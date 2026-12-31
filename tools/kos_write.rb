#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }

# kos_write.rb — Puerta única de escritura en KOS para varios agentes de IA a la vez.
#
# Uso: ruby tools/kos_write.rb --agente <nombre> <operación> [opciones]   (o KOS_AGENTE=<nombre>)
#   tarea agregar --proyecto ID --texto "Título — contexto" [--seccion "Por hacer"] [--hecha] [--detalle "segunda línea"]
#   tarea cerrar  --proyecto ID --buscar "parte del título"
#   inbox         --titulo "Tema" (--texto "..." | --archivo F | --archivo -)
#   decision      --titulo "..." --proyecto ID (--texto | --archivo)     # número asignado sin choques, estado: propuesta
#   lista         --lista movies.md --fila "| a | b |" [--seccion "Pendientes"]
#                                              # sin --seccion, la fila va a la última tabla; con --seccion, a la tabla de esa sección
#   archivo       --ruta R --archivo F        # crea o reemplaza un archivo entero (para lo que no tiene operación)
#   proyecto nuevo --id ID --nombre "Nombre" --objetivo "..." [--prioridad N] [--estado activo] [--nota "..."] [--codigo "dónde vive"]
#                                              # alta completa en un solo commit: manifest, project.md, tareas.md, links.md, registro e índice
#                                              # (la fila va a projects/index.md, o a projects/archivados.md si el estado es archivado o finalizado)
#                                              # (estados: activo, pausado, archivado, finalizado; id: minúsculas, números y guiones)
#   proyecto estado --id ID --estado ESTADO [--nota "..."] # actualiza manifest, registro, índice y ficha en una transacción
#                                              # estados: activo, activo-operativo, pausado, postergado, en-planificacion, archivado, finalizado, cerrado
#                                              # si el estado pasa a archivado, finalizado o cerrado (o vuelve), mueve la fila entre index.md y archivados.md
#   pendientes regenerar                      # regenera projects/pendientes.md (también entra solo en la misma transacción si se toca una ficha o tareas.md)
#   tomar         --proyecto ID [--minutos 30] [--nota "..."]   # reclamo: "estoy trabajando en esto"
#   soltar        --proyecto ID
#   reclamos                                  # quién está trabajando en qué
#   cierre        [--desde "3 hours ago"]     # arma el Cierre con los commits de este agente
#
# Garantías:
# - Un candado (.git/kos-write.lock) hace que las escrituras pasen de a una: nadie pisa a nadie.
# - El commit contiene solo este cambio, aplicado sobre HEAD, con el agente como autor. Los cambios
#   sin commitear de otros agentes en el mismo archivo se conservan en disco y no entran al commit.
# - Antes de commitear valida el árbol resultante; si aparece un error nuevo, no escribe nada.
# - No usa el índice compartido de Git para commitear: no choca con index.lock.
# Sale con 0 si escribió, 1 si falló la validación o la operación, 2 si el uso es incorrecto, 3 si hay un reclamo ajeno.

require "optparse"
require "pathname"
require "fileutils"
require "open3"
require "json"
require "date"
require "time"
require "tmpdir"
require "rubygems/package"
require "stringio"
require "yaml"
require_relative "lib/kos_pendientes"

ROOT = Pathname.new(ENV["KOS_ROOT"] || File.join(__dir__, "..")).expand_path
require_relative "lib/kos_como_servicio"
KosComoServicio.relanzar(File.realpath(__FILE__), ROOT)
MODO_ARCHIVO = KosComoServicio.modo_archivo(ROOT)
git_dir = Pathname.new(Open3.capture2("git", "-C", ROOT.to_s, "rev-parse", "--git-dir").first.strip)
git_dir = ROOT.join(git_dir) unless git_dir.absolute?
LOCK_FILE = git_dir.join("kos-write.lock")
CLAIMS_FILE = git_dir.join("kos-claims.json")
TODAY = Date.today.iso8601
# Formatos según el idioma del KOS (kos.yaml → lang: en); sin kos.yaml o sin lang, español.
EN = (File.read(ROOT.join("kos.yaml"))[/^lang:\s*(\w+)/, 1] == "en" rescue false)
def t(es, en) = (ENV["KOS_LANG"] ? ENV["KOS_LANG"] == "en" : EN) ? en : es
L = if EN
      { tasks: "tasks.md", created: "created", done: "done", proposed: "proposed",
        sections: { "Por hacer" => "To do", "En curso" => "In progress", "Hechas" => "Done", "Bloqueadas" => "Blocked", "Backlog" => "Backlog" },
        inbox: %w[Source Date Status Sensitivity], sensitivity: "internal",
        msg_task: "new task", msg_done: "task done", msg_row: "new row in" }
    else
      { tasks: "tareas.md", created: "creada", done: "hecha", proposed: "propuesta", sections: {},
        inbox: %w[Origen Fecha Estado Sensibilidad], sensitivity: "interna",
        msg_task: "tarea nueva", msg_done: "tarea hecha", msg_row: "fila nueva en" }
    end
def section(name) = L[:sections].fetch(name, name)
def tasks_rel(proyecto) = "projects/#{proyecto}/#{L[:tasks]}"

class KosError < StandardError
  attr_reader :code
  def initialize(msg, code = 1)
    super(msg)
    @code = code
  end
end

# Comandos y opciones también en inglés (los nombres en español siguen valiendo).
OPT_EN = { "--project" => "--proyecto", "--text" => "--texto", "--section" => "--seccion", "--search" => "--buscar", "--title" => "--titulo",
           "--file" => "--archivo", "--list" => "--lista", "--row" => "--fila", "--path" => "--ruta", "--note" => "--nota", "--since" => "--desde",
           "--message" => "--mensaje", "--minutes" => "--minutos", "--done" => "--hecha", "--detail" => "--detalle", "--agent" => "--agente",
           "--help" => "--ayuda", "--name" => "--nombre", "--goal" => "--objetivo", "--priority" => "--prioridad",
           "--status" => "--estado", "--code" => "--codigo" }.freeze
