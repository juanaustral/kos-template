## Agregar una película (módulo listas)
- Archivo: `knowledge/lists/movies.md`.
- Si {{OWNER_NAME}} no dice el título, pregúntalo y no escribas nada.
- Antes, busca el título en las dos tablas (sin distinguir tildes ni mayúsculas). Si ya está, no la dupliques; avisa.
- Pendiente: deja vacío lo que no sepas.
```bash
ruby tools/kos_write.rb --agente IA lista --lista movies.md --seccion "Pendientes" --fila "| Pendiente | Título | Año | Director | Género | Plataforma | Nota |"
```
- Vista con puntaje: con `archivo`, pásala a **Vistas** (`N` = siguiente número) y sácala de pendientes. Nunca cambies puntajes ni notas existentes.

## Agregar una serie o un libro (módulo listas)
- Archivos: `knowledge/lists/series.md` y `knowledge/lists/books.md`. Mismas reglas que las películas. `Estado`: `Pendiente`, `En curso`, `Terminada`, `Abandonada`.
```bash
ruby tools/kos_write.rb --agente IA lista --lista series.md --fila "| Pendiente | Título | Temporadas | Plataforma | Género | | Nota |"
ruby tools/kos_write.rb --agente IA lista --lista books.md --fila "| Pendiente | Título | Autor | Año | Género | | Nota |"
```
