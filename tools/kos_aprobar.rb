#!/usr/bin/env ruby
# encoding: utf-8
Encoding.default_external = Encoding::UTF_8
# kos_aprobar.rb — Aprobación de cambios críticos con tu PIN (por email te llega el aviso con el cambio).
#
#   La IA pide:     ruby tools/kos_aprobar.rb solicitar --descripcion "qué y por qué" (--patch cambio.diff | --comando "...")
#                   El servidor (no la IA) le manda al titular un aviso con el cambio exacto. La IA recibe solo el número de solicitud.
#   El titular aprueba: ruby tools/kos_aprobar.rb aplicar --id <solicitud>     (en una terminal real; muestra el cambio y pide el PIN sin eco)
#   Otras:          estado | probar-correo | cancelar --id <solicitud>
#
# El cambio queda fijado en el momento de pedirlo: se guarda aparte y se aplica ese, no otro. La solicitud vence a los 60 minutos,
# se anula a los 3 intentos fallidos con el PIN; 5 fallos en una hora traban todo una hora.
# Mientras las IA corran con acceso a /var/lib/kos (root), esto es una barrera de procedimiento; la separación real es la fase 4.
require_relative "lib/kos_aprobacion"
require_relative "lib/kos_como_servicio"
require "net/smtp"
require "base64"
require "cgi"
require "tmpdir"
K = KosAprobacion
def t(es, en) = K.t(es, en)

# Comandos y opciones también en inglés (como kos_skills.rb).
ALIAS_CMD = { "request" => "solicitar", "apply" => "aplicar", "status" => "estado", "test-mail" => "probar-correo", "cancel" => "cancelar" }.freeze
ALIAS_OPT = { "--description" => "--descripcion", "--command" => "--comando" }.freeze
ARGV.map! { |a| ALIAS_OPT.fetch(a, a) }
ARGV[0] = ALIAS_CMD.fetch(ARGV[0], ARGV[0]) if ARGV[0]

def uso(msg = nil)
  warn msg if msg
  warn t("Uso: kos_aprobar.rb solicitar --descripcion T (--patch F | --comando C) | aplicar --id ID | estado | cancelar --id ID", "Usage: kos_aprobar.rb request --description T (--patch F | --command C) | apply --id ID | status | test-mail | cancel --id ID")
  exit 2
end

def opcion(nombre) = (i = ARGV.index(nombre)) ? ARGV[i + 1] : nil
def pend_path(id) = K::ESTADO.join("pend-#{id}.json")
def carga_path(id) = K::ESTADO.join("pend-#{id}.carga")

def config
  c = K.leer_json(K::CONFIG, nil) or abort(t("Falta #{K::CONFIG} (destinatario y correo_env). Ver operations/aprobacion-por-email.md.", "Missing #{K::CONFIG} (destinatario and correo_env). See docs/manual/13-protection.md."))
  abort(t("#{K::CONFIG} necesita destinatario y correo_env", "#{K::CONFIG} needs destinatario and correo_env")) unless c["destinatario"] && c["correo_env"]
  c
end

def enviar(config, asunto, cuerpo, html = nil)
  if ENV["KOS_CORREO"] # pruebas: el mail se escribe en un archivo en vez de enviarse
    File.write(ENV["KOS_CORREO"], "Para: #{config["destinatario"]}\nAsunto: #{asunto}\n\n#{cuerpo}")
    File.write("#{ENV["KOS_CORREO"]}.html", html) if html
    return
  end
  env = File.readlines(config["correo_env"]).map(&:chomp).reject { |l| l.empty? || l.start_with?("#") }.to_h { |l| l.split("=", 2) }
  host, user, pass = env.values_at("SMTP_HOST", "SMTP_USER", "SMTP_PASS")
  abort(t("El correo no está configurado (#{config["correo_env"]})", "Email is not configured (#{config["correo_env"]})")) unless host && user && pass
  puerto = (env["SMTP_PORT"] || 587).to_i
  limite = "kos-#{SecureRandom.hex(8)}"
  parte = ->(tipo, texto) { "--#{limite}\r\nContent-Type: #{tipo}; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n#{Base64.encode64(texto)}" }
  cabecera = <<~MAIL.gsub("\n", "\r\n")
    From: KOS <#{user}>
    To: #{config["destinatario"]}
    Subject: =?UTF-8?B?#{Base64.strict_encode64(asunto)}?=
    Date: #{Time.now.rfc2822}
    MIME-Version: 1.0
    Content-Type: multipart/alternative; boundary="#{limite}"

  MAIL
  mensaje = cabecera + parte.call("text/plain", cuerpo) + (html ? parte.call("text/html", html) : "") + "--#{limite}--\r\n"
  smtp = Net::SMTP.new(host, puerto)
  env["SMTP_SECURE"] == "true" ? smtp.enable_tls : smtp.enable_starttls_auto
  smtp.start("localhost", user, pass, :plain) { |c| c.send_message(mensaje, user, config["destinatario"]) }
