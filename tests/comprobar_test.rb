#!/usr/bin/env ruby
# encoding: utf-8
# Prueba de tools/kos_comprobar.rb: KOS sano (ES y EN) da OK; fallas puntuales dan FALLÓ y exit 1.
require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
fallas = []

def sh(dir, *cmd, env: {})
  Open3.capture2e(env, *cmd, chdir: dir)
end

def preparar_kos(base, lang: "es")
  kos = File.join(base, "kos-#{lang}")
  FileUtils.mkdir_p(kos)
  Dir.children(ROOT).reject { |c| %w[.git backups exports].include?(c) }.each { |c| FileUtils.cp_r(File.join(ROOT, c), kos) }
  args = ["ruby", "tools/kos_init.rb", "--si", "--nombre", "Ana", "--idioma", lang == "en" ? "English" : "español",
          "--trato", lang == "en" ? "informal" : "tú", "--estilo", "direct", "--areas", "Work",
          "--modulos", "", "--ias", "", "--aprobadores", "Ana"]
  args += ["--lang", "en"] if lang == "en"
  out, st = sh(kos, *args)
  raise "kos_init (#{lang}) falló: #{out}" unless st.success?
  sh(kos, "git", "config", "--local", "user.name", "KOS")
  sh(kos, "git", "config", "--local", "user.email", "kos@example.invalid")
  sh(kos, "git", "add", "-A")
  out, st = sh(kos, "git", "commit", "-q", "-m", "KOS instalado")
  raise "commit inicial (#{lang}) falló: #{out}" unless st.success?
  kos
end

Dir.mktmpdir("kos-comprobar-test-") do |t|
  # 1. KOS sano en español -> exit 0, mensaje ES, no deja archivos nuevos
  kos_es = preparar_kos(t, lang: "es")
  antes = Dir[File.join(kos_es, "knowledge/inbox/*.md")].sort
  out, st = sh(kos_es, "ruby", "tools/kos_comprobar.rb")
  fallas << "ES sano no devolvió 0: #{out}" unless st.success?
  fallas << "ES sano no dijo RESULTADO: OK: #{out}" unless out.include?("RESULTADO: OK")
  fallas << "ES sano modificó knowledge/inbox" unless Dir[File.join(kos_es, "knowledge/inbox/*.md")].sort == antes

  # 2. Marcador {{ pendiente -> exit 1
  File.write(File.join(kos_es, "knowledge/README.md"), "Texto con {{PENDIENTE}}\n", mode: "a")
  out, st = sh(kos_es, "ruby", "tools/kos_comprobar.rb")
  fallas << "no detectó marcador {{: #{out}" if st.success? || !out.include?("[FAIL]")
  fallas << "no dijo RESULTADO: FALLÓ: #{out}" unless out.include?("RESULTADO: FALLÓ")

  # 3. Hooks desactivados -> exit 1
  kos_es2 = File.join(t, "kos-nohook")
  FileUtils.cp_r(kos_es, kos_es2)
  sh(kos_es2, "git", "checkout", "--", "knowledge/README.md")
  sh(kos_es2, "git", "config", "--unset", "core.hooksPath")
  out, st = sh(kos_es2, "ruby", "tools/kos_comprobar.rb")
  fallas << "no detectó hooks desactivados: #{out}" if st.success? || !out.include?("core.hooksPath")

  # 4. KOS sano en inglés -> exit 0, mensaje EN
  kos_en = preparar_kos(t, lang: "en")
  out, st = sh(kos_en, "ruby", "tools/kos_comprobar.rb")
  fallas << "EN sano no devolvió 0: #{out}" unless st.success?
  fallas << "EN sano no habló inglés: #{out}" unless out.include?("RESULT: OK") && out.include?("Validator with 0 errors")

  # 5. KOS sin commit inicial -> exit 1 en inglés
  kos_nocommit = File.join(t, "kos-nocommit")
  FileUtils.mkdir_p(kos_nocommit)
  Dir.children(ROOT).reject { |c| %w[.git backups exports].include?(c) }.each { |c| FileUtils.cp_r(File.join(ROOT, c), kos_nocommit) }
  sh(kos_nocommit, "ruby", "tools/kos_init.rb", "--si", "--lang", "en", "--nombre", "Ana", "--idioma", "English",
     "--trato", "informal", "--estilo", "direct", "--areas", "Work", "--modulos", "", "--ias", "", "--aprobadores", "Ana")
  out, st = sh(kos_nocommit, "ruby", "tools/kos_comprobar.rb")
  fallas << "sin commit inicial no falló: #{out}" if st.success? || !out.include?("RESULT: FAILED") || !out.include?("Initial commit present")
end

if fallas.empty?
  puts "comprobar_test: OK"
  exit 0
else
  puts "comprobar_test FALLÓ:\n- #{fallas.join("\n- ")}"
  exit 1
end
