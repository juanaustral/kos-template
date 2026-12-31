#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }

# kos_comprobar.rb — Comprobación única de que un KOS recién instalado quedó funcionando.
#
# Uso: ruby tools/kos_comprobar.rb [RAIZ]
# Comprueba:
#   1. Validador en 0 errores.
#   2. Sin marcadores {{MAYÚSCULAS}} pendientes (el ${{ }} de GitHub no cuenta).
#   3. Commit inicial presente en Git.
#   4. Hooks activos (pre-commit y pre-push) y prueba real de que pre-commit rechaza un archivo roto en copia temporal.
#   5. Escritura de prueba con kos_write.rb en copia temporal (no toca este KOS).
# Sale con 0 si todo está OK; 1 si falla alguna comprobación.

require "fileutils"
require "open3"
require "pathname"
require "tmpdir"

ROOT = Pathname.new(ARGV[0] || ENV["KOS_ROOT"] || File.join(__dir__, "..")).expand_path
EN = (ENV["KOS_LANG"] ? ENV["KOS_LANG"] == "en" : (File.read(ROOT.join("kos.yaml"))[/^lang:\s*(\w+)/, 1] == "en" rescue false))
def t(es, en) = EN ? en : es

TEXT_EXT = %w[.md .yaml .yml .mdc .csv .txt].freeze
SKIP_DIRS = %w[.git tools tests docs backups exports i18n].freeze
SKIP_COPY = %w[backups exports].freeze

results = []
record = lambda do |ok, label, detail = nil|
  results << { ok: ok, label: label, detail: detail }
end

def git_in(dir, *args)
  Open3.capture2e("git", "-C", dir.to_s, *args)
end

def copy_kos(src, dest)
  FileUtils.mkdir_p(dest)
  Dir.children(src.to_s).each do |entry|
    next if SKIP_COPY.include?(entry)
    FileUtils.cp_r(File.join(src.to_s, entry), File.join(dest.to_s, entry), preserve: true)
  end
  git_in(dest, "config", "--local", "user.name", "KOS")
  git_in(dest, "config", "--local", "user.email", "kos@example.invalid")
end

# 1. Validador en 0 errores
validator = ROOT.join("tools/kos_validate.rb")
if validator.file?
  vout, vst = Open3.capture2e("ruby", validator.to_s, ROOT.to_s)
  errs = vout[/Errores:\s*(\d+)|Errors:\s*(\d+)/] ? (vout[/Errores:\s*(\d+)|Errors:\s*(\d+)/, 1] || vout[/Errores:\s*(\d+)|Errors:\s*(\d+)/, 2]).to_i : nil
  if vst.success? && (errs.nil? || errs.zero?)
    record.call(true, t("Validador sin errores", "Validator with 0 errors"))
  else
    first_err = vout.lines.grep(/\AERROR/).first.to_s.strip
    record.call(false, t("Validador sin errores", "Validator with 0 errors"), first_err.empty? ? vout.lines.first.to_s.strip : first_err[0, 140])
  end
else
  record.call(false, t("Validador sin errores", "Validator with 0 errors"), t("falta tools/kos_validate.rb", "missing tools/kos_validate.rb"))
end

# 2. Sin marcadores {{...}} pendientes
con_marcadores = []
Dir.glob(ROOT.join("**/*").to_s, File::FNM_DOTMATCH).each do |p|
  next unless File.file?(p) && TEXT_EXT.include?(File.extname(p))
  rel = Pathname.new(p).relative_path_from(ROOT).to_s
  next if SKIP_DIRS.include?(rel.split("/").first)
  content = File.read(p, encoding: "utf-8", invalid: :replace, undef: :replace)
  con_marcadores << rel if content.match?(/\{\{[A-Z_]+\}\}/)
end
if con_marcadores.empty?
  record.call(true, t("Sin marcadores {{ pendientes", "No leftover {{ placeholders"))
else
  muestra = con_marcadores.first(3).join(", ")
  record.call(false, t("Sin marcadores {{ pendientes", "No leftover {{ placeholders"), "#{con_marcadores.size}: #{muestra}")
end

# 3. Commit inicial presente
has_repo = ROOT.join(".git").directory? || ROOT.join(".git").file?
head_out, head_st = has_repo ? git_in(ROOT, "rev-parse", "--verify", "HEAD") : ["", nil]
has_head = has_repo && head_st&.success? && !head_out.strip.empty?
if has_head
  record.call(true, t("Commit inicial presente", "Initial commit present"), head_out.strip[0, 7])
