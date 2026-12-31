#!/usr/bin/env ruby
# encoding: utf-8
# Prueba del pre-push: un push normal pasa; force y borrado de rama se bloquean.
require "tmpdir"
require "open3"
require "fileutils"
root = File.expand_path("..", __dir__)
fallas = []
def sh(dir, *cmd) = Open3.capture2e(*cmd, chdir: dir)
Dir.mktmpdir do |t|
  remoto = File.join(t, "remoto.git")
  a = File.join(t, "a")
  sh(t, "git", "init", "-q", "--bare", "-b", "main", remoto)
  sh(t, "git", "init", "-q", "-b", "main", a)
  FileUtils.mkdir_p(File.join(a, "tools"))
  FileUtils.cp_r(File.join(root, "tools/hooks"), File.join(a, "tools/hooks"))
  [%w[config user.name t], %w[config user.email t@t], %w[config core.hooksPath tools/hooks], ["remote", "add", "origin", remoto]].each { |c| sh(a, "git", *c) }
  commit = ->(n) { File.write(File.join(a, "f.txt"), n); sh(a, "git", "add", "f.txt"); sh(a, "git", "commit", "-q", "-m", n) }
  commit.("1"); commit.("2")
  _, st = sh(a, "git", "push", "-q", "origin", "main")
  fallas << "push normal bloqueado" unless st.success?
  commit.("3")
  _, st = sh(a, "git", "push", "-q", "origin", "main")
  fallas << "push que avanza bloqueado" unless st.success?
  sh(a, "git", "reset", "-q", "--hard", "HEAD~2"); commit.("otro")
  out, st = sh(a, "git", "push", "-q", "--force", "origin", "main")
  fallas << "force push NO bloqueado" if st.success?
  fallas << "mensaje sin explicar" unless out.include?("necesita la aprobación")
  sh(a, "git", "push", "-q", "origin", "main:rama2") # rama nueva: permitida (se crea antes de probar el borrado)
  _, st = sh(a, "git", "push", "origin", ":rama2")
  fallas << "borrado de rama NO bloqueado" if st.success?
  _, st = sh(a, "git", "push", "--no-verify", "--force", "origin", "main")
  fallas << "--no-verify del titular no funciona" unless st.success?

  # H4: kos_init y kos_doctor --arreglar activan pre-commit y pre-push a la vez.
  # En un KOS que todavía no trae kos_init, esta parte no corre.
  if File.file?(File.join(root, "tools/kos_init.rb"))
  kos = File.join(t, "kos")
  remoto2 = File.join(t, "remoto2.git")
  sh(t, "git", "init", "-q", "--bare", "-b", "main", remoto2)
  FileUtils.mkdir_p(kos)
  Dir.children(root).reject { |c| %w[.git backups exports].include?(c) }.each { |c| FileUtils.cp_r(File.join(root, c), kos) }
  out, st = sh(kos, "ruby", "tools/kos_init.rb", "--si", "--nombre", "Ana", "--idioma", "español",
               "--trato", "tú", "--estilo", "breve", "--areas", "Trabajo", "--modulos", "", "--ias", "", "--aprobadores", "Ana")
  fallas << "kos_init falló: #{out}" unless st.success?
  hp, = sh(kos, "git", "config", "core.hooksPath")
  fallas << "kos_init no activó core.hooksPath=tools/hooks (quedó: #{hp.strip})" unless hp.strip == "tools/hooks"
  fallas << "pre-commit no ejecutable tras kos_init" unless File.executable?(File.join(kos, "tools/hooks/pre-commit"))
  fallas << "pre-push no ejecutable tras kos_init" unless File.executable?(File.join(kos, "tools/hooks/pre-push"))
  [%w[config user.name t], %w[config user.email t@t], ["remote", "add", "origin", remoto2], %w[add -A]].each { |c| sh(kos, "git", *c) }
  out, st = sh(kos, "git", "commit", "-q", "-m", "inicial")
  fallas << "commit inicial válido bloqueado: #{out}" unless st.success?
  File.write(File.join(kos, "kos.yaml"), "roto: [sin cerrar\n")
  sh(kos, "git", "add", "kos.yaml")
  _, st = sh(kos, "git", "commit", "-q", "-m", "archivo roto")
  fallas << "pre-commit NO bloqueó YAML roto tras kos_init" if st.success?
  sh(kos, "git", "reset", "HEAD", "kos.yaml")
  sh(kos, "git", "checkout", "--", "kos.yaml")

  # Quitar hooksPath y permiso de ejecución; kos_doctor --arreglar debe restaurar ambos.
  sh(kos, "git", "config", "--unset", "core.hooksPath")
  File.chmod(0o644, File.join(kos, "tools/hooks/pre-commit"))
  out, _ = sh(kos, "ruby", "tools/kos_doctor.rb", "--arreglar")
  hp, = sh(kos, "git", "config", "core.hooksPath")
  fallas << "doctor --arreglar no restauró core.hooksPath (#{out})" unless hp.strip == "tools/hooks"
  fallas << "doctor --arreglar no restauró ejecutable en pre-commit" unless File.executable?(File.join(kos, "tools/hooks/pre-commit"))
  fallas << "doctor --arreglar no restauró ejecutable en pre-push" unless File.executable?(File.join(kos, "tools/hooks/pre-push"))
  File.write(File.join(kos, "kos.yaml"), "roto: [sin cerrar\n")
  sh(kos, "git", "add", "kos.yaml")
  _, st = sh(kos, "git", "commit", "-q", "-m", "archivo roto 2")
  fallas << "pre-commit NO bloqueó YAML roto tras doctor --arreglar" if st.success?
  sh(kos, "git", "reset", "HEAD", "kos.yaml")
  sh(kos, "git", "checkout", "--", "kos.yaml")
  out, st = sh(kos, "git", "push", "-q", "origin", "main")
  fallas << "push inicial falló: #{out}" unless st.success?
  File.write(File.join(kos, "README.md"), "# cambio\n")
  sh(kos, "git", "add", "README.md")
  out, st = sh(kos, "git", "commit", "-q", "-m", "segundo")
  fallas << "commit segundo falló: #{out}" unless st.success?
  out, st = sh(kos, "git", "push", "-q", "origin", "main")
  fallas << "push segundo falló: #{out}" unless st.success?
  sh(kos, "git", "reset", "-q", "--hard", "HEAD~1")
  out, st = sh(kos, "git", "push", "-q", "--force", "origin", "main")
  fallas << "pre-push NO bloqueó force tras doctor --arreglar: #{out}" if st.success?

  # Actualizar una instalación anterior (hook viejo en .git/hooks) deja activos los dos hooks.
  sh(kos, "git", "reset", "-q", "--hard", "origin/main")
  sh(kos, "git", "config", "--unset", "core.hooksPath")
  File.write(File.join(kos, ".git/hooks/pre-commit"), "#!/bin/sh\n# KOS: valida antes de cada commit.\nexec ruby tools/kos_validate.rb\n")
  out, st = sh(kos, "ruby", "tools/kos_update.rb", "--desde", root)
  hp, = sh(kos, "git", "config", "core.hooksPath")
  fallas << "kos_update no activó core.hooksPath (#{out})" unless st.success? && hp.strip == "tools/hooks"
  end
end
if fallas.empty? then puts "hooks_test: OK (H4 + pre-push)"; exit 0
else puts "hooks_test FALLÓ:\n- #{fallas.join("\n- ")}"; exit 1 end