end

# Mail en HTML con estilos en línea (los clientes de correo no leen hojas de estilo): tarjeta, cambio coloreado y aviso de vencimiento.
def html_aprobacion(id:, desc:, huella:, tipo:, rutas:, detalle:, vence:)
  e = ->(t) { CGI.escapeHTML(t.to_s) }
  cuerpo =
    if tipo == "patch"
      detalle.lines.map do |l|
        estilo = case l
                 when /\A(\+\+\+|---)/ then "color:#6b7280;"
                 when /\A\+/ then "background:#e6f6ea;color:#14532d;"
                 when /\A-/ then "background:#fdecec;color:#7f1d1d;"
                 when /\A@@/ then "background:#eef2ff;color:#3730a3;"
                 else "color:#374151;"
                 end
        "<div style=\"#{estilo}white-space:pre-wrap;word-break:break-word;padding:0 10px;\">#{e.(l.chomp)}&#8203;</div>"
      end.join
    else
      "<div style=\"color:#111827;white-space:pre-wrap;word-break:break-word;padding:2px 10px;\">#{e.(detalle)}</div>"
    end
  chips = rutas.map { |r| "<span style=\"display:inline-block;background:#eef2f7;color:#1f2937;border-radius:6px;padding:3px 8px;margin:2px 4px 2px 0;font:12px ui-monospace,Menlo,Consolas,monospace;\">#{e.(r)}</span>" }.join
  <<~HTML
    <!doctype html><html lang="#{t("es", "en")}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
    <body style="margin:0;padding:0;background:#f3f4f6;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f3f4f6;"><tr><td align="center" style="padding:24px 12px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:600px;background:#ffffff;border-radius:14px;border:1px solid #e5e7eb;font:15px/1.5 -apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#111827;">
      <tr><td style="padding:22px 26px 0 26px;">
        <div style="font-size:12px;letter-spacing:.08em;text-transform:uppercase;color:#b45309;font-weight:700;">#{t("KOS &middot; aprobaci&oacute;n pendiente", "KOS &middot; approval pending")}</div>
        <div style="font-size:21px;line-height:1.3;font-weight:700;margin-top:6px;">#{e.(desc)}</div>
        <div style="font-size:13px;color:#6b7280;margin-top:4px;">#{t("Una IA pidi&oacute; un cambio cr&iacute;tico. Debe leerse completo antes de aprobar.", "An AI requested a critical change. Read it in full before approving.")}</div>
      </td></tr>
      <tr><td style="padding:16px 26px 0 26px;">
        <div style="font-size:12px;font-weight:700;color:#6b7280;text-transform:uppercase;letter-spacing:.06em;">#{tipo == "patch" ? t("Archivos que toca", "Files it touches") : t("Acci&oacute;n en el servidor", "Action on the server")}</div>
        <div style="margin-top:6px;">#{tipo == "patch" ? chips : "<span style=\"color:#6b7280;\">#{t("un comando, tal cual aparece abajo", "a command, exactly as shown below")}</span>"}</div>
      </td></tr>
      <tr><td style="padding:14px 26px 0 26px;">
        <div style="border:1px solid #e5e7eb;border-radius:10px;overflow:hidden;font:12.5px/1.55 ui-monospace,Menlo,Consolas,monospace;background:#fafafa;padding:8px 0;">#{cuerpo}</div>
      </td></tr>
      <tr><td style="padding:18px 26px 0 26px;">
        <div style="background:#fff7ed;border:1px solid #fed7aa;border-radius:10px;padding:10px 14px;font-size:13px;color:#9a3412;">#{t("Vence a las #{e.(vence)}. Se aprueba con tu PIN, en la terminal del servidor.", "Expires at #{e.(vence)}. It is approved with your PIN, in the server terminal.")}</div>
      </td></tr>
      <tr><td style="padding:20px 26px 0 26px;">
        <div style="font-size:12px;font-weight:700;color:#6b7280;text-transform:uppercase;letter-spacing:.06em;">#{t("C&oacute;mo aprobar", "How to approve")}</div>
        <ol style="margin:8px 0 0 18px;padding:0;color:#374151;">
          <li>#{t("Entrar por SSH al servidor (no desde el chat de una IA).", "Log in to the server over SSH (not from an AI chat).")}</li>
          <li>#{t("Correr este comando:", "Run this command:")}</li>
        </ol>
        <div style="margin:8px 0 0 0;background:#0b1220;color:#e5e7eb;border-radius:8px;padding:10px 12px;font:13px ui-monospace,Menlo,Consolas,monospace;word-break:break-all;">ruby #{K::ROOT}/tools/kos_aprobar.rb #{t("aplicar", "apply")} --id #{e.(id)}</div>
        <ol start="3" style="margin:8px 0 0 18px;padding:0;color:#374151;"><li>#{t("Revisar el cambio que se muestra y escribir el PIN. No se ve mientras se tipea.", "Review the change shown and type your PIN. It is not shown as you type.")}</li></ol>
      </td></tr>
      <tr><td style="padding:20px 26px 24px 26px;">
        <div style="border-top:1px solid #e5e7eb;padding-top:12px;font-size:12px;color:#6b7280;">
          #{t("Si no reconoc&eacute;s este pedido, ignor&aacute; el mail: vence solo. El PIN nunca se comparte con una IA.", "If you do not recognize this request, ignore this email: it expires on its own. Never share your PIN with an AI.")}<br>
          #{t("Solicitud", "Request")} <span style="font-family:ui-monospace,Menlo,monospace;">#{e.(id)}</span> &middot; #{t("huella", "fingerprint")} <span style="font-family:ui-monospace,Menlo,monospace;">#{e.(huella[0, 16])}</span>
        </div>
      </td></tr>
    </table></td></tr></table></body></html>
  HTML
