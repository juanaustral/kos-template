# encoding: utf-8
# kos_borradores_acl.rb — Los borradores de skills/_propuestas/ se abren al grupo de agentes con una ACL (setfacl).
# Con ACL, los bits de grupo del modo (ls -l) son la MÁSCARA: si alguien le quita la escritura de grupo con chmod,
# la máscara queda en r-x y el permiso del grupo y de `dev` se anula aunque la entrada diga rw. El modo cerrado de
# kos_doctor no debe tratar esa escritura de grupo como una falla de esas carpetas, pero solo si la ACL es la que deja
# abrir_borrador (kos_skills.rb): si otra entrada da escritura, la excepción no vale y el doctor quita la máscara.
require "open3"
require "pathname"
require "etc"

module KosBorradoresAcl
  GRUPO = ENV["KOS_GRUPO_AGENTES"] || "kosagentes"

  # ¿Es un archivo o carpeta dentro de un borrador de skills/_propuestas/ (no la carpeta _propuestas en sí)?
  def self.en_borrador?(ruta, raiz)
    rel = Pathname.new(ruta.to_s).relative_path_from(Pathname.new(raiz.to_s)).each_filename.to_a
    rel.length >= 3 && rel[0] == "skills" && rel[1] == "_propuestas"
  rescue ArgumentError
    false
  end

  # Entradas de la ACL como [prefijo, tipo, nombre, permisos]; prefijo es "default" o nil. Lista vacía si no se pudo leer
  # (getfacl falta o termina con error): sin ACL confiable no hay excepción y el doctor cierra como siempre.
  def self.entradas(ruta)
    acl, estado = Open3.capture2("getfacl", "-pc", ruta.to_s, err: File::NULL)
    return [] unless estado.success?
    acl.lines.filter_map do |l|
      partes = l.sub(/#.*/, "").strip.split(":")
      next if partes.empty?
      partes.unshift(nil) if partes.length == 3
      partes.length == 4 ? partes : nil
    end
  rescue SystemCallError
    []
  end

  # Qué escritura hereda todo el árbol desde la raíz de KOS: la ACL por defecto de la raíz (en el VPS, user:kos y
  # user:titular). Se acepta que el borrador la tenga, de acceso o por defecto. Solo cuenta la escritura que deja la máscara
  # por defecto; la ACL de acceso de la raíz no se hereda y no cuenta. Se guarda como [tipo, nombre].
  def self.base(raiz)
    @base ||= {}
    @base[raiz.to_s] ||= begin
      lista = entradas(raiz).select { |pre, _, _, _| pre == "default" }
      mascara = lista.find { |_, tipo, _, _| tipo == "mask" }&.last || "rwx"
      lista.select do |_, tipo, nombre, perm|
        next false unless perm.include?("w") && %w[user group].include?(tipo)
        next false if tipo == "user" && nombre.empty? # el dueño de la raíz no es el dueño del borrador
        mascara.include?("w")
      end.map { |_, tipo, nombre, _| [tipo, nombre] }
    end
  end

  # ¿La ACL es exactamente la que deja abrir_borrador? Tiene que dar rw al grupo de agentes, y cualquier otra entrada con
  # escritura tiene que ser el dueño, la máscara, el grupo de agentes o una heredada de la raíz. "otros" nunca escribe.
  # acl_de: de dónde leer la ACL y el dueño, si no es la ruta (el doctor pasa el descriptor ya abierto, /proc/<pid>/fd/<n>).
  def self.abierto_a_agentes?(ruta, raiz = nil, grupo: GRUPO, acl_de: nil)
    lista = entradas(acl_de || ruta)
    return false unless lista.any? { |pre, tipo, nombre, perm| pre.nil? && tipo == "group" && nombre == grupo && perm.start_with?("rw") }
    st = acl_de ? File.stat(acl_de.to_s) : File.lstat(ruta.to_s)
    dueno = (Etc.getpwuid(st.uid).name rescue nil)
    permitidas = raiz ? base(raiz) : []
    mismo_grupo = raiz && (File.stat(raiz.to_s).gid == st.gid rescue false) # group:: solo vale si es el mismo grupo que en la raíz
    lista.all? do |_, tipo, nombre, perm|
      next true unless perm.include?("w")
      next true if tipo == "mask" || (tipo == "user" && (nombre.empty? || nombre == dueno))
      next true if tipo == "group" && nombre == grupo
      next false if tipo == "group" && nombre.empty? && !mismo_grupo
      tipo != "other" && permitidas.include?([tipo, nombre])
    end
  rescue SystemCallError
    false
  end

  # Bits de escritura que el modo cerrado no admite en esa ruta: grupo y otros (0o022), o solo otros (0o002) en un borrador abierto.
  def self.mascara_prohibida(ruta, raiz, grupo: GRUPO, acl_de: nil)
    escritura_de_grupo_esperada?(ruta, raiz, grupo: grupo, acl_de: acl_de) ? 0o002 : 0o022
  end

  # Sí cuando el borrador está abierto a los agentes a propósito: la escritura de grupo (máscara) es esperable.
  def self.escritura_de_grupo_esperada?(ruta, raiz, grupo: GRUPO, acl_de: nil)
    en_borrador?(ruta, raiz) && abierto_a_agentes?(ruta, raiz, grupo: grupo, acl_de: acl_de)
  end
end
