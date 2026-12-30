# The floating editor shares its TextBox, attachment strip and send pipeline with history.
$script:chatExpanded = $false
$script:floatWidth = 356.0
$script:floatUntil = 0
$script:floatLingerMs = 60000
$script:FloatMaxCards = 6

function Touch-ChatPet {
    $now = $script:sw.ElapsedMilliseconds
    if (-not $script:edgeDocked) { Wake-Pet; return }
    Wake-EdgePet $now
}

function Connect-FloatChat {
    param($Bubble)
    $script:floatStack = $Bubble.FindName('FloatStack')
    $script:floatReplies = $Bubble.FindName('FloatReplies')
    $script:floatScroll = $Bubble.FindName('FloatScroll')
    $script:floatThinking = $Bubble.FindName('FloatThinking')
    $script:historyToggle = $Bubble.FindName('HistoryToggle')
    $script:historyToggle.Add_Click({
        Set-ChatView (-not $script:chatExpanded)
        [void]$script:chatInput.Focus()
    })
    $Bubble.FindName('BackToFloat').Add_Click({ Set-ChatView $false; [void]$script:chatInput.Focus() })
    $Bubble.FindName('CloseHistory').Add_Click({ Hide-ChatBubble })
    $Bubble.FindName('ChatComposer').Add_SizeChanged({
        if ($script:chatBubbleOpen) { Update-ChatBubblePosition }
    })
    $script:floatScroll.Add_MouseEnter({ $script:floatUntil = $script:sw.ElapsedMilliseconds + $script:floatLingerMs })
    Set-ChatView $false
}

function Update-ChatComposerSize {
    if (-not $script:chatBubbleOpen) { return }
    # A newly visible child may still have its previous DesiredSize on this dispatcher tick.
    $composer = $script:chatBubble.FindName('ChatComposer')
    $composer.Child.InvalidateMeasure()
    $composer.InvalidateMeasure()
    Update-ChatBubblePosition
}

function Update-ChatSendColor {
    $send = $script:chatSendButton
    if (-not $send) { return }
    if ($script:chatBusy) { $send.Background = New-ChatBrush '#C34C6D' }
    else { $send.ClearValue([Windows.Controls.Control]::BackgroundProperty) }
}

function Set-ChatView {
    param([bool]$Expanded)
    if ($script:chatNewer.Visibility -eq 'Visible') { Show-ChatPage }
    $script:chatExpanded = $Expanded
    $historyVisibility = if ($Expanded) { 'Visible' } else { 'Collapsed' }
    foreach ($name in 'HistoryShadow','ChatBubbleBody','ChatResizeGrip') {
        $script:chatBubble.FindName($name).Visibility = $historyVisibility
    }
    $script:floatScroll.Visibility = if ($Expanded) { 'Collapsed' } else { 'Visible' }
    $script:floatThinking.Visibility = if ($script:chatBusy -and -not $Expanded) { 'Visible' } else { 'Collapsed' }
    $script:chatCloseButton.Visibility = $script:historyToggle.Visibility = if ($Expanded) { 'Collapsed' } else { 'Visible' }
    $script:chatSendButton.Width = if ($Expanded) { 60 } else { 52 }
    Update-FishComputerIndicator
    $script:readingHistory = $false
    $script:chatBubble.FindName('LatestMessage').Visibility = 'Collapsed'
    $script:floatStack.Margin = if ($Expanded) { [Windows.Thickness]::new(23,0,23,40) } else { [Windows.Thickness]::new(4) }
    $script:floatUntil = $script:sw.ElapsedMilliseconds + $script:floatLingerMs
    if ($script:chatPollTimer -and $script:chatBubbleOpen -and -not $script:chatExpanded) { $script:chatPollTimer.Start() }
    Update-ChatBubblePosition
    if ($Expanded) { Scroll-ChatToBottom } else { $script:floatScroll.ScrollToEnd() }
}

function Clear-FloatReplies {
    $script:floatReplies.Children.Clear()
    $script:floatUntil = 0
    $script:floatScroll.Opacity = 1
}

