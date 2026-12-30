# Blue Fat Fish Desktop Pet

[中文](README.md) · English

A Windows desktop pet for the DSH pixel mascot 大肥鱼, a playful little whale girl. She follows DSH / Claude Code agent states and can launch DSH from the context menu. She can chat from either edge of the screen using floating replies and a small input bar.

<img src="docs/ocean-chat.png" alt="History, floating chat and settings" width="100%">

## Launch the exe

Two double-clickable builds are provided:

- `BlueFatFishPet.exe` — a single-file build that extracts its assets on first launch
- `BlueFatFishPet-portable\BlueFatFishPet.exe` — keep this exe together with the `assets` folder and scripts beside it

Run `.\BlueFatFishPet.exe --chat` to pop open the chat bubble immediately. The exe is unsigned, so SmartScreen may ask you to choose “More info → Run anyway” the first time.

The source version still works through `launch.vbs` or `pet.ps1`.

## Floating chat

Right-click the pet and choose **和大肥鱼聊天**. A docked pet stays at the edge, with the editor on the inner side of the screen.

- Open **设置 → 桌宠名字** to give her a name of up to 16 characters. Save an empty field or choose **恢复默认** and save to restore 大肥鱼. The menu and chat views update immediately. DSH and API prompts use the name from the next turn. Renaming keeps your session, profile and custom persona. Use `{{petName}}` in a custom persona to refer to her current name.
- The compact editor is about 356 × 54 device-independent pixels. Up to three replies float above it: 大肥鱼 on the left and your own messages on the right. They fade after 60 seconds. Hover to keep them visible or scroll through longer replies.
- Choose **记录** to open the resizable transcript and settings. Each page shows up to 48 entries. Use **更早的消息** and **后一页** to browse this session. Use the speech bubble icon in the header to return to the compact view. Scroll up to pause automatic scrolling and use **回到最新** to follow new messages. The two views share the same draft, attachments and session.
- New installations use the local DSH CLI. Existing API users can select DSH in Settings. Install a CLI supporting headless JSON and session resumption. The pet uses DSH authentication and quota. It starts one dedicated session and reuses its ID across launches. The visible chat starts fresh on launch.
- The pet processes explicit nickname, preference and support cues in typed messages after successful DSH replies. Mood hints expire after 24 hours. Windows DPAPI protects the profile and session ID in %LOCALAPPDATA%\DafeiyuPet\companion.dat. Resetting the profile starts a fresh conversation and leaves the original DSH history intact.
- Drop up to three text files into chat or click ＋. Use UTF-8 and stay within 64 KB per file and 12,000 characters total. Click a filename to remove it. The selected model receives the contents on send. DSH retains the conversation locally. Right-click a reply to save it as text or Markdown.
- The pet disables the standard DSH file and shell tools. Optional OpenAI-compatible API mode includes a working directory summary and README excerpt. That mode keeps 30 recent messages in memory and stores the API key under Windows DPAPI.
- **Persona**: 大肥鱼 is a soft, clever, slightly cheeky little fish. Edit the Markdown `persona.md` in Settings; it applies from the next turn. 大肥鱼 is the only pet character.
- **Docked status bubble**: while tucked against either edge, the same pixel thought / code / waiting bubble appears as usual; chat requests also show the thinking bubble and hide it after the reply.
- Enter sends, Shift+Enter inserts a newline and Esc hides the bubble.

<img src="docs/chat-preview.png" alt="Chat transcript and grouped replies" width="420">

## Computer control in DSH chat

Open **设置** from the pet menu or the gear icon in the transcript. With DSH selected, enable **允许桌宠操作电脑** and save. It defaults to off. Your selection persists after closing chat and restarting. Saving API mode clears this permission. API chat and turns containing attachments stay read-only.

- Calculator, Paint, Notepad, Explorer and the Desktop, Downloads, Documents and Pictures folders have fixed launch actions. Try “打开计算器”.
- Other operations show the full Windows PowerShell 5.1 command. By default, each command waits for your approval. Commands start in your home folder with your Windows account permissions and can change files, access the network and launch programs. Run the pet as a standard user.
- **执行并继续** runs one command and sends its exit code, stdout and stderr back to the same DSH session to answer your original question. DSH stores these results and uses model quota. Output is limited to 3,000 characters total and preserves the beginning and end. See **记录** for details.
- **仅本机执行** runs the command without forwarding output to DSH. Use it for sensitive results. Neither option limits network access by the command itself.
- Enable **自动执行并继续** in settings and save to run commands without clicking each time. A three-second countdown precedes each command. Click **停下** to cancel. Results go back to the same DSH session. This preference persists across restarts and defaults to off on upgrades. Turn it off before processing sensitive data locally.
- A turn can run up to four commands. In manual mode **拒绝** cancels the proposed step. If the reply fails, results remain in the transcript and commands are never automatically retried.
- Stopping, hiding chat or reaching the 120-second timeout attempts to terminate the command process. Changes remain in effect and separately launched applications may keep running.

## Quick start (source)

Windows 10/11 with PowerShell 5.1 (built in). DSH chat also needs the local DSH CLI.

1. Clone or download this repository
2. Double-click `launch.vbs`
3. (Optional) Run `install-claude-hooks.ps1`, then restart Claude Code to sync its states

## Character

大肥鱼 (Whale Girl) is the only pet character.

## States

<img src="docs/states/states.png" alt="states" width="1000">

| Action | Agent state |
| --- | --- |
| Idle | Nothing running |
| Thinking | Waiting for a chat reply or interpreting results |
| Docs | Working with spreadsheets, slides and documents |
| Coding | Recognized source files and development tools during active operations |
| Web | `web_fetch` / `WebSearch` |
| Hungry | Thinking for over 45 seconds, dozing off |
| Slacking | Thinking for over 90 seconds |
| Waiting | The agent needs your confirmation / answer |
| Done | The turn finished |
| Sleeping | Idle for 3 minutes |

DSH Desktop, Web and CLI use shared projection data under DSH_HOME. Updates can lag by several seconds. Tool details vary by version. Claude Code needs the one-time hooks installer.

## Interactions

- Click left / right: dodge
- Triple-click: ticklish
- Double-click: hearts
- Drag halfway past either side of the primary screen or bring the pointer to the side and release to dock. She occasionally peeks out. After three minutes only a tuft of hair and intermittent Zzz remain. Pause near the tuft to see two flicks and a drowsy peek. She goes back to sleep on her own. Click to wake her at the edge, drag inward or choose 回到桌面 to return to the desktop.
- Right-click: launch DSH / **chat with the pet (floating bubbles)** / pet head / sleep / wake / **settings** / reset position / quit

## Launch

The **启动 DSH** context-menu item auto-detects the best local entry:

- `dst` → DSH web → DSH desktop → `dsh` CLI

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
- Chat title font: **ZCOOL KuaiLe** — SIL Open Font License 1.1; license in `assets/fonts/OFL.txt`

Characters and artwork belong to their original authors. This is an unofficial fan project for personal desktop use.
