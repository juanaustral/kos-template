# Generador de la vista única de pendientes de titular.
require "pathname"

module KosPendientes
  RUTA = "projects/pendientes.md"
  module_function

  def generar(root, overrides = {})
    root = Pathname.new(root)
    read = ->(rel) { overrides.fetch(rel) { root.join(rel).file? ? root.join(rel).read : "" } }
    vigentes = []
    ids = []
    read.call("projects/index.md").lines.each do |line|
      next unless line.start_with?("|") && (m = line.match(/`projects\/([^`\/]+)`/))
      id = m[1]
      ids << id
      text = read.call("projects/#{id}/project.md")
      en_corto = text[/^## En corto\s*$([\s\S]*?)(?=^## |\z)/, 1]
      next unless en_corto
      espera = en_corto.lines.find { |l| l.match?(/^\s*- \*\*Qué espera de titular:\*\*/i) }
      next unless espera
      valor = espera.sub(/^\s*- \*\*Qué espera de titular:\*\*\s*/, "").strip
      vigentes << [line.split("|")[1].strip, id, valor] unless valor.empty? || valor.match?(/\A(?:nada(?: por ahora)?)[.!]?\z/i)
    end
    tareas = []
    ids.sort.each do |id|
      read.call("projects/#{id}/tareas.md").lines.each do |line|
        next unless line.match?(/^\s*- \[ \]\s+titular:/i)
        tareas << [id, line.sub(/^\s*- \[ \]\s+/, "").strip]
      end
    end
    out = ["# Pendientes de titular", "", "Vista generada automáticamente desde las fichas vigentes y las tareas abiertas que empiezan con `titular:`. No editar a mano.", "", "## Según las fichas vigentes", ""]
    if vigentes.empty?
      out << "- No hay pendientes indicados en las fichas vigentes."
    else
      vigentes.each { |nombre, id, espera| out << "- **#{nombre}** (`projects/#{id}/project.md`): #{espera}" }
    end
    out.concat(["", "## Tareas abiertas de titular", ""])
    if tareas.empty?
      out << "- No hay tareas abiertas que empiecen con `titular:`."
    else
      tareas.each { |id, tarea| out << "- `projects/#{id}/tareas.md`: #{tarea}" }
    end
    out.join("\n") + "\n"
  end
end
