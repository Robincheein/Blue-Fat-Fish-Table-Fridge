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
    Save-ChatSettingsToDisk $settings
    Assert-Fish ((Read-ChatSettings).Provider -eq 'dsh') 'provider round trip'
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