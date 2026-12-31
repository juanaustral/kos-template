#!/usr/bin/env ruby
# encoding: utf-8
# proyecto nuevo y proyecto estado en un KOS recién instalado, en español y en inglés.
require "tmpdir"
require "open3"
require "fileutils"
require "yaml"

SRC = File.expand_path("..", __dir__)
NOMBRE_FIJO = "J" + "uan"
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
    if File.file?(ficha)
      ficha_txt = File.read(ficha)
      check(ficha_txt.include?(lang == "en" ? "Owner: Ana" : "Propietario: Ana"), "la ficha #{lang} no usa el nombre del dueño")
      check(!ficha_txt.include?(NOMBRE_FIJO), "la ficha #{lang} sigue con el nombre fijo")
    end
    if File.file?(manifiesto)
      check(File.read(manifiesto).include?('owner: "Ana"') || File.read(manifiesto).include?("owner: Ana"), "el manifest #{lang} no guarda al dueño")
    end
    if lang == "en"
      out, st = escribir(kos, "task", "add", "--project", id, "--text", "Ana: call the builder")
    else
      out, st = escribir(kos, "tarea", "agregar", "--proyecto", id, "--texto", "Ana: pedir presupuesto")
    end
    check(st.success?, "tarea del dueño #{lang} falló: #{out}")
    legado = "projects/pendientes-" + ("j" + "uan") + ".md"
    pend = ["projects/pendientes.md", legado].map { |r| File.join(kos, r) }.find { |p| File.file?(p) }
    check(pend && File.read(pend).include?("Ana:"), "la vista de pendientes #{lang} no muestra la tarea del dueño")
    check(pend && !File.read(pend).include?(NOMBRE_FIJO), "la vista de pendientes #{lang} trae el nombre fijo") if pend
    out, st = escribir(kos, lang == "en" ? "closing" : "cierre")
    check(st.success?, "cierre #{lang} falló: #{out}")
    check(out.include?("kos.yaml") || out.include?("a mano") || out.include?("by hand"), "el cierre #{lang} no explica cómo completar la última línea: #{out}")
    check(!out.include?("Falta: (completar)\n") && !out.include?("Missing: (fill in)\n"), "el cierre #{lang} deja (completar) sin explicación")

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

    # Mismo estado con una nota: no falla.
    cmd = lang == "en" ? ["project", "status", "--id", id, "--status", estado_archivo, "--note", "see the box"] : ["proyecto", "estado", "--id", id, "--estado", estado_archivo, "--nota", "ver la caja"]
    out, st = escribir(kos, *cmd)
    check(st.success?, "mismo estado con nota #{lang} falló: #{out}")

    # Mover la fila a otro índice no pisa lo que hay sin guardar.
    archivados = File.join(kos, "projects/archivados.md")
    cabecera = File.read(File.join(kos, "projects/index.md")).lines.grep(/\A\|/).first(2).join
    File.write(archivados, "# Archivados\n\n#{cabecera}")
    File.open(File.join(kos, "projects/index.md"), "a") { |f| f.write("\nLINEA SIN GUARDAR\n") }
    sh(kos, "git", "add", "projects/archivados.md")
    sh(kos, "git", "commit", "-q", "-m", "archivados", "--", "projects/archivados.md")
    cmd = lang == "en" ? ["project", "status", "--id", id, "--status", estado_pausa] : ["proyecto", "estado", "--id", id, "--estado", estado_pausa]
    escribir(kos, *cmd)
    cmd = lang == "en" ? ["project", "status", "--id", id, "--status", estado_archivo] : ["proyecto", "estado", "--id", id, "--estado", estado_archivo]
    out, st = escribir(kos, *cmd)
    check(st.success?, "archivar con archivados.md #{lang} falló: #{out}")
    check(File.read(File.join(kos, "projects/index.md")).include?("LINEA SIN GUARDAR"), "mover la fila #{lang} pisó lo que había sin guardar en el índice")
    check(File.read(archivados).include?("`projects/#{id}`"), "la fila #{lang} no llegó a archivados.md")

    # Un pendientes.md escrito a mano no se pisa.
    vista = File.join(kos, "projects/pendientes.md")
    mio = "# Mis cosas\n\nEscrito a mano.\n"
    File.write(vista, mio)
    out, st = lang == "en" ? escribir(kos, "task", "add", "--project", id, "--text", "Ana: check the roof") : escribir(kos, "tarea", "agregar", "--proyecto", id, "--texto", "Ana: revisar el techo")
    check(st.success?, "tarea con pendientes a mano #{lang} falló: #{out}")
    check(File.read(vista) == mio, "se pisó un pendientes.md escrito a mano (#{lang})")
    sh(kos, "git", "checkout", "-q", "--", "projects/pendientes.md")

    cfg = File.read(File.join(kos, "kos.yaml"))
    cfg2 = cfg.sub(/nombre:\s*"?Ana"?/, 'nombre: ""').sub(/name:\s*"?Ana"?/, 'name: ""')
    File.write(File.join(kos, "kos.yaml"), cfg2)
    if lang == "en"
      out, st = escribir(kos, "project", "new", "--id", "shed", "--name", "Shed", "--goal", "Store the tools")
    else
      out, st = escribir(kos, "proyecto", "nuevo", "--id", "galpon", "--nombre", "Galpon", "--objetivo", "Guardar las herramientas")
    end
    check(!st.success? && out.include?("kos.yaml"), "sin nombre de dueño #{lang} no explica cómo cargarlo: #{out}")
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