else
  record.call(false, t("Commit inicial presente", "Initial commit present"), has_repo ? t("sin commits todavía", "no commits yet") : t("no es un repositorio Git", "not a Git repository"))
end

# 4. Hooks activos y prueba de rechazo en copia temporal
hp_out, = has_repo ? git_in(ROOT, "config", "core.hooksPath") : [""]
pre_commit = ROOT.join("tools/hooks/pre-commit")
pre_push = ROOT.join("tools/hooks/pre-push")
# En Windows no hay permiso de ejecución: Git corre el hook si el archivo existe.
usable = ->(hook) { Gem.win_platform? ? hook.file? : hook.executable? }
hooks_cfg_ok = has_repo && hp_out.strip == "tools/hooks" && usable.call(pre_commit) && usable.call(pre_push)

if !hooks_cfg_ok
  faltan = []
  faltan << "core.hooksPath != tools/hooks" if hp_out.strip != "tools/hooks"
  faltan << "pre-commit" unless usable.call(pre_commit)
  faltan << "pre-push" unless usable.call(pre_push)
  record.call(false, t("Validador activo (pre-commit y pre-push)", "Validator active (pre-commit and pre-push)"), faltan.join(", "))
elsif !has_head
  record.call(false, t("Validador activo (pre-commit y pre-push)", "Validator active (pre-commit and pre-push)"), t("no se pudo probar sin commit inicial", "cannot test without initial commit"))
else
  Dir.mktmpdir("kos-comprobar-") do |tmp|
    copia = File.join(tmp, "kos")
    copy_kos(ROOT, copia)
    File.write(File.join(copia, "kos.yaml"), "roto: [sin cerrar\n")
    git_in(copia, "add", "kos.yaml")
    _, st = git_in(copia, "commit", "-q", "-m", "prueba-archivo-roto")
    if st.success?
      record.call(false, t("Validador activo (pre-commit y pre-push)", "Validator active (pre-commit and pre-push)"), t("pre-commit dejó pasar un YAML roto", "pre-commit allowed a broken YAML"))
    else
      record.call(true, t("Validador activo (pre-commit y pre-push)", "Validator active (pre-commit and pre-push)"), t("rechazó YAML roto en copia temporal", "rejected broken YAML in temp copy"))
    end
  end
end

# 5. Escritura de prueba en copia temporal (kos_write.rb)
writer = ROOT.join("tools/kos_write.rb")
if !writer.file?
  record.call(false, t("Escritura de prueba en copia temporal", "Test write in temp copy"), t("falta tools/kos_write.rb", "missing tools/kos_write.rb"))
elsif !has_head
  record.call(false, t("Escritura de prueba en copia temporal", "Test write in temp copy"), t("sin commit inicial no se puede probar kos_write.rb", "cannot test kos_write.rb without initial commit"))
else
  Dir.mktmpdir("kos-comprobar-write-") do |tmp|
    copia = File.join(tmp, "kos")
    copy_kos(ROOT, copia)
    env = { "KOS_ROOT" => copia, "KOS_AGENTE" => "kos-comprobar" }
    out, st = Open3.capture2e(env, "ruby", File.join(copia, "tools/kos_write.rb"),
                              "inbox", "--titulo", t("Prueba de comprobación", "Check test"),
                              "--texto", t("Escritura temporal verificada.", "Temporary write verified."))
    inbox_files = Dir[File.join(copia, "knowledge/inbox/*.md")]
    created = inbox_files.any? { |f| File.read(f, encoding: "utf-8").include?(t("Prueba de comprobación", "Check test")) }
    if st.success? && created
      record.call(true, t("Escritura de prueba en copia temporal", "Test write in temp copy"))
    else
      detail = out.lines.map(&:strip).reject(&:empty?).last.to_s[0, 140]
      record.call(false, t("Escritura de prueba en copia temporal", "Test write in temp copy"), detail.empty? ? t("no se creó el archivo", "file was not created") : detail)
    end
  end
end

ok_all = results.all? { |r| r[:ok] }
results.each do |r|
  mark = r[:ok] ? "[OK]" : "[FAIL]"
  suffix = r[:detail] && !r[:detail].empty? ? " (#{r[:detail]})" : ""
  puts "#{mark} #{r[:label]}#{suffix}"
end
puts ok_all ? t("RESULTADO: OK — KOS listo.", "RESULT: OK — KOS is ready.") : t("RESULTADO: FALLÓ — revisa los puntos de arriba.", "RESULT: FAILED — check the items above.")
exit(ok_all ? 0 : 1)
