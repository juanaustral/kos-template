#!/usr/bin/env ruby
# encoding: utf-8
# proyecto nuevo y proyecto estado en un KOS recién instalado, en español y en inglés.
require "tmpdir"
require "open3"
require "fileutils"
require "yaml"

SRC = File.expand_path("..", __dir__)
$fallas = []

def check(cond, msg)
  $fallas << msg unless cond
end

def sh(dir, *cmd)
  Open3.capture2e(*cmd, chdir: dir)
end

def instalar(tmp, lang)
  kos = File.join(tmp, "kos")
  FileUtils.mkdir_p(kos)
  system("rsync", "-a", "--exclude", ".git", "#{SRC}/", "#{kos}/")
  sh(kos, "git", "init", "-q", "-b", "main")
  sh(kos, "git", "config", "user.name", "KOS")
  sh(kos, "git", "config", "user.email", "kos@example.invalid")
  args = ["ruby", "tools/kos_init.rb", "--nombre", "Ana", "--areas", "Trabajo", "--modulos", "", "--ias", "", "--aprobadores", "Ana"]
  if lang == "en"
    args += ["--lang", "en", "--idioma", "English", "--trato", "informal", "--estilo", "brief"]
  else
    args += ["--idioma", "español", "--trato", "tú", "--estilo", "breve"]
  end
  out, st = sh(kos, *args)
  check(st.success?, "kos_init #{lang} falló: #{out}")
  sh(kos, "git", "add", "-A")
  out, st = sh(kos, "git", "commit", "-q", "-m", "instalado")
  check(st.success?, "commit de instalación #{lang} falló: #{out}")
  kos
end

def escribir(kos, *args)
  Open3.capture2e({ "KOS_ROOT" => kos }, "ruby", File.join(kos, "tools/kos_write.rb"), "--agente", "prueba", *args)
end

def validar(kos)
  Open3.capture2e("ruby", File.join(kos, "tools/kos_validate.rb"), kos)
end

def caso(lang)
  Dir.mktmpdir("kos-proyecto-#{lang}-") do |tmp|
    kos = instalar(tmp, lang)
    return if $fallas.any? { |f| f.include?("kos_init #{lang}") || f.include?("commit de instalación #{lang}") }
    if lang == "en"
      out, st = escribir(kos, "project", "new", "--id", "house", "--name", "House", "--goal", "Tidy the loft")
      id = "house"
      tasks = "tasks.md"
      estado_pausa = "paused"
      estado_archivo = "archived"
      linea = /^Status: /
    else
      out, st = escribir(kos, "proyecto", "nuevo", "--id", "casa", "--nombre", "Casa", "--objetivo", "Ordenar el altillo")
      id = "casa"
      tasks = "tareas.md"
      estado_pausa = "pausado"
      estado_archivo = "archivado"
      linea = /^Estado: /
    end
    check(st.success?, "proyecto nuevo #{lang} falló: #{out}")
    ficha = File.join(kos, "projects", id, "project.md")
    manifiesto = File.join(kos, "projects", id, "manifest.yaml")
    check(File.file?(ficha), "falta la ficha #{lang}")
    check(File.file?(File.join(kos, "projects", id, tasks)), "falta #{tasks} en #{lang}")
    check(File.read(ficha).match?(linea), "la ficha #{lang} no tiene la línea de estado") if File.file?(ficha)
    reg = YAML.load_file(File.join(kos, "registry/projects.yaml"))
    item = reg["projects"].find { |p| p["id"] == id }
    check(item && item["lifecycle"] == "active", "el registro #{lang} no quedó active: #{item.inspect}")
    indice = File.read(File.join(kos, "projects/index.md"))
    check(indice.include?("`projects/#{id}`"), "el índice #{lang} no tiene la fila")
    vout, vst = validar(kos)
    check(vst.success? && vout.include?("Errores: 0"), "validador tras alta #{lang}: #{vout.lines.grep(/ERROR|Errores/).join}")

    cmd = lang == "en" ? ["project", "status", "--id", id, "--status", estado_pausa] : ["proyecto", "estado", "--id", id, "--estado", estado_pausa]
    out, st = escribir(kos, *cmd)
    check(st.success?, "proyecto estado pausa #{lang} falló: #{out}")
    item = YAML.load_file(File.join(kos, "registry/projects.yaml"))["projects"].find { |p| p["id"] == id }
    check(item && item["lifecycle"] == "paused", "pausa #{lang} no quedó paused")
    check(File.read(manifiesto).include?("lifecycle: paused"), "el manifest #{lang} no dice paused") if File.file?(manifiesto)
    check(File.read(ficha).match?(linea), "la ficha #{lang} perdió la línea de estado") if File.file?(ficha)

    cmd = lang == "en" ? ["project", "status", "--id", id, "--status", estado_archivo] : ["proyecto", "estado", "--id", id, "--estado", estado_archivo]
    out, st = escribir(kos, *cmd)
    check(st.success?, "proyecto estado archivo #{lang} falló: #{out}")
    item = YAML.load_file(File.join(kos, "registry/projects.yaml"))["projects"].find { |p| p["id"] == id }
    check(item && item["lifecycle"] == "archived", "archivo #{lang} no quedó archived")
    indice = File.read(File.join(kos, "projects/index.md"))
    check(indice.include?("`projects/#{id}`"), "al archivar #{lang} la fila salió del índice (no hay archivados.md)")
    vout, vst = validar(kos)
    check(vst.success? && vout.include?("Errores: 0"), "validador tras archivar #{lang}: #{vout.lines.grep(/ERROR|Errores/).join}")
  end
end

caso("es")
caso("en")

if $fallas.empty?
  puts "proyecto_test: OK"
  exit 0
else
  puts "proyecto_test FALLÓ:\n- #{$fallas.join("\n- ")}"
  exit 1
end
