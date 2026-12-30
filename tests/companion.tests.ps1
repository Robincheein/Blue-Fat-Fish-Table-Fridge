# Windows PowerShell 5.1, STA. No network, GUI or live DSH session needed.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$assetRoot = Join-Path $root 'assets'
$launchDir = $root
$testDir = Join-Path $env:TEMP ('fish-tests-' + [guid]::NewGuid().ToString('N'))
$oldLocal = $env:LOCALAPPDATA
$env:LOCALAPPDATA = $testDir
function Assert-Fish($Condition, [string]$Label) {
    if (-not $Condition) { throw "Failed: $Label" }
    Write-Host "PASS $Label"
}
try {
    Add-Type -AssemblyName PresentationFramework
    . (Join-Path $root 'dsh-status.ps1')
    . (Join-Path $root 'chat.ps1')
    $dshCacheDir = Join-Path $testDir 'cache'
    [void][IO.Directory]::CreateDirectory($dshCacheDir)
    $path = Join-Path $dshCacheDir 'active.json'
    $rows = '{"turnBoundary":{"val":{"openTurnStartSeq":0}},"sessionStats":{"val":{"pendingCalls":{}}},"userQuestions":{"val":{"questions":{"active":[]}}}}'
    $proj = '{"record":{"rows":' + $rows + '}}'
    [IO.File]::WriteAllText($path,$proj)
    [IO.File]::WriteAllText((Join-Path $dshCacheDir 'idle.json'),'{"record":{"rows":{"turnBoundary":{"val":{"openTurnStartSeq":null}}}}}')
    Assert-Fish ((Get-DshStatus).state -eq 'thinking') 'active desktop session wins over idle'
    [IO.File]::WriteAllText($path,'{')
    Assert-Fish ((Get-DshStatus).state -eq 'thinking') 'partial write keeps last good state'
    [IO.File]::SetLastWriteTimeUtc($path,[datetime]::UtcNow.AddMinutes(-12))
    Assert-Fish ($null -eq (Get-DshStatus)) 'expired cache ignored'
    $r = ConvertFrom-Json $rows
    $r.sessionStats.val.pendingCalls = [pscustomobject]@{call=10}
    Assert-Fish ((ConvertFrom-DshRows $r 0).state -eq 'working') 'pending tool'
    $r.userQuestions.val.questions.active = @('question')
    Assert-Fish ((ConvertFrom-DshRows $r 0).state -eq 'waiting') 'question takes precedence'
    $r = ConvertFrom-Json '{"workingActivity":{"val":{"tracker":{"phase":"tool","activeTools":[{"name":"write","detail":"note.md"}]}}}}'
    Assert-Fish ((ConvertFrom-DshRows $r 0).tool -match 'note.md') 'legacy tool detail'
    [IO.File]::WriteAllText($path,'{"record":{"rows":{"turnBoundary":{"val":{"lastTurn":2,"openTurnStartSeq":null}}}}}')
    Assert-Fish ((Get-DshStatus).state -eq 'done') 'short completed turn'
    $b = [Windows.Markup.XamlReader]::Parse($script:ChatXaml)
    $w = [Windows.Markup.XamlReader]::Parse($script:ChatSettingsXaml)
    Assert-Fish ($b.FindName('FileStrip') -and $w.FindName('UseDsh')) 'WPF controls'
    $script:chatSettingsWindow = $w
    $w.FindName('UseDsh').IsChecked = $false
    Update-FishSettings
    Assert-Fish ($w.FindName('ComputerPanel').Visibility -eq 'Collapsed' -and $w.FindName('ApiPanel').Visibility -eq 'Visible') 'API form hides computer controls'
    $w.FindName('UseDsh').IsChecked = $true
    Update-FishSettings
    Assert-Fish ($w.FindName('ComputerPanel').Visibility -eq 'Visible' -and $w.FindName('MemoryPanel').Visibility -eq 'Visible') 'DSH form shows memory and permission'
    Assert-Fish ($w.FindName('SettingsSaveButton').Background.Color -eq $b.FindName('ChatSendButton').Background.Color) 'settings and chat use the same primary button color'
    $script:chatSettingsWindow = $null
    $selfCorrection = '["来，把头靠过来，咕噜。","先歇两分钟吧。"]' + [Environment]::NewLine +
        '第二条我说错了，像在指挥你。改一下：' + '["来，把头靠过来，咕噜。","先歇两分钟吧。"]'
    $fixed = @(ConvertTo-ChatReplyMessages $selfCorrection)
    Assert-Fish ($fixed.Count -eq 2 -and ($fixed -join '|') -notmatch '说错|\["') 'self-correcting reply uses the final array'
    $noBlank = @(ConvertTo-ChatReplyMessages "第一条`n`n`n第二条")
    Assert-Fish ($noBlank.Count -eq 2 -and ($noBlank -join '') -notmatch "`n`n") 'blank lines between sentences are split and removed'
    Assert-Fish ((Get-ChatDefaultPersona) -match '本鱼' -and (Get-ChatDefaultPersona) -notmatch '不 PUA') 'default persona is the playful fish card'
    Ensure-ChatDataDir
    $legacyHashes = $script:ChatLegacyPersonaHashes
    try {
        $legacy = '旧版默认人设'
        $script:ChatLegacyPersonaHashes = @((Get-ChatPersonaHash $legacy))
        [IO.File]::WriteAllText($script:ChatPersonaPath, $legacy)
        Ensure-ChatPersonaStorage
        Assert-Fish ((Get-Content $script:ChatPersonaPath -Raw -Encoding UTF8) -match '本鱼') 'untouched legacy persona upgrades to the new default'
        [IO.File]::WriteAllText($script:ChatPersonaPath, '我的自定义人设')
        $script:ChatLegacyPersonaHashes = @()
        Ensure-ChatPersonaStorage
        Assert-Fish ((Get-Content $script:ChatPersonaPath -Raw -Encoding UTF8).Trim() -eq '我的自定义人设') 'edited persona is preserved'
    } finally {
        $script:ChatLegacyPersonaHashes = $legacyHashes
    }
    $settings = Read-ChatSettings
    Assert-Fish ($settings.Provider -eq 'dsh') 'new settings use DSH'
    [IO.File]::WriteAllText($script:ChatSettingsPath,'{"version":1,"model":"old-model"}')
    Assert-Fish ((Read-ChatSettings).Provider -eq 'api') 'existing API settings retained'
    Assert-Fish ((Read-ChatSettings).PetName -eq '大肥鱼' -and (Resolve-ChatPetName '  ') -eq '大肥鱼') 'legacy and empty names use the default'
    Assert-Fish (-not (Resolve-ChatPetName ('鲸' * 17)) -and -not (Resolve-ChatPetName "A`nB")) 'reject long and multiline names'
    $script:chatSettings = $settings
    $script:chatSettingsWindow = $w
    $script:chatSettingsPersonaBox = $w.FindName('SettingsPersonaBox')
    $script:chatSettingsPersonaBox.Text = Get-ChatPersona
    $script:chatSettingsPersonaBox.Tag = $script:chatSettingsPersonaBox.Text
    [IO.File]::WriteAllText($script:ChatPersonaPath, '本鱼叫{{petName}}')
    $w.FindName('PetNameBox').Text = '  小鲸  '
    [void]$script:chatHistory.Add('旧消息')
    Save-ChatSettingsFromForm
    $script:chatSettingsWindow = $null
    $script:chatSettings = Read-ChatSettings
    $settings = $script:chatSettings
    Assert-Fish ((Get-ChatPetName) -eq '小鲸' -and $script:chatHistory.Contains('旧消息')) 'rename from settings persists without clearing chat'
    function Get-ChatProjectContext { return 'test' }
    Assert-Fish ((New-ChatSystemPrompt -Companion) -match '本鱼叫小鲸' -and (New-ChatSystemPrompt) -match '当前名字是 "小鲸"') 'DSH and API prompts use the current name'
    Assert-Fish ((Get-ChatPersona) -ceq '本鱼叫{{petName}}') 'name-only change preserves custom persona on disk'
    Assert-Fish ((Read-ChatSettings).Provider -eq 'dsh') 'provider round trip'
    Assert-Fish (-not (Read-ChatSettings).ComputerEnabled) 'computer access defaults off'
    $settings.ComputerEnabled = $true
    Save-ChatSettingsToDisk $settings
    Assert-Fish ((Read-ChatSettings).ComputerEnabled) 'DSH computer setting persists across restart'
    [IO.File]::WriteAllText($script:ChatSettingsPath,'{"version":4,"provider":"dsh","computerEnabled":true}')
    Assert-Fish ((Read-ChatSettings).ComputerEnabled -and -not (Read-ChatSettings).AutoRunCommands) 'legacy computer access does not grant automatic execution'
    [IO.File]::WriteAllText($script:ChatSettingsPath,'{"provider":"dsh","computerEnabled":true,"autoRunCommands":"true"}')
    Assert-Fish (-not (Read-ChatSettings).AutoRunCommands) 'malformed automatic preference ignored'
    $settings.AutoRunCommands = $true
    Save-ChatSettingsToDisk $settings
    Assert-Fish ((Read-ChatSettings).AutoRunCommands) 'explicit automatic preference persists across restart'
    $settings.ComputerEnabled = $false
    Save-ChatSettingsToDisk $settings
    Assert-Fish (-not (Read-ChatSettings).AutoRunCommands) 'disabling computer access clears automatic preference'
    $settings.ComputerEnabled = $true
    $settings.Provider = 'api'
    Save-ChatSettingsToDisk $settings
    Assert-Fish (-not (Read-ChatSettings).AutoRunCommands) 'API cannot retain automatic execution'
    Assert-Fish (-not (Read-ChatSettings).ComputerEnabled) 'switching to API clears computer access'
    [IO.File]::WriteAllText($script:ChatSettingsPath,'{"provider":"dsh","computerEnabled":"true"}')
    Assert-Fish (-not (Read-ChatSettings).ComputerEnabled) 'invalid permission values ignored'
    $ev = Read-FishEvents (@('{"type":"session","sessionId":"session-a"}','{"type":"thinking","text":"hidden"}','{"type":"final","text":"你好"}') -join [Environment]::NewLine)
    Assert-Fish ($ev.Session -eq 'session-a' -and $ev.Text -eq '你好') 'only final is displayed'
    Assert-Fish ((Read-FishEvents '{"type":"error","message":"session \"session-a\" does not exist"}').Missing) 'missing session'
    $lock = Lock-FishSession
    try {
        $locked = $false
        try { $other = Lock-FishSession; $other.Dispose() } catch { $locked = $true }
        Assert-Fish $locked 'two windows cannot write the same session'
        $m = Read-FishMemory
        Update-FishMemory $m $ev.Session '以后叫我小蓝，我喜欢西瓜，今天好累，听我说就好'
        $m = Read-FishMemory
        Update-FishMemory $m $ev.Session '我不喜欢西瓜，我喜欢橙子，我喜欢密码123456'
        $m = Read-FishMemory
        Assert-Fish ($m.Name -eq '小蓝' -and $m.Style -and $m.Mood -eq '累' -and $m.Turns -eq 2 -and $m.Likes.Count -eq 2 -and $m.Likes -contains '不喜欢西瓜') 'encrypted profile updates and corrections'
        Assert-Fish ($m.Name -eq '小蓝' -and (Get-ChatPetName) -eq '小鲸') 'profile and pet names are independent'
        $m.MoodAt = 1
        Assert-Fish ((Format-FishProfile $m) -notmatch '最近提到') 'mood expires'
    } finally { $lock.Dispose() }
    $attachment = Join-Path $testDir '中文.txt'
    [IO.File]::WriteAllText($attachment,'附件测试')
    Assert-Fish ((Get-FishAttachment $attachment).Body -eq '附件测试') 'UTF-8 attachment'
    [IO.File]::WriteAllText($attachment,('x' * 12001))
    $rejected = $false
    try { Get-FishAttachment $attachment } catch { $rejected = $true }
    Assert-Fish $rejected 'oversize attachment blocked'
} finally {
    $env:LOCALAPPDATA = $oldLocal
    if ([IO.Directory]::Exists($testDir) -and [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($testDir)) -eq [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') -and
        [IO.Path]::GetFileName($testDir) -match '^fish-tests-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $testDir -Recurse -Force
    }
}