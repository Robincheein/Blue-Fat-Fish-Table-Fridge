# Headless WPF layout and interaction checks, using only in-memory messages.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$root = Split-Path -Parent $PSScriptRoot
$assetRoot = Join-Path $root 'assets'
$launchDir = $root
$win = [Windows.Window]::new()
$win.Width = 226
$win.Height = 216
$win.Top = 245
$work = [Windows.SystemParameters]::WorkArea
$win.Left = $work.Left
$petLayer = [Windows.Controls.Grid]::new()
$img = [Windows.Controls.Image]::new()
$img.Width = $win.Width
$img.Height = $win.Height
$script:bob = [Windows.Media.TranslateTransform]::new()
$script:skin = 'whale'
$script:sw = [Diagnostics.Stopwatch]::StartNew()
function Set-Animation($Key) { $script:animKey = $Key }
$script:overlayCalls = @()
function Set-AgentOverlay($Kind, [switch]$NoWake) { $script:overlayCalls += [pscustomobject]@{ Kind = [string]$Kind; NoWake = [bool]$NoWake } }
function Clamp-ToScreen {}
function Save-PetState {}
function Wake-Pet { throw 'Chat tried to pull pet out of the edge' }
function Get-PetBaseRect { return $win }
function Assert-Chat($Ok, $Label) {
    if (-not $Ok) { throw "FAIL $Label" }
    Write-Host "PASS $Label"
}
. (Join-Path $root 'edge.ps1')
. (Join-Path $root 'chat.ps1')
function Write-ChatLog($Message) { throw $Message }
# Avoid reading user data or calling a model.
$script:chatInitialized = $true
$script:chatSettings = New-ChatDefaultSettings
$script:chatSettings.Provider = 'api'
$script:chatSettings.ApiBaseUrl = 'http://localhost'
$script:chatFont = [Windows.Media.FontFamily]::new('Microsoft YaHei UI')
$script:chatUserWidth = 663
$script:chatUserHeight = 607
try {
    Enter-EdgeDock 'Left' -Restore
    Ensure-ChatBubble
    $script:chatBubble.Visibility = 'Visible'
    $script:chatBubbleOpen = $true
    Set-ChatView $false
    $bar = Get-ChatBubblePlacement
    Assert-Chat ($bar.Width -le 360 -and $bar.Height -lt 70 -and $bar.Left -gt $work.Left + 110) 'compact by default, inward on left'
    $before = $bar.Top + $bar.Height
    Set-ChatBusy $true
    Assert-Chat ($script:floatThinking.Visibility -eq 'Visible' -and $script:edgeDocked) 'thinking stays docked'
    Assert-Chat (@($script:overlayCalls | Where-Object { $_.Kind -eq 'thinking' -and $_.NoWake }).Count -gt 0) 'thinking overlay stays docked'
    Set-ChatBusy $false
    Add-ChatMessage -Role 'user' -Text '今天有点累'
    $userCard = $script:floatReplies.Children[$script:floatReplies.Children.Count - 1]
    $linger = $script:floatUntil - $script:sw.ElapsedMilliseconds
    Assert-Chat ($userCard.Tag -eq 'user' -and $userCard.HorizontalAlignment -eq 'Right') 'user bubble on the right'
    Assert-Chat ($linger -gt 59000) 'floating bubbles stay longer'
    Show-ChatAssistantReply @('今天辛苦啦。','先喝口水吧。','我还在。')
    $assistantCard = $script:floatReplies.Children[1]
    Assert-Chat ($assistantCard.Tag -eq 'assistant' -and $assistantCard.HorizontalAlignment -eq 'Left') 'assistant bubble on the left'
    $null = Get-ChatBubblePlacement
    Assert-Chat ($userCard.HorizontalAlignment -eq 'Right' -and $assistantCard.HorizontalAlignment -eq 'Left') 'bubble alignment follows the sender'
    $one = $script:chatBubble.Height
    Show-Next-ChatReply
    $two = $script:chatBubble.Height
    Show-Next-ChatReply
    Complete-ChatTypers
    $three = $script:chatBubble.Height
    Assert-Chat ($one -gt $bar.Height -and $two -gt $one -and $three -gt $two) 'three successive replies grow upwards'
    Assert-Chat ([math]::Abs($before - $script:chatBubbleWindow.Top - $three) -lt 1) 'editor remains stationary'
    $script:chatInput.Text = '未发出的草稿'
    Set-FishFiles @([pscustomobject]@{ Name='notes.txt'; Body='test' })
    Set-ChatView $true
    Assert-Chat ($script:chatBubble.Width -gt 360 -and $script:floatScroll.Visibility -eq 'Collapsed') 'only history uses saved size'
    Set-ChatView $false
    Assert-Chat ($script:chatInput.Text -eq '未发出的草稿' -and $script:chatFiles.Count -eq 1) 'draft and file survive toggle'
    $count = $script:chatMessagesPanel.Children.Count
    $script:floatUntil = -1
    Update-FloatExpiry
    Assert-Chat (-not $script:floatReplies.Children.Count -and $script:chatMessagesPanel.Children.Count -eq $count) 'expiry keeps transcript'
    Exit-EdgeDock
    Enter-EdgeDock 'Right' -Restore
    $script:manualSleep = $true
    $at = $script:sw.ElapsedMilliseconds
    Update-EdgeDock $at
    Update-EdgeDock ($at + 2000)
    Touch-ChatPet
    Update-EdgeDock ($at + 2600)
    $right = Get-ChatBubblePlacement
    Assert-Chat ($script:edgeDocked -and $script:edgeAngle.Angle -eq -74 -and $right.Left + $right.Width -lt $work.Right - 110) 'sleeping pet wakes in place on the right'
    Set-ChatBusy $true
    Stop-ChatRequest
    Assert-Chat ($script:edgeDocked -and -not $script:chatBusy) 'cancel stays docked'
    foreach ($i in 1..3) { Add-ChatMessage -Role assistant -Text ('长回复' * 26) }
    Assert-Chat ($script:floatScroll.Height -eq 236 -and $script:floatReplies.Children.Count -eq 4) 'long replies scroll with bounded height'
} finally { Stop-ChatRuntime }