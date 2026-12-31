#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8

# kos_doctor.rb — Chequeo de salud de KOS con varios agentes. Sin IA.
#
# Uso: ruby tools/kos_doctor.rb [--arreglar] [--silencioso]
#   --arreglar   corrige lo seguro: permisos de grupo, candado de Git abandonado, temporales viejos, reclamos vencidos
#                (los permisos solo los puede corregir root o el dueño de cada archivo)
#   --visto      da por leídas las alertas de vigilancia pendientes (historia reescrita, borrados masivos)
#   --silencioso no imprime nada si todo está bien (para chequeos periódicos que solo avisan si hay algo)
# Revisa: permisos, index.lock abandonado, cambios sin commitear hace más de 2 h, sincronización con GitHub,
# índice de decisiones, validador. Sale con 1 si encontró algo.

require "open3"
require "json"
require "yaml"
require "time"
require "pathname"
require "fileutils"
require "etc"
require_relative "lib/kos_aprobacion"
require_relative "lib/kos_borradores_acl"

ROOT = Pathname.new(ENV["KOS_ROOT"] || File.join(__dir__, "..")).expand_path
require_relative "lib/kos_como_servicio"
KosComoServicio.relanzar(File.realpath(__FILE__), ROOT) unless Process.uid.zero?
CERRADO = KosComoServicio.cerrado?(ROOT)
File.umask(0o022) if CERRADO
EN = (ENV["KOS_LANG"] ? ENV["KOS_LANG"] == "en" : (File.read(ROOT.join("kos.yaml"))[/^lang:\s*(\w+)/, 1] == "en" rescue false))
def t(es, en) = EN ? en : es
ARGV.map! { |a| { "--fix" => "--arreglar", "--quiet" => "--silencioso", "--seen" => "--visto" }.fetch(a, a) } # también en inglés
arreglar = ARGV.include?("--arreglar")
silencioso = ARGV.include?("--silencioso")
problems = []
fixed = []
warnings = []

def git(*args) = Open3.capture3("git", "-C", ROOT.to_s, *args)[0] # sin avisos de Git (carpetas privadas que el usuario no puede leer)

# 1. Permisos. Modo cerrado: la carpeta de KOS es del usuario `kos`, nadie más escribe; solo `kos` y root (cron) lo mantienen.
#    Modo compartido (instalaciones sin usuario `kos`): todo editable por el grupo de la carpeta raíz.
shared = !CERRADO && (File.stat(ROOT).mode & 0o2000).positive? rescue false
group = shared ? File.stat(ROOT).gid : nil
kos_uid = KosComoServicio.kos&.uid
bad = []
if CERRADO || shared
  Dir.glob(ROOT.join("**/*").to_s, File::FNM_DOTMATCH).each do |p|
    next if p.end_with?("/.", "/..") || p.include?("/.git/objects/")
    next if CERRADO && (p.start_with?(ROOT.join("backups").to_s) || p.start_with?(ROOT.join("exports").to_s))
    st = File.lstat(p) rescue next
    next if st.symlink?
    if CERRADO
      # Borrador abierto a los agentes por ACL: su escritura de grupo (la máscara) es a propósito; quitarla anula el permiso de dev.
      # Igual se exige dueño `kos` y que "otros" no escriba.
      bad << p if st.uid != kos_uid || (st.mode & KosBorradoresAcl.mascara_prohibida(p, ROOT)).positive?
    else
      bad << p if (st.mode & 0o020).zero? || st.gid != group
    end
  end
