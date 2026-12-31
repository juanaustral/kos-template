# Recipes: how to do routine tasks in KOS

Write with `tools/kos_write.rb`, from the KOS folder. It checks that no errors appear and saves the version by itself: do not make another commit. Replace `AI` with your name in lowercase (`claude`, `codex`, `cursor`).

After writing, reread what you wrote. If the command fails, show the error to {{OWNER_NAME}} and do not say it was saved. If the request is ambiguous or a required detail is missing, ask before writing. Do not make things up.

For tasks without their own command, use `file`: read the whole file, make the smallest change in a copy outside KOS and save it.

```bash
ruby tools/kos_write.rb --agent AI file --path PATH --file COPY
```

Without a terminal, make the same change by hand in the file named, or hand over the "To log in KOS" block.

## Write down an idea or note
```bash
ruby tools/kos_write.rb --agent AI inbox --title "Topic" --text "What was said"
```
- It goes to `knowledge/inbox/` as a proposal. An idea is not an active project.
- Short note already sorted: `ruby tools/kos_write.rb --agent AI list --list notes.md --row "| YYYY-MM-DD | Topic | Note | Current | Source |"`.

## Find something written down
```bash
git grep -niI --untracked "word" -- knowledge projects decisions
```
Try synonyms too. Answer citing the file. If it is not there, say it was never written down; do not rebuild it from memory.

## Status and "what is waiting on me"
- Projects and status: `projects/index.md`. Detail of one: its `project.md` and `tasks.md`.
- What is waiting on {{OWNER_NAME}}: `projects/pendientes.md`. It updates itself when tasks or statuses are written; if it is missing or old: `ruby tools/kos_write.rb --agent AI pendientes regenerar`.
- A project's next step is the first task under `## In progress`; if there is none, the first under `## To do`.
- Answer briefly: where each active project stands, what is blocked and what {{OWNER_NAME}} has to do.

## Add or close a task
```bash
ruby tools/kos_write.rb --agent AI task add --project ID --text "Title — context"
ruby tools/kos_write.rb --agent AI task close --project ID --search "part of the title"
```
- `ID` is the folder name in `projects/`.
- If the task is for {{OWNER_NAME}} to do, start the text with `{{OWNER_NAME}}: ` so it shows up in `projects/pendientes.md`.
- Close a task only if you checked the result or {{OWNER_NAME}} says it is done. The command does not check for you. If you do not know, leave it open and ask.
- To move it to `## In progress` or `## Blocked`, edit `tasks.md` with `file`.

## Log a decision
```bash
ruby tools/kos_write.rb --agent AI decision --title "What was decided" --project ID --text "Reason, rejected alternatives and consequences"
```
- The number is assigned for you and it is saved as proposed in `decisions/index.md`. If it belongs to no project, use `--project global`.
- If it replaces another one, say so in the text. Changing an approved decision needs {{OWNER_NAME}}'s confirmation; never delete it.

## Create a project
Confirm the name and goal with {{OWNER_NAME}}.
```bash
ruby tools/kos_write.rb --agent AI project new --id my-project --name "Name" --goal "What it is for"
```
It creates the folder and adds it to the registry and the index. `--id` uses lowercase letters, digits and hyphens.

## Change a project's status
```bash
ruby tools/kos_write.rb --agent AI project status --id ID --status paused --note "Reason"
```
Statuses: `active`, `paused`, `deferred`, `planning`, `archived`, `finished`, `closed`.

## Log a reminder
```bash
ruby tools/kos_write.rb --agent AI list --list reminders.md --row "| Pending | YYYY-MM-DD | HH:MM | Reminder | Context | Source |"
```
If date or time is missing, ask; if there is none, write `to be clarified`. KOS does not ring at that time: say so. Do not write to calendars or external services without approval.

## Save a tool or app
```bash
ruby tools/kos_write.rb --agent AI list --list software.md --row "| Status | Name | Category | Use | Link | Note | Source |"
```

## Write down a movie, series or book
- The file that counts is in `knowledge/lists/` (`movies.md`, `series.md` or `books.md`). The ones in `modules/` are templates: do not write in them.
- If it does not exist, lists are off. Ask {{OWNER_NAME}} whether to turn them on and write nothing until they say yes.
- With a terminal, turn them on and then follow the "Add a movie" recipe, which appears at the end of this file:
```bash
ruby tools/kos_init.rb --solo-modulo lists
git add knowledge/lists ONBOARDING/RECIPES.md kos.yaml .kos
git commit -m "Turn on lists"
```
- Without a terminal, with their OK copy the template from `modules/lists/lists/` to `knowledge/lists/` and write there following `modules/lists/recipes.md`.

## Save a preference or a fact about {{OWNER_NAME}}
- Do not keep it in your memory.
- If {{OWNER_NAME}} says it and asks to keep it ("from now on…", "note that I prefer…"), add it to its section of `knowledge/profile.md` with `file`. If it applies to one project only, it goes in its `project.md`.
- If you inferred it yourself, save it with `inbox` as a proposal. It reaches the profile only with their approval.

## Close a piece of work
```bash
ruby tools/kos_write.rb --agent AI closing
```
It lists what you wrote with `kos_write.rb` in the last three hours. Copy the first two lines, add how you checked the result of the work, and write the third one yourself: what is still pending and a single next action, or `nothing`. You fill it in within your reply and do not need to save it. Do not hand over the text in parentheses.

<!-- kos:modules -->