end

def rutas_del_patch(patch)
  out, = K.git("apply", "--numstat", input: patch)
  out.lines.map { |l| l.split("\t", 3)[2].to_s.strip }.reject(&:empty?)
end

# Aplica el patch en una copia descartable de HEAD y corre el validador: no se pide aprobar algo que rompe KOS.
def valida_patch(patch)
  _, err, st = K.git("apply", "--check", input: patch)
  return t("el patch no aplica sobre HEAD: #{err.lines.first.to_s.strip}", "the patch does not apply on HEAD: #{err.lines.first.to_s.strip}") unless st.success?
  Dir.mktmpdir("kos-aprob") do |tmp|
    dir = File.join(tmp, "wt")
    _, e, s = K.git("worktree", "add", "-q", "--detach", dir, "HEAD")
    return t("no pude armar la copia de prueba: #{e.strip}", "could not build the test copy: #{e.strip}") unless s.success?
    begin
      Open3.capture3("git", "-C", dir, "apply", stdin_data: patch, binmode: true)
      v, = Open3.capture2e("ruby", K::ROOT.join("tools/kos_validate.rb").to_s, dir)
      errores = v[/Errores: (\d+)/, 1].to_i
      return "el validador marca #{errores} errores con este cambio: #{v.lines.grep(/\AERROR/).first.to_s.strip[0, 140]}" if errores.positive?
    ensure
      K.git("worktree", "remove", "--force", dir)
    end
  end
  nil
end

