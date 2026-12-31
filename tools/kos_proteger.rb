#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8
ARGV.map! { |a| a.dup.force_encoding(Encoding::UTF_8) }
# kos_proteger.rb — Cierra tu KOS en un servidor Linux: lo hace propiedad de un usuario de servicio (`kos`) y deja que las IA
# escriban solo por tools/kos_write.rb (que se relanza solo como `kos` con sudo). Es lo que lleva la protección al nivel 3.
#
#   ruby tools/kos_proteger.rb --agentes ana,bot            muestra qué haría; no cambia nada
#   sudo ruby tools/kos_proteger.rb --agentes ana,bot --cerrar    lo aplica (requiere root)
#   sudo ruby tools/kos_proteger.rb --abrir                 vuelta atrás, con la foto de permisos que se guardó antes de cerrar
#
# --agentes: usuarios del sistema con los que trabajan tus IA (no root). Entran al grupo `kosagentes`, que solo puede
# ejecutar kos_write.rb, kos_skills.rb (los comandos que escriben) y kos_doctor.rb como `kos`: nada más.
# Después: corre tus sesiones de IA con ese usuario (no root) y comprueba con `ruby tools/kos_proteccion.rb nivel`.
# Requisitos: Linux, root, sudo. Los cron de sync y doctor siguen corriendo como root: así las llaves de GitHub no salen de root.
require "optparse"
require "pathname"
require "open3"
require "fileutils"
require "time"
require_relative "lib/kos_como_servicio"

