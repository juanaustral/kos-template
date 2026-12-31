# Instalar KOS con tu IA

KOS guarda tus proyectos, tareas, decisiones e ideas en archivos tuyos. Para instalarlo puedes pedírselo a la IA que ya usas.

## El mensaje

Copia esto y pégalo en tu IA:

```text
Quiero que instales KOS, un sistema para guardar mis proyectos, tareas, decisiones e ideas en archivos míos.
Usa la versión previa v1.8.0-rc.1 (https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1), no la «última». La guía es https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALAR.md y el ZIP es https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip
Si no puedes abrir los enlaces, pídeme que te adjunte el ZIP.
Léela entera y síguela. Primero dime qué puedes hacer aquí (usar una terminal, crear y editar archivos, o solo leer y responder) y qué camino vas a usar.
Hazme las preguntas de una sola vez. Pide mi OK antes de instalar programas, tocar una carpeta que ya tenga cosas, cambiar la configuración de esta app o publicar algo.
No inventes datos sobre mí. Si algo falla, dímelo; no digas que quedó instalado sin haberlo comprobado.
```

Guías por aplicación: [Claude de escritorio](docs/manual/14-claude-escritorio.md) y [ChatGPT de escritorio](docs/manual/15-chatgpt-escritorio.md).

Lo que sigue son las instrucciones para la IA.

## Reglas durante la instalación

- Antes de empezar, di qué puedes hacer en esta conversación y qué camino vas a usar.
- Pide OK antes de instalar programas, tocar una carpeta que ya tenga archivos, borrar algo, cambiar la configuración de una app o publicar algo.
- No inventes datos de la persona. Si falta uno, pregúntalo.
- La persona puede no saber nada de programación. Explica cada paso y cada resultado con palabras comunes.
- No pidas ni guardes contraseñas, claves o números de documentos o tarjetas.

## Qué camino usar