def solicitar
  desc = opcion("--descripcion") or uso(t("Falta --descripcion", "Missing --description"))
  archivo, comando = opcion("--patch"), opcion("--comando")
  uso(t("Pasa --patch o --comando, uno solo", "Pass --patch or --command, only one")) unless archivo.nil? ^ comando.nil?
  abort(t("La zona crítica todavía no está activada: el titular tiene que correr tools/kos_pin.rb primero.", "The critical zone is not enabled yet: the owner has to run tools/kos_pin.rb first.")) unless K.activa?
  cfg = config
  if archivo
    patch = File.binread(archivo)
    abort(t("El patch está vacío", "The patch is empty")) if patch.empty?
    abort(t("El patch pesa más de 100 KB: dividirlo: el titular tiene que poder leerlo completo en el mail.", "The patch is over 100 KB: split it; the owner has to be able to read it in full in the email.")) if patch.bytesize > 100_000
    if (problema = valida_patch(patch))
      abort(t("No se envió la solicitud: #{problema}", "The request was not sent: #{problema}"))
    end
    tipo, carga, detalle = "patch", patch, t("Archivos: #{rutas_del_patch(patch).join(", ")}\n\n#{patch.dup.force_encoding('UTF-8').scrub}", "Files: #{rutas_del_patch(patch).join(", ")}\n\n#{patch.dup.force_encoding('UTF-8').scrub}")
  else
    tipo, carga, detalle = "comando", comando.b, t("Comando que se ejecutaría en el servidor, tal cual:\n\n  #{comando}", "Command that would run on the server, exactly as written:\n\n  #{comando}")
  end
  id = SecureRandom.hex(4)
  huella = Digest::SHA256.hexdigest("#{tipo}\0#{carga}")
  K.escribir_privado(pend_path(id), "id" => id, "tipo" => tipo, "huella" => huella, "descripcion" => desc, "creada" => Time.now.utc.iso8601,
                     "vence" => (Time.now + K::VIDA_SOLICITUD).utc.iso8601, "intentos" => 0)
  File.binwrite(carga_path(id), carga)
  File.chmod(0o600, carga_path(id).to_s)
  vence = (Time.now + K::VIDA_SOLICITUD).strftime("%H:%M")
  rutas = tipo == "patch" ? rutas_del_patch(carga) : []
  cuerpo = t(<<~ES, <<~EN)
    KOS · APROBACIÓN PENDIENTE
    #{"=" * 40}
    #{desc}

    Una IA pidió un cambio CRÍTICO. Debe leerse completo antes de aprobar.
    Solicitud: #{id}   Huella: #{huella[0, 16]}

    #{detalle}

    #{"-" * 40}
    Vence a las #{vence}. Se aprueba con tu PIN, en la terminal del servidor.
    #{"-" * 40}

    CÓMO APROBAR
      1. Entrar por SSH al servidor (no desde el chat de una IA).
      2. Correr:  ruby #{K::ROOT}/tools/kos_aprobar.rb aplicar --id #{id}
      3. Revisar el cambio que se muestra y escribir el PIN (no se ve mientras se tipea).

    Si no se reconoce este pedido, se ignora el mail: vence solo.
    El PIN nunca se comparte con una IA.
  ES
    KOS · APPROVAL PENDING
    #{"=" * 40}
    #{desc}

    An AI requested a CRITICAL change. Read it in full before approving.
    Request: #{id}   Fingerprint: #{huella[0, 16]}

    #{detalle}

    #{"-" * 40}
    Expires at #{vence}. It is approved with your PIN, in the server terminal.
    #{"-" * 40}

    HOW TO APPROVE
      1. Log in to the server over SSH (not from an AI chat).
      2. Run:  ruby #{K::ROOT}/tools/kos_aprobar.rb apply --id #{id}
      3. Review the change shown and type your PIN (it is not shown as you type).

    If you do not recognize this request, ignore this email: it expires on its own.
    Never share your PIN with an AI.
  EN
  html = html_aprobacion(id: id, desc: desc, huella: huella, tipo: tipo, rutas: rutas, detalle: tipo == "patch" ? carga.dup.force_encoding("UTF-8").scrub : comando, vence: vence)
  enviar(cfg, t("KOS · Aprobación pendiente: #{desc[0, 70]}", "KOS · Approval pending: #{desc[0, 70]}"), cuerpo, html)
  puts t("Solicitud #{id} enviada al titular, que debe aprobarla desde una terminal del servidor; vence en 15 minutos.", "Request #{id} sent to the owner, who must approve it from a server terminal; it expires in 15 minutes.")
