#!/usr/bin/env ruby
# encoding: utf-8
# kos_pin.rb — El titular crea su PIN de aprobación. Se corre una vez, en una terminal real del servidor.
#   ruby tools/kos_pin.rb              crea el PIN y la clave de emergencia (activa la zona crítica)
#   ruby tools/kos_pin.rb --reset      cambia el PIN, con la clave de emergencia
# El PIN no se guarda: solo un hash. La clave de emergencia se muestra una sola vez; guardarla fuera del servidor.
require_relative "lib/kos_aprobacion"
K = KosAprobacion
def t(es, en) = K.t(es, en)
reset = ARGV.include?("--reset")
actual = K.leer_json(K.secreto_path, nil)

if actual && !reset
  abort t("Ya hay un PIN. Para cambiarlo: ruby tools/kos_pin.rb --reset (pide la clave de emergencia).", "A PIN already exists. To change it: ruby tools/kos_pin.rb --reset (asks for the emergency key).")
end
if reset
  abort t("No hay PIN creado todavía.", "No PIN has been created yet.") unless actual
  abort t("Trabado por intentos fallidos hasta #{K.trabado?.localtime.strftime('%H:%M')}.", "Locked after failed attempts until #{K.trabado?.localtime.strftime('%H:%M')}.") if K.trabado?
  unless K.coincide?(K.pedir(t("Clave de emergencia: ", "Emergency key: ")).delete("- ").upcase, actual["emergencia"])
    K.anotar_fallo
    abort t("Clave de emergencia incorrecta.", "Wrong emergency key.")
  end
end

pin = K.pedir(t("PIN nuevo (6 a 12 dígitos): ", "New PIN (6 to 12 digits): "))
abort t("El PIN tiene que tener entre 6 y 12 dígitos.", "The PIN must be 6 to 12 digits.") unless pin.match?(/\A\d{6,12}\z/)
abort t("Ese PIN es demasiado fácil de adivinar.", "That PIN is too easy to guess.") if pin.chars.uniq.size < 3 || "01234567890123456789".include?(pin) || "98765432109876543210".include?(pin)
abort t("Los dos PIN no coinciden.", "The two PINs do not match.") unless K.pedir(t("Repetir el PIN: ", "Repeat the PIN: ")) == pin

datos = actual || {
  "hmac" => SecureRandom.hex(32),
  "activado_en_head" => K.git("rev-parse", "HEAD")[0].strip,
  "creado" => Time.now.utc.iso8601
}
datos["pin"] = K.hash_secreto(pin)
emergencia = nil
if actual.nil? || reset
  emergencia = SecureRandom.hex(10).upcase.scan(/.{5}/).join("-")
  datos["emergencia"] = K.hash_secreto(emergencia.delete("-"))
end
K.escribir_privado(K.secreto_path, datos)
K.limpiar_fallos
puts t("PIN guardado.", "PIN saved.")
puts t("CLAVE DE EMERGENCIA (se muestra una sola vez; guardarla fuera del servidor): #{emergencia}", "EMERGENCY KEY (shown only once; keep it off the server): #{emergencia}") if emergencia
puts t("Desde ahora los cambios críticos (registry/zonas.yaml) piden aprobación con tools/kos_aprobar.rb.", "From now on, critical changes (registry/zonas.yaml) need your PIN through tools/kos_aprobar.rb.") if actual.nil?
