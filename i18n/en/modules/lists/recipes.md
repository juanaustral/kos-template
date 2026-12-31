
## Add a movie (module lists)
- File: `knowledge/lists/movies.md`.
- If {{OWNER_NAME}} gives no title, ask for it and write nothing.
- First, search for the title in both tables (ignore accents and case). If it's there, don't duplicate; say so.
- To watch: leave empty what you don't know.
```bash
ruby tools/kos_write.rb --agent AI list --list movies.md --section "To watch" --row "| To watch | Title | Year | Director | Genre | Platform | Note |"
```
- Watched with a rating: with `file`, move it to **Watched** (`N` = next number) and remove it from To watch. Never change existing ratings or notes.

## Add a series or a book (module lists)
- Files: `knowledge/lists/series.md` and `knowledge/lists/books.md`. Same rules as movies. `Status`: `To start`, `In progress`, `Finished`, `Dropped`.
```bash
ruby tools/kos_write.rb --agent AI list --list series.md --row "| To start | Title | Seasons | Platform | Genre | | Note |"
ruby tools/kos_write.rb --agent AI list --list books.md --row "| To start | Title | Author | Year | Genre | | Note |"
```
