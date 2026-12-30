# In-memory DSH events, real WPF control handlers and harmless current-user PowerShell.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$assetRoot = Join-Path $root 'assets'
Add-Type -AssemblyName PresentationFramework
. (Join-Path $root 'chat.ps1')
function Assert-Computer($OK,$Name) {
    if (-not $OK) { throw "FAIL $Name" }
    Write-Host "PASS $Name"
}
function Click-Control($Id) {
    $b.FindName($Id).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
}
function Add-ChatSystemNotice($Text) { $script:notice = $Text }
function Add-ChatMessage($Role,$Text) { $script:localText = $Text }
function Update-FishMemory { $script:updates++ }
function Get-ChatPersona { return '测试' }
function Start-FishProcess($Request) { $script:sentPrompt = $Request.Prompt }
function Set-NextAnswer($Answer) {
    $ev = ConvertTo-Json -Compress -InputObject @{ type='final'; text=$Answer }
    $proc = [pscustomobject]@{HasExited=$true;ExitCode=0}
    $proc | Add-Member ScriptMethod Dispose {}
    $script:chatRequest.Process = $proc
    $script:chatRequest.Started = [Diagnostics.Stopwatch]::StartNew()
    $script:chatRequest.Out = @{IsCompleted=$true; Result=('{"type":"session","sessionId":"session-test"}' + [Environment]::NewLine + $ev)}
    $script:chatRequest.Err = @{IsCompleted=$true}
}
function Start-FishShortcut($Name) { $script:launched = $Name; return 'mock' }
function New-Answer($Answer) {
    $script:sentPrompt = ''
    $script:chatRequest = @{
        IsDsh=$true; Ticket='abc'; Lock=[IO.MemoryStream]::new(); Steps=0; Text='查一下结果'
    }
    Set-NextAnswer $Answer
}
function Wait-CommandResult {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Milliseconds 25
        if ($watch.Elapsed.TotalSeconds -gt 12) { throw 'command did not complete' }
        $result = Receive-FishResult $script:chatRequest
    } while ($null -eq $result -and $script:chatRequest.Phase -eq 'running')
    return $result
}
$b = [Windows.Markup.XamlReader]::Parse($script:ChatXaml)
$script:chatBubble = $b
$script:chatInput = $b.FindName('ChatInput')
$script:chatSettings = New-ChatDefaultSettings
$script:chatBubbleOpen = $true
$script:floatThinking = $b.FindName('FloatThinking')
$script:chatBubbleWindow = [Windows.Window]::new()
$script:floatReplies = $b.FindName('FloatReplies')
$script:floatScroll = $b.FindName('FloatScroll')
function Update-ChatBubblePosition {}
Connect-FishComputer $b
$script:chatSettingsWindow = [Windows.Markup.XamlReader]::Parse($script:ChatSettingsXaml)
$toggle = $script:chatSettingsWindow.FindName('ComputerToggle')
Assert-Computer ($toggle -and -not $b.FindName('ComputerToggle')) 'control is only in settings'
$autoToggle = $script:chatSettingsWindow.FindName('AutoRunToggle')
$autoToggle.IsChecked = $true
Assert-Computer (-not (Get-ChatSettingsFormValues).AutoRunCommands) 'disabled computer cannot grant automatic execution'
$toggle.IsChecked = $true
$script:chatSettingsWindow.FindName('UseDsh').IsChecked = $false
Assert-Computer (-not (Get-ChatSettingsFormValues).ComputerEnabled -and -not (Get-ChatSettingsFormValues).AutoRunCommands) 'API form cannot enable commands'
$script:chatSettingsWindow.FindName('UseDsh').IsChecked = $true
Assert-Computer ((Get-ChatSettingsFormValues).ComputerEnabled -and -not (Test-FishComputerEnabled)) 'unsaved changes do not affect chat'
Assert-Computer ((Get-ChatSettingsFormValues).AutoRunCommands -and -not (Test-FishAutoRun)) 'automatic preference only applies on save'
$shortcut = '{"ticket":"abc","open":"calculator"}'
New-Answer $shortcut
[void](Receive-FishResult $script:chatRequest)
Assert-Computer (-not $script:launched) 'disabled by default'
$script:chatSettings.ComputerEnabled = (Get-ChatSettingsFormValues).ComputerEnabled
Update-FishComputerIndicator
Assert-Computer ($b.FindName('ComputerIndicator').Visibility -eq 'Visible') 'saved permission shown in floating view'
$script:chatSettings.Provider = 'api'
Assert-Computer (-not (Test-FishComputerEnabled)) 'API cannot use DSH permission'
$script:chatSettings.Provider = 'dsh'
New-Answer $shortcut
$script:chatRequest.Attachments = @('example')
[void](Receive-FishResult $script:chatRequest)
Assert-Computer (-not $script:launched) 'attachments never launch apps'
New-Answer $shortcut
[void](Receive-FishResult $script:chatRequest)
Assert-Computer ($script:launched -eq 'calculator' -and $script:chatRequest.Phase -eq 'followup' -and
    -not $script:chatRequest.Ticket -and $script:sentPrompt.Contains('launchRequest')) 'shortcut sends launch status without granting another action'
