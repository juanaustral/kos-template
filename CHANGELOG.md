# Cambios

## 1.8.0-rc.1 — 2026-12-31
Versión previa. La estable sigue siendo la 1.7.1.
- Instalar pidiéndoselo a tu IA: un mensaje para copiar, `INSTALAR.md` e `INSTALL.md` (con terminal, creando archivos o solo leyendo) y guías para Claude y ChatGPT de escritorio.
- Nuevo `tools/kos_comprobar.rb`: comprueba que la instalación quedó bien.
- Instalador: `--trato` vos o usted, instalación sin preguntas y mensajes más claros cuando algo falta.
- Crear un proyecto y cambiar su estado con una orden (`proyecto nuevo`, `proyecto estado`), en español e inglés.
- `lista --seccion` agrega la fila en la tabla elegida.
- Recetas de uso diario reescritas con las órdenes de `kos_write.rb`: anotar, buscar, tareas, decisiones, proyectos, «qué espera de mí», preferencias y cierre.
- El nombre del dueño sale de `kos.yaml`; la vista de pendientes es `projects/pendientes.md` y no pisa un archivo escrito a mano.
- Anotar funciona aunque la máquina no tenga nombre ni correo de Git, y el historial no guarda el nombre del equipo.

## 1.7.1 — 2026-10-29
- Documentación al día con la protección de 1.7: README (beneficios), `tools/README.md` (herramientas nuevas), `registry/README.md` (zonas), regla 8 de `ONBOARDING/README.md` y enlaces a la guía de protección desde los capítulos de zonas, seguridad y varias IAs, en español e inglés.

## 1.7.0 — 2026-10-29
- Nuevo: protección del KOS por niveles (guía y detección, aprobación por email, cerrado). Guía: `docs/manual/13-proteccion.md`.
- Zonas: `registry/zonas.yaml` define lo crítico (reglas, herramientas, historial de Git, borrados masivos). `kos_write.rb` rechaza escribir ahí.
- Aprobación por email: `kos_aprobar.rb` envía el cambio exacto y un código de un solo uso; se confirma con un PIN (`kos_pin.rb`) en una terminal real. El correo es HTML con el cambio coloreado.
- Hook `pre-push` que frena el force push y borrar ramas; el doctor avisa de historia reescrita, borrados masivos y cambios críticos sin aprobación.
- `kos_proteger.rb` cierra un servidor Linux (usuario de servicio `kos`, sudo mínimo) y `kos_proteccion.rb` informa el nivel real y prueba un ataque. Sin servidor Linux o con la IA como administrador, el máximo es el nivel 2 y el manual lo dice.
- Herramientas alineadas con las de uso diario del autor (`kos_write`, `kos_sync`, `kos_doctor`, `kos_skills`). Los mensajes de las herramientas nuevas están solo en español.
- El instructivo para IA (`AGENTS.md`) explica la zona crítica.

## 1.6.0 — 2026-10-28
- Skills compartidas en dos idiomas: en un KOS en inglés, `kos_skills.rb` habla en inglés y usa comandos y archivos en inglés (`propose`, `submit`, `approve`, `_proposals/`, `CHANGES.md`, `evals/cases.md`, `approvers`). Los comandos y opciones en español siguen funcionando en cualquier idioma.
- README (GitHub) y README instalado con la sección de skills compartidas, en español e inglés. Las instrucciones para una IA incluyen el uso de skills y la pregunta de quién las aprueba.
- `kos_init.rb` acepta `--approvers` además de `--aprobadores`.

## 1.5.0 — 2026-10-28
- Nuevo: skills compartidas. Las skills (`SKILL.md`, formato abierto de agentskills.io) viven en `skills/` y las usan todas tus IAs. Las IAs proponen cambios y una persona de `skills/config.yaml` los aprueba; el validador da error si una skill aprobada cambia sin aprobación. Herramienta: `tools/kos_skills.rb`. Manual: `docs/manual/12-skills-compartidas.md`.
- `importar` trae skills de otras personas: avisa que son ajenas, muestra autor, licencia y riesgos, y pregunta si van tal cual o adaptadas. Sin licencia no entran.
- Skill guía `skills-kos` y casos de prueba por skill (`evals/casos.md`) para que la calidad sea pareja entre IAs.
- El asistente pregunta quién aprueba skills (`--aprobadores`) y, con Claude Code, crea los enlaces en `.claude/skills/`.
- Los comandos y mensajes de `kos_skills.rb` están en español.
- El actualizador toma la lista de archivos de motor de la versión nueva (antes no traía carpetas nuevas). Al actualizar desde 1.4.x, corre después `ruby tools/kos_init.rb --rellenar`: crea `skills/config.yaml` con tu nombre como aprobador.

