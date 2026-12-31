# KOS — your memory, any AI

KOS is a system that keeps **your knowledge in your own files instead of inside an AI's memory**. Projects, tasks, decisions, ideas and lists live in plain-text folders (Markdown) under Git. Any AI (Claude, ChatGPT, Codex, Cursor, Gemini) reads the same entry point, follows the same rules and logs what it does. Switch AIs whenever you want and lose nothing.

## Install by asking your AI
Copy this message and paste it into the AI you already use. The guide it will follow is [`INSTALL.md`](https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALL.md).

```text
I want you to install KOS, a system for keeping my projects, tasks, decisions and ideas in my own files.
Use the v1.8.0-rc.1 preview (https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1), not the latest release. The guide is https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALL.md and the ZIP is https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip
If you can't open the links, ask me to attach the ZIP.
Read all of it and follow it. First tell me what you can do here (use a terminal, create and edit files, or only read and answer) and which path you will take.
Ask me all the questions at once. Get my OK before you install programs, touch a folder that already has things in it, change this app's settings or publish anything.
Don't make up information about me. If something fails, tell me; don't say it is installed unless you have checked.
```

## Five-step setup
1. Install **Git** and **Ruby 3** (see `docs/manual/01-installation.md`).
2. Copy this template into a folder of your own (or use "Use this template" on GitHub).
3. In that folder run `ruby tools/kos_init.rb --lang en` and answer the questions.
4. Save: `git add -A && git commit -m "KOS installed"`.
5. Connect your first AI (`docs/manual/03-connect-your-ais.md`) and ask: *"Read AGENTS.md and summarize KOS in five lines."*

One-page version: [`docs/manual/quickstart.md`](docs/manual/quickstart.md).

## What lives where
| Folder | What it holds |
|---|---|
| `AGENTS.md` | The single entry point for any AI. |
| `ONBOARDING/` | Rules, recipes and workflow for AIs. |
| `projects/` | One folder per project: brief, manifest and tasks. |
| `decisions/` | Current and past decisions. |
| `knowledge/` | Your profile, areas, unsorted ideas (inbox) and lists. |
| `registry/` | Master list of projects and the critical zones (`zonas.yaml`). |
| `templates/` | Starting points for new files. |
| `adapters/` | How to connect each AI. |
| `modules/` | Optional modules (lists, finance). |
| `skills/` | Skills shared by all your AIs, approved by you ([manual](docs/manual/12-shared-skills.md)). |
| `tools/`, `tests/` | Setup wizard, validator, backup, privacy check, and protection (PIN approval, protection level). |
| `docs/manual/` | The manual, for you. |

## Protection
Ordinary things (tasks, ideas, lists) flow freely and are reversible. **Critical** things (the rules, the tools, Git history, mass deletions) only change with your approval: you get an email notice with the exact change, and you confirm it with your PIN. Check your real level with `ruby tools/kos_proteccion.rb nivel` ([manual](docs/manual/13-protection.md)). On a personal computer the ceiling is level 2; a real lock needs a Linux server and the AI running as an unprivileged user.

## Manual
Start with [`docs/manual/00-what-is-kos.md`](docs/manual/00-what-is-kos.md). Full index in [`docs/manual/README.md`](docs/manual/README.md).

License: PolyForm Shield 1.0.0 (use it for anything; do not sell or redistribute it) — [`LICENSE.md`](LICENSE.md). Changes: [`CHANGELOG.md`](CHANGELOG.md).
