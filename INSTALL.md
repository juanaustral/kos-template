# Install KOS with your AI

KOS keeps your projects, tasks, decisions and ideas in files that belong to you. You can ask the AI you already use to install it.

## The message

Copy this and paste it into your AI:

```text
I want you to install KOS, a system for keeping my projects, tasks, decisions and ideas in my own files.
Use the v1.8.0-rc.1 preview (https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1), not the latest release. The guide is https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALL.md and the ZIP is https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip
If you can't open the links, ask me to attach the ZIP.
Read all of it and follow it. First tell me what you can do here (use a terminal, create and edit files, or only read and answer) and which path you will take.
Ask me all the questions at once. Get my OK before you install programs, touch a folder that already has things in it, change this app's settings or publish anything.
Don't make up information about me. If something fails, tell me; don't say it is installed unless you have checked.
```

Guides by app (also installed with your KOS): [Claude desktop](https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/i18n/en/docs/manual/14-claude-desktop.md) and [ChatGPT desktop](https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/i18n/en/docs/manual/15-chatgpt-desktop.md).

The rest is for the AI.

## Rules during installation

- Before you start, say what you can do in this conversation and which path you will take.
- Get an OK before installing programs, touching a folder that already has files, deleting anything, changing an app's settings or publishing anything.
- Don't make up information about the person. If something is missing, ask.
- The person may know nothing about programming. Explain each step and each result in plain words.
- Don't ask for or store passwords, keys, or ID or card numbers.

## Which path to take