## 1.4.4 — 2026-10-28
- README bilingüe (español e inglés): cómo funciona, requisitos previos, instrucciones para que una IA instale y use KOS, conexión por IA y herramienta, autoría y licencia.
- Tres imágenes en `docs/img/` (portada, flujo y zonas).

## 1.4.3 — 2026-10-28
- CHANGELOG sin nombres propios (el titular figura solo en `LICENSE.md`).

## 1.4.2 — 2026-10-28
- Licencia con titular (línea `Required Notice` de `LICENSE.md`).
- `kos_privacy_check.rb`: las líneas que empiezan con `!` en la lista son frases exactas permitidas.

## 1.4.1 — 2026-10-28
- Licencia: PolyForm Shield 1.0.0. Puedes usar KOS para lo que quieras (personal, trabajo, clientes) y modificarlo; no puedes venderlo ni ofrecerlo como producto propio, aunque sea gratis. `LICENSE.md` trae un resumen y el texto oficial.
- `kos_write.rb` permite editar `.gitignore`; su prueba ignora `KOS_AGENTE` de la terminal; `kos_doctor.rb` no muestra avisos de Git sobre carpetas sin permiso de lectura.

## 1.4.0 — 2026-10-28
- Nuevo: varias IAs a la vez sin pisarse. `tools/kos_write.rb` es la puerta única de escritura (candado, commit solo del propio cambio con la IA como autor, validación previa, números de decisión sin choques, reclamos de trabajo y Cierre). Manual: `docs/manual/11-varias-ias.md`.
- Nuevo: `tools/kos_sync.rb` (único pull/push con GitHub, para cron) y `tools/kos_doctor.rb` (candados trabados, cambios olvidados, sincronización, índice de decisiones, validador; `--arreglar`).
- El respaldo incluye todo el historial de Git (`kos-historial.bundle`) y la verificación lo comprueba.
- El validador detecta también claves de AWS, Slack y Google.
- Instalación guiada por una IA para quien no usa la terminal (quickstart).

## 1.3.0 — 2026-10-28
- Nuevo: `ruby tools/kos_update.rb --desde <zip o carpeta>` actualiza KOS a una versión nueva. Reemplaza solo el motor (reglas, herramientas, manual, moldes, módulos, adaptadores), nunca tus datos. Con `--simular` muestra el plan sin tocar nada.
- Si editaste un archivo del motor, se respeta: la versión nueva queda al lado como `.kos-new` y el validador avisa.
- Migraciones de datos por `schema_version` (`tools/migraciones/`).
- `.kos/lock.yaml` registra la versión instalada y la huella de cada archivo de motor. Archivo `VERSION`.

## 1.2.0 — 2026-10-28
- Arreglo: un nombre o estilo con comillas o barras ya no rompe `kos.yaml` ni los manifiestos.
- Arreglo: el asistente no toca ningún archivo hasta terminar las preguntas; un error o Ctrl-C no deja la instalación a medias.
- Arreglo: el chequeo de filas de listas también funciona en GitHub (compara contra el estado anterior al push). Para borrar a propósito: `[permitir-borrar-filas]` en el mensaje del commit.
- Nuevo: el validador corre antes de cada commit (hook `pre-commit` que instala el asistente).
- Nuevo: `ruby tools/kos_init.rb --rellenar` completa tus datos en los archivos de una versión nueva y repone las recetas de módulos.
- Pruebas para los cuatro casos.

## 1.1.0 — 2026-10-28
- Versión completa en inglés: `ruby tools/kos_init.rb --lang en` (reglas, recetas, adaptadores, módulos y manual).
- El asistente acepta `--only-module` y nombres de módulo en inglés (`lists`, `finance`).

## 1.0.0 — 2026-10-27
- Primera versión: método KOS (entrada para IAs, reglas, zonas, recetas, registro obligatorio y Cierre).
- Asistente de instalación `tools/kos_init.rb`.
- Validador con módulos opcionales, respaldo verificable y chequeo de privacidad.
- Adaptadores para Claude Code, Claude.ai, ChatGPT, Codex, Cursor y Gemini.
- Módulos opcionales: listas y finanzas.
- Manual de uso completo en español.
