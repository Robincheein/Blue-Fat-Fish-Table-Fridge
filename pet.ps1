param(
    [double]$Scale = 0.75,
    [switch]$OpenChat
)

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

$root = $PSScriptRoot
$assetRoot = Join-Path $root 'assets'
. (Join-Path $root 'chat.ps1')
$timingsPath = Join-Path $assetRoot 'timings.json'
$errorLog = Join-Path $root 'pet-error.log'
$statePath = Join-Path $root 'pet-state.json'

# 启动目标：桌宠只有大肥鱼一种形象，启动 DSH。
if ($env:DAFEIYU_INSTALL_DIR -and (Test-Path -LiteralPath $env:DAFEIYU_INSTALL_DIR)) {
    $launchDir = $env:DAFEIYU_INSTALL_DIR
} else {
    $launchDir = $root
}

# --------------------------------------------------------------- agent status
# DSH：新旧会话投影兼容
# Claude Code：hooks 写的本地状态文件
$dshHome = $env:DSH_HOME
if (-not $dshHome) { $dshHome = Join-Path $env:USERPROFILE '.dsh' }
$dshCacheDir = Join-Path $dshHome 'storages\session_projcache\sessions'
$petStatusDir = Join-Path $env:LOCALAPPDATA 'dafeiyu-pet'
$claudeStatusPath = Join-Path $petStatusDir 'claude-status.json'

$SKINS = @{
    whale = @{
        Name = '大肥鱼'
        W    = [math]::Round(301 * $Scale)
        H    = [math]::Round(288 * $Scale)
        ImgH = [math]::Round(288 * $Scale)
    }
}

# --------------------------------------------------------------- saved state
$script:skin = 'whale'
$saveLeft = $null
$saveTop = $null

if (Test-Path -LiteralPath $statePath) {
    try {
        $st = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($null -ne $st.Left) { $saveLeft = [double]$st.Left }
        if ($null -ne $st.Top) { $saveTop = [double]$st.Top }
    } catch { }
}

$meta0 = $SKINS[$script:skin]

