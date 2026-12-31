#!/usr/bin/env ruby
# encoding: utf-8
# Prueba de los mensajes y comandos en inglés de kos_aprobar, kos_pin, kos_write, kos_doctor y del hook pre-push.
# Corre en un KOS descartable con `lang: en` en kos.yaml.
require "tmpdir"
require "open3"
require "fileutils"
require "json"
require "time"
raiz = File.expand_path("..", __dir__)
fallas = []
Dir.mktmpdir("kos-idioma-test") do |t|
  kos = File.join(t, "kos"); estado = File.join(t, "estado"); correo = File.join(t, "mail.txt")
  FileUtils.mkdir_p(kos)
  system("rsync", "-rl", "--exclude", ".git", "--exclude", "backups", "--exclude", "exports", "--exclude", "__pycache__", "--exclude", ".venv", "--exclude", "ms-playwright", "--exclude", "node_modules", "#{raiz}/", "#{kos}/")
  Dir.chdir(kos) { system("git", "init", "-q", "-b", "main", "."); system("git", "config", "core.hooksPath", "/dev/null"); %w[user.name user.email].each { |k| system("git", "config", k, "t") }; system("git", "add", "-A"); system("git", "commit", "-q", "-m", "base") }
  cfg = File.join(t, "cfg.json"); File.write(cfg, JSON.generate("destinatario" => "owner@test", "correo_env" => "/dev/null"))
  env = { "KOS_LANG" => "en", "KOS_ROOT" => kos, "KOS_ESTADO" => estado, "KOS_CONFIG" => cfg, "KOS_CORREO" => correo }
  run = ->(tool, *args, entrada: nil) { e = env.dup; e["KOS_TEST_ENTRADA"] = entrada if entrada; Open3.capture2e(e, "ruby", File.join(kos, "tools", tool), *args) }

  out, = run.call("kos_aprobar.rb", "status")
  fallas << "status no habla inglés: #{out.lines.first}" unless out.include?("Critical zone: not enabled")
  out, st = run.call("kos_pin.rb", entrada: "482913\n482913")
  fallas << "kos_pin no habla inglés: #{out}" unless st.success? && out.include?("PIN saved.") && out.include?("EMERGENCY KEY")
  File.write(File.join(kos, "AGENTS.md"), File.read(File.join(kos, "AGENTS.md")) + "\nrule two\n")
  patch = File.join(t, "c.diff"); File.write(patch, `git -C #{kos} diff`); system("git", "-C", kos, "checkout", "-q", "AGENTS.md")
  out, st = run.call("kos_aprobar.rb", "request", "--description", "add rule two", "--patch", patch)
  fallas << "request falló: #{out}" unless st.success? && out.include?("sent to the owner")
  id = out[/Request (\h+)/, 1]
  mail = File.read(correo) rescue ""
  html = File.read("#{correo}.html") rescue ""
  fallas << "mail de texto sin inglés" unless mail.include?("APPROVAL PENDING") && mail.include?("HOW TO APPROVE") && mail.include?(" apply --id #{id}")
  fallas << "mail HTML sin inglés" unless html.include?('lang="en"') && html.include?("Expires at") && html.include?("How to approve") && !html.include?("Your code")
  fallas << "mail inglés con español" if mail =~ /\b(Código|Solicitud|Cor#{"ré"}|Ent#{"rá"}|Vence)\b/
  _, st = run.call("kos_aprobar.rb", "apply", "--id", id, entrada: "000000")
  fallas << "apply con datos malos pasó" if st.success?
  out, = run.call("kos_aprobar.rb", "apply", "--id", id, entrada: "000000")
  fallas << "apply no habla inglés: #{out}" unless out.include?("Wrong PIN") && out.include?("Request #{id}:")
  out, = run.call("kos_aprobar.rb", "cancel", "--id", id)
  fallas << "cancel no habla inglés: #{out}" unless out.include?("cancelled")
  out, = run.call("kos_aprobar.rb", "test-mail")
  fallas << "test-mail no habla inglés: #{out}" unless out.include?("Test email sent")
  # kos_write con comandos y opciones en inglés
  File.write(File.join(t, "x"), "x")
  out, st = run.call("kos_write.rb", "--agent", "tester", "file", "--path", "AGENTS.md", "--file", File.join(t, "x"))
  fallas << "kos_write zona crítica no habla inglés: #{out}" unless !st.success? && out.include?("critical zone")
  out, = run.call("kos_write.rb", "--agent", "tester", "task", "add", "--project", "no-existe", "--text", "x")
  fallas << "aliases task add / --project / --text no se entienden: #{out}" if out.include?("invalid option") || out.include?("Missing --proyecto")
  out, = run.call("kos_write.rb", "--agent", "tester", "claims")
  fallas << "claims no habla inglés: #{out}" unless out.include?("No projects are taken")
  out, = run.call("kos_write.rb", "--agent", "tester", "nonsense")
  fallas << "ayuda de operaciones no habla inglés" unless out.include?("Operations:")
  # doctor en inglés
  out, = run.call("kos_doctor.rb", "--fix")
  fallas << "doctor sin inglés: #{out}" if out =~ /todo bien|arreglado|sin activar|sin commitear/
  # hook pre-push en inglés
  remoto = File.join(t, "remoto.git"); Open3.capture2e("git", "init", "-q", "--bare", "-b", "main", remoto)
  Open3.capture2e("git", "-C", kos, "config", "core.hooksPath", "tools/hooks"); Open3.capture2e("git", "-C", kos, "remote", "add", "origin", remoto)
  Open3.capture2e("git", "-C", kos, "push", "-q", "origin", "main")
  Open3.capture2e("git", "-C", kos, "reset", "-q", "--hard", "HEAD~0"); File.write(File.join(kos, "z.txt"), "z"); Open3.capture2e("git", "-C", kos, "add", "z.txt"); Open3.capture2e("git", "-C", kos, "commit", "-q", "-m", "z")
  Open3.capture2e("git", "-C", kos, "push", "-q", "origin", "main")
  Open3.capture2e("git", "-C", kos, "reset", "-q", "--hard", "HEAD~1"); File.write(File.join(kos, "w.txt"), "w"); Open3.capture2e("git", "-C", kos, "add", "w.txt"); Open3.capture2e("git", "-C", kos, "commit", "-q", "-m", "w")
  out, st = Open3.capture2e({ "KOS_LANG" => "en" }, "git", "-C", kos, "push", "-q", "--force", "origin", "main")
  fallas << "hook sin inglés: #{out}" unless !st.success? && out.include?("blocked") && out.include?("explicit approval")
end
if fallas.empty? then puts "idioma_test: OK"; exit 0
else puts "idioma_test FALLÓ:\n- #{fallas.join("\n- ")}"; exit 1 end
