# Blue Fat Fish Desktop Pet

[中文](README.md) · English

A Windows desktop pet for the DSH pixel mascots. It follows the DSH / Claude Code agent states, can switch between Whale Girl / Claude Girl / Codex Girl / Kimi Girl / MiniMax Girl, and can launch your local agents from the context menu. She can chat from either edge of the screen using floating replies and a small input bar.

<img src="docs/floating-chat.png" alt="Floating replies and input bar beside a docked pet" width="487">

## Launch the exe

Two double-clickable builds are provided:

- `BlueFatFishPet.exe` — a single-file build that extracts its assets on first launch
- `BlueFatFishPet-portable\BlueFatFishPet.exe` — keep this exe together with the `assets` folder and scripts beside it

Run `.\BlueFatFishPet.exe --chat` to pop open the chat bubble immediately. The exe is unsigned, so SmartScreen may ask you to choose “More info → Run anyway” the first time.

The source version still works through `launch.vbs` or `pet.ps1`.

## Floating chat

Right-click the pet and choose **和大肥鱼聊天**. A docked pet stays at the edge, with the editor on the inner side of the screen.

- The compact editor is about 356 × 52 device-independent pixels. Up to three replies float above it. They fade after 16 seconds. Hover to keep them visible or scroll through longer replies.
- Choose **记录** to open the resizable transcript and settings. Choose **气泡** to return to the compact view. The two views share the same draft, attachments and session.
- New installations use the local DSH CLI. Existing API users can select DSH in Settings. Install a CLI supporting headless JSON and session resumption. The pet uses DSH authentication and quota. It starts one dedicated session and reuses its ID across launches. The visible chat starts fresh on launch.
- The pet processes explicit nickname, preference and support cues in typed messages after successful DSH replies. Mood hints expire after 24 hours. Windows DPAPI protects the profile and session ID in %LOCALAPPDATA%\DafeiyuPet\companion.dat. Resetting the profile starts a fresh conversation and leaves the original DSH history intact.
- Drop up to three text files into chat or click ＋. Use UTF-8 and stay within 64 KB per file and 12,000 characters total. Click a filename to remove it. The selected model receives the contents on send. DSH retains the conversation locally. Right-click a reply to save it as text or Markdown.
- The pet disables the standard DSH file and shell tools. Optional OpenAI-compatible API mode includes a working directory summary and README excerpt. That mode keeps 30 recent messages in memory and stores the API key under Windows DPAPI.
- Enter sends, Shift+Enter inserts a newline and Esc hides the bubble.

## Quick start (source)

Windows 10/11 with PowerShell 5.1 (built in). DSH chat also needs the local DSH CLI.

1. Clone or download this repository
2. Double-click `launch.vbs`
3. (Optional) Run `install-claude-hooks.ps1`, then restart Claude Code to sync its states

## Characters

Switchable: Whale Girl, Claude Girl, Codex Girl, Kimi Girl, MiniMax Girl. Static characters have their own thinking / working / waiting / sleeping poses:

<img src="docs/four-agent-actions-preview.png" alt="character actions" width="900">

## States

<img src="docs/states/states.png" alt="states" width="1000">

| Action | Agent state |
| --- | --- |
| Idle | Nothing running |
| Thinking | Thinking / waiting for the first token |
| Docs | Writing / editing `.md`, `.txt` documents |
| Coding | Using tools / writing code |
| Web | `web_fetch` / `WebSearch` |
| Hungry | Thinking for over 45 seconds, dozing off |
| Slacking | Thinking for over 90 seconds |
| Waiting | The agent needs your confirmation / answer |
| Done | The turn finished |
| Sleeping | Idle for 3 minutes |

DSH Desktop, Web and CLI use shared projection data under DSH_HOME. Updates can lag by several seconds. Tool details vary by version. Claude Code needs the one-time hooks installer. Static characters use their own pose images; Qwen's portrait is still a draft and is not in the menu.

## Interactions

- Click left / right: dodge
- Triple-click: ticklish
- Double-click: hearts
- Drag halfway past either side of the primary screen or bring the pointer to the side and release to dock. She occasionally peeks out. After three minutes only a tuft of hair and intermittent Zzz remain. Pause near the tuft to see two flicks and a drowsy peek. She goes back to sleep on her own. Click to wake her at the edge, drag inward or choose 回到桌面 to return to the desktop.
- Right-click: launch / **chat with the pet (floating bubbles)** / pet head / change skin / sleep / wake / **settings** / reset position / quit

## Launch

The context menu item follows the current skin and auto-detects the best local entry:

- Whale Girl: `dst` → DSH web → DSH desktop → `dsh` CLI
- Claude Girl: `claude` CLI → Claude desktop → claude.ai
- Codex Girl: ChatGPT desktop → `codex` CLI → chatgpt.com/codex
- Kimi Girl: opens kimi.com
- MiniMax Girl: opens agent.minimax.io

## Build the exe

Run in Windows PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\packaging\build.ps1
```

Outputs:

| Path | Purpose |
| --- | --- |
| `dist\BlueFatFishPet.exe` | single-file build with embedded assets |
| `dist\BlueFatFishPet-portable\` | portable folder |
| `dist\BlueFatFishPet-portable-win64.zip` | zipped portable folder |
| `dist\SHA256SUMS.txt` | SHA-256 checksums |

The build uses the built-in .NET Framework 4.x `csc.exe`; no extra dependency is installed. The launcher uses scripts and assets next to itself when present and falls back to the embedded payload otherwise.

## Credits

- Characters and TUI: **dsh-TUI** — https://github.com/ccch1mneyyy/dsh-TUI
- Harness: **DeepSeek Harness** — https://github.com/deepseek-ai/deepseek-harness
- Chat font: **ZCOOL KuaiLe** — SIL Open Font License 1.1; license in `assets/fonts/OFL.txt`

Characters and artwork belong to their original authors. This is an unofficial fan project for personal desktop use.