ROOT = Pathname.new(ENV["KOS_ROOT"] || File.join(__dir__, "..")).expand_path
EN = (ENV["KOS_LANG"] ? ENV["KOS_LANG"] == "en" : (File.read(ROOT.join("kos.yaml"))[/^lang:\s*(\w+)/, 1] == "en" rescue false))
def t(es, en) = EN ? en : es
# Opciones también en inglés.
ARGV.map! { |a| { "--agents" => "--agentes", "--close" => "--cerrar", "--open" => "--abrir", "--help" => "--ayuda" }.fetch(a, a) }
ENV["PATH"] = "#{ENV["PATH"]}:/usr/sbin:/sbin"
opts = { servicio: "kos", grupo: "kosagentes", agentes: [] }
OptionParser.new do |o|
  o.on("--agentes LISTA") { |v| opts[:agentes] = v.split(",").map(&:strip).reject(&:empty?) }
  o.on("--cerrar") { opts[:cerrar] = true }
  o.on("--abrir") { opts[:abrir] = true }
  o.on("--ayuda") { puts File.read(__FILE__)[/\A.*?^require/m].lines.grep(/\A#/).map { |l| l.sub(/\A# ?/, "") }.join; exit }
end.parse!
FOTO = Pathname.new(ENV["KOS_ESTADO"] || "/var/lib/kos").join("foto-permisos.txt")
SUDOERS = Pathname.new(ENV["KOS_SUDOERS_DIR"] || "/etc/sudoers.d").join("kos-agentes")
EXCLUIDOS = %w[backups exports].map { |d| ROOT.join(d).to_s }

def sh(*cmd) = Open3.capture2e(*cmd)
def paso(texto) = puts("  - #{texto}")
def sin_excluidos = ["find", ROOT.to_s, "(", *EXCLUIDOS.flat_map { |e| ["-path", e, "-o"] }.tap(&:pop), ")", "-prune", "-o"]

abort t("Solo funciona en Linux.", "Linux only.") unless RUBY_PLATFORM.include?("linux")
abort t("Falta tools/lib/kos_como_servicio.rb: ¿es un KOS completo?", "tools/lib/kos_como_servicio.rb is missing: is this a complete KOS?") unless ROOT.join(".git").exist?
ruby_bin = File.executable?("/usr/bin/ruby") ? "/usr/bin/ruby" : abort(t("Hace falta ruby en /usr/bin/ruby (es la ruta exacta que autoriza sudoers).", "Ruby is needed at /usr/bin/ruby (it is the exact path sudoers authorizes)."))

sudoers = <<~SUDO
  # #{SUDOERS} — KOS cerrado: quién puede escribir y cómo. Solo como el usuario `#{opts[:servicio]}` y solo con estas herramientas.
  # Sin argumentos y con argumentos son dos entradas distintas para sudoers.
  Cmnd_Alias KOS_HERRAMIENTAS = #{ruby_bin} #{ROOT}/tools/kos_write.rb, #{ruby_bin} #{ROOT}/tools/kos_write.rb *, \\
      #{ruby_bin} #{ROOT}/tools/kos_doctor.rb, #{ruby_bin} #{ROOT}/tools/kos_doctor.rb *, \\
      #{ruby_bin} #{ROOT}/tools/kos_skills.rb *
  Defaults:%#{opts[:grupo]} env_keep += "KOS_AGENTE"
  Defaults:%#{opts[:grupo]} umask=0022, umask_override
  %#{opts[:grupo]} ALL=(#{opts[:servicio]}) NOPASSWD: KOS_HERRAMIENTAS
SUDO

if opts[:abrir]
  abort t("Hace falta ser root.", "You must be root.") unless Process.uid.zero?
  abort t("No hay foto de permisos (#{FOTO}): no sé a qué estado volver.", "There is no permissions snapshot (#{FOTO}): I do not know which state to go back to.") unless FOTO.file?
  FOTO.each_line do |l|
    next if l.start_with?("#")
    modo, dueno, ruta = l.chomp.split(" ", 3)
    next if File.symlink?(ruta) || !File.exist?(ruta)
    sh("chown", "-h", dueno, ruta); sh("chmod", modo, ruta)
  end
  compartido = FOTO.read[/^# sharedRepository: (\S+)/, 1]
  sh("git", "-C", ROOT.to_s, "config", "core.sharedRepository", compartido) if compartido && compartido != "-"
  SUDOERS.delete if SUDOERS.file?
  puts t("KOS vuelve al modo anterior (permisos de la foto del #{FOTO.mtime.strftime('%Y-%m-%d %H:%M')}).", "KOS goes back to its previous mode (permissions from the snapshot of #{FOTO.mtime.strftime('%Y-%m-%d %H:%M')}).")
  exit
end

puts(opts[:cerrar] ? t("Cerrando KOS en #{ROOT}:", "Closing KOS at #{ROOT}:") : t("Esto haría (agrega --cerrar para aplicarlo):", "This is what it would do (add --close to apply it):"))
paso t("foto de los permisos actuales en #{FOTO} (para poder volver con --abrir)", "snapshot of the current permissions at #{FOTO} (so you can go back with --open)")
paso t("usuario de servicio `#{opts[:servicio]}` y grupo `#{opts[:grupo]}` (si no existen)", "service user `#{opts[:servicio]}` and group `#{opts[:grupo]}` (if they do not exist)")
paso "usuarios de IA al grupo: #{opts[:agentes].empty? ? t("(ninguno: indica --agentes usuario1,usuario2)", "(none: give --agents user1,user2)") : opts[:agentes].join(", ")}"
paso t("sudoers mínimo en #{SUDOERS}, validado con visudo antes de activarse", "minimal sudoers at #{SUDOERS}, validated with visudo before it is enabled")
paso t("KOS pasa a ser de `#{opts[:servicio]}`, sin escritura de grupo ni de otros; core.sharedRepository se quita", "KOS becomes owned by `#{opts[:servicio]}`, with no group or other write access; core.sharedRepository is removed")
paso t("tools/kos_doctor.rb --arreglar deja todo en orden", "tools/kos_doctor.rb --arreglar (or --fix) tidies everything up")
puts t("Nota: las sesiones de IA tienen que correr con uno de esos usuarios, no con root: root se saltea todo lo anterior.", "Note: AI sessions must run as one of those users, not as root: root bypasses all of the above.") if opts[:agentes].any?
exit unless opts[:cerrar]

abort t("Hace falta ser root (sudo ruby tools/kos_proteger.rb --cerrar ...).", "You must be root (sudo ruby tools/kos_proteger.rb --close ...).") unless Process.uid.zero?
abort t("Indica al menos un usuario de IA con --agentes (no uses root).", "Give at least one AI user with --agents (do not use root).") if opts[:agentes].empty? || opts[:agentes].include?("root")
opts[:agentes].each { |u| abort t("El usuario #{u} no existe.", "User #{u} does not exist.") unless sh("id", u)[1].success? }
abort t("KOS ya está cerrado.", "KOS is already closed.") if KosComoServicio.cerrado?(ROOT)

FileUtils.mkdir_p(FOTO.dirname.to_s, mode: 0o700)
foto, = sh(*sin_excluidos, "-printf", "%m %u:%g %p\n")
compartido = sh("git", "-C", ROOT.to_s, "config", "core.sharedRepository")[0].strip
File.open(FOTO.to_s, "w", 0o600) { |f| f.puts "# sharedRepository: #{compartido.empty? ? "-" : compartido}"; f.write(foto) }
sh("useradd", "-r", "-M", "-d", ROOT.to_s, "-s", "/usr/sbin/nologin", opts[:servicio]) unless sh("id", opts[:servicio])[1].success?
sh("groupadd", opts[:grupo]) unless sh("getent", "group", opts[:grupo])[1].success?
opts[:agentes].each { |u| sh("usermod", "-aG", opts[:grupo], u) }
nuevo = Pathname.new("#{SUDOERS}.nuevo") # con punto en el nombre, sudo lo ignora hasta que se valida
File.write(nuevo.to_s, sudoers); File.chmod(0o440, nuevo.to_s)
out, st = sh("visudo", "-cf", nuevo.to_s)
(nuevo.delete; abort t("El sudoers generado no es válido; no se cambió nada más.\n#{out}", "The generated sudoers is not valid; nothing else was changed.\n#{out}")) unless st.success?
File.rename(nuevo.to_s, SUDOERS.to_s)
sh("git", "-C", ROOT.to_s, "config", "--unset", "core.sharedRepository")
sh(*sin_excluidos, "-exec", "chown", "-h", "#{opts[:servicio]}:#{opts[:servicio]}", "{}", "+")
sh(*sin_excluidos, "-type", "d", "-exec", "chmod", "755", "{}", "+")
sh(*sin_excluidos, "-type", "f", "-exec", "chmod", "go-w", "{}", "+")
out, = sh(ruby_bin, ROOT.join("tools/kos_doctor.rb").to_s, "--arreglar")
puts out unless ["KOS: todo bien.", "KOS: all good."].include?(out.strip)
puts t("Listo. Comprueba como uno de tus usuarios de IA: ruby #{ROOT}/tools/kos_proteccion.rb nivel (y `ataque`). Vuelta atrás: sudo ruby #{ROOT}/tools/kos_proteger.rb --abrir", "Done. Check as one of your AI users: ruby #{ROOT}/tools/kos_proteccion.rb level (and `attack`). To undo: sudo ruby #{ROOT}/tools/kos_proteger.rb --open")