foreach ($bad in @('{"ticket":"old","open":"notepad"}',
    '{"ticket":"old","powershell":"Get-Date","reason":"读表"}',
    '{"ticket":"abc","powershell":"Get-Date","reason":null}',
    '{"ticket":"abc","powershell":"Get-Date","reason":42}',
    '{"ticket":"abc","powershell":"Get-Date","other":"unexpected"}',
    '{"ticket":"abc","powershell":"Get-Date","reason":"读表","other":"unexpected"}',
    ('{"ticket":"abc","powershell":"Get-Date","reason":"' + ('x' * 181) + '"}'),
    '{"ticket":"abc","open":"custom.exe"}',
    '{"ticket":"abc","open":"notepad","powershell":"123"}','{"ticket":"abc","powershell":"x\u202Ey"}')) {
    $blocked = $false
    try { Read-FishComputerAction $bad 'abc' } catch { $blocked = $true }
    Assert-Computer $blocked 'invalid or stale proposal rejected'
}
Assert-Computer ($null -eq (Read-FishComputerAction '["hello"]' 'abc')) 'ordinary reply remains chat'
$code = 'Write-Output "鱼 $([math]::Pow(2,5)) D:\test\"'
$answer = ConvertTo-Json -InputObject @{ticket='abc';powershell=$code} -Compress
try {
    New-Answer '{"ticket":"abc","powershell":"Write-Output 42","reason":"先核对 Excel 的工作表。"}'
    [void](Receive-FishResult $script:chatRequest)
    Assert-Computer ($script:chatRequest.Phase -eq 'review' -and -not $script:chatRequest.Process -and
        $b.FindName('ComputerCode').Text -ceq 'Write-Output 42' -and $script:localText -eq '先核对 Excel 的工作表。') 'initial proposal accepts display-only reason and still waits for approval'
    Click-Control DeclineComputer
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    Assert-Computer ($script:chatRequest.Phase -eq 'review' -and -not $script:chatRequest.Process -and
        $b.FindName('ComputerCode').Text -ceq $code -and $b.FindName('RunLocal') -and $b.FindName('RunComputer')) 'exact command and separate local and continue actions'
    Click-Control DeclineComputer
    Assert-Computer (-not $script:chatRequest -and $script:notice -match '没有执行') 'reject cancels the pending command'
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    Click-Control RunLocal
    $pid1 = $script:chatRequest.Process.Id
    Click-Control RunLocal
    Assert-Computer ($pid1 -and $script:chatRequest.Process.Id -eq $pid1) 'one approval starts only one process'
    $result = Wait-CommandResult
    Assert-Computer ($result.Local.Contains('鱼 32 D:\test\') -and -not $script:sentPrompt) 'UTF-8 quoting survives and output stays local'
    $probe = Join-Path $env:TEMP ('fish-command-' + [guid]::NewGuid().ToString('N'))
    try {
        $create = "[void][IO.Directory]::CreateDirectory('" + $probe.Replace("'","''") + "')"
        New-Answer (ConvertTo-Json -InputObject @{ticket='abc';powershell=$create} -Compress)
        [void](Receive-FishResult $script:chatRequest)
        Assert-Computer (-not [IO.Directory]::Exists($probe)) 'no change until approved'
        Click-Control RunLocal
        $result = Wait-CommandResult
        Assert-Computer ([IO.Directory]::Exists($probe) -and $result.Local -match '退出码 0') 'approved command creates a temporary folder'
    } finally {
        if ([IO.Directory]::Exists($probe)) { [IO.Directory]::Delete($probe) }
    }
    New-Answer '{"ticket":"abc","powershell":"Start-Sleep -Seconds 25"}'
    [void](Receive-FishResult $script:chatRequest)
    Click-Control RunLocal
    $active = [Diagnostics.Process]::GetProcessById($script:chatRequest.Process.Id)
    try {
        Stop-ChatRequest
        Assert-Computer ($active.WaitForExit(3000) -and -not $script:chatRequest) 'stop terminates the running PowerShell process'
    } finally { $active.Dispose() }
    $before = $script:updates
    $longCode = "'开头' + ('x' * 18000) + '最后一行'; [Console]::Error.WriteLine('失败信息'); exit 7"
    New-Answer (ConvertTo-Json -InputObject @{ticket='abc';powershell=$longCode} -Compress)
    [void](Receive-FishResult $script:chatRequest)
    Click-Control RunComputer
    Wait-CommandResult
    $req = $script:chatRequest
    $data = ConvertFrom-Json -InputObject ($script:sentPrompt.Split([char]10)[-1])
    Assert-Computer ($req.Phase -eq 'followup' -and $req.Resume -eq 'session-test' -and
        $data.originalRequest -eq $req.Text -and $data.command -eq $longCode) 'continues original task in same session'
    Assert-Computer ($data.result.exitCode -eq 7 -and $data.result.stderr -match '失败信息' -and
        $data.result.stdout -match '开头' -and $data.result.stdout -match '最后一行' -and
        $data.result.stdout -match '输出已截断' -and ($data.result.stdout.Length + $data.result.stderr.Length) -le 3000) 'keeps stdout head and tail, stderr and failure exit code'
    $ticket = $req.Ticket
    Assert-Computer ($ticket -and $ticket -ne 'abc' -and -not $req.Share) 'next action has fresh ticket and needs consent'
    $blocked = $false
    try { Read-FishComputerAction ('{"ticket":"'+$ticket+'","open":"notepad"}') $ticket -Followup } catch { $blocked=$true }
    Assert-Computer $blocked 'followup cannot automatically open a shortcut'
    Set-NextAnswer (ConvertTo-Json -InputObject @{ticket=$ticket; powershell='Write-Output (13 + 29)'; reason='还要确认结果'} -Compress)
    [void](Receive-FishResult $req)
    Assert-Computer ($req.Phase -eq 'review' -and -not $req.Process -and $req.Steps -eq 1 -and
        $script:localText -eq '还要确认结果' -and $b.FindName('ComputerCaption').Text -match '第 2 步') 'new step waits for approval with reason'
    Click-Control RunComputer
    Wait-CommandResult
    Assert-Computer ($req.Phase -eq 'followup' -and $req.Ticket -ne $ticket -and $script:sentPrompt -match '42') 'second result reaches the same conversation'
    Set-NextAnswer '["结果是 42"]'
    $answer2 = Receive-FishResult $req
    Assert-Computer ($answer2.Text -match '42' -and $script:updates -eq ($before + 1)) 'final answer with one profile update per user turn'
    New-Answer '{"ticket":"abc","powershell":"$null = 5"}'
    $script:chatRequest.Steps = $script:FishMaxSteps - 1
    [void](Receive-FishResult $script:chatRequest)
    Click-Control RunComputer
    Wait-CommandResult
    Assert-Computer (-not $script:chatRequest.Ticket -and $script:localText -match '没有返回文本' -and
        $script:chatRequest.Phase -eq 'followup') 'empty output is explicit and the last step forces a text answer'
    Set-NextAnswer $shortcut
    $blocked = $false
    try { [void](Receive-FishResult $script:chatRequest) } catch { $blocked = $true }
    Assert-Computer $blocked 'expired action is not executed or displayed as a reply'
    $script:chatSettings.AutoRunCommands = $true
    Update-FishComputerIndicator
    Assert-Computer ($b.FindName('ChatSubtitle').Text -match '自动执行' -and
        $b.FindName('ComputerIndicator').ToolTip -match '自动执行') 'both chat views identify automatic execution'
    New-Answer $answer
    $script:chatRequest.Attachments = @('example')
    $reply = Receive-FishResult $script:chatRequest
    Assert-Computer ($reply.Text -match '没有执行' -and -not $script:chatRequest.AutoSeconds) 'attachment cannot schedule a command'
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    $old = $script:chatRequest
    Assert-Computer ($old.AutoSeconds -eq 3 -and -not $old.Process -and
        $b.FindName('ManualActions').Visibility -eq 'Collapsed' -and $b.FindName('AutoRunHint').Visibility -eq 'Visible') 'countdown replaces manual approvals'
    $old.Started = @{Elapsed=[timespan]::FromSeconds(1.2)}
    [void](Receive-FishResult $old)
    Assert-Computer (-not $old.Process -and $b.FindName('ComputerCaption').Text -match '2 秒') 'countdown does not run early'
    Stop-ChatRequest
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    $old.Started = @{Elapsed=[timespan]::FromSeconds(4)}
    [void](Receive-FishResult $old)
    Assert-Computer (-not $old.Process -and -not $script:chatRequest.Process) 'cancelled countdown cannot run a replacement turn'
    $script:chatSettings.AutoRunCommands = $false
    [void](Receive-FishResult $script:chatRequest)
    Assert-Computer (-not $script:chatRequest) 'revoking automatic access cancels pending execution'
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    Assert-Computer ($b.FindName('ManualActions').Visibility -eq 'Visible' -and -not $script:chatRequest.AutoSeconds) 'manual review restored'
    Click-Control DeclineComputer
    $script:chatSettings.AutoRunCommands = $true
    New-Answer '{"ticket":"abc","powershell":"Write-Output 21"}'
    $req = $script:chatRequest
    [void](Receive-FishResult $req)
    $wait = [Diagnostics.Stopwatch]::StartNew()
    while ($req.Phase -eq 'review' -and $wait.Elapsed.TotalSeconds -lt 6) {
        Start-Sleep -Milliseconds 80
        [void](Receive-FishResult $req)
    }
    Assert-Computer ($req.Process -and $req.Steps -eq 1 -and $req.Share -and $wait.Elapsed.TotalSeconds -ge 2.9) 'real countdown runs once with no clicks'
    Wait-CommandResult
    $data = ConvertFrom-Json -InputObject ($script:sentPrompt.Split([char]10)[-1])
    Assert-Computer ($data.result.stdout.Trim() -eq '21' -and $req.Resume -eq 'session-test') 'automatic result reaches original DSH session'
    Set-NextAnswer (ConvertTo-Json -InputObject @{ticket=$req.Ticket; powershell='Write-Output (21 * 2)'} -Compress)
    [void](Receive-FishResult $req)
    Assert-Computer ($req.AutoSeconds -eq 3 -and -not $req.Process -and $b.FindName('ComputerCaption').Text -match '第 2 步') 'follow-up gets its own countdown'
    $req.Started = @{Elapsed=[timespan]::FromSeconds(4)}
    [void](Receive-FishResult $req)
    Wait-CommandResult
    $data = ConvertFrom-Json -InputObject ($script:sentPrompt.Split([char]10)[-1])
    Assert-Computer ($req.Steps -eq 2 -and $data.result.stdout.Trim() -eq '42') 'follow-up command runs and shares without clicks'
    Set-NextAnswer '["结果是 42"]'
    Assert-Computer ((Receive-FishResult $req).Text -match '42') 'automatic chain ends in a text answer'
    New-Answer $answer
    [void](Receive-FishResult $script:chatRequest)
    Hide-ChatBubble
    Assert-Computer ((Test-FishComputerEnabled) -and -not $script:chatRequest -and
        $b.FindName('ComputerReview').Visibility -eq 'Collapsed') 'hide cancels pending approval without changing saved preference'
} finally {
    if ($script:chatRequest) { Stop-ChatWorkerObject $script:chatRequest }
    $script:chatBubbleWindow.Close()
}
