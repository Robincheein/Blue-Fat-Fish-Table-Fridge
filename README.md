# 大肥鱼桌宠

[English](README.en.md) · 中文

大肥鱼是 Windows 桌面上的像素鲸娘。她会跟随 DeepSeek Harness 和 Claude Code 的工作状态变换动作；右键可以启动 DSH 或打开聊天。拖到屏幕左右边缘，她会躲起来偷偷看你。

<img src="docs/ocean-chat.png" alt="聊天记录、悬浮气泡和聊天设置" width="100%">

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

右键桌宠，选择「和大肥鱼聊天」。菜单会跟随你设置的名字变化。平时只显示一条约 356 × 54 的输入栏。她贴在左右边缘时，输入栏和回复会出现在桌面内侧。睡着时会探出半个脑袋继续聊，仍然停在原来那一侧。

- **给她起名**　打开「设置 → 桌宠名字」，输入最多 16 个字并保存。留空或点「恢复默认」再保存，就能改回「大肥鱼」。改名会同步菜单、聊天标题和输入提示，从下一轮起传给 DSH 或 API。原有会话、用户画像和手写人设都会保留。自定义人设里可以写 `{{petName}}` 来引用她当前的名字。
- **悬浮回复**：每轮最多 3 条短消息，大肥鱼的气泡靠左、自己发送的靠右。约 60 秒后淡出，鼠标悬停可以继续读。长回复可用滚轮查看。
- **记录**：展开本次运行中的对话和设置。每页显示最多 48 条，在顶部点「更早的消息」翻看旧记录，底部点「后一页」继续。点击顶部的对话气泡图标返回，草稿和待发附件保持不变。向上翻看旧消息时，新回复不会打断阅读，点「回到最新」可继续跟随。只有展开的记录面板采用保存的尺寸，可以拖动右上角调整，双击恢复默认。
- **附件和快捷键**：点「＋」或拖入文本文件。Enter 发送，Shift+Enter 换行，Esc 或「×」收起。点击「停下」可取消请求。
- **人设**：大肥鱼是一只软乎乎、机灵、有点俏皮的小鱼。在设置里编辑 `persona.md` Markdown 人设，保存后下一轮生效；默认只使用大肥鱼这一种形象。
- **贴边状态气泡**：她贴在屏幕左右边缘时，思考 / 工作 / 等待会照常冒出和平时一样的像素气泡；聊天请求进行中也会显示思考气泡，回复后收起。

<img src="docs/chat-preview.png" alt="像素海景聊天记录与分组气泡" width="420">

### DSH 续聊与陪伴记忆

- 首次使用默认选择 DSH。请装好支持 `headless --json --session-id` 的 DSH CLI 并登录。已有 API 配置会保留，想改用 DSH 就在「设置」开启「使用本机 DSH 续聊」并保存。记录面板的标题显示当前方式。
- 第一次发送时自动创建专用会话。以后复用同一 ID 和固定目录 `%LOCALAPPDATA%\DafeiyuPet\companion`，重启后仍能续聊。气泡只展示本次运行的消息。DSH 明确报告会话已不存在时才重新创建。检测按钮只检查命令行入口。
- 桌宠通过 `pet-chat.yml` 让本次 headless 调用使用 DSH 保存的登录或环境凭据，禁用默认文件和命令工具。无需在桌宠重复填 Key。对话会发送给 DSH 的模型服务并使用相应额度，DSH 会保留本地会话。
- 每轮成功后，本地规则从你输入的文字提取「以后叫我小蓝」「我喜欢橙子」「听我说就好」等线索。最近心情只提示 24 小时，最多记 6 条喜好，不从附件提取。画像和会话 ID 由 Windows 当前用户 DPAPI 加密保存在 `%LOCALAPPDATA%\DafeiyuPet\companion.dat`。设置里可查看或清除并换新会话。清除不删除 DSH 里的历史。
- 点「＋」或把文本文件拖入气泡，点文件名可移除。最多 3 个，每个 64 KB 以内，合计不超过 12000 字，推荐 UTF-8。发送会把文件内容交给当前模型，避免添加敏感信息。右键回复可以复制或另存为 TXT / Markdown。带附件的这轮只读，开启电脑操作后也一样。
- 关闭 DSH 可以用 OpenAI 兼容接口。仅 API 模式会附带所选工作目录摘要和 README 节选，默认是安装目录。API Key 由 DPAPI 加密写入 `chat-settings.json`。API 历史只在内存中保留最近 30 条，切换聊天方式时清空。

### 聊天中操作电脑

右键桌宠进入「设置」，或在记录面板点齿轮。选用本机 DSH，开启「允许桌宠操作电脑」并保存。默认关闭，保存后收起聊天和重启都会保留。悬浮栏的小电脑图标和记录页标题旁的标签会显示已开启状态。切换至 API 并保存会清除该权限。

[查看设置界面](docs/settings-preview.png)