end

# Muestra en la terminal el cambio exacto que se va a aprobar (lo imprime la herramienta, no la IA).
def mostrar_cambio(p, carga)
  color = $stdout.tty?
  paint = ->(txt, code) { color ? "\e[#{code}m#{txt}\e[0m" : txt }
  puts "=" * 60
  puts t("Solicitud #{p["id"]}: #{p["descripcion"]}", "Request #{p["id"]}: #{p["descripcion"]}")
  puts t("Vence a las #{Time.parse(p["vence"]).localtime.strftime('%H:%M')}", "Expires at #{Time.parse(p["vence"]).localtime.strftime('%H:%M')}")
  puts "=" * 60
  if p["tipo"] == "patch"
    puts t("Archivos: #{rutas_del_patch(carga).join(", ")}", "Files: #{rutas_del_patch(carga).join(", ")}")
    puts
    carga.dup.force_encoding("UTF-8").scrub.each_line do |l|
      puts(l.start_with?("+") && !l.start_with?("+++") ? paint.(l.chomp, 32) : l.start_with?("-") && !l.start_with?("---") ? paint.(l.chomp, 31) : l.chomp)
    end
  else
    puts t("Comando que se ejecutaría en el servidor, tal cual:", "Command that would run on the server, exactly as written:")
    puts
    puts "  #{carga.dup.force_encoding("UTF-8")}"
  end
  puts "=" * 60
end

