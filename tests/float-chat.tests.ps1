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
    $script:miChat = [Windows.Controls.MenuItem]::new()
    $script:chatSettings.PetName = '小鲸'
    Update-ChatVisualSettings
    Assert-Chat ($script:miChat.Header -eq '和小鲸聊天' -and $script:chatBubbleWindow.Title -eq '小鲸 · 聊天') 'rename refreshes menu and window'
    Assert-Chat ($script:chatBubble.FindName('ChatTitle').Text -eq '小鲸' -and $script:chatPlaceholder.Text -eq '和小鲸说说话…') 'both chat views follow the selected name'
    Set-ChatView $false
    $bar = Get-ChatBubblePlacement
    Assert-Chat ($bar.Width -le 360 -and $bar.Height -lt 70 -and $bar.Left -gt $work.Left + 110) 'compact by default, inward on left'
    Set-FishFiles @([pscustomobject]@{ Name='notes.txt'; Body='test' })
    Assert-Chat ($script:chatBubble.Height -gt ($bar.Height + 20)) 'attachments resize the floating editor immediately'
    Set-FishFiles @()
    $script:chatRequest = @{Phase='review';Code='Get-Date'}
    Set-FishComputerProgress '等你确认'
    Assert-Chat ($script:chatBubble.Height -gt ($bar.Height + 100)) 'review fits above editor on first layout'
    $script:chatRequest = $null
    Set-FishComputerProgress
    Assert-Chat ($script:chatBubble.Height -eq $bar.Height) 'editor shrinks after review'
    $before = $bar.Top + $bar.Height
    Set-ChatBusy $true
    Assert-Chat ($script:floatThinking.Visibility -eq 'Visible' -and $script:edgeDocked) 'thinking stays docked'
    Assert-Chat (@($script:overlayCalls | Where-Object { $_.Kind -eq 'thinking' -and $_.NoWake }).Count -gt 0) 'thinking overlay stays docked'
    Set-ChatBusy $false
    Add-ChatMessage -Role 'user' -Text '今天有点累'
    $userCard = $script:floatReplies.Children[$script:floatReplies.Children.Count - 1]
    Assert-Chat ($userCard.Style -eq $script:chatMessageBubbles[-1].Style) 'same outgoing style in both views'
    $linger = $script:floatUntil - $script:sw.ElapsedMilliseconds
    Assert-Chat ($userCard.Tag -eq 'user' -and $userCard.HorizontalAlignment -eq 'Right') 'user bubble on the right'
    Assert-Chat ($linger -gt 59000) 'floating bubbles stay longer'
    Show-ChatAssistantReply @('今天辛苦啦。','先喝口水吧。','我还在。')
    $assistantCard = $script:floatReplies.Children[1]
    Assert-Chat ($assistantCard.Tag -eq 'assistant' -and $assistantCard.HorizontalAlignment -eq 'Left') 'assistant bubble on the left'
    Assert-Chat ($assistantCard.Style -eq $script:chatMessageBubbles[-1].Style) 'same incoming style in both views'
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
    $b = $script:chatBubble
    Assert-Chat ($b.FindName('HistoryToggle').Visibility -eq 'Collapsed' -and $b.FindName('BackToFloat').Content) 'history moves controls to header'
    $messages = @($script:chatMessagesPanel.Children | Where-Object { $_.Tag -eq 'assistant' })
    Assert-Chat ($messages[-1].Children.Count -eq 1) 'adjacent replies share an avatar'
    $b.FindName('BackToFloat').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert-Chat (-not $script:chatExpanded -and $b.FindName('HistoryToggle').Visibility -eq 'Visible') 'header returns to floating chat'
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
    Set-FishFiles @()
    $script:chatUserHeight = 360
    Set-ChatView $true
    $script:chatBubbleWindow.Content = $null
    $b.Measure([Windows.Size]::new($b.Width,$b.Height))
    $b.Arrange([Windows.Rect]::new(0,0,$b.Width,$b.Height))
    $b.UpdateLayout()
    $script:chatScroll.ScrollToEnd()
    $b.UpdateLayout()
    $script:chatScroll.ScrollToTop()
    $b.UpdateLayout()
    Assert-Chat ($script:readingHistory -and $b.FindName('LatestMessage').Visibility -eq 'Visible') 'scroll up to read older messages'
    Add-ChatMessage assistant '新的一条'
    $b.UpdateLayout()
    Assert-Chat ($script:chatScroll.VerticalOffset -eq 0) 'new messages leave older messages in place'
    $b.FindName('LatestMessage').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $b.UpdateLayout()
    Assert-Chat (-not $script:readingHistory -and $script:chatScroll.VerticalOffset -eq $script:chatScroll.ScrollableHeight) 'jump back to latest'

    Complete-ChatTypers
    for ($i=1;$i -le 110;$i++) {
        if ($i -eq 41) { Add-ChatSystemNotice '系统通知保留' }
        Add-ChatMessage assistant "第 $i 条"
    }
    Assert-Chat ($script:chatRows.Count -eq $script:chatPageSize -and $script:chatMessageBubbles.Count -le $script:chatPageSize) 'long transcript bounds WPF controls'
    $apiContext = $script:chatHistory.Count
    $total = $script:chatTranscript.Count
    $script:chatOlder.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $position = $script:chatPageStart
    Assert-Chat ($script:chatNewer.Visibility -eq 'Visible' -and $script:chatMessageBubbles[-1].Child.Text -eq '第 62 条') 'older page restores text and notices'
    Add-ChatMessage assistant '下一条'
    Assert-Chat ($script:chatPageStart -eq $position -and $script:chatMessageBubbles[-1].Child.Text -eq '第 62 条') 'incoming messages preserve earlier page'
    $script:chatOlder.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert-Chat ($script:chatPageStart -eq 0 -and $script:chatOlder.Visibility -eq 'Collapsed') 'earliest page available'
    $script:chatNewer.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert-Chat ($script:chatPageStart -gt 0) 'next page advances'
    $b.FindName('LatestMessage').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Assert-Chat ($script:chatMessageBubbles[-1].Child.Text -eq '下一条' -and $script:chatTranscript.Count -eq $total + 1 -and $script:chatHistory.Count -eq $apiContext) 'page navigation never replays messages into context'
    Set-ChatView $false
    Assert-Chat $script:chatPollTimer.IsEnabled 'float expiry resumes'
    Hide-ChatBubble
    Assert-Chat (-not $script:chatPollTimer.IsEnabled) 'idle hidden chat stops polling'
    # Drive the real send handler with an offline DSH stub. Even mentioning code
    # in plain chat should not start a keyboard animation.
    Exit-EdgeDock
    function Wake-Pet { $script:manualSleep=$false }
    function Test-ChatReady { return $true }
    function Start-FishRequest { return @{ IsDsh=$true; Lock=[IO.MemoryStream]::new() } }
    $script:chatBubbleOpen=$true
    $script:chatSettings.Provider='dsh'
    $script:chatSettings.ComputerEnabled=$true
    $script:animKey='typing'
    $script:chatInput.Text='今天不想写代码，只想聊聊天。'
    Send-ChatMessage
    Assert-Chat ($script:chatBusy -and $script:animKey -eq 'thinking' -and -not $script:overlayCalls[-1].Kind) 'plain chat starts thinking even when previous work was coding'
    $script:chatRequest.Code='Get-Item sample.xlsx'
    $script:chatRequest.Phase='review'
    Set-FishComputerProgress '等你确认'
    Assert-Chat ($script:animKey -eq 'idle' -and $script:overlayCalls[-1].Kind -eq 'waiting') 'approval shows the question mark'
    $script:chatRequest.Phase='running'
    Set-FishComputerProgress '执行中'
    Assert-Chat ($script:animKey -eq 'idle' -and $script:overlayCalls[-1].Kind -eq 'docs') 'spreadsheet work shows the document overlay'
    $script:chatRequest.Phase='followup'
    Set-FishComputerProgress '正在读结果'
    Assert-Chat ($script:animKey -eq 'thinking') 'reading the result returns to thought pose'
    Stop-ChatRequest
    Assert-Chat (-not $script:chatBusy -and -not $script:overlayCalls[-1].Kind) 'cancel clears chat motion'
    Assert-Chat ((Get-ActivityKind working '' '') -eq 'task' -and (Get-ActivityKind working 'edit' 'test.ps1') -eq 'working' -and
        (Get-ActivityKind working 'edit' 'course.pptx') -eq 'docs') 'only known code activity uses keyboard'
} finally { Stop-ChatRuntime }