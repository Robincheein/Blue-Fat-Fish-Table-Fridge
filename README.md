# 大肥鱼桌宠

[English](README.en.md) · 中文

大肥鱼是 Windows 桌面上的像素鲸娘。她会跟随 DeepSeek Harness 和 Claude Code 的工作状态变换动作。右键能换形象、启动本机 agent 或打开聊天。拖到屏幕左右边缘，她会躲起来偷偷看你。

<img src="docs/floating-chat.png" alt="贴边时的悬浮输入条和两条回复" width="487">

## 直接启动

发布包提供两种启动方式，双击 exe 即可，不需要再打开 PowerShell：

- `BlueFatFishPet.exe`：单文件版，可以单独复制；第一次启动时会自动解压运行所需素材
- `BlueFatFishPet-portable\BlueFatFishPet.exe`：便携版，需要和同目录的 `assets`、脚本一起移动

想一打开就直接弹出聊天气泡，可以运行：

```powershell
.\BlueFatFishPet.exe --chat
```

exe 未签名，SmartScreen 可能会提示「Windows 已保护你的电脑」，选择「更多信息 → 仍要运行」即可。第一次启动解压需要几秒钟。

源码方式仍然可用：双击 `launch.vbs` 或运行 `pet.ps1`。

## 悬浮聊天

右键桌宠 →「和大肥鱼聊天」。平时只显示一条约 356 × 52 的输入栏。她贴在左右边缘时，输入栏和回复会出现在桌面内侧。睡着时会探出半个脑袋继续聊，仍然停在原来那一侧。

- **悬浮回复**：每轮最多 3 条短消息，逐条向上冒出。约 16 秒后淡出，鼠标悬停可以继续读。长回复可用滚轮查看。
- **记录**：展开本次运行中的对话和设置。点击「气泡」返回，草稿和待发附件保持不变。只有展开的记录面板采用保存的尺寸，可以拖动右上角调整，双击恢复默认。
- **附件和快捷键**：点「＋」或拖入文本文件。Enter 发送，Shift+Enter 换行，Esc 或「×」收起。点击「停下」可取消请求。
- **人设**：在设置里编辑大肥鱼的 Markdown 人设，保存后下一轮生效。

### DSH 续聊与陪伴记忆

- 首次使用默认选择 DSH。请装好支持 `headless --json --session-id` 的 DSH CLI 并登录。已有 API 配置会保留，想改用 DSH 就在「设置」勾选「使用本机 DSH 续聊」并保存。记录面板的标题显示当前方式。
- 第一次发送时自动创建专用会话。以后复用同一 ID 和固定目录 `%LOCALAPPDATA%\DafeiyuPet\companion`，重启后仍能续聊。气泡只展示本次运行的消息。DSH 明确报告会话已不存在时才重新创建。检测按钮只检查命令行入口。
- 桌宠通过 `pet-chat.yml` 让本次 headless 调用使用 DSH 保存的登录或环境凭据，禁用默认文件和命令工具。无需在桌宠重复填 Key。对话会发送给 DSH 的模型服务并使用相应额度，DSH 会保留本地会话。
- 每轮成功后，本地规则从你输入的文字提取「以后叫我小蓝」「我喜欢橙子」「听我说就好」等线索。最近心情只提示 24 小时，最多记 6 条喜好，不从附件提取。画像和会话 ID 由 Windows 当前用户 DPAPI 加密保存在 `%LOCALAPPDATA%\DafeiyuPet\companion.dat`。设置里可查看或清除并换新会话。清除不删除 DSH 里的历史。
- 点「＋」或把文本文件拖入气泡，点文件名可移除。最多 3 个，每个 64 KB 以内，合计不超过 12000 字，推荐 UTF-8。发送会把文件内容交给当前模型，避免添加敏感信息。右键回复可以复制或另存为 TXT / Markdown。聊天不开放自主修改项目和执行命令。
- 取消勾选 DSH 可以用 OpenAI 兼容接口。仅 API 模式会附带所选工作目录摘要和 README 节选，默认是安装目录。API Key 由 DPAPI 加密写入 `chat-settings.json`。API 历史只在内存中保留最近 30 条，切换聊天方式时清空。

## 快速开始（源码）

Windows 10 / 11 自带的 PowerShell 5.1 可运行桌宠。DSH 续聊需要本机 DSH CLI。

1. 克隆或下载本仓库
2. 双击 `launch.vbs`
3. （可选）运行 `install-claude-hooks.ps1`，再重启 Claude Code，让 Claude Code 的状态也同步过来