OP_EN = { "task" => "tarea", "list" => "lista", "file" => "archivo", "take" => "tomar", "release" => "soltar", "claims" => "reclamos", "closing" => "cierre", "project" => "proyecto" }.freeze
SUB_EN = { "add" => "agregar", "close" => "cerrar", "new" => "nuevo", "status" => "estado" }.freeze
ARGV.map! { |a| OPT_EN.fetch(a, a) }
opts = { seccion: "Por hacer", minutos: 30, desde: "12 hours ago" }
parser = OptionParser.new do |o|
  o.banner = t("Uso: ruby tools/kos_write.rb --agente NOMBRE <operación> [opciones]", "Usage: ruby tools/kos_write.rb --agent NAME <operation> [options]")
  o.on("--agente NOMBRE") { |v| opts[:agente] = v }
  %i[proyecto texto seccion buscar titulo archivo lista fila ruta nota desde mensaje id nombre objetivo prioridad estado codigo].each do |k|
    o.on("--#{k} VALOR") { |v| opts[k] = v; opts[:seccion_explicita] = true if k == :seccion }
  end
  o.on("--minutos N", Integer) { |v| opts[:minutos] = v }
  o.on("--hecha", t("La tarea se registra ya hecha", "The task is recorded as already done")) { opts[:hecha] = true }
  o.on("--detalle TEXTO", t("Segunda línea, sangrada", "Second line, indented")) { |v| opts[:detalle] = v }
  o.on("--ayuda") { puts File.read(__FILE__)[/^# kos_write.*?^# Sale con[^\n]*/m].gsub(/^# ?/, ""); exit }
end
parser.parse!
op = ARGV.shift
op = OP_EN.fetch(op, op)
sub = ARGV.shift if %w[tarea proyecto pendientes].include?(op)
sub = SUB_EN.fetch(sub, sub) if sub
agente = (opts[:agente] || ENV["KOS_AGENTE"]).to_s.strip.downcase

def git(*args, env: {}, stdin: nil, ok: true)
  out, err, st = Open3.capture3(env, "git", "-C", ROOT.to_s, *args, stdin_data: stdin.to_s, binmode: true)
  raise KosError, t("git #{args.first} falló: #{err.strip[0, 300]}", "git #{args.first} failed: #{err.strip[0, 300]}") if ok && !st.success?
  [out.force_encoding(Encoding::UTF_8), st.success?]
end

def head_text(rel)
  out, ok = git("show", "HEAD:#{rel}", ok: false)
  ok ? out : nil
end

def slug(text)
  text.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")[0, 60]
end

def with_lock(timeout = 120)
  File.open(LOCK_FILE, File::RDWR | File::CREAT, MODO_ARCHIVO) do |f|
    File.chmod(MODO_ARCHIVO, LOCK_FILE) rescue nil # con umask 022 quedaría cerrado para los otros usuarios del grupo
    deadline = Time.now + timeout
    until f.flock(File::LOCK_EX | File::LOCK_NB)
      raise KosError, t("KOS ocupado más de #{timeout}s (candado #{LOCK_FILE})", "KOS busy for more than #{timeout}s (lock #{LOCK_FILE})") if Time.now > deadline
      sleep 0.2
    end
    yield
  end
end

def read_body(opts)
  return opts[:texto] if opts[:texto]
  return $stdin.read if opts[:archivo] == "-"
  return File.read(opts[:archivo], encoding: "utf-8") if opts[:archivo]
  raise KosError.new(t("Falta --texto o --archivo", "Missing --texto or --archivo"), 2)
end

def need(opts, *keys)
  keys.each { |k| raise KosError.new(t("Falta --#{k}", "Missing --#{k}"), 2) if opts[k].to_s.strip.empty? }
end

def free_path(rel)
  base = rel.sub(/\.md\z/, "")
  candidate = rel
  n = 1
  while ROOT.join(candidate).exist? || head_text(candidate)
    n += 1
    candidate = "#{base}-#{n}.md"
  end
  candidate
end

# --- Validación: errores nuevos del árbol resultante respecto de HEAD ---
def validation_errors(tree)
  Dir.mktmpdir("kos-write-") do |tmp|
    archive, = Open3.capture2("git", "-C", ROOT.to_s, "archive", "--format=tar", tree, binmode: true)
    Gem::Package::TarReader.new(StringIO.new(archive)).each do |entry| # sin tar externo: anda igual en Windows
      dest = File.join(tmp, entry.full_name)
      if entry.directory?
        FileUtils.mkdir_p(dest)
      elsif entry.file?
        FileUtils.mkdir_p(File.dirname(dest))
        File.binwrite(dest, entry.read.to_s)
      end
    end
    out, = Open3.capture2e("ruby", ROOT.join("tools/kos_validate.rb").to_s, tmp)
    out.force_encoding(Encoding::UTF_8).lines.grep(/\AERROR /).map { |l| l.gsub(tmp, "").strip }
  end
end

# --- Zona crítica: estas rutas no se escriben por acá; se piden con tools/kos_aprobar.rb ---
# La lista sale de registry/zonas.yaml tal como está en HEAD (editar el archivo en disco no la cambia).
ZONA_CRITICA_RESPALDO = %w[AGENTS.md ONBOARDING/ tools/ registry/zonas.yaml .claude/ .github/ .gitignore].freeze
def zona_critica?(rel)
  zonas = YAML.safe_load(head_text("registry/zonas.yaml").to_s) rescue nil
  rutas = Array(zonas.is_a?(Hash) ? zonas.dig("critica", "rutas") : nil)
  rutas = ZONA_CRITICA_RESPALDO if rutas.empty?
  rutas.any? { |z| rel == z || rel.start_with?(z.end_with?("/") ? z : "#{z}/") }
end

# --- Transacción: aplica cambios sobre HEAD (para el commit) y sobre el disco (para conservar lo ajeno) ---
# changes: { "ruta" => ->(texto_o_nil) { nuevo_texto } }
def transact(changes, agente, message)
  changes.each_key do |rel|
    raise KosError.new(t("#{rel} es zona crítica: no se escribe con kos_write. Requiere la aprobación del titular: tools/kos_aprobar.rb solicitar.", "#{rel} is in the critical zone: it is not written with kos_write. It needs the owner's approval: tools/kos_aprobar.rb request."), 4) if zona_critica?(rel)
  end
  if changes.key?(KosPendientes::RUTA)
    ruta = ROOT.join(KosPendientes::RUTA)
    actuales = [head_text(KosPendientes::RUTA), (ruta.read(encoding: "utf-8") if ruta.file?)]
    unless actuales.all? { |x| KosPendientes.generada?(x) }
      aviso = t("#{KosPendientes::RUTA} está escrito a mano: no lo toco.", "#{KosPendientes::RUTA} was written by hand: left as it is.")
      changes = changes.reject { |rel, _| rel == KosPendientes::RUTA }
      raise KosError, aviso if changes.empty?
      warn aviso
    end
  end
  3.times do
    head, = git("rev-parse", "HEAD")
    head.strip!
    plan = changes.map do |rel, fn|
      in_head = head_text(rel)
      disk = ROOT.join(rel).file? ? File.read(ROOT.join(rel), encoding: "utf-8") : nil
      new_head = fn.call(in_head)
      new_disk = disk == in_head ? new_head : fn.call(disk)
      [rel, new_head, new_disk]
    end
    if changes.key?(KosPendientes::RUTA)
      head_overrides = plan.to_h { |rel, text, _disk| [rel, text] }
      disk_overrides = plan.to_h { |rel, _text, disk| [rel, disk] }
      generated_head = KosPendientes.generar(ROOT, head_overrides)
      generated_disk = KosPendientes.generar(ROOT, disk_overrides)
      plan.map! { |rel, text, disk| rel == KosPendientes::RUTA ? [rel, generated_head, generated_disk] : [rel, text, disk] }
    end

    Dir.mktmpdir("kos-index-") do |tmp|
      env = { "GIT_INDEX_FILE" => File.join(tmp, "index") }
      git("read-tree", head, env: env)
      plan.each do |rel, new_head, _|
        blob, = git("hash-object", "-w", "--stdin", stdin: new_head)
        git("update-index", "--add", "--cacheinfo", "100644,#{blob.strip},#{rel}", env: env)
      end
      tree, = git("write-tree", env: env)
      tree.strip!
      head_tree, = git("rev-parse", "#{head}^{tree}")
      fresh = validation_errors(tree) - validation_errors(head_tree.strip)
      raise KosError, t("La validación falló; no se escribió nada:\n#{fresh.join("\n")}", "Validation failed; nothing was written:\n#{fresh.join("\n")}") unless fresh.empty?

      # Autor y committer: si no se fija el committer, Git usa la cuenta de la máquina
      # (y, sin un nombre de equipo con punto, se niega a guardar).
      nombre = agente.split(/[\/_-]/).map(&:capitalize).join("/")
      email = "#{agente.tr("/", "-")}@kos.local"
      author = { "GIT_AUTHOR_NAME" => nombre, "GIT_AUTHOR_EMAIL" => email,
                 "GIT_COMMITTER_NAME" => nombre, "GIT_COMMITTER_EMAIL" => email }
      commit, = git("commit-tree", tree, "-p", head, "-m", message, env: author)
      commit.strip!
      _, moved = git("update-ref", "-m", "kos_write: #{message[0, 60]}", "HEAD", commit, head, ok: false)
      next unless moved # alguien commiteó por fuera entre medio: se reintenta sobre el HEAD nuevo

      plan.each do |rel, new_head, new_disk|
        path = ROOT.join(rel)
        FileUtils.mkdir_p(path.dirname)
        tmpfile = path.dirname.join(".#{path.basename}.kos-tmp-#{$$}")
        File.write(tmpfile, new_disk)
        File.chmod(MODO_ARCHIVO, tmpfile)
        File.rename(tmpfile, path)
        sync_index(rel, head, new_head)
      end
      return commit
    end
  end
  raise KosError, t("HEAD cambió tres veces seguidas; prueba de nuevo", "HEAD changed three times in a row; try again")
end

# Deja el índice compartido igual a HEAD para ese archivo, salvo que otro agente tenga algo preparado ahí.
def sync_index(rel, old_head, new_text)
  staged, = git("ls-files", "-s", "--", rel, ok: false)
  old_blob, had = git("rev-parse", "#{old_head}:#{rel}", ok: false)
  return unless staged.strip.empty? ? !had : staged.split[1] == old_blob.strip
  blob, = git("hash-object", "-w", "--stdin", stdin: new_text)
  20.times do
    _, ok = git("update-index", "--add", "--cacheinfo", "100644,#{blob.strip},#{rel}", ok: false)
    return if ok
    sleep 0.5
  end
  warn t("Aviso: no pude actualizar el índice para #{rel} (index.lock ocupado); git status puede mostrarlo raro.", "Note: could not update the index for #{rel} (index.lock busy); git status may look odd.")
end

# --- Reclamos ---
def claims
  data = CLAIMS_FILE.file? ? JSON.parse(CLAIMS_FILE.read) : {}
  data.select { |_k, c| Time.parse(c["hasta"]) > Time.now }
rescue JSON::ParserError
  {}
end

def save_claims(data)
  File.write(CLAIMS_FILE, JSON.pretty_generate(data))
  File.chmod(MODO_ARCHIVO, CLAIMS_FILE)
end

def warn_claim(proyecto, agente)
  c = claims[proyecto]
  warn t("Aviso: #{c["agente"]} está trabajando en #{proyecto} hasta #{c["hasta"][11, 5]} (#{c["nota"]})", "Note: #{c["agente"]} is working on #{proyecto} until #{c["hasta"][11, 5]} (#{c["nota"]})") if c && c["agente"] != agente
end

# --- Operaciones sobre texto ---
def insert_in_section(text, section, line)
  raise KosError, t("El archivo no existe en HEAD", "The file does not exist in HEAD") if text.nil?
  lines = text.lines
  i = lines.index { |l| l.strip == "## #{section}" } or raise KosError, t("No hay sección '## #{section}'", "There is no section '## #{section}'")
  j = i + 1
  j += 1 while lines[j]&.strip&.empty?
  lines.insert(j, "#{line}\n")
  lines.insert(j + 1, "\n") unless lines[j + 1].nil? || lines[j + 1].start_with?("- ", "  ")
  lines.join
end

def close_task(text, needle)
  raise KosError, t("El archivo no existe en HEAD", "The file does not exist in HEAD") if text.nil?
  lines = text.lines
  hits = lines.each_index.select { |k| lines[k].start_with?("- [ ]") && lines[k].downcase.include?(needle.downcase) }
  raise KosError, t("Ninguna tarea abierta contiene '#{needle}'", "No open task contains '#{needle}'") if hits.empty?
  raise KosError, t("Hay #{hits.size} tareas abiertas con '#{needle}'; sé más preciso", "#{hits.size} open tasks contain '#{needle}'; be more specific") if hits.size > 1
  k = hits.first
  block = [lines[k]]
  block << lines[k + block.size] while lines[k + block.size]&.match?(/\A {2,}\S/)
  lines.slice!(k, block.size)
  block[0] = block[0].sub("- [ ]", "- [x]").sub(/\s*\((creada|created) [^)]*\)\s*$/, "").rstrip + " (#{L[:done]} #{TODAY})\n"
  # Algunos proyectos llaman a la sección "## Hecho" en vez de "## Hechas".
  hechas = ["Hechas", "Hecho"].map { |n| section(n) }.find { |n| lines.any? { |l| l.strip == "## #{n}" } } || section("Hechas")
  insert_in_section(lines.join, hechas, block.join.chomp)
end

def append_table_row(text, row)
  raise KosError, t("La lista no existe en HEAD", "The list does not exist in HEAD") if text.nil?
  lines = text.lines
  last = lines.rindex { |l| l.start_with?("|") } or raise KosError, t("La lista no tiene tabla", "The list has no table")
  lines.insert(last + 1, "#{row.strip}\n")
  lines.join
end

# La fila entra en la tabla de esa sección, no en la última del archivo.
def append_row_in_section(text, section, row)
  raise KosError, t("La lista no existe en HEAD", "The list does not exist in HEAD") if text.nil?
  lines = text.lines
  i = lines.index { |l| l.strip == "## #{section}" }
  raise KosError, t("No hay sección '## #{section}'", "There is no section '## #{section}'") unless i
  fin = (i + 1...lines.size).find { |k| lines[k].start_with?("#") } || lines.size
  last = nil
  (i + 1...fin).each { |k| last = k if lines[k].start_with?("|") }
  raise KosError, t("La sección '## #{section}' no tiene tabla", "Section '## #{section}' has no table") unless last
  lines.insert(last + 1, "#{row.strip}\n")
  lines.join
end

# --- Proyecto nuevo: archivos que el validador exige juntos (manifest, project.md, registro) ---
ESTADOS_PROYECTO = { "activo" => "active", "pausado" => "paused", "archivado" => "archived", "finalizado" => "finished" }.freeze
ESTADOS_CAMBIO = { "activo" => "active", "activo-operativo" => "active-operational", "pausado" => "paused", "postergado" => "deferred", "en-planificacion" => "planning", "archivado" => "archived", "finalizado" => "finished", "cerrado" => "finished" }.freeze
# El comando acepta el nombre en español o en inglés. Adentro se usa la clave en español.
ALIASES_ESTADO = ESTADOS_CAMBIO.keys.to_h { |k| [k, k] }.merge(
  "active" => "activo", "paused" => "pausado", "archived" => "archivado", "finished" => "finalizado", "closed" => "cerrado",
  "deferred" => "postergado", "planning" => "en-planificacion", "active-operational" => "activo-operativo"
).freeze
VISIBLE_ESTADO = {
  "es" => { "activo" => "activo", "pausado" => "pausado", "archivado" => "archivado", "finalizado" => "finalizado", "cerrado" => "cerrado", "postergado" => "postergado", "en-planificacion" => "en planificación", "activo-operativo" => "activo operativo" },
  "en" => { "activo" => "active", "pausado" => "paused", "archivado" => "archived", "finalizado" => "finished", "cerrado" => "closed", "postergado" => "deferred", "en-planificacion" => "planning", "activo-operativo" => "active operational" }
}.freeze

def canon_estado(raw, tabla)
  key = ALIASES_ESTADO[raw.to_s.strip.downcase]
  key if key && tabla.key?(key)
end

def visible_estado(canon) = VISIBLE_ESTADO[EN ? "en" : "es"].fetch(canon)

def estados_validos(tabla)
  tabla.keys.map { |k| v = VISIBLE_ESTADO["en"][k]; v == k ? k : "#{k} (#{v})" }.join(", ")
end

def update_project_status(text, id, lifecycle)
  raise KosError, "No existe el archivo del proyecto en HEAD" if text.nil?
  raise KosError, "No se encontró lifecycle en projects/#{id}/manifest.yaml" unless text.match?(/^lifecycle:\s*\S+/)
  text.sub(/^lifecycle:[ \t]*\S+/, "lifecycle: #{lifecycle}")
end

def update_registry_status(text, id, lifecycle)
  raise KosError, "registry/projects.yaml no existe en HEAD" if text.nil?
  lines = text.lines
  start = lines.index { |line| line.match?(/^  - id: #{Regexp.escape(id)}\s*$/) }
  raise KosError, "El proyecto #{id} no está en el registro" unless start
  finish = (start + 1...lines.size).find { |i| lines[i].match?(/^  - id:/) } || lines.size
  idx = (start...finish).find { |i| lines[i].match?(/^    lifecycle:/) }
  raise KosError, "El registro de #{id} no tiene lifecycle" unless idx
  lines[idx] = lines[idx].sub(/lifecycle:\s*\S+/, "lifecycle: #{lifecycle}")
  lines.join
end

def update_index_status(text, id, visible, label = nil)
  raise KosError, "projects/index.md no existe en HEAD" if text.nil?
  lines = text.lines
  idx = lines.index { |line| line.start_with?("|") && line.include?("`projects/#{id}`") }
  raise KosError, "No hay fila de #{id} en projects/index.md" unless idx
  cols = lines[idx].split("|")
  # Si el índice ya dice este estado, no se pisa (se conservan fecha y detalle)
  return text if label && cols[2].to_s.strip.downcase.match?(/\A#{Regexp.escape(label.downcase)}(?! operativo)(\s|\(|;|\z)/)
  cols[2] = " #{visible} "
  lines[idx] = cols.join("|")
  lines.join
end

# --- Índice de proyectos partido: vigentes en index.md; archivados, cerrados y finalizados en archivados.md ---
INDICE_VIGENTES = "projects/index.md"
INDICE_ARCHIVADOS = "projects/archivados.md"
ESTADOS_CERRADOS = %w[archivado finalizado cerrado].freeze

# Si no existe el índice de archivados (una instalación nueva de la plantilla), la fila se queda en index.md.
def indice_para(estado)
  return INDICE_VIGENTES unless ESTADOS_CERRADOS.include?(estado)
  head_text(INDICE_ARCHIVADOS) ? INDICE_ARCHIVADOS : INDICE_VIGENTES
end

def project_row_index(lines, id) = lines.index { |line| line.start_with?("|") && line.include?("`projects/#{id}`") }

# Cambios del índice para pasar el proyecto a `estado`: actualiza su fila y, si corresponde, la mueve de un archivo al otro.
def index_changes_for_status(id, estado, visible, detail, label)
  src = [INDICE_VIGENTES, INDICE_ARCHIVADOS].find { |f| (txt = head_text(f)) && project_row_index(txt.lines, id) }
  raise KosError, t("No hay fila de #{id} en #{INDICE_VIGENTES} ni en #{INDICE_ARCHIVADOS}", "No row for #{id} in #{INDICE_VIGENTES} or #{INDICE_ARCHIVADOS}") unless src
  dest = indice_para(estado)
  updated = update_index_status(head_text(src), id, "#{visible} (#{detail})", label)
  return { src => ->(tx) { update_index_status(tx, id, "#{visible} (#{detail})", label) } } if src == dest
  row = updated.lines[project_row_index(updated.lines, id)]
  quitar = ->(tx) { tx.lines.reject { |l| l.start_with?("|") && l.include?("`projects/#{id}`") }.join }
  { src => quitar, dest => ->(tx) { append_table_row(tx, row) } }
end

def update_project_status_line(text, id, visible, note)
  raise KosError, t("projects/#{id}/project.md no existe en HEAD", "projects/#{id}/project.md does not exist in HEAD") if text.nil?
  lines = text.lines
  idx = lines.index { |line| line.start_with?("Estado:", "Status:") }
  raise KosError, t("Falta la línea Estado: en projects/#{id}/project.md", "Missing the Status: line in projects/#{id}/project.md") unless idx
  previous = lines[idx].sub(/^(Estado|Status):\s*/, "").strip
  # Si la ficha ya dice este estado, no se pisa (se conservan fecha y detalle)
  return text if previous.downcase.match?(/\A#{Regexp.escape(visible.downcase)}(?! operativo| operational)(\s|\(|;|[.,]|\z)/) && note.to_s.strip.empty?
  detail = "#{TODAY}#{note.to_s.strip.empty? ? "" : "; #{note.strip}"}"
  prefijo = EN ? "Status" : "Estado"
  antes = EN ? "before" : "antes"
  lines[idx] = "#{prefijo}: #{visible.capitalize} (#{detail}); #{antes}: #{previous}\n"
  lines.join
end

def append_project_registry(text, id, nombre, lifecycle, prioridad, nota)
  raise KosError, t("registry/projects.yaml no existe en HEAD", "registry/projects.yaml does not exist in HEAD") if text.nil?
  raise KosError.new(t("El proyecto #{id} ya está en el registro", "Project #{id} is already in the registry"), 2) if text.match?(/^\s*- id: #{Regexp.escape(id)}\s*$/)
  entry = "  - id: #{id}\n    name: #{nombre.to_json}\n    lifecycle: #{lifecycle}\n    priority: #{prioridad}\n    confidence: medium\n    path: projects/#{id}\n"
  entry += "    registry_note: #{nota.to_json}\n" unless nota.to_s.strip.empty?
  text.end_with?("\n") ? text + entry : text + "\n" + entry
end

def dueno_exigido
  nombre = KosPendientes.dueno(ROOT)
  return nombre if nombre
  raise KosError.new(t(
    "Falta el nombre del dueño. Hay que completarlo en kos.yaml (dueno.nombre o owner.name), o instalar con ruby tools/kos_init.rb --nombre \"Tu nombre\".",
    "The owner name is missing. Set it in kos.yaml (dueno.nombre or owner.name), or install with ruby tools/kos_init.rb --name \"Your name\"."
  ), 2)
end

def new_project_files(o)
  id = o[:id]
  lifecycle = ESTADOS_PROYECTO.fetch(o[:estado])
  visible = visible_estado(o[:estado])
  nombre = o[:nombre].strip
  dueno = dueno_exigido
  codigo = o[:codigo].to_s.strip
  codigo = codigo.empty? ? t("todavía no hay (a definir)", "not set yet") : codigo
  hecho = EN ? "no-deploy-without-owner-approval" : "sin-despliegue-sin-aprobacion-del-dueno"
  manifest = "schema_version: 1\nproject_id: #{id}\nname: #{nombre.to_json}\nlifecycle: #{lifecycle}\npriority: #{o[:prioridad]}\nowner: #{dueno.to_json}\n" \
             "context:\n  areas: []\nskills: {enabled: [], planned: []}\n" \
             "tools:\n  read: [projects/#{id}]\n  write: [projects/#{id}]\nmemory: {scope: \"project:#{id}\", cross_project: deny}\n" \
             "security: {max_autonomy: A2, sensitivity: internal}\ndefinition_of_done:\n  - codigo-en-repositorio\n  - #{hecho}\n"
  if EN
    project = "# #{nombre}\n\nID: `#{id}`\nScope: `project:#{id}`\nStatus: #{visible.capitalize}\nOwner: #{dueno}\nRegistered: #{TODAY}\n\n" \
              "## Goal\n\n#{o[:objetivo].strip}\n\n## Where things live\n\n- **Status and tasks:** this project and `#{L[:tasks]}`.\n- **Code:** #{codigo}.\n- **Links:** `links.md`.\n\n" \
              "## Next action\n\nAdd the first tasks in `#{L[:tasks]}`.\n"
    tareas = "# Tasks — #{id}\n\n## In progress\n\n## To do\n\n## Backlog\n\n## Blocked\n\n## Done\n"
    links = "# Links — #{id}\n\n- (no links yet)\n"
  else
    project = "# #{nombre}\n\nID: `#{id}`\nAlcance: `project:#{id}`\nEstado: #{visible.capitalize}\nPropietario: #{dueno}\nRegistrado: #{TODAY}\n\n" \
              "## Objetivo\n\n#{o[:objetivo].strip}\n\n## Dónde vive cada cosa\n\n- **Estado y tareas:** este proyecto y `#{L[:tasks]}`.\n- **Código:** #{codigo}.\n- **Links:** `links.md`.\n\n" \
              "## Próxima acción\n\nDefinir las primeras tareas en `#{L[:tasks]}`.\n"
    tareas = "# Tareas — #{id}\n\nConvención en `ONBOARDING/RECETAS.md`.\n\n## En curso\n\n## Por hacer\n\n## Backlog\n\n## Bloqueadas\n\n## Hechas\n"
    links = "# Links — #{id}\n\n- (sin links todavía)\n"
  end
  { "projects/#{id}/manifest.yaml" => manifest, "projects/#{id}/project.md" => project, "projects/#{id}/#{L[:tasks]}" => tareas, "projects/#{id}/links.md" => links }
end

begin
  if %w[tarea proyecto inbox decision lista archivo tomar soltar pendientes].include?(op) && !agente.match?(%r{\A[a-z0-9][a-z0-9/_-]{0,30}\z})
    raise KosError.new(t("Falta --agente (ej.: claude, codex, cursor/agente) o KOS_AGENTE", "Missing --agente (e.g. claude, codex, cursor/agent) or KOS_AGENTE"), 2)
  end

  case [op, sub]
  in ["pendientes", "regenerar"]
    with_lock { puts transact({ KosPendientes::RUTA => ->(_) { KosPendientes.generar(ROOT) } }, agente, "pendientes: regenerar vista") }
  in ["tarea", "agregar"]
    need(opts, :proyecto, :texto)
    rel = tasks_rel(opts[:proyecto])
    warn_claim(opts[:proyecto], agente)
    line = opts[:hecha] ? "- [x] #{opts[:texto].strip} (#{L[:done]} #{TODAY})" : "- [ ] #{opts[:texto].strip} (#{L[:created]} #{TODAY})"
    line += "\n      #{opts[:detalle].strip}" if opts[:detalle]
    with_lock { puts transact({ rel => ->(t) { insert_in_section(t, section(opts[:seccion]), line) }, KosPendientes::RUTA => ->(_) { KosPendientes.generar(ROOT) } }, agente, opts[:mensaje] || "#{opts[:proyecto]}: #{L[:msg_task]}") }
  in ["tarea", "cerrar"]
    need(opts, :proyecto, :buscar)
    rel = tasks_rel(opts[:proyecto])
    with_lock { puts transact({ rel => ->(t) { close_task(t, opts[:buscar]) }, KosPendientes::RUTA => ->(_) { KosPendientes.generar(ROOT) } }, agente, opts[:mensaje] || "#{opts[:proyecto]}: #{L[:msg_done]}") }
  in ["inbox", nil]
    need(opts, :titulo)
    body = read_body(opts)
    with_lock do
      rel = free_path("knowledge/inbox/#{TODAY}-#{slug(opts[:titulo])}.md")
      o, f, e, se = L[:inbox]
      text = "# #{opts[:titulo].strip}\n\n#{o}: #{agente}\n#{f}: #{TODAY}\n#{e}: proposed\n#{se}: #{L[:sensitivity]}\n\n#{body.strip}\n"
      puts transact({ rel => ->(_) { text } }, agente, opts[:mensaje] || "inbox: #{opts[:titulo].strip}")
      puts rel
    end
  in ["decision", nil]
    need(opts, :titulo, :proyecto)
    body = read_body(opts)
    with_lock do
      used = (Dir[ROOT.join("decisions/DEC-*.md").to_s].map { |p| File.basename(p) } +
              git("ls-tree", "--name-only", "HEAD", "decisions/")[0].lines.map { |l| File.basename(l.strip) })
             .filter_map { |n| n[/\ADEC-(\d+)/, 1]&.to_i }
      id = format("DEC-%03d", (used.max || 0) + 1)
      rel = "decisions/#{id}-#{slug(opts[:titulo])}.md"
      text = "---\nid: #{id}\ntitle: #{opts[:titulo].strip.to_json}\nstatus: #{L[:proposed]}\ndate: #{TODAY}\nproject_id: #{opts[:proyecto]}\n" \
             "source: #{agente} vía kos_write.rb\ntype: decision\nsensitivity: interna\n---\n# #{id} — #{opts[:titulo].strip}\n\n#{body.strip}\n"
      row = "| #{id} | #{TODAY} | #{opts[:titulo].strip.tr("|", "/")} | #{L[:proposed]} | #{opts[:proyecto]} |"
      puts transact({ rel => ->(_) { text }, "decisions/index.md" => ->(t) { append_table_row(t, row) } },
                    agente, opts[:mensaje] || "decisions: #{id} #{opts[:titulo].strip} (#{L[:proposed]})")
      puts rel
    end
  in ["lista", nil]
    need(opts, :lista, :fila)
    raise KosError.new(t("Falta el nombre de --seccion", "Missing the --section name"), 2) if opts[:seccion_explicita] && opts[:seccion].to_s.strip.empty?
    rel = "knowledge/lists/#{File.basename(opts[:lista])}"
    poner = if opts[:seccion_explicita]
              ->(t) { append_row_in_section(t, opts[:seccion].strip, opts[:fila]) }
            else
              ->(t) { append_table_row(t, opts[:fila]) }
            end
    with_lock { puts transact({ rel => poner }, agente, opts[:mensaje] || "lists: #{L[:msg_row]} #{File.basename(rel)}") }
  in ["archivo", nil]
    need(opts, :ruta)
    rel = Pathname.new(opts[:ruta]).cleanpath.to_s
    raise KosError.new(t("Ruta fuera de KOS o interna: #{rel}", "Path outside KOS or internal: #{rel}"), 2) if rel.start_with?("/", "..", ".git/") || rel == ".git"
    body = read_body(opts)
    with_lock do
      disk = ROOT.join(rel).file? ? File.read(ROOT.join(rel), encoding: "utf-8") : nil
      raise KosError, t("#{rel} tiene cambios sin commitear de otro agente; no lo piso", "#{rel} has uncommitted changes from another agent; not overwriting it") if disk && disk != head_text(rel)
      changes = { rel => ->(_) { body } }
      changes[KosPendientes::RUTA] = ->(_) { KosPendientes.generar(ROOT) } if rel.match?(%r{\Aprojects/[^/]+/(?:project|tareas|tasks)\.md\z})
      puts transact(changes, agente, opts[:mensaje] || t("#{rel.split("/")[0, 2].join("/")}: actualizado", "#{rel.split("/")[0, 2].join("/")}: updated"))
    end
  in ["proyecto", "nuevo"]
    need(opts, :id, :nombre, :objetivo)
    id = opts[:id].strip
    raise KosError.new(t("Id inválido '#{id}': usa minúsculas, números y guiones (ej.: mi-proyecto)", "Invalid id '#{id}': use lowercase letters, digits and hyphens (e.g. my-project)"), 2) unless id.match?(/\A[a-z0-9]+(-[a-z0-9]+)*\z/) && id.size <= 60
    opts[:id] = id
    pedido = (opts[:estado] || "activo").strip.downcase
    canon = canon_estado(pedido, ESTADOS_PROYECTO)
    raise KosError.new(t("Estado inválido '#{pedido}': #{estados_validos(ESTADOS_PROYECTO)}", "Invalid status '#{pedido}': #{estados_validos(ESTADOS_PROYECTO)}"), 2) unless canon
    opts[:estado] = canon
    opts[:prioridad] = (opts[:prioridad] || "3").strip
    raise KosError.new(t("--prioridad debe ser un número del 1 al 5", "--prioridad must be a number from 1 to 5"), 2) unless opts[:prioridad].match?(/\A[1-5]\z/)
    [:nombre, :objetivo, :codigo, :nota].each { |k| raise KosError.new(t("--#{k} no puede tener saltos de línea", "--#{k} cannot contain line breaks"), 2) if k != :objetivo && opts[k].to_s.match?(/[\r\n]/) }
    with_lock do
      raise KosError.new(t("El proyecto #{id} ya existe", "Project #{id} already exists"), 2) if ROOT.join("projects", id).exist? || !git("ls-tree", "--name-only", "HEAD", "projects/#{id}", ok: false)[0].strip.empty?
      changes = new_project_files(opts).transform_values { |text| ->(_) { text } }
      changes[KosPendientes::RUTA] = ->(_) { KosPendientes.generar(ROOT) }
      changes["registry/projects.yaml"] = ->(tx) { append_project_registry(tx, id, opts[:nombre].strip, ESTADOS_PROYECTO[opts[:estado]], opts[:prioridad], opts[:nota]) }
      codigo_fila = opts[:codigo].to_s.strip.empty? ? t("sin código todavía", "no code yet") : opts[:codigo].strip.tr("|", "/")
      row = "| #{opts[:nombre].strip.tr("|", "/")} | #{visible_estado(opts[:estado])} | #{opts[:prioridad]} | `projects/#{id}` | #{codigo_fila} |"
      changes[indice_para(opts[:estado])] = ->(tx) { append_table_row(tx, row) }
      puts transact(changes, agente, opts[:mensaje] || "#{id}: alta del proyecto")
      puts "projects/#{id}/"
    end
  in ["proyecto", "estado"]
    need(opts, :id, :estado)
    id = opts[:id].strip
    raise KosError.new(t("Id inválido '#{id}'", "Invalid id '#{id}'"), 2) unless id.match?(/\A[a-z0-9]+(-[a-z0-9]+)*\z/) && id.size <= 60
    pedido = opts[:estado].strip.downcase
    estado = canon_estado(pedido, ESTADOS_CAMBIO)
    raise KosError.new(t("Estado inválido '#{pedido}': #{estados_validos(ESTADOS_CAMBIO)}", "Invalid status '#{pedido}': #{estados_validos(ESTADOS_CAMBIO)}"), 2) unless estado
    raise KosError.new(t("--nota no puede tener saltos de línea ni |", "--note cannot contain line breaks or |"), 2) if opts[:nota].to_s.match?(/[\r\n|]/)
    lifecycle = ESTADOS_CAMBIO.fetch(estado)
    visible = visible_estado(estado)
    with_lock do
      changes = {
        "projects/#{id}/manifest.yaml" => ->(tx) { update_project_status(tx, id, lifecycle) },
        "registry/projects.yaml" => ->(tx) { update_registry_status(tx, id, lifecycle) },
        "projects/#{id}/project.md" => ->(tx) { update_project_status_line(tx, id, visible, opts[:nota]) },
        KosPendientes::RUTA => ->(_) { KosPendientes.generar(ROOT) }
      }
      nota = opts[:nota].to_s.strip
      changes.merge!(index_changes_for_status(id, estado, visible, "#{TODAY}#{nota.empty? ? "" : "; #{nota}"}", nota.empty? ? visible : nil))
      puts transact(changes, agente, opts[:mensaje] || "#{id}: estado #{estado}")
    end
  in ["tomar", nil]
    need(opts, :proyecto)
    with_lock do
      data = claims
      c = data[opts[:proyecto]]
      raise KosError.new(t("#{c["agente"]} ya está en #{opts[:proyecto]} hasta #{c["hasta"][11, 5]} (#{c["nota"]})", "#{c["agente"]} is already on #{opts[:proyecto]} until #{c["hasta"][11, 5]} (#{c["nota"]})"), 3) if c && c["agente"] != agente
      data[opts[:proyecto]] = { "agente" => agente, "hasta" => (Time.now + opts[:minutos] * 60).iso8601, "nota" => opts[:nota].to_s }
      save_claims(data)
      puts t("#{agente} tomó #{opts[:proyecto]} por #{opts[:minutos]} min", "#{agente} took #{opts[:proyecto]} for #{opts[:minutos]} min")
    end
  in ["soltar", nil]
    need(opts, :proyecto)
    with_lock do
      data = claims
      data.delete(opts[:proyecto]) if data.dig(opts[:proyecto], "agente") == agente
      save_claims(data)
      puts t("#{agente} soltó #{opts[:proyecto]}", "#{agente} released #{opts[:proyecto]}")
    end
  in ["reclamos", nil]
    list = claims
    puts list.empty? ? t("Nadie tiene proyectos tomados.", "No projects are taken.") : list.map { |p, c| t("#{p}: #{c["agente"]} hasta #{c["hasta"][11, 5]} #{c["nota"]}", "#{p}: #{c["agente"]} until #{c["hasta"][11, 5]} #{c["nota"]}") }
  in ["cierre", nil]
    raise KosError.new(t("Falta --agente", "Missing --agente"), 2) if agente.empty?
    out, = git("log", "--author=#{agente.tr("/", "-")}@kos.local", "--since=#{opts[:desde]}", "--name-only", "--format=")
    files = out.lines.map(&:strip).reject(&:empty?).uniq
    vout, = Open3.capture2e("ruby", ROOT.join("tools/kos_validate.rb").to_s, ROOT.to_s)
    puts t("Registrado en KOS: #{files.empty? ? "nada para registrar" : files.join(", ")}", "Logged in KOS: #{files.empty? ? "nothing to log" : files.join(", ")}")
    puts t("Comprobado con: validador — #{vout[/Errores: \d+/] || "sin resultado"}", "Verified with: validator — #{vout[/Errores: \d+/] || "no result"}")
    puts t("Falta: (completar a mano esta línea: qué queda pendiente y la próxima acción; si no queda nada, escribir «nada»)", "Missing: (fill in this line by hand: what is still pending and the next action; if nothing is left, write \"nothing\")")
  else
    raise KosError.new(parser.banner + t("\nOperaciones: pendientes regenerar, tarea agregar|cerrar, proyecto nuevo, inbox, decision, lista, archivo, tomar, soltar, reclamos, cierre. Ayuda: --ayuda", "\nOperations: project new, task add|close, inbox, decision, list, file, take, release, claims, closing (the Spanish names also work). Help: --help"), 2)
  end
rescue KosError => e
  warn e.message
  exit e.code
end
