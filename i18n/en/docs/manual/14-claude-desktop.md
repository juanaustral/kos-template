# 14 — Claude desktop

What the Claude app can do with KOS, according to its official documentation as read on 2026-12-31. Installing KOS from this app is **not tested**. Apps change often: if something does not match, go by the documentation.

The app exists for macOS, Windows and Linux (beta).

## Which mode to use

| Mode | What it can do | Plan | Path in the install guide |
|---|---|---|---|
| **Code** tab, with **Local** | Works in a folder on your computer and runs commands there | Pro, Max, Ultra, Team or Enterprise | A |
| Chat or Cowork with access to a folder | Reads, organizes and creates files in the folder you give it. Commands run on Anthropic's servers, not on your computer | Paid | B1 |
| Chat project with uploaded files | Reads what you upload and answers | Free too (up to five projects) | B2 |

The install guide is [INSTALL.md](https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALL.md).

## Install with the Code tab
1. Open the **Code** tab.
2. In the selector for where it runs, choose **Local**. With **Cloud** it would work on a server.
3. Open a new, empty folder for KOS.
4. Paste the message from the install guide.
5. The app may ask for permission before running commands or changing files, depending on the permission mode. Read what it is about to do before you accept.

## Limits
- Chat or Cowork: your files are only within reach while the app is open. The Cowork page names macOS and Windows for local file access.
- By default, Claude asks before permanently deleting files in folders you connected.
- Files uploaded to a chat: up to 20 per conversation. KOS files are small.
- A new version of projects is being rolled out in stages and works differently. It is not tested with KOS.

## Not tested
- Whether Cowork can run the KOS installer in its environment against your folder. Don't consider it installed without the path A checks on your computer.
- Installation on Windows.

## Sources (read on 2026-12-31)
- [Claude Code in the desktop app](https://code.claude.com/docs/en/desktop) and [quickstart](https://code.claude.com/docs/en/desktop-quickstart)
- [Chat and Cowork are one Claude](https://support.claude.com/en/articles/16761823-claude-cowork-and-chat-are-one-claude)
- [Get started with Cowork](https://support.claude.com/en/articles/13345190-get-started-with-claude-cowork)
- [What are projects](https://support.claude.com/en/articles/9517075-what-are-projects)
- [Upload files to Claude](https://support.claude.com/en/articles/8241126-upload-files-to-claude)

Previous: [Protection](13-protection.md). Next: [ChatGPT desktop](15-chatgpt-desktop.md).