try {
    if (-not (Test-Path -LiteralPath $timingsPath)) {
        throw "找不到素材：$timingsPath"
    }

    $timings = Get-Content -LiteralPath $timingsPath -Raw -Encoding UTF8 | ConvertFrom-Json

    # ---------------------------------------------------------------- window
    $win = New-Object System.Windows.Window
    $win.WindowStyle = [System.Windows.WindowStyle]::None
    $win.AllowsTransparency = $true
    $win.Background = [System.Windows.Media.Brushes]::Transparent
    $win.Topmost = $true
    $win.ShowInTaskbar = $false
    $win.ShowActivated = $false
    $win.ResizeMode = [System.Windows.ResizeMode]::NoResize
    $win.Width = $meta0.W
    $win.Height = $meta0.H
    $win.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
    $win.UseLayoutRounding = $true

    $grid = New-Object System.Windows.Controls.Grid
    $win.Content = $grid
    $script:petRootGrid = $grid

    $petLayer = New-Object System.Windows.Controls.Grid
    $petLayer.Width = $meta0.W
    $petLayer.Height = $meta0.H
    $petLayer.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $petLayer.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
    $script:petLayer = $petLayer
    [void]$grid.Children.Add($petLayer)

    $img = New-Object System.Windows.Controls.Image
    $img.Stretch = [System.Windows.Media.Stretch]::Fill
    $img.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center
    $img.VerticalAlignment = [System.Windows.VerticalAlignment]::Bottom
    $img.Width = $meta0.W
    $img.Height = $meta0.ImgH
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($img, [System.Windows.Media.BitmapScalingMode]::NearestNeighbor)
    [void]$petLayer.Children.Add($img)

    $thoughtImg = New-Object System.Windows.Controls.Image
    $thoughtImg.Stretch = [System.Windows.Media.Stretch]::Fill
    $thoughtImg.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $thoughtImg.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
    $thoughtImg.IsHitTestVisible = $false
    $thoughtImg.Visibility = [System.Windows.Visibility]::Collapsed
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($thoughtImg, [System.Windows.Media.BitmapScalingMode]::NearestNeighbor)
    [void]$petLayer.Children.Add($thoughtImg)

    $codeImg = New-Object System.Windows.Controls.Image
    $codeImg.Stretch = [System.Windows.Media.Stretch]::Fill
    $codeImg.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $codeImg.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
    $codeImg.IsHitTestVisible = $false
    $codeImg.Visibility = [System.Windows.Visibility]::Collapsed
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($codeImg, [System.Windows.Media.BitmapScalingMode]::NearestNeighbor)
    [void]$petLayer.Children.Add($codeImg)

    $script:bob = New-Object System.Windows.Media.TranslateTransform(0, 0)
    $img.RenderTransform = $script:bob

    # ------------------------------------------------------------ status bubble
    $statusBorder = New-Object System.Windows.Controls.Border
    $statusBorder.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromArgb(245, 16, 29, 53))
    $statusBorder.BorderBrush = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromArgb(230, 246, 227, 184))
    $statusBorder.BorderThickness = New-Object System.Windows.Thickness -ArgumentList 2
    $statusBorder.CornerRadius = [System.Windows.CornerRadius]::new(10)
    $statusBorder.Padding = New-Object System.Windows.Thickness -ArgumentList 10, 6, 10, 6

    $statusText = New-Object System.Windows.Controls.TextBlock
    try { $statusText.FontFamily = Get-ChatFont } catch { $statusText.FontFamily = New-Object System.Windows.Media.FontFamily -ArgumentList 'Microsoft YaHei UI' }
    $statusText.FontSize = 14
    $statusText.FontWeight = [System.Windows.FontWeights]::SemiBold
    $statusText.Foreground = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(255, 242, 216))
    $statusText.Text = ''
    $statusText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center

    $statusIcon = New-Object System.Windows.Controls.Image
    $statusIcon.Width = 30
    $statusIcon.Height = 27
    $statusIcon.Stretch = [System.Windows.Media.Stretch]::Uniform
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($statusIcon, [System.Windows.Media.BitmapScalingMode]::NearestNeighbor)
    $statusIconWrap = New-Object System.Windows.Controls.Border
    $statusIconWrap.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(255, 242, 216))
    $statusIconWrap.CornerRadius = [System.Windows.CornerRadius]::new(7)
    $statusIconWrap.Padding = New-Object System.Windows.Thickness -ArgumentList 3, 2, 3, 2
    $statusIconWrap.Margin = New-Object System.Windows.Thickness -ArgumentList 0, 0, 7, 0
    $statusIconWrap.Visibility = [System.Windows.Visibility]::Collapsed
    $statusIconWrap.Child = $statusIcon

    $statusStack = New-Object System.Windows.Controls.StackPanel
    $statusStack.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $statusStack.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [void]$statusStack.Children.Add($statusIconWrap)
    [void]$statusStack.Children.Add($statusText)
    $statusBorder.Child = $statusStack

    $statusPopup = New-Object System.Windows.Controls.Primitives.Popup
    $statusPopup.Child = $statusBorder
    $statusPopup.PlacementTarget = $petLayer
    $statusPopup.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Top
    $statusPopup.VerticalOffset = -4
    $statusPopup.HorizontalOffset = 60
    $statusPopup.AllowsTransparency = $true
    $statusPopup.StaysOpen = $true
    $statusPopup.IsHitTestVisible = $false
    $statusPopup.PopupAnimation = [System.Windows.Controls.Primitives.PopupAnimation]::None

    . (Join-Path $root 'edge.ps1')

    function Clamp-ToScreen {
        $work = [System.Windows.SystemParameters]::WorkArea
        $maxLeft = $work.Right - $win.Width
        $maxTop = $work.Bottom - $win.Height
        if ($win.Left -lt $work.Left) { $win.Left = $work.Left }
        elseif ($win.Left -gt $maxLeft) { $win.Left = $maxLeft }
        if ($win.Top -lt $work.Top) { $win.Top = $work.Top }
        elseif ($win.Top -gt $maxTop) { $win.Top = $maxTop }
    }

    # ------------------------------------------------------------- placement
    $wa = [System.Windows.SystemParameters]::WorkArea
    $win.Left = $wa.Right - $win.Width - 70
    $win.Top = $wa.Bottom - $win.Height - 4

    if ($null -ne $saveLeft) { $win.Left = $saveLeft }
    if ($null -ne $saveTop) { $win.Top = $saveTop }
    Clamp-ToScreen

    function Save-PetState {
        try {
            $baseLeft = $win.Left + $petLayer.Margin.Left
            $baseTop = $win.Top + $petLayer.Margin.Top
            $obj = [ordered]@{
                Left = [math]::Round($baseLeft, 1)
                Top  = [math]::Round($baseTop, 1)
                Skin = 'whale'
                Docked = $script:edgeDocked -and $script:edgeTurn -ne 'out'
                DockSide = $script:edgeSide
            }
            $obj | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
        } catch { }
    }

    function Get-PetBaseRect {
        $meta = $SKINS[$script:skin]
        return [pscustomobject]@{
            Left   = [double]($win.Left + $petLayer.Margin.Left)
            Top    = [double]($win.Top + $petLayer.Margin.Top)
            Width  = [double]$meta.W
            Height = [double]$meta.H
        }
    }

    function Reset-Position {
        Exit-EdgeDock
        if ($script:chatBubbleOpen) {
            try { Hide-ChatBubble } catch { }
        }
        $work = [System.Windows.SystemParameters]::WorkArea
        $win.Left = $work.Right - $win.Width - 70
        $win.Top = $work.Bottom - $win.Height - 4
        Clamp-ToScreen
        Save-PetState
    }

    function Resolve-AgentCommand {
        param([string]$Name, [string[]]$Fallbacks)

        $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd) { return $cmd.Source }

        foreach ($p in $Fallbacks) {
            if ($p -and (Test-Path -LiteralPath $p)) { return $p }
        }
        return $null
    }

    function Get-StartAppAumid {
        param([string]$NamePattern, [string]$IdPattern)

        try {
            $app = Get-StartApps | Where-Object { $_.Name -like $NamePattern -or $_.AppID -like $IdPattern } | Select-Object -First 1
            if ($null -ne $app) { return [string]$app.AppID }
        } catch { }
        return $null
    }

    function Start-Terminal {
        param([string]$cmd, [string]$workDir)

        $wt = Get-Command wt.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $wt) {
            $wtArgs = '-d "' + $workDir + '" powershell.exe -ExecutionPolicy Bypass -NoExit -Command "' + $cmd + '"'
            Start-Process -FilePath $wt.Source -ArgumentList $wtArgs
        } else {
            Start-Process -FilePath 'powershell.exe' -ArgumentList @('-ExecutionPolicy', 'Bypass', '-NoExit', '-Command', "Set-Location '$workDir'; $cmd") -WorkingDirectory $workDir
        }
    }

    function Start-Agent {
        $script:lastInput = $script:sw.ElapsedMilliseconds

        try {
            $workDir = $launchDir
            if (-not (Test-Path -LiteralPath $workDir)) { $workDir = $env:USERPROFILE }

            $dst = Resolve-AgentCommand 'dst' @(
                (Join-Path $env:APPDATA 'npm\dst.cmd'),
                (Join-Path $env:APPDATA 'npm\dst.ps1')
            )
            if ($dst) { Start-Terminal "& '$dst'" $workDir; return }

            if (Test-Path -LiteralPath (Join-Path $dshHome 'profiles\web')) {
                $dsh = Resolve-AgentCommand 'dsh' @(
                    (Join-Path $env:APPDATA 'npm\dsh.cmd'),
                    (Join-Path $env:APPDATA 'npm\dsh.ps1'),
                    (Join-Path $env:ProgramFiles 'nodejs\dsh.cmd')
                )
                if ($dsh) { Start-Terminal "& '$dsh' web" $workDir; return }
            }

            $aumid = Get-StartAppAumid '*DeepSeek*' 'com.deepseek.dsh'
            if ($aumid) { Start-Process -FilePath "shell:AppsFolder\$aumid"; return }

            $dsh = Resolve-AgentCommand 'dsh' @(
                (Join-Path $env:APPDATA 'npm\dsh.cmd'),
                (Join-Path $env:APPDATA 'npm\dsh.ps1'),
                (Join-Path $env:ProgramFiles 'nodejs\dsh.cmd')
            )
            if ($dsh) { Start-Terminal "& '$dsh'" $workDir; return }

            [System.Windows.MessageBox]::Show('没找到 DSH 入口（dst / web / desktop / dsh）。', '大肥鱼桌宠', 'OK', 'Warning') | Out-Null
        } catch {
            [System.Windows.MessageBox]::Show("启动失败：$($_.Exception.Message)", '大肥鱼桌宠', 'OK', 'Warning') | Out-Null
        }
    }

    # --------------------------------------------------------------- animation
    $script:sw = [System.Diagnostics.Stopwatch]::StartNew()
    $script:animKey = ''
    $script:frames = $null
    $script:frame = 0
    $script:deadline = 0
    $script:loop = $true
    $script:after = 'idle'
    $script:lastInput = 0
    $script:nextVariation = 14000
    $script:clickTimes = @()
    $script:pressed = $false
    $script:dragging = $false
    $script:dpi = 1.0
    $script:frameCache = @{}

    $script:agentState = 'idle'
    $script:agentSource = ''
    $script:agentTs = 0
    $script:doneUntil = 0
    $script:doneEventTs = 0
    $script:lastStatusAt = 0
    $script:agentSince = 0
    $script:wakeAt = 0
    $script:awakeUntil = 0
    $script:bestTool = ''
    $script:bestFile = ''
    $script:dockedAgentWasActive = $false
    $script:dockedDoneUntil = 0
    $script:dockedChatWasBusy = $false
    $script:overlayKind = ''
    $script:overlayFrame = 0
    $script:overlayDeadline = 0

    function Load-Bitmap {
        param([string]$path)

        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = New-Object System.Uri($path)
        $bmp.EndInit()
        $bmp.Freeze()
        return $bmp
    }

    $script:overlayFrames = @{}
    $script:overlayDurs = @{}
    foreach ($k in @('thinking', 'working')) {
        $srcKey = 'thinking'
        if ($k -eq 'working') { $srcKey = 'typing' }

        $frames = @()
        foreach ($f in (Get-ChildItem (Join-Path $assetRoot ('status\' + $k)) -Filter '*.png' | Sort-Object Name)) {
            $frames += (Load-Bitmap $f.FullName)
        }
        $script:overlayFrames[$k] = $frames

        $durs = @()
        foreach ($fr in $timings.$srcKey) { $durs += [int]$fr.dur }
        $script:overlayDurs[$k] = $durs
    }

    foreach ($k in @('docs', 'web', 'rice', 'fish', 'waiting')) {
        $script:overlayFrames[$k] = @((Load-Bitmap (Join-Path $assetRoot ('status\' + $k + '.png'))))
        $script:overlayDurs[$k] = @(600000)
    }

    $thoughtImg.Source = $script:overlayFrames['thinking'][0]
    $thoughtImg.Width = [math]::Round(105 * $Scale)
    $thoughtImg.Height = [math]::Round(95 * $Scale)
    $thoughtImg.Margin = New-Object System.Windows.Thickness -ArgumentList @([math]::Round(195 * $Scale), [math]::Round(8 * $Scale), 0, 0)

    $codeImg.Source = $script:overlayFrames['working'][0]
    $codeImg.Width = [math]::Round(105 * $Scale)
    $codeImg.Height = [math]::Round(70 * $Scale)
    $codeImg.Margin = New-Object System.Windows.Thickness -ArgumentList @([math]::Round(195 * $Scale), [math]::Round(5 * $Scale), 0, 0)

    function Get-AnimationFrames {
        param([string]$key)

        $cacheKey = $script:skin + '/' + $key
        if ($script:frameCache.ContainsKey($cacheKey)) {
            return $script:frameCache[$cacheKey]
        }

        $list = New-Object System.Collections.ArrayList
        $entries = $timings.$key
        if ($null -eq $entries) { $key = 'idle'; $entries = $timings.'idle' }
        foreach ($f in $entries) {
            $path = Join-Path (Join-Path $assetRoot $key) $f.file
            [void]$list.Add([pscustomobject]@{ Img = (Load-Bitmap $path); Dur = [int]$f.dur })
        }

        $script:frameCache[$cacheKey] = $list
        return $list
    }

    function Set-Animation {
        param(
            [string]$key,
            [bool]$loop = $true,
            [string]$after = 'idle'
        )

        $frames = Get-AnimationFrames $key
        $script:actionStartedAt = $script:sw.ElapsedMilliseconds
        $script:animKey = $key
        $script:frames = $frames
        $script:frame = 0
        $script:loop = $loop
        $script:after = $after
        $img.Source = $frames[0].Img
        $script:deadline = $script:sw.ElapsedMilliseconds + $frames[0].Dur

        if ($key -eq 'idle' -and $loop) {
            $script:nextVariation = $script:sw.ElapsedMilliseconds + (Get-Random -Minimum 14000 -Maximum 34000)
        }
    }

    function Wake-Pet {
        Exit-EdgeDock
        $script:manualSleep = $false
        $script:lastInput = $script:sw.ElapsedMilliseconds
        if ($script:animKey -in @('sleeping','doze','eyes-closed')) {
            Set-Animation 'waking' $false 'idle'
        }
    }

    function Update-Animation {
        $now = $script:sw.ElapsedMilliseconds
        if ($script:edgeDocked) {
            Update-EdgeDock $now
            if ($script:edgeTurn) { return }
        }

        $script:bob.X = 0
        $script:bob.Y = 0

        if ($null -eq $script:frames) { return }

        if ($now -ge $script:deadline) {
            $script:frame++
            if ($script:frame -ge $script:frames.Count) {
                if ($script:loop) {
                    $script:frame = 0
                } else {
                    Set-Animation $script:after $true
                    return
                }
            }
            $f = $script:frames[$script:frame]
            $img.Source = $f.Img
            $script:deadline = $now + $f.Dur
        }

        $now = $script:sw.ElapsedMilliseconds

        if ($script:edgeDocked -or $script:chatBusy -or $script:dragging) { return }
        if ($script:agentState -eq 'idle' -and
            $script:animKey -eq 'idle' -and $script:loop -and $now -ge $script:nextVariation) {
            $pick = @('idle-look', 'idle-spout', 'swim', 'music') | Get-Random
            Set-Animation $pick $false 'idle'
            $script:nextVariation = $now + (Get-Random -Minimum 16000 -Maximum 38000)
            return
        }

        if ($script:agentState -eq 'idle' -and
            $script:animKey -ne 'sleeping' -and $script:animKey -ne 'waking' -and
            (($now - $script:lastInput) -gt 180000)) {
            Set-Animation 'sleeping' $true
        }
    }

    function React-Click {
        param([double]$localX, [int]$clickCount)

        $now = $script:sw.ElapsedMilliseconds
        $script:lastInput = $now

        $script:clickTimes = @($script:clickTimes | Where-Object { ($now - $_) -lt 1600 })
        $script:clickTimes += $now

        if ($script:clickTimes.Count -ge 3) {
            $script:clickTimes = @()
            Set-Animation 'tickle' $false 'idle'
            return
        }

        if ($clickCount -ge 2) {
            Set-Animation 'smile-hearts' $false 'idle'
            return
        }

        if ($localX -lt ($SKINS[$script:skin].W * 0.5)) {
            Set-Animation 'poke-left' $false 'idle'
        } else {
            Set-Animation 'poke-right' $false 'idle'
        }
    }

    # ------------------------------------------------------------ agent status
    function Set-StatusBubble {
        param([string]$text, [string]$iconKind = '')

        if ($null -eq $text -or $text -eq '' -or -not $script:edgeDocked) {
            $statusPopup.IsOpen = $false
            return
        }
        $statusIconWrap.Visibility = [System.Windows.Visibility]::Collapsed
        if ($iconKind -and $script:overlayFrames.ContainsKey($iconKind)) {
            $frames = $script:overlayFrames[$iconKind]
            if ($frames -and $frames.Count -gt 0) {
                $pick = 0
                if ($iconKind -eq 'thinking' -and $frames.Count -gt 5) { $pick = 5 }
                $statusIcon.Source = $frames[$pick]
                $statusIconWrap.Visibility = [System.Windows.Visibility]::Visible
            }
        }
        $statusText.Text = $text
        $statusPopup.IsOpen = $true
    }

    function Set-AgentOverlay {
        param([string]$kind)

        if ($kind -eq $script:overlayKind) { return }

        $thoughtImg.Visibility = [System.Windows.Visibility]::Collapsed
        $codeImg.Visibility = [System.Windows.Visibility]::Collapsed
        $script:overlayKind = ''


        $src = $null
        if ($kind -ne '' -and $script:animKey -eq 'sleeping') {
            Wake-Pet
        }

        if ($kind -eq 'working') {
            $codeImg.Source = $script:overlayFrames['working'][0]
            $codeImg.Visibility = [System.Windows.Visibility]::Visible
            $src = $script:overlayFrames['working']
        } elseif ($script:overlayFrames.ContainsKey($kind)) {
            $thoughtImg.Source = $script:overlayFrames[$kind][0]
            $thoughtImg.Visibility = [System.Windows.Visibility]::Visible
            $src = $script:overlayFrames[$kind]
        }

        if ($null -ne $src) {
            $script:overlayKind = $kind
            $script:overlayFrame = 0
            $script:overlayDeadline = 0
        }
    }

    function Update-OverlayAnimation {

        $kind = $script:overlayKind
        if ($kind -ne 'thinking' -and $kind -ne 'working') { return }

        $frames = $script:overlayFrames[$kind]
        $durs = $script:overlayDurs[$kind]
        if ($null -eq $frames -or $frames.Count -eq 0) { return }
        if ($frames.Count -le 1) { return }

        $now = $script:sw.ElapsedMilliseconds
        if ($now -lt $script:overlayDeadline) { return }

        $script:overlayFrame++
        if ($script:overlayFrame -ge $frames.Count) { $script:overlayFrame = 0 }

        if ($kind -eq 'working') { $codeImg.Source = $frames[$script:overlayFrame] }
        else { $thoughtImg.Source = $frames[$script:overlayFrame] }

        $d = 200
        if ($script:overlayFrame -lt $durs.Count) { $d = $durs[$script:overlayFrame] }
        $script:overlayDeadline = $now + $d
    }

    . (Join-Path $root 'dsh-status.ps1')

    function Get-ClaudeStatus {
        if (-not (Test-Path -LiteralPath $claudeStatusPath)) { return $null }

        try {
            $j = Get-Content -LiteralPath $claudeStatusPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $ts = [double]$j.ts
            $age = ([DateTimeOffset]::Now.ToUnixTimeMilliseconds() - $ts) / 1000.0
            if ($age -gt 3600) { return $null }

            $state = [string]$j.state
            if ($state -eq 'thinking' -or $state -eq 'working' -or $state -eq 'done' -or $state -eq 'idle' -or $state -eq 'waiting') {
                return @{ state = $state; ts = $ts; source = 'claude'; tool = [string]$j.tool; file = [string]$j.file }
            }
            return $null
        } catch {
            return $null
        }
    }

    function Get-ActivityKind {
        param([string]$state, [string]$tool, [string]$file)

        if ($state -eq 'thinking') { return 'thinking' }
        if ($state -ne 'working') { return '' }

        $all = ($tool + ' ' + $file).ToLowerInvariant()
        if ($all -match 'web_fetch|web_search|webfetch|websearch|fetch|http://|https://') { return 'web' }
        if ($all -match '\.(md|mdx|markdown|txt|rst|docx?|pdf)') { return 'docs' }
        return 'working'
    }

    function Get-BestAgentStatus {
        $best = $null
        foreach ($s in @((Get-DshStatus), (Get-ClaudeStatus))) {
            if ($null -eq $s) { continue }
            $active = $s.state -in @('thinking','working','waiting')
            $previousActive = $best.state -in @('thinking','working','waiting')
            if (-not $best -or ($active -and -not $previousActive) -or
                ($active -eq $previousActive -and $s.ts -gt $best.ts)) { $best = $s }
        }
        return $best
    }

    function Update-DockedStatusBubble {
        if (-not $script:edgeDocked) {
            $statusPopup.IsOpen = $false
            return
        }
        if ($script:manualSleep -or $script:dragging) {
            $script:dockedAgentWasActive = $false
            $script:dockedDoneUntil = 0
            $script:dockedChatWasBusy = $false
            Set-StatusBubble ''
            return
        }

        $now = $script:sw.ElapsedMilliseconds
        if ($script:chatBusy) {
            $script:dockedChatWasBusy = $true
            $script:dockedAgentWasActive = $false
            $script:dockedDoneUntil = 0
            Set-StatusBubble '…' 'thinking'
            return
        }
        if ($script:dockedChatWasBusy) {
            $script:dockedChatWasBusy = $false
            $script:dockedDoneUntil = $now + 2800
            Set-StatusBubble '✓ 完成'
            return
        }

        $best = Get-BestAgentStatus
        $active = $null -ne $best -and $best.state -in @('thinking','working','waiting')
        if ($active) {
            $script:dockedAgentWasActive = $true
            $script:dockedDoneUntil = 0
            if ($best.state -eq 'waiting') {
                Set-StatusBubble '？' 'waiting'
            } elseif ($best.state -eq 'working') {
                Set-StatusBubble '…' 'working'
            } else {
                Set-StatusBubble '…' 'thinking'
            }
            return
        }
        if ($null -ne $best -and $best.state -eq 'done') {
            $script:dockedAgentWasActive = $false
            $script:dockedDoneUntil = $now + 2800
            Set-StatusBubble '✓ 完成'
            return
        }
        if ($script:dockedAgentWasActive) {
            $script:dockedAgentWasActive = $false
            $script:dockedDoneUntil = $now + 2800
            Set-StatusBubble '✓ 完成'
            return
        }
        if ($script:dockedDoneUntil -gt $now) {
            Set-StatusBubble '✓ 完成'
            return
        }
        $script:dockedDoneUntil = 0
        Set-StatusBubble ''
    }

    function Update-AgentStatus {
        if ($script:edgeDocked) {
            Update-DockedStatusBubble
            return
        }
        if ($script:manualSleep -or $script:dragging -or $script:chatBusy) { return }
        $now = $script:sw.ElapsedMilliseconds
        if (($now - $script:lastStatusAt) -lt 800) { return }
        $script:lastStatusAt = $now

        $best = Get-BestAgentStatus

        $state = 'idle'
        $source = ''
        $script:bestTool = ''
        $script:bestFile = ''
        if ($null -ne $best) {
            $state = [string]$best.state
            $source = [string]$best.source
            $script:bestTool = [string]$best.tool
            $script:bestFile = [string]$best.file
        }

        $previous = $script:agentState

        if ($previous -eq 'done' -and $state -in @('idle','done') -and $now -lt $script:doneUntil) {
            $state = 'done'
        }

        if ($state -eq 'done' -and $previous -ne 'done' -and $null -ne $best -and $best.ts -le $script:doneEventTs) {
            $state = 'idle'
        }

        if ($state -eq 'idle' -and ($previous -eq 'thinking' -or $previous -eq 'working' -or $previous -eq 'waiting')) {
            $state = 'done'
        }

        if ($state -in @('thinking','working','waiting')) {
            $script:lastInput = $now
            if ($script:animKey -eq 'sleeping') { Set-Animation 'idle' $true }
        }
        if ($state -ne $previous) {
            $script:agentState = $state
            $script:agentSource = $source
            if ($state -eq 'thinking' -and $previous -ne 'thinking') {
                $script:agentSince = $now
                $script:wakeAt = 0
                $script:awakeUntil = 0
            }
            if ($state -ne 'thinking') {
                $script:wakeAt = 0
                $script:awakeUntil = 0
            }

            if ($state -eq 'thinking' -or $state -eq 'working') {
                $script:doneUntil = 0
                Set-StatusBubble '…'
                Set-AgentOverlay $state
                if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                    Set-Animation 'idle' $true
                }
                $script:lastInput = $now
            } elseif ($state -eq 'done') {
                Set-StatusBubble '✓ 完成'
                Set-AgentOverlay ''
                $script:doneUntil = $now + 3200
                if ($null -ne $best) { $script:doneEventTs = $best.ts } else { $script:doneEventTs = $now }
                if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                    $doneAnim = @('happy', 'thumbs-up') | Get-Random
                    Set-Animation $doneAnim $false 'idle'
                }
            } else {
                Set-StatusBubble ''
                Set-AgentOverlay ''
                $script:doneUntil = 0
                if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                    Set-Animation 'idle' $true
                }
            }
        }

        if ($script:agentState -eq 'done' -and $script:doneUntil -gt 0 -and $now -gt $script:doneUntil) {
            $script:agentState = 'idle'
            $script:doneUntil = 0
            Set-StatusBubble ''
            Set-AgentOverlay ''
            if ($script:animKey -in @('idle', 'happy')) {
                Set-Animation 'idle' $true
            }
        }

        $kind = ''
        if ($script:agentState -eq 'waiting') {
            $kind = 'waiting'
        } elseif ($script:agentState -eq 'thinking') {
            $thinkMs = $now - $script:agentSince
            $longKind = ''
            if ($thinkMs -gt 90000) { $longKind = 'fish' }
            elseif ($thinkMs -gt 45000) { $longKind = 'rice' }

            if ($longKind -ne '') {
                if ($now -lt $script:awakeUntil) {
                    $kind = 'thinking'
                } else {
                    if ($script:wakeAt -le 0) {
                        $script:wakeAt = $now + (Get-Random -Minimum 12000 -Maximum 28000)
                    }
                    if ($now -ge $script:wakeAt) {
                        Set-Animation 'wakeup' $false 'idle'
                        $script:awakeUntil = $now + (Get-Random -Minimum 7000 -Maximum 14000)
                        $script:wakeAt = 0
                        $kind = 'thinking'
                    } else {
                        $kind = $longKind
                    }
                }
            } else {
                $kind = 'thinking'
            }
        } elseif ($script:agentState -eq 'working') {
            $kind = Get-ActivityKind 'working' $script:bestTool $script:bestFile
        }

        if ($kind -eq 'working') {
            Set-AgentOverlay ''
            if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                if ($script:animKey -ne 'typing') { Set-Animation 'typing' $true }
            }
        } elseif ($kind -eq 'docs') {
            Set-AgentOverlay 'docs'
            if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                if ($script:animKey -ne 'typing-homework') { Set-Animation 'typing-homework' $true }
            }
        } elseif ($kind -eq 'rice' -or $kind -eq 'fish') {
            Set-AgentOverlay $kind
            if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework')) {
                Set-Animation 'eyes-close' $false 'doze'
            }
        } elseif ($kind -eq 'waiting') {
            Set-AgentOverlay 'waiting'
            if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                if ($script:animKey -ne 'idle') { Set-Animation 'idle' $true }
            }
        } elseif ($kind -ne '') {
            Set-AgentOverlay $kind
            if ($script:animKey -in @('idle', 'thinking', 'typing', 'typing-homework', 'eyes-close', 'eyes-closed', 'wakeup', 'doze', 'waiting')) {
                if ($script:animKey -ne 'idle') { Set-Animation 'idle' $true }
            }
        } else {
            Set-AgentOverlay ''
        }

    }

    # ------------------------------------------------------------------ input
    $win.Add_MouseEnter({
            param($s, $e)
            if (-not $script:edgeDocked) { Wake-Pet }
        })

    $win.Add_MouseLeftButtonDown({
            param($s, $e)
            $pos = $e.GetPosition($win)
            $petWidth = [double]$SKINS[$script:skin].W
            $petHeight = [double]$SKINS[$script:skin].H
            $petLeft = $petLayer.Margin.Left
            $petTop = $petLayer.Margin.Top
            if ($pos.X -lt $petLeft -or $pos.X -gt ($petLeft + $petWidth) -or
                $pos.Y -lt $petTop -or $pos.Y -gt ($petTop + $petHeight)) {
                return
            }

            if (-not $script:edgeDocked) { $script:lastInput = $script:sw.ElapsedMilliseconds }

            if (-not $script:edgeDocked -and $script:animKey -in @('sleeping','doze','eyes-closed')) {
                Wake-Pet
                return
            }

            $script:pressX = $pos.X - $petLeft
            $script:pressCount = $e.ClickCount
            $script:pressed = $true
            $script:dragging = $false
            $script:startCursor = [System.Windows.Forms.Cursor]::Position
            $script:startLeft = $win.Left
            $script:startTop = $win.Top
            if (-not $win.CaptureMouse()) { $script:pressed = $false }
        })

    $win.Add_MouseMove({
            param($s, $e)
            if (-not $script:pressed) { return }
            if ([System.Windows.Input.Mouse]::LeftButton -ne [System.Windows.Input.MouseButtonState]::Pressed) { return }

            [void](Move-PetDrag ([Windows.Forms.Cursor]::Position))
        })

    $win.Add_MouseLeftButtonUp({
            param($s, $e)
            if ($script:pressed) { Complete-PetDrag ([Windows.Forms.Cursor]::Position) }
        })

    $win.Add_LostMouseCapture({
        if (-not $script:pressed) { return }
        $script:pressed = $false
        $script:dragShift.X = 0
        if ($script:dragging) {
            $script:dragging = $false
            Clamp-ToScreen
            Set-Animation 'idle' $true
        }
    })

    # ------------------------------------------------------------ context menu
    $menu = New-Object System.Windows.Controls.ContextMenu

    $miLaunch = New-Object System.Windows.Controls.MenuItem
    $miLaunch.Header = '启动 DSH'
    $miLaunch.Add_Click({ param($s, $e) Start-Agent })
    $menu.Items.Add($miLaunch) | Out-Null

    $miChat = New-Object System.Windows.Controls.MenuItem
    $miChat.Header = '和大肥鱼聊天'
    $miChat.Add_Click({
            param($s, $e)
            try { Show-ChatWindow }
            catch {
                Write-ChatLog ('打开聊天窗失败: ' + $_.Exception.Message)
                [System.Windows.MessageBox]::Show("聊天窗没打开：$($_.Exception.Message)", '大肥鱼桌宠', 'OK', 'Warning') | Out-Null
            }
        })
    $menu.Items.Add($miChat) | Out-Null

    $miPet = New-Object System.Windows.Controls.MenuItem
    $miPet.Header = '摸摸头'
    $miPet.Add_Click({
            param($s, $e)
            Exit-EdgeDock
            $script:lastInput = $script:sw.ElapsedMilliseconds
            Set-Animation 'tickle' $false 'idle'
        })
    $menu.Items.Add($miPet) | Out-Null

    $miHappy = New-Object System.Windows.Controls.MenuItem
    $miHappy.Header = '开心一下'
    $miHappy.Add_Click({ param($s, $e) Exit-EdgeDock; $script:lastInput = $script:sw.ElapsedMilliseconds; Set-Animation 'happy' $false 'idle' })
    $menu.Items.Add($miHappy) | Out-Null

    $miSleep = New-Object System.Windows.Controls.MenuItem
    $miSleep.Header = '睡一会儿'
    $miSleep.Add_Click({ param($s, $e) $script:manualSleep = $true; if (-not $script:edgeDocked) { Set-Animation 'sleeping' $true }; Set-AgentOverlay '' })
    $menu.Items.Add($miSleep) | Out-Null

    $miWake = New-Object System.Windows.Controls.MenuItem
    $miWake.Header = '叫醒她'
    $menu.Add_Opened({
        $miWake.Header = if ($script:edgeDocked) { '回到桌面' } else { '叫醒她' }
    })
    $miWake.Add_Click({ param($s, $e) if ($script:edgeDocked) { Exit-EdgeDock -Animate } else { Wake-Pet } })
    $menu.Items.Add($miWake) | Out-Null

    $menu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null

    $miReset = New-Object System.Windows.Controls.MenuItem
    $miReset.Header = '回到右下角'
    $miReset.Add_Click({ param($s, $e) Reset-Position })
    $menu.Items.Add($miReset) | Out-Null

    $miSettings = New-Object System.Windows.Controls.MenuItem
    $miSettings.Header = '设置…'
    $miSettings.Add_Click({
            param($s, $e)
            try { Show-ChatSettingsWindow }
            catch {
                Write-ChatLog ('打开设置窗失败: ' + $_.Exception.Message)
                [System.Windows.MessageBox]::Show("设置窗没打开：$($_.Exception.Message)", '大肥鱼桌宠', 'OK', 'Warning') | Out-Null
            }
        })
    $menu.Items.Add($miSettings) | Out-Null

    $menu.Items.Add((New-Object System.Windows.Controls.Separator)) | Out-Null

    $miQuit = New-Object System.Windows.Controls.MenuItem
    $miQuit.Header = '退出'
    $miQuit.Add_Click({ param($s, $e) Save-PetState; $win.Close() })
    $menu.Items.Add($miQuit) | Out-Null

    $petLayer.ContextMenu = $menu

    # ------------------------------------------------------------------- timer
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(30)
    $timer.Add_Tick({ param($s, $e) Update-Animation })

    $statusTimer = New-Object System.Windows.Threading.DispatcherTimer
    $statusTimer.Interval = [TimeSpan]::FromMilliseconds(1000)
    $statusTimer.Add_Tick({ param($s, $e) Update-AgentStatus })

    $overlayTimer = New-Object System.Windows.Threading.DispatcherTimer
    $overlayTimer.Interval = [TimeSpan]::FromMilliseconds(80)
    $overlayTimer.Add_Tick({ param($s, $e) Update-OverlayAnimation })

    $win.Add_Loaded({
            param($s, $e)
            try {
                $script:dpi = [double][System.Windows.Media.VisualTreeHelper]::GetDpi($win).DpiScaleX
            } catch {
                $script:dpi = 1.0
            }
            Clamp-ToScreen
            if ($st.Docked) { Enter-EdgeDock $st.DockSide -Restore }
            $timer.Start()
            $statusTimer.Start()
            $overlayTimer.Start()
            Update-AgentStatus
        })

    $win.Add_Closing({
            param($s, $e)
            Save-PetState
            $timer.Stop()
            $statusTimer.Stop()
            $overlayTimer.Stop()
            Stop-ChatOnExit
        })

    Set-Animation 'idle' $true
    if ($OpenChat) {
        $win.Add_Loaded({ Show-ChatWindow })
    }
    # --------------------------------------------------------------------- run
    $app = New-Object System.Windows.Application
    $app.ShutdownMode = [System.Windows.ShutdownMode]::OnMainWindowClose
    [void]$app.Run($win)
} catch {
    $_ | Out-String | Set-Content -LiteralPath $errorLog -Encoding UTF8
    throw
}