## 角色

可切换：鲸娘、Claude 娘、Codex 娘、Kimi 娘、MiniMax 娘。静态角色也有自己的思考 / 工作 / 等待 / 睡觉姿势：

<img src="docs/four-agent-actions-preview.png" alt="四位角色的动作" width="900">

## 动作与状态

<img src="docs/states/states.png" alt="动作与状态" width="1000">

| 动作 | 表示 agent 的状态 |
| --- | --- |
| 待机 | 没在干活 |
| 思考 | 正在思考 / 等第一个 token |
| 写文档 | 在写 / 改 `.md`、`.txt` 文档 |
| 写代码 | 在调工具、写代码 |
| 读网页 | 在用 `web_fetch` / `WebSearch` |
| 想吃饭 | 思考超过 45 秒，开始打瞌睡 |
| 摸鱼 | 思考超过 90 秒 |
| 等你确认 | agent 需要你确认或回答 |
| 完成 | 这一轮完成 |
| 睡觉 | 3 分钟没人理她 |

DSH 桌面版、Web 和 CLI 只要共用 DSH_HOME 即可自动联动。兼容 workingActivity 和 turnBoundary 投影，缓存写入会有几秒延迟。新版未提供工具名时统一显示工作动作。Claude Code 需要跑一次 hooks 安装脚本。静态角色会用各自的姿势图；Qwen 的立绘还在草稿阶段，暂未放进菜单。

## 互动

- 点左边 / 右边：扭头躲
- 连点 3 下：怕痒
- 双击：冒爱心
- 左右贴边：把半个身子拖出主屏左侧或右侧再松开。抓住靠边的部位时，鼠标拖到边缘也能触发。她会偶尔探头张望，3 分钟不互动就只露呆毛或发梢，间歇冒出 Zzz。
- 呆毛睡着时，鼠标靠近并稍作停留，她会抖两下、睁一只眼睛看看你。没有下文就慢慢缩回去继续睡。移开鼠标再靠近可以再次触发。
- 轻点呆毛会唤醒她，仍然贴在原来一侧。点醒着的脑袋会探头。想让她整只出来，可以向桌面内侧拖，或右键选「回到桌面」。
- 右键：启动 / **和大肥鱼聊天（悬浮气泡）** / 摸头 / 换形象 / 睡一会儿 / 叫醒她 / **设置** / 回到右下角 / 退出

## 启动

右键「启动」会按当前形象自动挑本机入口：

- 鲸娘：`dst` → 网页版 DSH → 桌面版 DSH → `dsh` CLI
- Claude 娘：`claude` CLI → Claude 桌面版 → claude.ai
- Codex 娘：ChatGPT 桌面版 → `codex` CLI → chatgpt.com/codex
- Kimi 娘：打开 kimi.com
- MiniMax 娘：打开 agent.minimax.io

## 离线回归测试

悬浮聊天、贴边唤醒和记录切换测试使用 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\float-chat.tests.ps1`。

在项目根目录运行 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\companion.tests.ps1`，覆盖 DSH 状态、配置兼容、画像更新与附件校验。左右贴边与过渡测试使用 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\edge.tests.ps1`。

## 打包成 exe

在 Windows PowerShell 里运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\packaging\build.ps1
```

产物：

| 路径 | 用途 |
| --- | --- |
| `dist\BlueFatFishPet.exe` | 单文件版，内嵌全部素材 |
| `dist\BlueFatFishPet-portable\` | 便携目录，exe 与素材一起分发 |
| `dist\BlueFatFishPet-portable-win64.zip` | 便携目录压缩包 |
| `dist\SHA256SUMS.txt` | 文件校验值 |

打包需要系统自带的 .NET Framework 4.x `csc.exe`，不会额外安装依赖。启动器会优先使用 exe 旁边的脚本和素材；找不到时才解压内置 payload，所以同一份源码可以同时产出单文件版和便携版。

## 参考项目

- 角色素材与 TUI：**dsh-TUI** — https://github.com/ccch1mneyyy/dsh-TUI
- 底层 harness：**DeepSeek Harness** — https://github.com/deepseek-ai/deepseek-harness
- 聊天字体：**ZCOOL KuaiLe**（站酷快乐体）— SIL Open Font License 1.1，许可文本见 `assets/fonts/OFL.txt`

角色与美术版权归原作者；本项目是非官方粉丝作品，仅用于个人桌面装饰。
