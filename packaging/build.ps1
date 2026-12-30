param(
    [switch]$KeepBuild,
    [switch]$SkipZip
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$packaging = Join-Path $root 'packaging'
$version = '1.5.8'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$icon = Join-Path $packaging 'app.ico'
$launcherSource = Join-Path $packaging 'launcher.cs'

if (-not (Test-Path -LiteralPath $csc)) { throw "找不到 csc.exe：$csc" }
if (-not (Test-Path -LiteralPath $icon)) { throw "找不到应用图标：$icon" }
if (-not (Test-Path -LiteralPath $launcherSource)) { throw "找不到启动器源码：$launcherSource" }
if (-not (Test-Path -LiteralPath (Join-Path $root 'pet.ps1'))) { throw '项目根目录里找不到 pet.ps1' }
if (-not (Test-Path -LiteralPath (Join-Path $root 'chat.ps1'))) { throw '项目根目录里找不到 chat.ps1' }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$build = Join-Path $env:TEMP ('dafeiyu-build-' + $stamp + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
$stage = Join-Path $build 'app'
$zipPath = Join-Path $build 'payload.zip'
$versionPath = Join-Path $build 'payload.version'
$exePath = Join-Path $build 'BlueFatFishPet.exe'
$thinExePath = Join-Path $build 'BlueFatFishPet-thin.exe'
$dist = Join-Path $root 'dist'
$portable = Join-Path $dist 'BlueFatFishPet-portable'
$singleExe = Join-Path $dist 'BlueFatFishPet.exe'
$zipOut = Join-Path $dist 'BlueFatFishPet-portable-win64.zip'
$sumsOut = Join-Path $dist 'SHA256SUMS.txt'

function Copy-PayloadFile {
    param([string]$Source, [string]$Destination)
    $parent = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

try {
    Write-Host '[1/5] 准备发布目录...' -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $stage -Force | Out-Null

    $topFiles = @(
        'pet.ps1',
        'chat.ps1',
        'float-chat.ps1',
        'companion.ps1',
        'computer.ps1',
        'pet-chat.yml',
        'animation.ps1',
        'edge.ps1',
        'dsh-status.ps1',
        'chat-bubble.xaml',
        'chat-theme.xaml',
        'chat-settings.xaml',
        'persona.md',
        'claude-status.ps1',
        'install-claude-hooks.ps1',
        'launch.vbs',
        'README.md',
        'README.en.md'
    )
    foreach ($name in $topFiles) {
        $source = Join-Path $root $name
        if (-not (Test-Path -LiteralPath $source)) {
            if ($name -in @('claude-status.ps1', 'install-claude-hooks.ps1', 'launch.vbs')) {
                Write-Warning "可选文件不存在，跳过：$name"
                continue
            }
            throw "打包所需的文件不存在：$name"
        }
        Copy-PayloadFile $source (Join-Path $stage $name)
    }

    $docsSource = Join-Path $root 'docs'
    if (Test-Path -LiteralPath $docsSource) {
        Copy-Item -LiteralPath $docsSource -Destination (Join-Path $stage 'docs') -Recurse -Force
    }

    $assetRoot = Join-Path $root 'assets'
    $assetCount = 0
    Get-ChildItem -LiteralPath $assetRoot -Recurse -File | ForEach-Object {
        $relative = $_.FullName.Substring($root.Length + 1)
        if ($relative -match '(^|\\)sources(\\|$)') { return }
        if ($_.Name -match '-(source|generated-original|before-approved-v2)\.png$') { return }
        if ($_.Name -match '-draft-') { return }
        if ($_.Extension -notin @('.png', '.json', '.ttf', '.txt')) { return }
        $target = Join-Path $stage $relative
        Copy-PayloadFile $_.FullName $target
        $assetCount++
    }

    $readmeExe = @"
大肥鱼桌宠 v$version
====================

启动方式
--------
发布包有两种用法：

1. 根目录的 BlueFatFishPet.exe 是单文件版，可以单独复制、双击启动。
2. BlueFatFishPet-portable 文件夹里的 exe 是便携版，需要和旁边的
   assets、脚本一起整个文件夹移动再启动。

也可以带 --chat 参数直接打开聊天气泡：
    BlueFatFishPet.exe --chat

双击后默认只显示桌宠；右键可以选择聊天和设置。

右键桌宠
--------
- 在「设置 → 桌宠名字」中改名并保存，最多 16 个字。留空保存可恢复「大肥鱼」。
- 右键选择「和大肥鱼聊天」，菜单随名字变化。贴边也能聊天。点击「记录」展开本次对话，点顶部气泡图标切回小输入条
- 设置…：切换 DSH / API，编辑人设，查看和清除陪伴画像
- 启动 DSH / 摸头 / 睡觉 / 退出
- 贴在屏幕左右边缘时，思考/工作和聊天请求也会冒和平时一样的像素气泡

聊天设置
--------
在设置中选用本机 DSH，开启「允许桌宠操作电脑」并保存。默认关闭，重启后保留选择。PowerShell 命令默认逐条确认，每轮最多 4 步。
可在设置中开启「自动执行并继续」。命令会在 3 秒后自动执行并回传结果，倒计时期间点「停下」可取消。命令可改删文件或联网。
「执行并继续」将最多 3000 字输出发回同一 DSH 会话并保留，继续回答。敏感内容请先关闭自动执行，再选「仅本机执行」。
首次使用默认复用本机 DSH 登录与会话，需要安装支持 headless --json 的 DSH。
拖入文本附件或点「＋ 文件」，发送时内容会交给当前模型，DSH 会保留会话。
向左或向右拖出半身，或将鼠标拖到边缘再松手。靠近呆毛时会偷偷探头，轻点只在原地醒来。向内拖动或右键选「回到桌面」即可出来。

也可关闭 DSH 并使用 OpenAI 兼容接口，例如 DeepSeek：
    地址：https://api.deepseek.com/v1
    模型：deepseek-chat
    API Key：在设置里填写

API Key 会用 Windows 当前用户加密保存到本机：
    %LOCALAPPDATA%\DafeiyuPet\chat-settings.json

API 模式默认把“安装目录”（也就是这个 exe 所在的文件夹）作为工作目录。
API 模式的对话内容会发送到你配置的 API，大肥鱼在聊天里只能看到目录摘要，不会直接修改文件。

字体
----
聊天标题使用 ZCOOL KuaiLe，SIL Open Font License 1.1。
许可文本在 assets\fonts\OFL.txt。

角色与美术版权归原作者；本项目是非官方粉丝作品。
"@
    $readmePath = Join-Path $stage '启动说明.txt'
    [IO.File]::WriteAllText($readmePath, $readmeExe, (New-Object System.Text.UTF8Encoding($true)))

    Write-Host ('[2/5] 打包 payload（' + $assetCount + ' 个素材文件）...') -ForegroundColor Cyan
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath, [IO.Compression.CompressionLevel]::Optimal, $false)
    $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $payloadVersion = "$version-$($zipHash.Substring(0, 10))"
    [IO.File]::WriteAllText($versionPath, $payloadVersion, (New-Object System.Text.UTF8Encoding($false)))

    Write-Host '[3/5] 编译 BlueFatFishPet.exe...' -ForegroundColor Cyan
    Copy-Item -LiteralPath $launcherSource -Destination (Join-Path $build 'launcher.cs') -Force
    Copy-Item -LiteralPath $icon -Destination (Join-Path $build 'app.ico') -Force

    Push-Location $build
    try {
        $baseArgs = @(
            '/nologo',
            '/target:winexe',
            '/platform:anycpu',
            '/optimize+',
            '/utf8output',
            '/win32icon:app.ico',
            '/reference:System.dll',
            '/reference:System.Core.dll',
            '/reference:System.Windows.Forms.dll',
            '/reference:System.IO.Compression.dll',
            '/reference:System.IO.Compression.FileSystem.dll'
        )

        Write-Host '      -> 单文件版（内嵌资源）'
        $fatArgs = $baseArgs + @(
            '/resource:payload.zip,payload.zip',
            '/resource:payload.version,payload.version',
            '/out:BlueFatFishPet.exe',
            'launcher.cs'
        )
        $compileOutput = & $csc @fatArgs 2>&1
        if ($compileOutput) { $compileOutput | ForEach-Object { Write-Host $_ } }
        if ($LASTEXITCODE -ne 0) { throw "csc 编译单文件版失败（退出码 $LASTEXITCODE）" }

        Write-Host '      -> 便携版（读取旁边文件）'
        $thinArgs = $baseArgs + @(
            '/out:BlueFatFishPet-thin.exe',
            'launcher.cs'
        )
        $compileOutput = & $csc @thinArgs 2>&1
        if ($compileOutput) { $compileOutput | ForEach-Object { Write-Host $_ } }
        if ($LASTEXITCODE -ne 0) { throw "csc 编译便携版失败（退出码 $LASTEXITCODE）" }
    } finally {
        Pop-Location
    }
    if (-not (Test-Path -LiteralPath $exePath)) { throw '编译完成但没有找到单文件 exe。' }
    if (-not (Test-Path -LiteralPath $thinExePath)) { throw '编译完成但没有找到便携版 exe。' }

    Write-Host '[4/5] 组装 portable 目录和单文件版...' -ForegroundColor Cyan
    $distFull = [IO.Path]::GetFullPath($dist)
    $rootFull = [IO.Path]::GetFullPath($root)
    if (-not $distFull.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "拒绝清理不在项目目录下的 dist：$distFull"
    }
    if (-not (Test-Path -LiteralPath $dist)) {
        New-Item -ItemType Directory -Path $dist -Force | Out-Null
    }
    # Keep only local user state; old packaged files must not linger in the
    # portable folder after characters/modules are removed.
    if (-not (Test-Path -LiteralPath $portable)) {
        New-Item -ItemType Directory -Path $portable -Force | Out-Null
    } else {
        $portableStatePath = Join-Path $portable 'pet-state.json'
        $savedPortableState = $null
        if (Test-Path -LiteralPath $portableStatePath -PathType Leaf) {
            $savedPortableState = [IO.File]::ReadAllBytes($portableStatePath)
        }
        Get-ChildItem -LiteralPath $portable -Force | Remove-Item -Recurse -Force
        if ($null -ne $savedPortableState) {
            [IO.File]::WriteAllBytes($portableStatePath, $savedPortableState)
        }
    }

    Copy-Item -Path (Join-Path $stage '*') -Destination $portable -Recurse -Force
    Copy-Item -LiteralPath $thinExePath -Destination (Join-Path $portable 'BlueFatFishPet.exe') -Force
    Copy-Item -LiteralPath $exePath -Destination $singleExe -Force

    if (-not $SkipZip) {
        Write-Host '[5/5] 压缩 portable 包...' -ForegroundColor Cyan
        if (Test-Path -LiteralPath $zipOut) { Remove-Item -LiteralPath $zipOut -Force }
        $zipSource = Join-Path $build 'BlueFatFishPet-portable'
        Copy-Item -LiteralPath $stage -Destination $zipSource -Recurse
        Copy-Item -LiteralPath $thinExePath -Destination (Join-Path $zipSource 'BlueFatFishPet.exe')
        [IO.Compression.ZipFile]::CreateFromDirectory($zipSource, $zipOut, [IO.Compression.CompressionLevel]::Optimal, $true)
    } else {
        Write-Host '[5/5] 跳过 zip。' -ForegroundColor DarkGray
    }

    $hashLines = @()
    $hashLines += ((Get-FileHash -LiteralPath $singleExe -Algorithm SHA256).Hash.ToLowerInvariant() + '  BlueFatFishPet.exe')
    $hashLines += ((Get-FileHash -LiteralPath (Join-Path $portable 'BlueFatFishPet.exe') -Algorithm SHA256).Hash.ToLowerInvariant() + '  BlueFatFishPet-portable/BlueFatFishPet.exe')
    if (Test-Path -LiteralPath $zipOut) {
        $hashLines += ((Get-FileHash -LiteralPath $zipOut -Algorithm SHA256).Hash.ToLowerInvariant() + '  BlueFatFishPet-portable-win64.zip')
    }
    [IO.File]::WriteAllLines($sumsOut, $hashLines, (New-Object System.Text.UTF8Encoding($false)))

    Write-Host ''
    Write-Host '打包完成！' -ForegroundColor Green
    Get-Item -LiteralPath $singleExe, $portable, $zipOut -ErrorAction SilentlyContinue |
        Select-Object FullName, Length, LastWriteTime | Format-Table -AutoSize
    Write-Host ('单文件版：' + $singleExe)
    Write-Host ('便携目录：' + $portable)
    if (Test-Path -LiteralPath $zipOut) { Write-Host ('便携压缩包：' + $zipOut) }
    Write-Host ('文件校验：' + $sumsOut)
} finally {
    if (-not $KeepBuild) {
        try {
            if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($build)) -eq [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') -and
                [IO.Path]::GetFileName($build) -match '^dafeiyu-build-\d{8}-\d{6}-[0-9a-f]{6}$' -and (Test-Path -LiteralPath $build)) {
                Remove-Item -LiteralPath $build -Recurse -Force
            }
        } catch {
            Write-Warning ('清理临时构建目录失败：' + $build)
        }
    } else {
        Write-Host ('保留构建目录：' + $build)
    }
}
