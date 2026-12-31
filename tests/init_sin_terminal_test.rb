#!/usr/bin/env ruby
# encoding: utf-8
# kos_init sin terminal interactiva: no aplica valores por defecto en silencio.
require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
fallas = []

def sh(dir, *cmd)
  Open3.capture2e(*cmd, chdir: dir)
end

def copiar(dest)
  FileUtils.mkdir_p(dest)
  Dir.children(ROOT).reject { |c| %w[.git backups exports].include?(c) }.each do |c|
    FileUtils.cp_r(File.join(ROOT, c), dest)
  end
end

Dir.mktmpdir("kos-init-notty-") do |t|
  kos = File.join(t, "sin-si")
  copiar(kos)
  antes = File.read(File.join(kos, "kos.yaml"))
  out, st = sh(kos, "ruby", "tools/kos_init.rb")
  fallas << "sin --si terminó en 0: #{out}" if st.success?
  fallas << "sin --si no avisó: #{out}" unless out.include?("valores por defecto") && out.include?("No se cambió nada")
  fallas << "sin --si modificó kos.yaml" unless File.read(File.join(kos, "kos.yaml")) == antes

  kos_en = File.join(t, "sin-si-en")
  copiar(kos_en)
  antes_en = File.read(File.join(kos_en, "kos.yaml"))
  out, st = sh(kos_en, "ruby", "tools/kos_init.rb", "--lang", "en")
  fallas << "EN sin --si terminó en 0: #{out}" if st.success?
  fallas << "EN sin --si no avisó en inglés: #{out}" unless out.include?("will not use defaults") && out.include?("Nothing was changed")
  fallas << "EN sin --si modificó kos.yaml" unless File.read(File.join(kos_en, "kos.yaml")) == antes_en

  kos_si = File.join(t, "con-si")
  copiar(kos_si)
  out, st = sh(kos_si, "ruby", "tools/kos_init.rb", "--si")
  fallas << "--si sin datos falló: #{out}" unless st.success?
  fallas << "--si sin --nombre no avisó: #{out}" unless out.include?("Aviso:") && out.include?("--nombre") && out.include?("Dueño")
  yaml = File.read(File.join(kos_si, "kos.yaml"))
  fallas << "--si no escribió el nombre por defecto" unless yaml.include?("Dueño")
  fallas << "--si no marcó instalado" unless yaml.include?("instalado: true")

  kos_en_si = File.join(t, "con-si-en")
  copiar(kos_en_si)
  out, st = sh(kos_en_si, "ruby", "tools/kos_init.rb", "--si", "--lang", "en")
  fallas << "--si EN falló: #{out}" unless st.success?
  fallas << "--si EN no avisó en inglés: #{out}" unless out.include?("Notice:") && out.include?("--nombre") && out.include?("Owner")
  yaml = File.read(File.join(kos_en_si, "kos.yaml"))
  fallas << "--si EN no escribió Owner" unless yaml.include?("Owner")
  fallas << "--si EN no marcó installed" unless yaml.include?("installed: true")

  kos_full = File.join(t, "con-datos")
  copiar(kos_full)
  out, st = sh(kos_full, "ruby", "tools/kos_init.rb", "--si", "--nombre", "Ana", "--idioma", "español",
               "--trato", "tú", "--estilo", "breve", "--areas", "Trabajo", "--modulos", "", "--ias", "",
               "--aprobadores", "Ana")
  fallas << "--si con datos falló: #{out}" unless st.success?
  fallas << "--si con datos avisó un defecto: #{out}" if out.include?("Aviso:")
  fallas << "--si con datos no usó Ana" unless File.read(File.join(kos_full, "kos.yaml")).include?("Ana")

  # Los ocho datos sin --si y sin terminal: no hay nada que preguntar, instala.
  datos = ["--nombre", "Ana", "--idioma", "español", "--trato", "tú", "--estilo", "breve", "--areas", "Trabajo",
           "--modulos", "", "--ias", "", "--aprobadores", "Ana"]
  kos_datos = File.join(t, "datos-sin-si")
  copiar(kos_datos)
  out, st = sh(kos_datos, "ruby", "tools/kos_init.rb", *datos)
  fallas << "con los ocho datos y sin --si no instaló: #{out}" unless st.success?
  fallas << "con los ocho datos y sin --si no marcó instalado" unless File.read(File.join(kos_datos, "kos.yaml")).include?("instalado: true")
end

if fallas.empty?
  puts "init_sin_terminal_test: OK"
  exit 0
else
  puts "init_sin_terminal_test FALLÓ:\n- #{fallas.join("\n- ")}"
  exit 1
end