- 说「打开下载文件夹」或「帮我开计算器」。计算器、画图、记事本、资源管理器和桌面、下载、文档、图片文件夹使用固定快捷操作，可以直接打开。
- 说「帮我在桌面新建一个叫旅行计划的文件夹」。其他任务会先显示 Windows PowerShell 5.1 命令。默认需要逐条核对内容和路径。命令从用户主目录开始，使用当前 Windows 用户的权限，可以改删文件、联网和启动程序。请用普通身份启动桌宠，遇到不懂的命令先拒绝。
- **执行并继续** 会运行当前命令，将退出码、标准输出和标准错误交给原 DSH 会话，继续回答最初的问题。输出合计最多 3000 字，过长时保留开头和结尾。DSH 会保留这些内容并消耗模型额度。点「记录」可以查看本次回传的输出。
- **仅本机执行** 只在本地显示结果，桌宠不把输出发给 DSH。涉及隐私或敏感数据时请选择此项。两种模式均不限制命令本身联网。
- 想免去逐条确认，在设置中打开 **自动执行并继续** 并保存。每条命令会显示 3 秒倒计时，随后自动执行并把结果交给原 DSH 会话。倒计时期间点「停下」可取消。开关重启后保留，旧版升级默认关闭。处理敏感资料时请先关掉自动执行，再选「仅本机执行」。
- 每轮最多执行 4 条。手动模式下点「拒绝」可取消待确认的操作。点击「停下」、收起气泡或运行超过 120 秒时，桌宠会尝试结束命令进程。已完成的操作不会撤销，已启动的其他程序可能继续运行。续聊失败时仍能查看本地记录，不会重跑上一条命令。
- 常用快捷操作只回传已发出启动请求的状态，无法确认窗口或文件的内容。

## 快速开始（源码）

Windows 10 / 11 自带的 PowerShell 5.1 可运行桌宠。DSH 续聊需要本机 DSH CLI。

1. 克隆或下载本仓库
2. 双击 `launch.vbs`
3. （可选）运行 `install-claude-hooks.ps1`，再重启 Claude Code，让 Claude Code 的状态也同步过来

## 角色

桌宠只有大肥鱼（鲸娘）一种形象。

## 动作与状态

<img src="docs/states/states.png" alt="动作与状态" width="1000">

| 动作 | 表示 agent 的状态 |
| --- | --- |
| 待机 | 没在干活 |
| 思考 | 等待聊天回复、解读执行结果或等待模型响应 |
| 文档气泡 | 正在处理表格、幻灯片、文档等文件 |
| 写代码 | 工具活动或正在执行的命令中识别出代码文件或开发工具 |
| 读网页 | 在用 `web_fetch` / `WebSearch` |
| 想吃饭 | 思考超过 45 秒，开始打瞌睡 |
| 摸鱼 | 思考超过 90 秒 |
| 等你确认 | agent 需要你确认或回答 |
| 完成 | 这一轮完成 |
| 睡觉 | 3 分钟没人理她 |

DSH 桌面版、Web 和 CLI 只要共用 DSH_HOME 即可自动联动。兼容 workingActivity 和 turnBoundary 投影，缓存写入会有几秒延迟。无法判断任务类型时使用普通工作动作。Claude Code 需要跑一次 hooks 安装脚本。

## 互动

- 点左边 / 右边：扭头躲
- 连点 3 下：怕痒
- 双击：冒爱心
- 左右贴边：把半个身子拖出主屏左侧或右侧再松开。抓住靠边的部位时，鼠标拖到边缘也能触发。她会偶尔探头张望，3 分钟不互动就只露呆毛或发梢，间歇冒出 Zzz。
- 呆毛睡着时，鼠标靠近并稍作停留，她会抖两下、睁一只眼睛看看你。没有下文就慢慢缩回去继续睡。移开鼠标再靠近可以再次触发。
- 轻点呆毛会唤醒她，仍然贴在原来一侧。点醒着的脑袋会探头。想让她整只出来，可以向桌面内侧拖，或右键选「回到桌面」。
- 右键：启动 DSH / **和大肥鱼聊天（悬浮气泡）** / 摸头 / 睡一会儿 / 叫醒她 / **设置** / 回到右下角 / 退出

## 启动

右键「启动 DSH」会自动挑本机入口：

- `dst` → 网页版 DSH → 桌面版 DSH → `dsh` CLI

## 长时间运行

桌宠只保留最近 6 组动作的帧缓存。贴边睡眠时用平移显示 Zzz，聊天收起且没有未完成请求时停止轮询。若动画回调延迟或执行耗时达到 250 毫秒，程序会在本机 %LOCALAPPDATA%\DafeiyuPet\motion-stalls.log 记录时间、版本、耗时、贴边状态和缓存数量。每分钟最多一条，约 16 KiB 后循环覆盖，不含对话正文、文件名和屏幕内容。

## 离线回归测试

运行 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\animation.tests.ps1` 检查逐帧时序、按需加载、状态气泡和贴边探头。动画保留 `assets/timings.json` 中的原始帧时长。

电脑权限测试使用 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\computer.tests.ps1`。测试模拟 DSH 回复，实际执行临时目录创建与命令停止。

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
- 聊天标题字体：**ZCOOL KuaiLe**（站酷快乐体）— SIL Open Font License 1.1，许可文本见 `assets/fonts/OFL.txt`

角色与美术版权归原作者；本项目是非官方粉丝作品，仅用于个人桌面装饰。