function Add-FloatReply {
    param([string]$Text, $SourceText, $Menu, [switch]$Notice, [switch]$IsError, [string]$Role = 'assistant')
    if (-not $script:floatReplies) { return }
    while ($script:floatReplies.Children.Count -ge $script:FloatMaxCards) { $script:floatReplies.Children.RemoveAt(0) }
    $isUser = $Role -eq 'user'
    $card = [Windows.Controls.Border]::new()
    $style = if ($IsError) { 'Warning' } elseif ($Notice) { 'Notice' } elseif ($isUser) { 'Sent' } else { 'Reply' }
    $card.Style = $script:chatBubble.FindResource($style)
    $card.Margin = [Windows.Thickness]::new(2,1,2,5)
    $card.MaxWidth = 316
    $card.Tag = if ($Notice) { 'notice' } elseif ($isUser) { 'user' } else { 'assistant' }
    if ($Menu) { $card.ContextMenu = $Menu }
    $grid = [Windows.Controls.Grid]::new()
    $card.Child = $grid
    $label = [Windows.Controls.TextBlock]::new()
    $label.LineHeight = 22
    $label.TextWrapping = 'Wrap'
    if ($SourceText) {
        # Reserve the complete sentence before the typewriter starts, so the editor stays still.
        $space = [Windows.Controls.TextBlock]::new()
        $space.Text = $Text
        $space.LineHeight = $label.LineHeight
        $space.TextWrapping = 'Wrap'
        $space.Visibility = 'Hidden'
        [void]$grid.Children.Add($space)
        $binding = [Windows.Data.Binding]::new('Text')
        $binding.Source = $SourceText
        $binding.Mode = 'OneWay'
        [void]$label.SetBinding([Windows.Controls.TextBlock]::TextProperty, $binding)
    } else { $label.Text = $Text }
    [void]$grid.Children.Add($label)
    [void]$script:floatReplies.Children.Add($card)
    $script:floatScroll.Opacity = 1
    $script:floatUntil = $script:sw.ElapsedMilliseconds + $script:floatLingerMs
    if ($script:chatPollTimer -and $script:chatBubbleOpen -and -not $script:chatExpanded) { $script:chatPollTimer.Start() }
    if (-not $script:chatExpanded) {
        $oldHeight = $script:floatScroll.ActualHeight
        Update-ChatBubblePosition
        if ($oldHeight -gt 0 -and $script:floatScroll.Height -gt $oldHeight) {
            $distance = $script:floatScroll.Height - $oldHeight
            foreach ($previous in $script:floatReplies.Children) {
                if ($previous -eq $card) { continue }
                $motion = [Windows.Media.TranslateTransform]::new()
                $previous.RenderTransform = $motion
                $rise = [Windows.Media.Animation.DoubleAnimation]::new($distance, 0, [Windows.Duration]::new([TimeSpan]::FromMilliseconds(200)))
                $rise.EasingFunction = [Windows.Media.Animation.QuadraticEase]::new()
                $motion.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $rise)
            }
        }
        $script:floatScroll.ScrollToEnd()
        Animate-ChatEntrance $card
    }
}

function Update-FloatExpiry {
    if (-not $script:chatBubbleOpen -or $script:chatExpanded -or -not $script:floatUntil) { return }
    $now = $script:sw.ElapsedMilliseconds
    if ($script:floatScroll.IsMouseOver -or $script:chatBusy) {
        $script:floatUntil = $now + $script:floatLingerMs
    }
    foreach ($card in $script:floatReplies.Children) {
        if ($card.ContextMenu -and $card.ContextMenu.IsOpen) { $script:floatUntil = $now + $script:floatLingerMs; break }
    }
    $remaining = $script:floatUntil - $now
    if ($remaining -le 0) {
        Clear-FloatReplies
        Update-ChatBubblePosition
    } else {
        $script:floatScroll.Opacity = [math]::Min(1.0, $remaining / 550.0)
    }
}

function Get-ChatBubblePlacement {
    $work = [Windows.SystemParameters]::WorkArea
    $margin = 6.0
    $base = Get-PetBaseRect
    $center = $base.Left + 0.5 * $base.Width
    $w = if ($script:chatExpanded) { [double]$script:chatUserWidth } else { $script:floatWidth }
    $w = [math]::Min($w, $work.Width - 2 * $margin)
    if ($script:edgeDocked) {
        $w = [math]::Min($w, [math]::Max(300.0, $work.Width - 0.57 * $base.Width - 2 * $margin))
    }
    # The ScrollViewer can still report the previous extent in the same dispatcher tick.
    # Measure its content directly when appending consecutive replies.
    if (-not $script:chatExpanded) {
        $script:floatReplies.Measure([Windows.Size]::new(($w - 8), [double]::PositiveInfinity))
        $script:floatScroll.Height = [math]::Min(236.0, [math]::Ceiling($script:floatReplies.DesiredSize.Height))
    }
    $script:floatStack.InvalidateMeasure()
    $script:floatStack.Measure([Windows.Size]::new($w, [double]::PositiveInfinity))
    $h = [math]::Ceiling($script:floatStack.DesiredSize.Height)
    if ($script:chatExpanded) {
        $script:chatBubble.FindName('ComposerSpace').Height = [Windows.GridLength]::new([math]::Max(60.0, $h - 14))
        $h = [math]::Max([double]$script:chatUserHeight, $h + 130)
    }
    $h = [math]::Min($h, $work.Height - 2 * $margin)
    $above = $base.Top - $h + 24
    # Reserve room for replies before the first one arrives. Never flip sides mid-sentence.
    $room = if ($script:chatExpanded) { $h } else { 338.0 }
    $beside = $script:edgeDocked -or $base.Top - $room + 24 -lt $work.Top + $margin
    $right = if ($script:edgeDocked) { $script:edgeSide -eq 'Right' } else { $center -gt $work.Left + $work.Width / 2 }
    if ($beside) {
        $gap = if ($script:edgeDocked) { 0.57 * $base.Width + 2 } else { $base.Width }
        $x = if ($right) { $base.Left + $base.Width - $gap - $w } else { $base.Left + $gap }
        $y = $base.Top + $base.Height * 0.83 - $h
    } else {
        $x = $center - $w / 2
        $y = $above
    }
    $x = [math]::Max($work.Left + $margin, [math]::Min($x, $work.Right - $w - $margin))
    $y = [math]::Max($work.Top + $margin, [math]::Min($y, $work.Bottom - $h - $margin))
    # Bubble alignment follows the sender, not the side of the screen.
    $script:floatThinking.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $script:chatTail.Visibility = if ($script:chatExpanded -and -not $beside) { 'Visible' } else { 'Collapsed' }
    return [pscustomobject]@{ Width=$w; Height=$h; Left=$x; Top=$y; PetCenterOffset=$center-$x }
}