# Generador de la vista única de pendientes del dueño.
require "pathname"
require "yaml"
require "date"

module KosPendientes
  # En este KOS el archivo histórico se llama así. El exportador lo deja en projects/pendientes.md.
  RUTA = "projects/pendientes.md"
  module_function

  # Un KOS sin kos.yaml (anterior a la plantilla) sigue usando su nombre de siempre.
  SIN_CONFIGURACION = "titular"

  # ¿El texto es una vista que generó esta herramienta? Un archivo escrito a mano no se pisa.
  def generada?(texto)
    return true if texto.to_s.strip.empty?
    texto.match?(/\A# (Pendientes|Pending items)\b[^\n]*\n\n(Vista generada|Generated from|Falta el nombre|The owner name)/)
  end

  def dueno(root)
    path = Pathname.new(root).join("kos.yaml")
    return SIN_CONFIGURACION unless path.file?
    cfg = YAML.safe_load(path.read, permitted_classes: [Date, Time], aliases: true)
    return nil unless cfg.is_a?(Hash)
    box = cfg["dueno"] || cfg["owner"]
    return nil unless box.is_a?(Hash)
    name = (box["nombre"] || box["name"]).to_s.strip
    return nil if name.empty? || name.include?("{{")
    name
  rescue StandardError
    nil
  end

  def ingles?(root)
    path = Pathname.new(root).join("kos.yaml")
    return false unless path.file?
    path.read[/^lang:\s*(\w+)/, 1] == "en"
  rescue StandardError
    false
  end

  def sin_nombre(en)
    if en
      "# Pending items\n\nThe owner name is missing. Set `owner.name` in kos.yaml (or `dueno.nombre`). " \
        "A new install fills it in with `ruby tools/kos_init.rb --name \"Your name\"`.\n"
    else
      "# Pendientes\n\nFalta el nombre del dueño. Hay que completarlo en kos.yaml (`dueno.nombre` o `owner.name`). " \
        "Al instalar se carga con `ruby tools/kos_init.rb --nombre \"Tu nombre\"`.\n"
    end
  end

  def generar(root, overrides = {})
    root = Pathname.new(root)
    nombre = dueno(root)
    en = ingles?(root)
    return sin_nombre(en) unless nombre
    read = ->(rel) { overrides.fetch(rel) { root.join(rel).file? ? root.join(rel).read : "" } }
    marcas = ["Qué espera de #{nombre}:", "Waiting on #{nombre}:"]
    vigentes = []
    ids = []
    read.call("projects/index.md").lines.each do |line|
      next unless line.start_with?("|") && (m = line.match(/`projects\/([^`\/]+)`/))
      id = m[1]
      ids << id
      text = read.call("projects/#{id}/project.md")
      en_corto = text[/^## En corto\s*$([\s\S]*?)(?=^## |\z)/, 1] || text[/^## In short\s*$([\s\S]*?)(?=^## |\z)/, 1]
      next unless en_corto
      espera = en_corto.lines.find { |l| marcas.any? { |marca| l.match?(/^\s*- \*\*#{Regexp.escape(marca)}\*\*/i) } }
      next unless espera
      valor = espera.sub(/^\s*- \*\*[^*]+\*\*\s*/, "").strip
      vigentes << [line.split("|")[1].strip, id, valor] unless valor.empty? || valor.match?(/\A(?:nada(?: por ahora)?|nothing(?: for now)?)[.!]?\z/i)
    end
    tareas = []
    ids.sort.each do |id|
      %w[tareas.md tasks.md].each do |archivo|
        read.call("projects/#{id}/#{archivo}").lines.each do |line|
          next unless line.match?(/^\s*- \[ \]\s+#{Regexp.escape(nombre)}:/i)
          tareas << [id, line.sub(/^\s*- \[ \]\s+/, "").strip]
        end
      end
    end
    if en
      out = ["# Pending items for #{nombre}", "", "Generated from current project files and open tasks that start with `#{nombre}:`. Do not edit by hand.", "", "## From current project files", ""]
      out << (vigentes.empty? ? "- No pending items in the current project files." : nil)
      vigentes.each { |nom, id, espera| out << "- **#{nom}** (`projects/#{id}/project.md`): #{espera}" }
      out.compact!
      out.concat(["", "## Open tasks for #{nombre}", ""])
      out << (tareas.empty? ? "- No open tasks starting with `#{nombre}:`." : nil)
    else
      out = ["# Pendientes de #{nombre}", "", "Vista generada automáticamente desde las fichas vigentes y las tareas abiertas que empiezan con `#{nombre}:`. No editar a mano.", "", "## Según las fichas vigentes", ""]
      out << (vigentes.empty? ? "- No hay pendientes indicados en las fichas vigentes." : nil)
      vigentes.each { |nom, id, espera| out << "- **#{nom}** (`projects/#{id}/project.md`): #{espera}" }
      out.compact!
      out.concat(["", "## Tareas abiertas de #{nombre}", ""])
      out << (tareas.empty? ? "- No hay tareas abiertas que empiecen con `#{nombre}:`." : nil)
    end
    out.compact!
    tareas.each { |id, tarea| out << "- `projects/#{id}/tareas.md`: #{tarea}" } unless en
    tareas.each { |id, tarea| out << "- `projects/#{id}/tasks.md`: #{tarea}" } if en
    out.join("\n") + "\n"
  end
end