| What you can do | Path |
|---|---|
| Run commands on the same folder where KOS will live | [A](#path-a-with-a-terminal) |
| Create and edit files in that folder, without running commands on it | [B1](#b1-you-can-create-and-edit-files) |
| Only read what is attached and answer | [B2](#b2-you-can-only-read-and-answer) |

Path A applies even if the folder is on the person's own server. If your commands run in a separate environment, which is not where KOS will live, use B1 or B2.

## Path A: with a terminal

Run the commands inside the KOS folder unless a step says otherwise.

### 1. Check the programs

```bash
git --version
ruby -v
```

You need Git 2.28 or newer and Ruby 3.0 or newer. Git keeps the history and lets you undo; Ruby runs the installer.

If one is missing or too old, explain what it is for and ask for an OK to install it:

- macOS: `xcode-select --install` brings Git; `brew install ruby` installs Ruby if [Homebrew](https://brew.sh) is already there. The Ruby that ships with macOS is usually old: if `ruby -v` still shows that one, Homebrew says during installation how to use the new one.
- Windows: [Git for Windows](https://git-scm.com/download/win) and [RubyInstaller](https://rubyinstaller.org) 3.x with Devkit.
- Debian or Ubuntu: `sudo apt install git ruby`.

Then check the versions again. If they can't be installed, say so and use path B.

### 2. Put all the questions at once

1. In which folder do you want KOS? Suggest a new one, for example `kos` inside Documents.
2. What should AIs call you?
3. Which language should they answer in?
4. Informal or formal address?
5. What answer style do you prefer? If unsure: "direct and brief, no fluff or emojis".
6. Which areas of your life or work will you use it for? For example: Work, Health, Study.
7. Do you want lists (movies, series, books) or an expense log? None is fine.
8. Which AIs do you use? The installer accepts `claude-code`, `claude-ai`, `chatgpt`, `codex`, `cursor` and `gemini`.
9. Who approves changes to skills (the recipes AIs follow)? Usually the same person.

### 3. Download KOS

Download the [KOS ZIP of the v1.8.0-rc.1 preview](https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip) ([release notes](https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1)) to a temporary folder and unzip it. If you can't download it, ask the person to do it and tell you where it is. Don't clone the public repository.

Copy the contents of the folder inside the ZIP, including hidden files (the ones starting with a dot), to the chosen folder. If that folder already has files, don't mix them: say so and ask. If KOS is already installed there, stop: to update it see the maintenance page of its manual, `docs/manual/07-maintenance.md`.

### 4. Run the installer

Inside the KOS folder, with the person's answers:

```bash
ruby tools/kos_init.rb --lang en --si --nombre "NAME" --idioma "English" --trato "informal" --estilo "STYLE" --areas "Work,Personal" --modulos "listas,finanzas" --ias "claude-code" --aprobadores "NAME"
```

`--lang en` installs KOS in English. Replace each value with the answer. If they want no modules or use none of the listed AIs, remove `--modulos` or `--ias` entirely; the installer says it leaves them empty.

It must end with `Errores: 0` (zero errors) and `Done.`

### 5. Save the first version

See whether Git already has a name and email:

```bash
git config user.name
git config user.email
```

If either returns nothing, ask the person. If they don't want to give an email, use `kos@localhost`. Save them for this folder only:

```bash
git config user.name "NAME"
git config user.email "EMAIL"
```

Then:

```bash
git add -A
git commit -m "KOS installed"
```

### 6. Check the installation

```bash
ruby tools/kos_comprobar.rb
```

It must end with `RESULT: OK — KOS is ready.` Tell the person what was checked: the files have no errors, their details were filled in, the first version is saved, every change is reviewed before it is saved, and something can be noted down (tried in a temporary copy).

If it ends with `RESULT: FAILED`, don't say it is installed. Common causes:

- "not a Git repository": run `git init -b main`, then `ruby tools/kos_doctor.rb --arreglar`, and repeat step 5.
- "no commits yet": repeat step 5.
- `core.hooksPath`, `pre-commit` or `pre-push`: run `ruby tools/kos_doctor.rb --arreglar` and check again.

If your app asks for permission to write in the `.git` folder, explain that this is where the history is kept.

### 7. Connect the AI

The simplest way is to open the KOS folder as the AI's working folder. Claude Code and Codex read the instructions there by themselves.

So that the AI uses KOS from other folders too, ask for an OK and add this to its general instructions, with the real path:

```text
My memory and source of truth is KOS, at PATH. Before working, read its AGENTS.md and follow its rules. What gets decided or learned is logged there.
```

In Claude Code it goes in `~/.claude/CLAUDE.md`; in Codex, in `~/.codex/AGENTS.md`. For other AIs see `docs/manual/03-connect-your-ais.md` in the installed KOS.

If the person doesn't give the OK, change nothing and go on to step 8. Explain that KOS works the same when its folder is opened as the working folder, and list this connection under `Pending:`.

### 8. Wrap up

Say where KOS is and ask the person to open a new conversation in that folder and type: "Read AGENTS.md and summarize KOS in five lines."

Mention these, and do nothing without an OK:

- Cloud copy: a GitHub repository, always private.
- Protection so an AI can't change important things without approval: `docs/manual/13-protection.md` in the installed KOS.

End with three lines:

```text
Logged in KOS: <files, or "nothing to log">
Verified with: <result of kos_comprobar.rb>
Pending: <what is left and one single next action>
```

## Path B: without a terminal

Without commands, KOS stays as folders and files with rules. The automatic error check, the history that lets you undo and the protection are missing. Tell the person before starting. Once they have an AI with a terminal, it is best to install again with path A in another folder and ask it to move over what was written in `knowledge/`, `projects/` and `decisions/`.

First the person downloads the [ZIP of the v1.8.0-rc.1 preview](https://github.com/juanaustral/kos-template/archive/refs/tags/v1.8.0-rc.1.zip) ([release notes](https://github.com/juanaustral/kos-template/releases/tag/v1.8.0-rc.1)) and unzips it.

### B1: you can create and edit files

1. Ask the questions of [step 2 of path A](#2-put-all-the-questions-at-once), except the ones about modules and AIs. Work on the unzipped folder.
2. To get the English version: first, with an OK, delete the paths listed in `i18n/en/_remove.txt`. Then copy everything inside `i18n/en/`, except `_remove.txt`, over the folder, keeping the same paths. Do it in that order.
3. The files have marks between double curly braces. Replace each with the value: `OWNER_NAME` (name), `IDIOMA` (language), `TRATO` (form of address), `ESTILO` (style), `APROBADOR` (approver) and `FECHA_INSTALACION` (today's date, YYYY-MM-DD). Don't change anything inside `tools/`, `tests/`, `docs/` or `i18n/`.
4. In `kos.yaml` don't change `installed: false`: the installer sets that mark.
5. Search for double curly braces again outside those four folders and say which ones are left.
6. Help write `knowledge/profile.md` and the first project in `projects/`, using only what the person tells you.
7. Say that it is prepared but not automatically checked.

The list and expense modules are turned on with path A.

### B2: you can only read and answer

1. Ask the person to create a project in their chat app and upload these five files, taken from `i18n/en/` inside the unzipped folder: `AGENTS.md`, `ONBOARDING/README.md`, `ONBOARDING/RECIPES.md`, `projects/index.md` and `knowledge/profile.md`.
2. Ask for name, language, form of address and style. The marks between double curly braces in those files stand for that information.
3. Give them the text of `i18n/en/adapters/paste-into-any-ai.md` (from the horizontal line on) with that information filled in, to paste into the project instructions. Replace the reference to the `AGENTS.md` link with "the AGENTS.md file uploaded to the project".
4. You can't save anything: whenever there is something to log, give a "To log in KOS" block with the file and the exact text, and say it is not saved yet.
5. When the person changes a file, they have to upload it again.

If you can't read one of the files, ask for it. Don't guess what it says.
