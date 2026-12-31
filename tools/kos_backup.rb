#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }

# kos_backup.rb — Respaldo verificable de KOS.
#
# Uso:
#   ruby tools/kos_backup.rb [RAIZ] [DESTINO]
#       Crea <DESTINO>/kos-<fecha>.tar.gz (por defecto en backups/) y su SHA256.
#       Si KOS está en Git, el respaldo incluye kos-historial.bundle con todo el historial
#       (para recuperarlo: git clone kos-historial.bundle kos).
#   ruby tools/kos_backup.rb --verify <respaldo.tar.gz>
#       Comprueba el SHA256, extrae a un directorio temporal y corre el validador sobre la copia.

require "pathname"
require "fileutils"
require "digest"
require "time"
require "tmpdir"
require "open3"
EN = (ENV["KOS_LANG"] ? ENV["KOS_LANG"] == "en" : (File.read(File.join(__dir__, "..", "kos.yaml"))[/^lang:\s*(\w+)/, 1] == "en" rescue false))
def t(es, en) = EN ? en : es

def sha256(path) = Digest::SHA256.file(path).hexdigest

if ARGV[0] == "--verify"
  bundle = Pathname.new(ARGV[1].to_s).expand_path
  abort t("No existe el respaldo: #{bundle}", "Backup not found: #{bundle}") unless bundle.file?
  sums = Pathname.new("#{bundle}.sha256")
  if sums.file?
    abort t("El respaldo no coincide con su SHA256 (alterado o incompleto).", "The backup does not match its SHA256 (altered or incomplete).") unless sha256(bundle) == sums.read.split(/\s+/).first
  else
    puts t("Aviso: no hay archivo .sha256; solo se prueba la extracción.", "Note: there is no .sha256 file; only extraction is tested.")
  end
  Dir.mktmpdir("kos-restore-") do |tmp|
    abort t("No se pudo extraer el respaldo.", "The backup could not be extracted.") unless system("tar", "-xzf", bundle.to_s, "-C", tmp)
    stdout, _stderr, status = Open3.capture3("ruby", File.join(tmp, "tools/kos_validate.rb"), tmp)
    puts stdout
    abort t("La restauración no pasa la validación.", "The restore does not pass validation.") unless status.success?
    hist = File.join(tmp, "kos-historial.bundle")
    if File.file?(hist)
      abort t("El historial de Git del respaldo está dañado.", "The Git history in the backup is damaged.") unless system("git", "bundle", "verify", "-q", hist, out: File::NULL, err: File::NULL)
      puts t("Historial de Git: OK", "Git history: OK")
    end
    puts t("RESTAURACIÓN OK — #{bundle.basename} se extrae y valida.", "RESTORE OK — #{bundle.basename} extracts and validates.")
  end
  exit 0
end

root = Pathname.new(ARGV.shift || ".").expand_path
dest = Pathname.new(ARGV.shift || root.join("backups")).expand_path
FileUtils.mkdir_p(dest)
ENV["COPYFILE_DISABLE"] = "1"
stamp = Time.now.strftime("%Y%m%d-%H%M%S")
bundle = dest.join("kos-#{stamp}.tar.gz")
exclusions = %w[--exclude=./.git --exclude=./backups --exclude=node_modules --exclude=.env --exclude=.env.* --exclude=.DS_Store]
history = root.join("kos-historial.bundle")
if root.join(".git").exist?
  ok = system("git", "-C", root.to_s, "bundle", "create", "-q", history.to_s, "--all", err: File::NULL)
  puts t("Aviso: no se pudo guardar el historial de Git (¿sin commits?).", "Note: the Git history could not be saved (no commits?).") unless ok
end
begin
  abort t("Falló la creación del respaldo.", "Creating the backup failed.") unless system("tar", *exclusions, "-czf", bundle.to_s, "-C", root.to_s, ".")
ensure
  FileUtils.rm_f(history)
end
digest = sha256(bundle)
File.write("#{bundle}.sha256", "#{digest}  #{bundle.basename}\n")
puts t("Respaldo: #{bundle}", "Backup: #{bundle}")
puts "SHA256:   #{digest}"
puts t("Verificar: ruby tools/kos_backup.rb --verify #{bundle}", "Verify: ruby tools/kos_backup.rb --verify #{bundle}")