def aplicar
  id = opcion("--id") or uso(t("Falta --id", "Missing --id"))
  p = K.leer_json(pend_path(id)) or abort(t("No existe la solicitud #{id} (o ya se usó).", "Request #{id} does not exist (or was already used)."))
  if (hasta = K.trabado?)
    abort(t("Aprobaciones trabadas por intentos fallidos hasta las #{hasta.localtime.strftime('%H:%M')}.", "Approvals locked after failed attempts until #{hasta.localtime.strftime('%H:%M')}."))
  end
  if Time.now > Time.parse(p["vence"])
    pend_path(id).delete; carga_path(id).delete
    abort(t("La solicitud #{id} venció. Que la IA la pida de nuevo.", "Request #{id} expired. The AI must ask again."))
  end
  secreto = K.leer_json(K.secreto_path) or abort(t("No hay PIN creado.", "No PIN has been created."))
  carga = File.binread(carga_path(id))
  unless Digest::SHA256.hexdigest("#{p["tipo"]}\0#{carga}") == p["huella"] # el cambio guardado ya no es el que se pidió: se anula sin preguntar nada
    pend_path(id).delete; carga_path(id).delete
    abort(t("El cambio guardado no coincide con su huella: solicitud anulada.", "The stored change does not match its fingerprint: request cancelled."))
  end
  mostrar_cambio(p, carga)
  pin = K.pedir("PIN: ")
  pin_ok = K.coincide?(pin, secreto["pin"])
  unless pin_ok
    K.anotar_fallo
    p["intentos"] += 1
    if p["intentos"] >= K::INTENTOS_POR_SOLICITUD
      pend_path(id).delete; carga_path(id).delete
      abort(t("PIN incorrecto. La solicitud #{id} quedó anulada por demasiados intentos.", "Wrong PIN. Request #{id} was cancelled after too many attempts."))
    end
    K.escribir_privado(pend_path(id), p)
    abort(t("PIN incorrecto (intento #{p["intentos"]} de #{K::INTENTOS_POR_SOLICITUD}).", "Wrong PIN (attempt #{p["intentos"]} of #{K::INTENTOS_POR_SOLICITUD})."))
  end
  K.limpiar_fallos
  pend_path(id).delete # una vez usado, no sirve más aunque la aplicación falle
  commit = nil
  File.open(K::ROOT.join(".git/kos-write.lock").to_s, File::RDWR | File::CREAT, KosComoServicio.modo_archivo(K::ROOT)) do |lock|
    lock.flock(File::LOCK_EX)
    if p["tipo"] == "patch"
      rutas = rutas_del_patch(carga)
      sucias = rutas.select { |r| !K.git("status", "--porcelain", "--", r)[0].strip.empty? }
      abort(t("Hay cambios sin commitear en #{sucias.join(", ")}: no aplico encima.", "There are uncommitted changes in #{sucias.join(", ")}: not applying on top.")) if sucias.any?
      _, err, st = K.git("apply", "--index", input: carga)
      abort(t("El patch ya no aplica: #{err.strip}", "The patch no longer applies: #{err.strip}")) unless st.success?
      msg = t("#{p["descripcion"]}\n\nAprobado-por: titular (solicitud #{id})", "#{p["descripcion"]}\n\nApproved-by: owner (request #{id})")
      _, err, st = K.git("commit", "-q", "-m", msg, "--", *rutas)
      abort(t("No pude commitear: #{err.strip}", "Could not commit: #{err.strip}")) unless st.success?
      commit = K.git("rev-parse", "HEAD")[0].strip
    else
      out, st = Open3.capture2e("bash", "-c", carga.dup.force_encoding("UTF-8"), chdir: K::ROOT.to_s)
      puts out.lines.last(15).join
      commit = nil
      abort(t("El comando terminó con error (código #{st.exitstatus}).", "The command failed (exit code #{st.exitstatus}).")) unless st.success?
    end
  end
  KosComoServicio.normalizar_dueno(K::ROOT) # lo que escribió root vuelve a ser de `kos`
  File.open(K.log_path.to_s, "a", 0o600) { |f| f.puts JSON.generate("id" => id, "tipo" => p["tipo"], "huella" => p["huella"], "commit" => commit, "descripcion" => p["descripcion"], "fecha" => Time.now.utc.iso8601) }
  carga_path(id).delete
  puts t("Aprobado y aplicado (solicitud #{id}#{commit ? ", commit #{commit[0, 7]}" : ""}).", "Approved and applied (request #{id}#{commit ? ", commit #{commit[0, 7]}" : ""}).")
end

def probar_correo
  cfg = config
  enviar(cfg, t("KOS · Prueba de correo de aprobaciones", "KOS · Approval email test"), t("Este es un mail de prueba de KOS. Si lo ves, las aprobaciones te van a llegar acá.\nNo trae ningún código ni pide nada.\nSi está en spam, marcarlo como \"no es spam\".", "This is a KOS test email. If you can see it, approvals will reach you here.\nIt contains no code and asks for nothing.\nIf it is in spam, mark it as \"not spam\"."))
  puts t("Mail de prueba enviado a #{cfg["destinatario"]}.", "Test email sent to #{cfg["destinatario"]}.")
end

def estado
  pendientes = Dir[K::ESTADO.join("pend-*.json").to_s].filter_map { |f| K.leer_json(Pathname.new(f)) }
  puts t("Zona crítica: #{K.activa? ? "activa" : "sin activar (falta el PIN)"}", "Critical zone: #{K.activa? ? "active" : "not enabled (PIN missing)"}")
  pendientes.each { |x| puts "- #{x["id"]} #{x["tipo"]}: #{x["descripcion"][0, 70]} #{t("vence", "expires")} #{Time.parse(x["vence"]).localtime.strftime('%H:%M')}" }
  puts t("Sin solicitudes pendientes.", "No pending requests.") if pendientes.empty?
end

def cancelar
  id = opcion("--id") or uso(t("Falta --id", "Missing --id"))
  [pend_path(id), carga_path(id)].each { |f| f.delete if f.file? }
  puts t("Solicitud #{id} cancelada.", "Request #{id} cancelled.")
end

case ARGV.first
when "solicitar" then solicitar
when "aplicar" then aplicar
when "probar-correo" then probar_correo
when "estado" then estado
when "cancelar" then cancelar
else uso
end
