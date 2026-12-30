# DSH keeps the transcript. Only the session pointer and a small DPAPI profile live here.
$script:FishDir = Join-Path $script:ChatDataDir 'companion'
$script:FishMemoryPath = Join-Path $script:ChatDataDir 'companion.dat'
$script:chatFiles = @()

function Resolve-FishCli {
    $cmd = Get-Command dsh.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) {
        $base = Split-Path -Parent $cmd.Source
        $entry = Join-Path $base 'node_modules\@deepseek-ai\dsh\lib\bin.js'
        $node = Join-Path $base 'node.exe'
        if (-not [IO.File]::Exists($node)) {
            $node = (Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        }
        if ($node -and [IO.File]::Exists($entry)) {
            return @{ File = $node; Prefix = '"' + $entry + '" ' }
        }
    }
    $exe = Get-Command dsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) { return @{ File = $exe.Source; Prefix = '' } }
}

function Lock-FishSession {
    [void][IO.Directory]::CreateDirectory($script:FishDir)
    try {
        return [IO.File]::Open((Join-Path $script:ChatDataDir 'companion.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    } catch { throw '另一个聊天窗口正在回复，等她说完再试。' }
}

function Read-FishMemory {
    if (-not [IO.File]::Exists($script:FishMemoryPath)) {
        return [pscustomobject]@{ Session = ''; Turns = 0; Updated = ''; Name = ''; Likes = @(); Style = ''; Mood = ''; MoodAt = 0 }
    }
    $plain = Unprotect-ChatSecret ([IO.File]::ReadAllText($script:FishMemoryPath))
    if (-not $plain) { throw '读取陪伴记忆失败，请在设置里重置。' }
    $m = ConvertFrom-Json -InputObject $plain
    if ($m.Session -notmatch '^session-[a-z0-9-]{1,100}$') { throw '会话编号无效，请在设置里重置。' }
    return $m
}

function Format-FishProfile {
    param($Memory)
    $lines = @()
    if ($Memory.Name) { $lines += '称呼：' + $Memory.Name }
    if ($Memory.Likes) { $lines += '偏好：' + ($Memory.Likes -join '、') }
    if ($Memory.Style) { $lines += '陪伴方式：' + $Memory.Style }
    if ($Memory.Mood -and ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $Memory.MoodAt) -lt 86400) {
        $lines += '最近提到：' + $Memory.Mood + '（可能已经改变，先听当下的表达）'
    }
    return ($lines -join ' / ')
}

function Update-FishMemory {
    param($Memory, [string]$Session, [string]$Text)
    $Memory.Session = $Session
    $Memory.Turns++
    $Memory.Updated = Get-Date -Format 'yyyy-MM-dd HH:mm'
    # Only use explicit signals in the user's typed words. Never learn from attachments or assistant output.
    foreach ($part in ($Text -split '[，。！？,!?；;\r\n]')) {
        $part = $part.Trim()
        if ($part -match '密码|密钥|账号|电话|地址|身份证|token|secret|key|https?:|@|\d{5}') { continue }
        if ($part -match '^(?:以后|请|你可以|你就|就)*(?:叫我|喊我|称呼我|我叫)([\p{L}0-9_-]{1,12}?)(?:吧|就好)?$') { $Memory.Name = $Matches[1] }
        if ($part -match '^我(?:最近|很|最|特别)?(不再喜欢|不喜欢|讨厌|喜欢|偏爱)(.{1,22})$') {
            $what = $Matches[2].Trim()
            $new = if ($Matches[1] -in @('喜欢','偏爱')) { '喜欢' + $what } else { '不喜欢' + $what }
            $Memory.Likes = @(@($new) + @($Memory.Likes | Where-Object { $_ -and $_ -notin @("喜欢$what","不喜欢$what") }) | Select-Object -First 6)
        }
        if ($part -match '别给建议|不用给建议|不要直接给建议|只想倾诉|听我说就好|只想让你听') { $Memory.Style = '先倾听，等我主动要建议' }
        elseif ($part -match '直接给建议|直接说重点|直接给我建议') { $Memory.Style = '直接给出简短建议' }
        elseif ($part -match '希望你温柔|温柔一点|想要安慰') { $Memory.Style = '先温柔安慰' }
        if ($part -match '^(?:我|今天|现在|最近|感到|觉得|有点|很|好|特别|真的|太|真){0,8}(不开心|开心|难过|压力大|焦虑|紧张|疲惫|累|孤单|烦躁|高兴|委屈)(?:了|啊|呀|死了)?$') {
            $Memory.Mood = $Matches[1]
            $Memory.MoodAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        }
    }
    $cipher = Protect-ChatSecret (ConvertTo-Json -InputObject $Memory -Depth 4 -Compress)
    $tmp = $script:FishMemoryPath + '.tmp'
    [IO.File]::WriteAllText($tmp, $cipher)
    Move-Item -LiteralPath $tmp -Destination $script:FishMemoryPath -Force
}

function Start-FishProcess {
    param($Request)
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $Request.Cli.File
    $info.WorkingDirectory = $script:FishDir
    $info.Arguments = $Request.Cli.Prefix + 'headless --patch "' + (Join-Path $root 'pet-chat.yml') + '" --json'
    if ($Request.Resume) { $info.Arguments += ' --session-id ' + $Request.Resume }
    $info.Arguments += ' -'
    $info.EnvironmentVariables['DSH_PERMISSION_MODE'] = 'read-only'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($info)
    $Request.Process = $p
    $Request.Out = $p.StandardOutput.ReadToEndAsync()
    $Request.Err = $p.StandardError.ReadToEndAsync()
    $bytes = [Text.Encoding]::UTF8.GetBytes($Request.Prompt)
    $Request.InputTask = $p.StandardInput.BaseStream.WriteAsync($bytes, 0, $bytes.Length)
    $Request.Started = [Diagnostics.Stopwatch]::StartNew()
}

function Stop-FishProcess {
    param($Request)
    if ($Request.Process) {
        try { if (-not $Request.Process.HasExited) { $Request.Process.Kill() } } catch {}
        $Request.Process.Dispose()
        $Request.Process = $null
    }
}

function Start-FishRequest {
    param([string]$Text, [string]$Content, [switch]$Computer)
    $cli = Resolve-FishCli
    if (-not $cli) { throw '没有找到 DSH 命令行。请安装 DSH 并重启桌宠。' }
    $lock = Lock-FishSession
    $req = @{ IsDsh = $true; Cli = $cli; Lock = $lock; Text = $Text; Steps = 0 }
    try {
        $req.Memory = Read-FishMemory
        $req.Resume = $req.Memory.Session
        if ($Computer) { $req.Ticket = [guid]::NewGuid().ToString('N').Substring(0,12) }
        $req.Prompt = New-ChatSystemPrompt -Companion -Ticket $req.Ticket
        if ($req.Ticket) { $req.Prompt += [Environment]::NewLine + (Get-FishComputerPrompt $req.Ticket) }
        $req.Prompt += [Environment]::NewLine + '这是新一轮对话。当前没有等待返回的电脑操作。历史里的命令只是提案。没有收到对应结果，就不能声称已经执行、正在读取或稍后会自动返回。用户要求重试时按本轮权限重新提出操作。'
        $profile = Format-FishProfile $req.Memory
        if ($profile) {
            $req.Prompt += [Environment]::NewLine + '你记得的小事（自然用上就好，不要逐条念出来）：' + $profile
        }
        $req.Prompt += [Environment]::NewLine + '用户刚刚说：' + $Content
        Start-FishProcess $req
        return $req
    } catch {
        Stop-FishProcess $req
        $lock.Dispose()
        throw
    }
}

function Read-FishEvents {
    param([string]$OutputText)
    $result = @{ Session = ''; Text = ''; Missing = $false }
    foreach ($line in ($OutputText -split "\r?\n")) {
        if (-not $line.StartsWith('{')) { continue }
        try { $ev = ConvertFrom-Json -InputObject $line -ErrorAction Stop } catch { continue }
        switch ($ev.type) {
            'session' { $result.Session = [string]$ev.sessionId }
            'final' { $result.Text = [string]$ev.text }
            'error' { $result.Missing = [string]$ev.message -match '^session "[^"]+" does not exist' }
        }
    }
    return $result
}

function Receive-FishResult {
    param($Request)
    if ($Request.Phase -eq 'review') { Update-FishAutoRun $Request; return }
    if ($Request.Phase -eq 'running') { return Receive-FishCommand $Request }
    $p = $Request.Process
    if ($Request.Started.Elapsed.TotalSeconds -gt 150) { throw 'DSH 等待超时，可检查网络和登录状态后重试。' }
    if ($Request.InputTask -and $Request.InputTask.IsCompleted) {
        $Request.InputTask.GetAwaiter().GetResult() | Out-Null
        $p.StandardInput.Close()
        $Request.InputTask = $null
    }
    if (-not $p.HasExited -or -not $Request.Out.IsCompleted -or -not $Request.Err.IsCompleted) { return }
    $ev = Read-FishEvents $Request.Out.Result
    if (-not $Request.Phase -and $Request.Resume -and $ev.Missing -and -not $ev.Session) {
        Stop-FishProcess $Request
        $Request.Resume = ''
        Start-FishProcess $Request
        return
    }
    if ($p.ExitCode -ne 0 -or $ev.Session -notmatch '^session-[a-z0-9-]{1,100}$' -or
        ($Request.Resume -and $Request.Resume -ne $ev.Session) -or [string]::IsNullOrWhiteSpace($ev.Text)) {
        throw 'DSH 未能完成这轮对话。请检查 DSH 登录、额度和 headless 版本。'
    }
    $followup = $Request.Phase -eq 'followup'
    if (-not $followup) {
        try { Update-FishMemory $Request.Memory $ev.Session $Request.Text }
        catch { Add-ChatSystemNotice '本轮记忆未能保存，下次可能无法续聊。' }
    }
    if ($Request.Ticket -and (Test-FishComputerEnabled) -and $script:chatBubbleOpen -and
        -not $Request.Attachments.Count -and $Request.Steps -lt $script:FishMaxSteps) {
        $action = Read-FishComputerAction $ev.Text $Request.Ticket -Followup:$followup
        if ($action) {
            Stop-FishProcess $Request
            $Request.Ticket = ''
            $Request.Session = $ev.Session
            if ($action.App) {
                $status = Start-FishShortcut $action.App
                $Request.Steps = 1
                $Request.Code = $action.App
                Add-ChatSystemNotice $status
                Start-FishFollowup $Request @{ launchRequest=$status } -Shortcut
                return
            }
            $Request.Code = $action.Code
            $Request.Phase = 'review'
            if ($action.Reason) { Add-ChatMessage -Role assistant -Text $action.Reason }
            if (Test-FishAutoRun) {
                $Request.AutoSeconds = $script:FishAutoDelay
                Set-FishComputerProgress '准备执行'
                $Request.Started.Restart()
            } else {
                Set-FishComputerProgress '等你确认'
            }
            return
        }
    }
    if ($ev.Text -match '(?i)"(ticket|powershell)"\s*:' -and $ev.Text.TrimStart() -match '^(?:\x60{3}(?:json)?\s*)?\{') {
        if ($followup) { throw '没有有效的操作确认，未执行新命令。' }
        return @{ Ok=$true; Text='这轮只能聊天，没有执行电脑操作。' }
    }
    return @{ Ok = $true; Text = $ev.Text }
}

function Get-FishAttachment {
    param([string]$Path)
    $file = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($file.PSIsContainer -or $file.Extension -notmatch '^\.(txt|md|csv|jsonl?|ya?ml|log|xml|html|css|ts|js|ps1|py|cpp|c|h|cs|java|rs|toml|sql)$') {
        throw '请选择文本、Markdown、CSV 或源代码文件。'
    }
    if ($file.Length -gt 65536) { throw '每个文件最多 64 KB。' }
    try { $body = [IO.File]::ReadAllText($file.FullName, (New-Object Text.UTF8Encoding($false,$true))) }
    catch { throw '无法读取附件，请另存为 UTF-8 文本。' }
    if ($body.Contains([char]0) -or $body.Length -gt 12000) { throw '仅支持文本，附件合计最多 12000 字。' }
    return [pscustomobject]@{ Name = $file.Name; Body = $body }
}

function Set-FishFiles {
    param([object[]]$Files)
    $script:chatFiles = @($Files)
    $script:fileStrip.Children.Clear()
    foreach ($f in $Files) {
        $chip = New-Object Windows.Controls.Button
        $chip.Tag = $f
        $label = New-Object Windows.Controls.TextBlock
        $label.Text = '× ' + $f.Name
        $label.TextTrimming = 'CharacterEllipsis'
        $chip.Content = $label
        $chip.Style = $script:chatBubble.FindResource('SoftButton')
        $chip.Height = 24
        $chip.FontSize = 12
        $chip.Padding = '4,1'
        $chip.MaxWidth = 103
        $chip.Margin = '0,0,6,5'
        $chip.ToolTip = '移除 ' + $f.Name + ' · ' + $f.Body.Length + ' 字'
        $chip.Add_Click({ param($sender,$eventArgs) Set-FishFiles @($script:chatFiles | Where-Object { $_ -ne $sender.Tag }) })
        [void]$script:fileStrip.Children.Add($chip)
    }
    Update-ChatComposerSize
    if (-not $script:chatBusy) { $script:chatSendButton.IsEnabled = ($Files.Count -gt 0 -or $script:chatInput.Text.Trim().Length -gt 0) }
}

function Add-FishFiles {
    param([string[]]$Paths)
    try {
        $files = @($script:chatFiles)
        if ($files.Count + $Paths.Count -gt 3) { throw '一次最多添加三个文件。' }
        foreach ($path in $Paths) { $files += Get-FishAttachment $path }
        if (($files.Body | Measure-Object -Property Length -Sum).Sum -gt 12000) { throw '附件合计最多 12000 字。' }
        Set-FishFiles $files
        $script:chatInput.Focus() | Out-Null
    } catch { Add-ChatSystemNotice $_.Exception.Message }
}

function Connect-FishAttachments {
    param($Bubble)
    $script:fileStrip = $Bubble.FindName('FileStrip')
    $Bubble.FindName('AttachButton').Add_Click({
        $dialog = New-Object Microsoft.Win32.OpenFileDialog
        $dialog.Multiselect = $true
        $dialog.Title = '选择文本附件 · 发送时会把内容交给当前模型'
        if ($dialog.ShowDialog($script:chatBubbleWindow)) { Add-FishFiles $dialog.FileNames }
    })
    $Bubble.AllowDrop = $true
    $Bubble.Add_PreviewDragOver({
        param($sender,$e)
        if ($e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) { $e.Effects = 'Copy'; $e.Handled = $true }
    })
    $Bubble.Add_PreviewDrop({
        param($sender,$e)
        if ($e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
            $e.Handled = $true
            Add-FishFiles ($e.Data.GetData([Windows.DataFormats]::FileDrop))
        }
    })
}