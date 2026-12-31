#!/usr/bin/env ruby
# encoding: utf-8
# Una fila con --seccion cae en esa sección aunque no sea la última tabla.
require "tmpdir"
require "open3"
require "fileutils"

SRC = File.expand_path("..", __dir__)
fallas = []
def check(cond, msg)
  fallas << msg unless cond
end

LISTA = <<~MD
  # Películas

  ## Pendientes

  | Estado | Título |
  |---|---|
  | pendiente | Ya estaba |

  ## Vistas

  | Estado | Título |
  |---|---|
  | vista | Otra |
MD

Dir.mktmpdir("kos-lista-") do |tmp|
  kos = File.join(tmp, "kos")
  gitconfig = File.join(tmp, "gitconfig")
  File.write(gitconfig, "[safe]\n\tdirectory = *\n")
  env = { "GIT_CONFIG_GLOBAL" => gitconfig }
  _, st = Open3.capture2e(env, "git", "clone", "-q", SRC, kos)
  abort "No se pudo clonar" unless st.success?
  FileUtils.cp(File.join(SRC, "tools/kos_write.rb"), File.join(kos, "tools/kos_write.rb"))
  FileUtils.cp_r(File.join(SRC, "tools/lib/."), File.join(kos, "tools/lib"))
  g = ->(*a) { Open3.capture2e(env, "git", "-C", kos, "-c", "user.name=KOS", "-c", "user.email=kos@example.invalid", *a) }
  rel = "knowledge/lists/peliculas-prueba.md"
  File.write(File.join(kos, rel), LISTA)
  g.("add", rel)
  g.("commit", "-qm", "lista de prueba")
  w = ->(*a) { Open3.capture2e(env.merge("KOS_ROOT" => kos), "ruby", File.join(kos, "tools/kos_write.rb"), "--agente", "prueba", *a) }

  out, st = w.("lista", "--lista", "peliculas-prueba.md", "--seccion", "Pendientes", "--fila", "| pendiente | La que no es vista |")
  check(st.success?, "lista --seccion falló: #{out}")
  text = File.read(File.join(kos, rel))
  pend = text[/## Pendientes\n.*?## Vistas/m].to_s
  vistas = text[/## Vistas\n.*/m].to_s
  check(pend.include?("La que no es vista"), "la película pendiente no quedó en Pendientes")
  check(!vistas.include?("La que no es vista"), "la película pendiente cayó en Vistas")

  out, st = w.("list", "--list", "peliculas-prueba.md", "--section", "Pendientes", "--row", "| pendiente | Otra pendiente |")
  check(st.success?, "list --section falló: #{out}")
  text = File.read(File.join(kos, rel))
  pend = text[/## Pendientes\n.*?## Vistas/m].to_s
  vistas = text[/## Vistas\n.*/m].to_s
  check(pend.include?("Otra pendiente") && !vistas.include?("Otra pendiente"), "el alias en inglés no respetó la sección")

  antes = text.dup
  out, st = w.("lista", "--lista", "peliculas-prueba.md", "--seccion", "No existe", "--fila", "| x | y |")
  check(!st.success?, "aceptó una sección que no existe")
  check(File.read(File.join(kos, rel)) == antes, "escribió igual aunque la sección no existe")

  out, st = w.("lista", "--lista", "peliculas-prueba.md", "--fila", "| vista | Va al final |")
  check(st.success?, "lista sin sección falló: #{out}")
  text = File.read(File.join(kos, rel))
  vistas = text[/## Vistas\n.*/m].to_s
  check(vistas.include?("Va al final"), "sin --seccion no usó la última tabla")
end

if fallas.empty?
  puts "lista_test: OK"
  exit 0
else
  puts "lista_test FALLÓ:\n- #{fallas.join("\n- ")}"
  exit 1
end