| Lo que puedes hacer | Camino |
|---|---|
| Ejecutar comandos sobre la misma carpeta donde va a vivir KOS | [A](#camino-a-con-terminal) |
| Crear y editar archivos en esa carpeta, sin ejecutar comandos sobre ella | [B1](#b1-puedes-crear-y-editar-archivos) |
| Solo leer lo que te adjuntan y responder | [B2](#b2-solo-puedes-leer-y-responder) |

El camino A vale aunque la carpeta esté en un servidor propio de la persona. Si tus comandos corren en un entorno aparte, que no es donde va a vivir KOS, usa B1 o B2.

## Camino A: con terminal

Los comandos se escriben en la carpeta de KOS, salvo que se diga otra cosa.

### 1. Comprueba los programas

```bash
git --version
ruby -v
```

Hace falta Git 2.28 o superior y Ruby 3.0 o superior. Git guarda el historial y permite deshacer; Ruby ejecuta el instalador.

Si falta alguno, o es viejo, explica para qué sirve y pide OK para instalarlo:

- macOS: `xcode-select --install` trae Git; `brew install ruby` instala Ruby si ya está [Homebrew](https://brew.sh). El Ruby que trae macOS suele ser viejo: si `ruby -v` sigue mostrando ese, Homebrew indica al instalar cómo usar el nuevo.
- Windows: [Git for Windows](https://git-scm.com/download/win) y [RubyInstaller](https://rubyinstaller.org) 3.x con Devkit.
- Debian o Ubuntu: `sudo apt install git ruby`.

Después vuelve a comprobar las versiones. Si no se pueden instalar, dilo y usa el camino B.

### 2. Haz todas las preguntas juntas

1. ¿En qué carpeta quieres KOS? Propón una nueva, por ejemplo `kos` dentro de Documentos.
2. ¿Cómo quieres que te llamen las IAs?
3. ¿En qué idioma quieres que te respondan?
4. ¿Cómo quieres que te traten: tú, vos o usted?
5. ¿Qué estilo de respuesta prefieres? Si no sabe: "directo y breve, sin relleno ni emojis".
6. ¿En qué áreas de tu vida o trabajo lo vas a usar? Por ejemplo: Trabajo, Salud, Estudio.
7. ¿Quieres listas (películas, series, libros) o registro de gastos? Puede ser ninguno.
8. ¿Qué IAs usas? Los valores que acepta el instalador son `claude-code`, `claude-ai`, `chatgpt`, `codex`, `cursor` y `gemini`.
9. ¿Quién aprueba los cambios en las skills (las recetas que siguen las IAs)? Normalmente, la misma persona.

### 3. Descarga KOS

Descarga el [ZIP de la versión previa v1.8.0-rc.1](https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip) ([notas de la versión](https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1)) a una carpeta temporal y descomprímelo. Si no puedes descargarlo, pide a la persona que lo haga y te diga dónde quedó. No clones el repositorio público.

Copia el contenido de la carpeta que trae el ZIP, incluidos los archivos ocultos (los que empiezan con punto), a la carpeta elegida. Si esa carpeta ya tiene archivos, no mezcles: avisa y pregunta. Si ya hay un KOS instalado, no sigas: para actualizarlo está [`docs/manual/07-mantenimiento.md`](docs/manual/07-mantenimiento.md).

### 4. Ejecuta el instalador

Dentro de la carpeta de KOS, con las respuestas de la persona:

```bash
ruby tools/kos_init.rb --si --nombre "NOMBRE" --idioma "español" --trato "tú" --estilo "ESTILO" --areas "Trabajo,Personal" --modulos "listas,finanzas" --ias "claude-code" --aprobadores "NOMBRE"
```

Cambia cada valor por la respuesta. Si no quiere módulos o no usa ninguna IA de la lista, quita `--modulos` o `--ias` completos; el instalador avisa que los deja vacíos. `--idioma` es el idioma en que responden las IAs. Si la persona quiere todo KOS en inglés, sigue [INSTALL.md](INSTALL.md).

Debe terminar con `Errores: 0` y `Listo.`

### 5. Guarda la primera versión

Mira si Git ya tiene nombre y correo:

```bash
git config user.name
git config user.email
```

Si alguno no devuelve nada, pregunta a la persona. Si no quiere dar un correo, usa `kos@localhost`. Guárdalos solo para esta carpeta:

```bash
git config user.name "NOMBRE"
git config user.email "CORREO"
```

Luego:

```bash
git add -A
git commit -m "KOS instalado"
```

### 6. Comprueba la instalación

```bash
ruby tools/kos_comprobar.rb
```

Debe terminar con `RESULTADO: OK — KOS listo.` Cuéntale a la persona qué se comprobó: que los archivos no tienen errores, que sus datos quedaron completados, que la primera versión está guardada, que cada cambio se revisa antes de guardarse y que se puede anotar algo (lo prueba en una copia temporal).

Si termina con `RESULTADO: FALLÓ`, no digas que quedó instalado. Las causas comunes:

- "no es un repositorio Git": ejecuta `git init -b main`, después `ruby tools/kos_doctor.rb --arreglar` y repite el paso 5.
- "sin commits todavía": repite el paso 5.
- `core.hooksPath`, `pre-commit` o `pre-push`: ejecuta `ruby tools/kos_doctor.rb --arreglar` y vuelve a comprobar.

Si tu aplicación pide permiso para escribir en la carpeta `.git`, explica que es donde se guarda el historial.

### 7. Conecta la IA

La forma más simple es abrir la carpeta de KOS como carpeta de trabajo de la IA. Claude Code y Codex leen allí las instrucciones solos.

Para que la IA use KOS desde otras carpetas, pide OK y agrega a sus instrucciones generales, con la ruta real:

```text
Mi memoria y fuente de verdad es KOS, en RUTA. Antes de trabajar, lee su AGENTS.md y sigue sus reglas. Lo que se decida o aprenda se registra allí.
```

En Claude Code van en `~/.claude/CLAUDE.md`; en Codex, en `~/.codex/AGENTS.md`. Las demás están en [`docs/manual/03-conectar-tus-ias.md`](docs/manual/03-conectar-tus-ias.md).

Si la persona no da el OK, no cambies nada y sigue con el paso 8. Explícale que KOS funciona igual al abrir su carpeta como carpeta de trabajo, y anota esta conexión en `Falta:`.

### 8. Cierra

Di dónde quedó KOS y pide a la persona que abra una conversación nueva en esa carpeta y escriba: "Lee AGENTS.md y resúmeme KOS en cinco líneas."

Menciona, sin hacerlo sin OK:

- Copia en la nube: un repositorio de GitHub, siempre privado.
- Protección para que una IA no cambie lo importante sin aprobación: [`docs/manual/13-proteccion.md`](docs/manual/13-proteccion.md).

Termina con tres líneas:

```text
Registrado en KOS: <archivos, o "nada para registrar">
Comprobado con: <resultado de kos_comprobar.rb>
Falta: <lo pendiente y una sola próxima acción>
```

## Camino B: sin terminal

Sin comandos, KOS queda como carpetas y archivos con reglas. Faltan la revisión automática de errores, el historial para deshacer y la protección. Díselo a la persona antes de empezar. Cuando tenga una IA con terminal, conviene instalar de nuevo con el camino A en otra carpeta y pedirle que pase allí lo escrito en `knowledge/`, `projects/` y `decisions/`.

Primero la persona descarga el [ZIP de la versión previa v1.8.0-rc.1](https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip) ([notas de la versión](https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1)) y lo descomprime.

### B1: puedes crear y editar archivos

1. Haz las preguntas del [paso 2 del camino A](#2-haz-todas-las-preguntas-juntas), sin las de módulos e IAs. Trabaja sobre la carpeta descomprimida.
2. En los archivos de la carpeta hay marcas entre llaves dobles. Reemplaza cada una por el dato: `OWNER_NAME` (nombre), `IDIOMA`, `TRATO`, `ESTILO`, `APROBADOR` (quien aprueba) y `FECHA_INSTALACION` (la fecha de hoy, AAAA-MM-DD). No cambies nada dentro de `tools/`, `tests/`, `docs/` ni `i18n/`.
3. En `kos.yaml` no cambies `instalado: false`: esa marca la pone el instalador.
4. Vuelve a buscar llaves dobles fuera de esas cuatro carpetas y di cuáles quedaron.
5. Ayuda a escribir `knowledge/profile.md` y el primer proyecto en `projects/`, solo con lo que la persona te cuente.
6. Di que quedó preparado sin comprobación automática.

Los módulos de listas y gastos se activan con el camino A.

### B2: solo puedes leer y responder

1. Pide a la persona que cree un proyecto en su aplicación de chat y suba estos cinco archivos: `AGENTS.md`, `ONBOARDING/README.md`, `ONBOARDING/RECETAS.md`, `projects/index.md` y `knowledge/profile.md`.
2. Haz las preguntas del nombre, idioma, trato y estilo. Las marcas entre llaves dobles de esos archivos corresponden a esos datos.
3. Entrega el texto de `adapters/pegar-en-una-ia.md` (desde la línea horizontal) con esos datos ya puestos, para que lo pegue en las instrucciones del proyecto. Cambia la referencia al enlace de `AGENTS.md` por "el archivo AGENTS.md subido al proyecto".
4. No puedes guardar nada: cada vez que haya algo para registrar, entrega un bloque "Para registrar en KOS" con el archivo y el texto exacto, y di que todavía no quedó guardado.
5. Cuando la persona cambie un archivo, tiene que volver a subirlo.

Si no puedes leer alguno de los archivos, pídelo. No supongas su contenido.
