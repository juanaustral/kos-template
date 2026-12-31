#!/usr/bin/env ruby
# encoding: utf-8
# El doctor avisa de borrados masivos reales, no de archivos movidos ni de las propuestas de skills que se vacían al aprobar.
require "tmpdir"
require "open3"
require "fileutils"
require "json"
raiz = File.expand_path("..", __dir__)
fallas = []
Dir.mktmpdir("kos-vigilancia-test") do |t|
  kos = File.join(t, "kos"); FileUtils.mkdir_p(kos)
  system("rsync", "-rl", "--exclude", ".git", "--exclude", "backups", "--exclude", "exports", "--exclude", "__pycache__", "--exclude", ".venv", "--exclude", "ms-playwright", "--exclude", "node_modules", "#{raiz}/", "#{kos}/")
  g = ->(*a) { Open3.capture2e("git", "-C", kos, "-c", "core.hooksPath=/dev/null", "-c", "user.name=t", "-c", "user.email=t@t", *a) }
  g.("init", "-q", "-b", "main")
  FileUtils.mkdir_p(File.join(kos, "skills/_propuestas/x")); FileUtils.mkdir_p(File.join(kos, "knowledge/notas"))
  12.times { |i| File.write(File.join(kos, "skills/_propuestas/x/f#{i}.md"), "contenido #{i}\n" * 6); File.write(File.join(kos, "knowledge/notas/n#{i}.md"), "nota #{i}\n" * 6) }
  g.("add", "-A"); g.("commit", "-qm", "base")
  env = { "KOS_ROOT" => kos, "KOS_ESTADO" => File.join(t, "estado"), "KOS_CONFIG" => File.join(t, "cfg.json") }
  doctor = -> { r = Open3.capture2e(env, "ruby", File.join(kos, "tools/kos_doctor.rb")); Open3.capture2e(env, "ruby", File.join(kos, "tools/kos_doctor.rb"), "--visto"); r }
  File.write(File.join(kos, ".git/kos-vigia.json"), JSON.generate("head" => g.("rev-parse", "HEAD")[0].strip))
  FileUtils.rm_rf(File.join(kos, "skills/_propuestas")); g.("add", "-A"); g.("commit", "-qm", "se vacían las propuestas")
  out, = doctor.call
  fallas << "avisó de borrado masivo en las propuestas de skills: #{out}" if out.include?("borrado masivo")
  File.write(File.join(kos, ".git/kos-vigia.json"), JSON.generate("head" => g.("rev-parse", "HEAD")[0].strip))
  FileUtils.mkdir_p(File.join(kos, "knowledge/archivo")); 12.times { |i| FileUtils.mv(File.join(kos, "knowledge/notas/n#{i}.md"), File.join(kos, "knowledge/archivo/n#{i}.md")) }
  g.("add", "-A"); g.("commit", "-qm", "se mueven las notas")
  out, = doctor.call
  fallas << "avisó de borrado masivo por archivos movidos: #{out}" if out.include?("borrado masivo")
  File.write(File.join(kos, ".git/kos-vigia.json"), JSON.generate("head" => g.("rev-parse", "HEAD")[0].strip))
  FileUtils.rm_rf(File.join(kos, "knowledge/archivo")); g.("add", "-A"); g.("commit", "-qm", "se borran las notas")
  out, = doctor.call
  fallas << "no avisó de un borrado masivo real" unless out.include?("borrado masivo")
end
if fallas.empty? then puts "vigilancia_test: OK"; exit 0
else puts "vigilancia_test FALLÓ:\n- #{fallas.join("\n- ")}"; exit 1 end
