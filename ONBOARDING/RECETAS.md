# Recetas: cómo hacer las tareas habituales en KOS

Para escribir se usa `tools/kos_write.rb`, desde la carpeta de KOS. Revisa que no aparezcan errores y guarda la versión por sí solo: no hagas otro commit. Cambia `IA` por tu nombre en minúsculas (`claude`, `codex`, `cursor`).

Después de escribir, relee lo escrito. Si la orden falla, muestra el error a {{OWNER_NAME}} y no digas que quedó anotado. Si el pedido es ambiguo o falta un dato necesario, pregunta antes de escribir. No inventes.

Para las tareas sin orden propia se usa `archivo`: lee el archivo entero, haz el cambio mínimo en una copia fuera de KOS y guárdala.

```bash
ruby tools/kos_write.rb --agente IA archivo --ruta RUTA --archivo COPIA
```

Sin terminal, haz el mismo cambio a mano en el archivo indicado, o entrega el bloque "Para registrar en KOS".

## Anotar una idea o nota
```bash
ruby tools/kos_write.rb --agente IA inbox --titulo "Tema" --texto "Lo que se dijo"
```
- Queda en `knowledge/inbox/` como propuesta. Una idea no es un proyecto activo.
- Nota corta ya clasificada: `ruby tools/kos_write.rb --agente IA lista --lista notes.md --fila "| AAAA-MM-DD | Tema | Nota | Vigente | Fuente |"`.

## Buscar algo anotado
```bash
git grep -niI --untracked "palabra" -- knowledge projects decisions
```
Prueba también con sinónimos y con y sin tildes. Contesta citando el archivo. Si no aparece, di que no está anotado; no lo reconstruyas de memoria.

## Estado y «qué espera de mí»
- Proyectos y estado: `projects/index.md`. Detalle de uno: su `project.md` y su `tareas.md`.
- Lo que espera {{OWNER_NAME}}: `projects/pendientes.md`. Se actualiza solo al escribir tareas o estados; si falta o está viejo: `ruby tools/kos_write.rb --agente IA pendientes regenerar`.
- El siguiente paso de un proyecto es la primera tarea de `## En curso`; si no hay, la primera de `## Por hacer`.
- Responde corto: en qué va cada proyecto activo, qué está trabado y qué le toca a {{OWNER_NAME}}.

## Agregar o cerrar una tarea
```bash
ruby tools/kos_write.rb --agente IA tarea agregar --proyecto ID --texto "Título — contexto"
ruby tools/kos_write.rb --agente IA tarea cerrar --proyecto ID --buscar "parte del título"
```
- `ID` es el nombre de la carpeta en `projects/`.
- Si la tarea le toca a {{OWNER_NAME}}, empieza el texto con `{{OWNER_NAME}}: ` para que aparezca en `projects/pendientes.md`.
- Cierra una tarea solo si comprobaste el resultado o {{OWNER_NAME}} dice que está hecha. La orden no lo comprueba por ti. Si no lo sabes, déjala abierta y pregunta.
- Para pasarla a `## En curso` o a `## Bloqueadas`, edita `tareas.md` con `archivo`.

## Registrar una decisión
```bash
ruby tools/kos_write.rb --agente IA decision --titulo "Qué se decidió" --proyecto ID --texto "Razón, alternativas descartadas y consecuencias"
```
- El número se asigna solo y queda como propuesta en `decisions/index.md`. Si no es de un proyecto, usa `--proyecto global`.
- Si reemplaza a otra, dilo en el texto. Cambiar una decisión aprobada requiere la confirmación de {{OWNER_NAME}}; no la borres.

## Crear un proyecto
Confirma con {{OWNER_NAME}} el nombre y el objetivo.
```bash
ruby tools/kos_write.rb --agente IA proyecto nuevo --id mi-proyecto --nombre "Nombre" --objetivo "Para qué es"
```
Crea la carpeta y lo suma al registro y al índice. `--id` va en minúsculas, con números y guiones.

## Cambiar el estado de un proyecto
```bash
ruby tools/kos_write.rb --agente IA proyecto estado --id ID --estado pausado --nota "Motivo"
```
Estados: `activo`, `pausado`, `postergado`, `en-planificacion`, `archivado`, `finalizado`, `cerrado`.

## Registrar un recordatorio
```bash
ruby tools/kos_write.rb --agente IA lista --lista reminders.md --fila "| Pendiente | AAAA-MM-DD | HH:MM | Recordatorio | Contexto | Fuente |"
```
Si falta fecha u hora, pregunta; si no hay, escribe `pendiente de aclaración`. KOS no avisa a la hora: dilo. No escribas en calendarios ni servicios externos sin aprobación.

## Guardar una herramienta o software
```bash
ruby tools/kos_write.rb --agente IA lista --lista software.md --fila "| Estado | Nombre | Categoría | Uso | Link | Nota | Fuente |"
```

## Anotar una película, serie o libro
- El archivo que vale está en `knowledge/lists/` (`movies.md`, `series.md` o `books.md`). Los de `modules/` son moldes: no escribas en ellos.
- Si no existe, las listas están apagadas. Pregunta a {{OWNER_NAME}} si quiere activarlas y no escribas nada hasta que diga que sí.
- Con terminal, actívalas y después sigue la receta «Agregar una película», que aparece al final de este archivo:
```bash
ruby tools/kos_init.rb --solo-modulo listas
git add knowledge/lists ONBOARDING/RECETAS.md kos.yaml .kos
git commit -m "Activar listas"
```
- Sin terminal, con su OK copia el molde de `modules/listas/lists/` a `knowledge/lists/` y anota ahí según `modules/listas/recetas.md`.

## Guardar una preferencia o un dato sobre {{OWNER_NAME}}
- No lo guardes en tu memoria.
- Si {{OWNER_NAME}} lo dice y pide que quede («de ahora en adelante…», «anota que prefiero…»), agrégalo en su sección de `knowledge/profile.md` con `archivo`. Si es de un solo proyecto, va en su `project.md`.
- Si lo dedujiste tú, anótalo con `inbox` como propuesta. Pasa al perfil solo con su aprobación.

## Cerrar un trabajo
```bash
ruby tools/kos_write.rb --agente IA cierre
```
Lista lo que escribiste con `kos_write.rb` en las últimas tres horas. Copia las dos primeras líneas, añade cómo comprobaste el resultado del trabajo y escribe tú la tercera: lo pendiente y una sola próxima acción, o `nada`. La completas en tu respuesta y no hace falta guardarla. No entregues el texto entre paréntesis.

<!-- kos:modulos -->