end
if bad.any?
  if arreglar && CERRADO
    if Process.uid.zero?
      KosComoServicio.normalizar_dueno(ROOT)
      raiz_real = File.realpath(ROOT)
      o_path = File::Constants.const_defined?(:PATH) ? File::PATH : 0o10000000 # O_PATH de Linux: abre también sockets y FIFOs
      bad.each do |p|
        # Como root: se abre sin seguir enlaces y se revisa y cambia lo abierto, si sigue dentro de KOS. Si entre la revisión
        # y el arreglo alguien cambió el archivo (o una carpeta del medio) por un enlace u otro archivo, no se toca nada de
        # afuera y la excepción del borrador se decide con la ACL del archivo que de verdad se va a cambiar.
        File.open(p, o_path | File::NOFOLLOW) do |f|
          fd = "/proc/#{Process.pid}/fd/#{f.fileno}"
          st = File.stat(fd)
          next if st.symlink? || !File.realpath(fd).start_with?("#{raiz_real}/")
          quitar = KosBorradoresAcl.mascara_prohibida(File.realpath(fd), raiz_real, acl_de: fd)
          File.chmod(st.mode & 0o7777 & ~quitar, fd) if (st.mode & quitar).positive?
        end
      rescue SystemCallError
        nil
      end
    end
    left = bad.count { |p| (st = File.lstat(p) rescue nil) && (st.uid != kos_uid || (st.mode & KosBorradoresAcl.mascara_prohibida(p, ROOT)).positive?) }
    fixed << t("dueño y permisos de #{bad.size - left} archivos (modo cerrado)", "owner and permissions of #{bad.size - left} files (closed mode)") if bad.size > left
    problems << t("#{left} archivos fuera del modo cerrado (correr como root)", "#{left} files outside closed mode (run as root)") if left.positive?
  elsif arreglar
    bad.each do |p|
      File.chmod(File.lstat(p).mode | 0o020 | (File.directory?(p) ? 0o2000 : 0), p)
      File.chown(nil, group, p) if group
    rescue SystemCallError
      next
    end
    left = bad.count { |p| File.exist?(p) && ((File.lstat(p).mode & 0o020).zero? || (group && File.lstat(p).gid != group)) }
    fixed << t("permisos de grupo en #{bad.size - left} archivos", "group permissions on #{bad.size - left} files")
    problems << t("#{left} archivos sin escritura de grupo (correr como root)", "#{left} files without group write (run as root)") if left.positive?
  else
    problems << (CERRADO ? t("#{bad.size} archivos que no son de `kos` o admiten escritura ajena (ej.: #{bad.first.delete_prefix("#{ROOT}/")})", "#{bad.size} files that are not owned by `kos` or allow foreign writes (e.g. #{bad.first.delete_prefix("#{ROOT}/")})") : t("#{bad.size} archivos sin escritura de grupo (ej.: #{bad.first.delete_prefix("#{ROOT}/")})", "#{bad.size} files without group write (e.g. #{bad.first.delete_prefix("#{ROOT}/")})"))
  end
end

# 2. index.lock abandonado (más de 10 min y ningún git corriendo).
lock = ROOT.join(".git/index.lock")
if lock.exist? && Time.now - lock.mtime > 600
  running = (Open3.capture2("pgrep", "-x", "git")[0].strip rescue "") # sin pgrep (Windows): se asume que no corre
  if running.empty? && arreglar
    lock.delete
    fixed << t("borrado un .git/index.lock abandonado", "removed an abandoned .git/index.lock")
  else
    problems << t(".git/index.lock tiene #{((Time.now - lock.mtime) / 60).round} min#{running.empty? ? " (abandonado)" : ""}", ".git/index.lock is #{((Time.now - lock.mtime) / 60).round} min old#{running.empty? ? " (abandoned)" : ""}")
  end
end

# 3. Temporales de escrituras interrumpidas.
Dir.glob(ROOT.join("**/.*.kos-tmp-*").to_s, File::FNM_DOTMATCH).each do |p|
  next unless Time.now - File.mtime(p) > 600
  arreglar ? (File.delete(p) && fixed << t("temporal borrado: #{p.delete_prefix("#{ROOT}/")}", "temp file removed: #{p.delete_prefix("#{ROOT}/")}")) : problems << t("temporal abandonado: #{p.delete_prefix("#{ROOT}/")}", "abandoned temp file: #{p.delete_prefix("#{ROOT}/")}")
end

# 4. Reclamos vencidos.
claims_file = ROOT.join(".git/kos-claims.json")
if claims_file.file?
  data = JSON.parse(claims_file.read) rescue {}
  vivos = data.select { |_k, c| (Time.parse(c["hasta"]) rescue Time.at(0)) > Time.now }
  if vivos.size != data.size && arreglar
    File.write(claims_file, JSON.pretty_generate(vivos))
    fixed << t("#{data.size - vivos.size} reclamos vencidos limpiados", "#{data.size - vivos.size} expired claims cleaned")
  end
end

# 5. Cambios sin commitear hace más de 2 horas (un agente que se colgó o se olvidó).
viejos = git("status", "--porcelain").lines.map { |l| l[3..].strip.delete('"') }.select do |rel|
  path = ROOT.join(rel)
  path.exist? && Time.now - path.mtime > 7200
end
problems << t("#{viejos.size} cambios sin commitear hace más de 2 h: #{viejos.first(3).join(", ")}", "#{viejos.size} changes uncommitted for over 2 h: #{viejos.first(3).join(", ")}") if viejos.any?

# 6. Sincronización con GitHub (la hace kos_sync.rb; solo se revisa si alguna vez corrió).
sync_file = ROOT.join(".git/kos-sync.json")
if sync_file.file?
  s = JSON.parse(sync_file.read) rescue {}
  edad = Time.now - (Time.parse(s["fecha"]) rescue Time.at(0))
  problems << "kos_sync: #{s["mensaje"]}" if s["ok"] == false
  problems << t("kos_sync no corre hace #{(edad / 60).round} min", "kos_sync has not run for #{(edad / 60).round} min") if edad > 1800
end

# 7. Índice de decisiones (vigentes en index.md, reemplazadas y retiradas en historicas.md): cada DEC con su fila,
#    y el estado de la fila empieza igual que el del archivo.
idx_files = %w[decisions/index.md decisions/historicas.md].map { |r| ROOT.join(r) }.select(&:file?)
if idx_files.any?
  rows = idx_files.flat_map { |f| f.read.lines.grep(/\A\| DEC-\d+ \|/) }.to_h { |l| c = l.strip.delete_suffix("|").split("|").map(&:strip); [c[1], c[-2].to_s] }
  Dir[ROOT.join("decisions/DEC-*.md").to_s].sort.each do |f|
    id = File.basename(f)[/\ADEC-\d+/]
    status = File.read(f)[/^status:\s*(.+)$/, 1].to_s.strip.delete('"')
    if !rows.key?(id)
      problems << t("decisions/index.md ni decisions/historicas.md tienen fila para #{id}", "decisions/index.md and decisions/historicas.md have no row for #{id}")
    elsif !status.empty? && rows[id].split.first.to_s.downcase != status.split.first.to_s.downcase
      problems << t("#{id}: estado en el índice «#{rows[id]}» y en el archivo «#{status}»", "#{id}: status in the index «#{rows[id]}» and in the file «#{status}»")
    else
      historica = rows[id].match?(/\A(reemplazada|retirada|superseded|withdrawn)/i)
      en_historicas = idx_files.any? { |x| x.basename.to_s == "historicas.md" && x.read.include?("| #{id} |") }
      problems << t("#{id} está #{rows[id].split.first}: su fila va en decisions/historicas.md", "#{id} is #{rows[id].split.first}: its row belongs in decisions/historicas.md") if historica && !en_historicas
      problems << t("#{id} está vigente (#{rows[id].split.first}): su fila va en decisions/index.md", "#{id} is current (#{rows[id].split.first}): its row belongs in decisions/index.md") if !historica && en_historicas
    end
  end
end

# 8b. Vigilancia de estructura. Mira los commits nuevos desde la última pasada.
#     - historia reescrita (el último HEAD vigilado ya no es ancestro del actual)
#     - borrados masivos, o una carpeta de proyecto borrada entera
#     - toques a la zona crítica (registry/zonas.yaml); se anotan en .git/kos-vigia.log para medir cuántos son
vigia = []
zonas = (YAML.load_file(ROOT.join("registry/zonas.yaml").to_s) rescue nil)
if zonas
  marca = ROOT.join(".git/kos-vigia.json")
  head = git("rev-parse", "HEAD").strip
  previo = (JSON.parse(marca.read)["head"] rescue nil)
  rango = nil
  if previo && previo != head
    if !Open3.capture2e("git", "-C", ROOT.to_s, "merge-base", "--is-ancestor", previo, head)[1].success?
      vigia << t("historia de KOS reescrita: #{previo[0, 7]} ya no está en #{head[0, 7]} (cambio crítico)", "KOS history rewritten: #{previo[0, 7]} is no longer in #{head[0, 7]} (critical change)")
    else
      rango = "#{previo}..#{head}"
    end
  end
  if rango
    crit = Array(zonas.dig("critica", "rutas"))
    maxb = zonas.dig("critica", "borrados", "max_archivos_por_commit").to_i
    git("log", "--format=%H", rango).split.each do |c|
      # -M: un archivo movido (renombrado) no cuenta como borrado. Las carpetas de propuestas de skills se vacían al aprobar: tampoco cuentan.
      cambios = git("diff-tree", "--no-commit-id", "--name-status", "-r", "-M", "--root", c).lines.map { |l| l.strip.split("\t", 2) }
      ignorar = Array(zonas.dig("critica", "borrados", "ignorar_rutas")).then { |l| l.empty? ? %w[skills/_propuestas/ skills/_proposals/] : l }
      borrados = cambios.select { |st, _| st == "D" }.map(&:last).reject { |r| ignorar.any? { |i| r.start_with?(i) } }
      asunto = git("log", "-1", "--format=%an: %s", c).strip[0, 90]
      vigia << t("borrado masivo en #{c[0, 7]} (#{borrados.size} archivos): #{asunto}", "mass deletion in #{c[0, 7]} (#{borrados.size} files): #{asunto}") if maxb.positive? && borrados.size > maxb
      carpetas = borrados.map { |r| r[%r{\Aprojects/[^/]+/}] }.compact.uniq
      carpetas.each do |dir|
        quedan = git("ls-tree", "-r", "--name-only", c, dir).strip
        vigia << t("carpeta de proyecto borrada entera en #{c[0, 7]}: #{dir}", "whole project folder deleted in #{c[0, 7]}: #{dir}") if quedan.empty?
      end
      tocadas = cambios.map(&:last).select { |r| crit.any? { |z| r == z || r.start_with?(z) } }
      next if tocadas.empty?
      # Con el PIN creado (zona crítica activa), un cambio crítico posterior a la activación necesita su aprobación registrada.
      sec = KosAprobacion.leer_json(KosAprobacion.secreto_path, nil)
      base = sec && sec["activado_en_head"]
      if base && c != base && Open3.capture2e("git", "-C", ROOT.to_s, "merge-base", "--is-ancestor", base, c)[1].success? && !KosAprobacion.aprobados.include?(c)
        vigia << t("cambio crítico sin aprobación en #{c[0, 7]} (#{tocadas.first(3).join(", ")}): #{asunto}", "critical change without approval in #{c[0, 7]} (#{tocadas.first(3).join(", ")}): #{asunto}")
      end
      File.open(ROOT.join(".git/kos-vigia.log"), "a") { |f| f.puts "#{Time.now.utc.iso8601} #{c[0, 7]} critica: #{tocadas.first(5).join(", ")} | #{asunto}" }
    end
  end
  marca.write(JSON.generate("head" => head, "fecha" => Time.now.utc.iso8601))
end
# Las alertas quedan pendientes hasta que el titular (o una IA, avisándole) las marque con `--visto`: la pasada de cron no las consume.
pend = ROOT.join(".git/kos-alertas.txt")
visto = ARGV.include?("--visto")
nuevas = (pend.file? ? pend.read.lines.map(&:chomp) : []) | vigia
pend.write(visto ? "" : nuevas.map { |l| l + "\n" }.join)
problems.concat(nuevas) unless visto

# 8b2. Modo cerrado: git no debe crear archivos con escritura de grupo (core.sharedRepository los dejaría en 664).
if CERRADO && !git("config", "core.sharedRepository").strip.empty?
  if arreglar
    git("config", "--unset", "core.sharedRepository")
    fixed << t("core.sharedRepository quitado (modo cerrado)", "core.sharedRepository removed (closed mode)")
  else
    problems << t("core.sharedRepository está activo en modo cerrado (correr con --arreglar)", "core.sharedRepository is on in closed mode (run with --arreglar)")
  end
end

# 8c. Hooks de Git activos (pre-push frena force y borrado de ramas).
# Si existe tools/hooks/pre-commit (el validador), también tiene que estar activo: si no, --arreglar
# deja core.hooksPath en tools/hooks y el pre-commit deja de correr.
hp = git("config", "core.hooksPath").strip
hook_pre_push = ROOT.join("tools/hooks/pre-push")
hook_pre_commit = ROOT.join("tools/hooks/pre-commit")
exigir_pre_commit = hook_pre_commit.file?
hooks_ok = hp == "tools/hooks" && hook_pre_push.executable? && (!exigir_pre_commit || hook_pre_commit.executable?)
unless hooks_ok
  if arreglar && hook_pre_push.file?
    File.chmod(0o755, hook_pre_push.to_s)
    File.chmod(0o755, hook_pre_commit.to_s) if exigir_pre_commit
    git("config", "core.hooksPath", "tools/hooks")
    fixed << t("hooks de Git activados: pre-commit y pre-push (core.hooksPath = tools/hooks)", "Git hooks enabled: pre-commit and pre-push (core.hooksPath = tools/hooks)")
  else
    faltan = []
    faltan << "core.hooksPath != tools/hooks" if hp != "tools/hooks"
    faltan << "pre-commit" if exigir_pre_commit && !hook_pre_commit.executable?
    faltan << "pre-push" unless hook_pre_push.executable?
    problems << t("hooks de Git sin activar (#{faltan.join(", ")})", "Git hooks not enabled (#{faltan.join(", ")})")
  end
end

# 8d. Latido: sello de que el doctor corrió (lo mira la prueba semanal, fase 5).
ROOT.join(".git/kos-doctor.json").write(JSON.generate("fecha" => Time.now.utc.iso8601, "problemas" => problems.size)) rescue nil

# 8. Validador.
vout, = Open3.capture2e("ruby", ROOT.join("tools/kos_validate.rb").to_s, ROOT.to_s)
errores = vout[/Errores: (\d+)/, 1].to_i
problems << t("validador: #{errores} errores (#{vout.lines.grep(/\AERROR/).first.to_s.strip[0, 120]})", "validator: #{errores} errors (#{vout.lines.grep(/\AERROR/).first.to_s.strip[0, 120]})") if errores.positive?

# 9. Reglas globales: aviso informativo, no afecta el código de salida. Si la herramienta no está, no se avisa.
reglas = ROOT.join("tools/kos_reglas.rb")
if reglas.file?
  reglas_out, reglas_status = Open3.capture2e("ruby", reglas.to_s, "verificar")
  warnings << t("reglas globales: #{reglas_out.strip}", "global rules: #{reglas_out.strip}") unless reglas_status.success?
end

KosComoServicio.normalizar_dueno(ROOT)

unless silencioso && problems.empty? && fixed.empty? && warnings.empty?
  puts t("KOS: todo bien.", "KOS: all good.") if problems.empty? && fixed.empty? && warnings.empty?
  fixed.each { |f| puts t("- KOS arreglado: #{f}", "- KOS fixed: #{f}") }
  problems.each { |p| puts "- KOS: #{p}" }
  warnings.each { |w| puts t("- Aviso KOS: #{w}", "- KOS warning: #{w}") }
end
exit(problems.empty? ? 0 : 1)
