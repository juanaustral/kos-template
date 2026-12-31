# 15 — ChatGPT desktop

What the ChatGPT app can do with KOS, according to its official documentation as read on 2026-12-31. Installing KOS from this app is **not tested**. Apps change often: if something does not match, go by the documentation.

The app exists for macOS, Windows and Linux.

## Which mode to use

| Mode | What it can do | Plan | Path in the install guide |
|---|---|---|---|
| **Codex** | Works with folders on your computer and has a terminal | All, including Free and Go | A |
| Local project in ChatGPT | Reads and changes files in the folders you add | Depends on your plan and workspace | B1 |
| Project with uploaded files | Reads what you upload and answers | Free: 5 files; Go and Plus: 25; Pro, Business, Enterprise and Edu: 40 | B2 |

The install guide is [INSTALL.md](https://github.com/juanaustral/kos-template/blob/v1.8.0-rc.1/INSTALL.md).

Tasks you start on the web or on your phone can't reach the files on your computer.

## Install with Codex
1. In the app, open **Codex**.
2. Open a new, empty folder for KOS, on your computer (not in the cloud).
3. Paste the message from the install guide.
4. Codex may ask for permission to use the internet, install programs or write in the `.git` folder, which is where the history is kept. With the default permissions that folder is protected against changes. Read what it is about to do before you accept.

## Limits and privacy
- Projects with files: up to 10 can be uploaded at a time. The five files of path B2 fill the Free plan quota.
- The documentation warns that messages and task context may be stored in the cloud even when a task runs on your computer.
- On the Free, Plus and Pro plans, OpenAI may use what is accessed from projects to train its models if **Improve the model for everyone** is on. KOS holds personal data: check that setting first.

## Not tested
- The full installation with Codex, and the permissions it asks for when logging things in daily use.
- Installation on Windows.

## Sources (read on 2026-12-31)
- [Quickstart](https://learn.chatgpt.com/docs/quickstart), [projects](https://learn.chatgpt.com/docs/projects), [terminal](https://learn.chatgpt.com/docs/integrated-terminal) and [permissions](https://learn.chatgpt.com/docs/permissions)
- [Agentic tools in ChatGPT](https://help.openai.com/en/articles/20001275-agentic-tools-in-chatgpt)
- [Using Codex with your plan](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan)
- [Projects in ChatGPT](https://help.openai.com/en/articles/10169521-projects-in-chatgpt)

Previous: [Claude desktop](14-claude-desktop.md).
