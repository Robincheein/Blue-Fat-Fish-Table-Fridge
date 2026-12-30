# A clipped, rotated idle sprite keeps the body on the hidden side of the seam.
$script:edgeDocked = $false
$script:edgeAngle = New-Object Windows.Media.RotateTransform
$script:edgeShift = New-Object Windows.Media.TranslateTransform
$script:edgeTransforms = New-Object Windows.Media.TransformGroup
$script:edgeTransforms.Children.Add($script:edgeAngle)
$script:edgeTransforms.Children.Add($script:edgeShift)
$edgeHit = New-Object Windows.Controls.Border
$edgeHit.HorizontalAlignment = 'Left'
$edgeHit.VerticalAlignment = 'Center'
$edgeHit.Background = [Windows.Media.BrushConverter]::new().ConvertFromString('#01000001')
$edgeHit.Visibility = 'Collapsed'
[Windows.Automation.AutomationProperties]::SetName($edgeHit, '轻点叫醒，往里拖回桌面')
[void]$petLayer.Children.Add($edgeHit)
$edgeZ = New-Object Windows.Controls.TextBlock
$edgeZ.Text = 'Zᶻᶻ'
$script:edgeZShift = [Windows.Media.TranslateTransform]::new()
$edgeZ.RenderTransform = $script:edgeZShift
$edgeZ.FontFamily = 'Consolas'
$edgeZ.FontWeight = 'Bold'
$edgeZ.Foreground = [Windows.Media.Brushes]::LightSkyBlue
$edgeZ.Effect = [Windows.Media.Effects.DropShadowEffect]::new()
$edgeZ.Effect.Color = [Windows.Media.Colors]::MidnightBlue
$edgeZ.Effect.ShadowDepth = 1
$edgeZ.Effect.BlurRadius = 3
$edgeZ.HorizontalAlignment = 'Left'
$edgeZ.VerticalAlignment = 'Top'
$edgeZ.IsHitTestVisible = $false
$edgeZ.Visibility = 'Collapsed'
[void]$petLayer.Children.Add($edgeZ)

# Keep the native window inside the work area. Clip only the sprite when the
# intended drag position crosses a side, even if Windows clamps the HWND.
$script:edgeSide = 'Left'
$script:dragShift = [Windows.Media.TranslateTransform]::new()
$petLayer.RenderTransform = $script:dragShift

function Get-EdgePlacement {
    param([double]$Left, [double]$CursorX, [double]$Width, [Windows.Rect]$Work)
    $x = [math]::Max($Work.Left, [math]::Min($Left, $Work.Right - $Width))
    $overhang = $Left - $x
    $side = ''
    # A grip close to the leading edge may never let the centre cross it.
    if ($overhang -le -0.5 * $Width -or ($overhang -lt 0 -and $CursorX -le $Work.Left + 10)) {
        $side = 'Left'
    } elseif ($overhang -ge 0.5 * $Width -or ($overhang -gt 0 -and $CursorX -ge $Work.Right - 10)) {
        $side = 'Right'
    }
    $limit = 0.70 * $Width
    return @{ Left = $x; Shift = [math]::Max(-$limit,[math]::Min($limit,$overhang)); Side = $side }
}

function Move-PetDrag {
    param($Cursor)
    $dx = ($Cursor.X - $script:startCursor.X) / $script:dpi
    $dy = ($Cursor.Y - $script:startCursor.Y) / $script:dpi
    if (-not $script:dragging) {
        if ([math]::Abs($dx) + [math]::Abs($dy) -lt 4) { return }
        if ($script:edgeDocked) {
            # Finger jitter and vertical motion at the edge should not undock her.
            if ($dx * $script:edgeSign -lt 12) { return }
            Exit-EdgeDock
        }
        $script:dragging = $true
        Set-AgentOverlay ''
        Set-Animation (@('drag', 'carrying') | Get-Random) $true
    }
    $work = [Windows.SystemParameters]::WorkArea
    $placement = Get-EdgePlacement ($script:startLeft + $dx) ($Cursor.X / $script:dpi) $win.Width $work
    $win.Left = $placement.Left
    $win.Top = [math]::Max($work.Top, [math]::Min(($script:startTop + $dy), ($work.Bottom - $win.Height)))
    $script:dragShift.X = $placement.Shift
    $script:lastInput = $script:sw.ElapsedMilliseconds
    return $placement.Side
}

function Complete-PetDrag {
    param($Cursor)
    # MouseUp may carry a newer position than the last MouseMove.
    $side = Move-PetDrag $Cursor
    $script:pressed = $false
    $win.ReleaseMouseCapture()
    if ($script:dragging) {
        $script:dragging = $false
        if ($side) { Enter-EdgeDock $side; return }
        $script:dragShift.X = 0
        Set-Animation 'idle' $true
        Save-PetState
    } elseif ($script:edgeDocked) {
        Wake-EdgePet $script:sw.ElapsedMilliseconds -Click
    } else {
        React-Click $script:pressX $script:pressCount
    }
}

function Enter-EdgeDock {
    param([string]$Side = 'Left', [switch]$Restore)
    $work = [Windows.SystemParameters]::WorkArea
    $script:edgeSide = if ($Side -eq 'Right') { 'Right' } else { 'Left' }
    $script:edgeSign = if ($Side -eq 'Right') { -1.0 } else { 1.0 }
    $win.Left = if ($Side -eq 'Right') { $work.Right - $win.Width } else { $work.Left }
    $script:edgeDocked = $true
    $script:manualSleep = $false
    $script:lastInput = $script:sw.ElapsedMilliseconds
    $script:edgeNext = $script:lastInput + 5000
    $script:edgeLookUntil = 0
    $script:edgeSleepAt = $null
    $script:edgeRiseAt = $null
    $script:edgeCuriousAt = $null
    $script:edgeNearAt = $null
    $script:edgeNearArmed = $false
    $script:edgeAngle.Angle = 0
    $script:edgeShift.X = $script:dragShift.X
    $script:edgeShift.Y = 0
    $script:dragShift.X = 0
    $petLayer.ClipToBounds = $true
    $img.RenderTransformOrigin = [Windows.Point]::new(0.5,0.5)
    $img.RenderTransform = $script:edgeTransforms
    $edgeHit.HorizontalAlignment = $script:edgeSide
    $edgeZ.HorizontalAlignment = $script:edgeSide
    $edgeHit.Width = [math]::Max(28, $win.Width * 0.17)
    $edgeHit.Height = $win.Height * 0.5
    $edgeHit.Visibility = 'Visible'
    $edgeZ.FontSize = [math]::Max(14, $win.Width * 0.10)
    Set-AgentOverlay ''
    Start-EdgeTurn 'in'
    if ($Restore) {
        Update-EdgeTurn 600
    }
    if ($script:chatBubbleOpen) { Update-ChatBubblePosition }
    Save-PetState
}

function Exit-EdgeDock {
    param([switch]$Animate)
    if (-not $script:edgeDocked) { return }
    if ($Animate) {
        if ($script:edgeTurn -ne 'out') { Start-EdgeTurn 'out' }
        return
    }
    $script:edgeTurn = ''
    $script:edgeDocked = $false
    $script:manualSleep = $false
    $script:lastInput = $script:sw.ElapsedMilliseconds
    $script:agentState = 'idle'
    $img.Clip = $null
    $petLayer.ClipToBounds = $false
    $img.RenderTransformOrigin = [Windows.Point]::new(0,0)
    $img.RenderTransform = $script:bob
    $edgeHit.Visibility = 'Collapsed'
    $edgeZ.Visibility = 'Collapsed'
    if ($script:animKey -ne 'idle') { Set-Animation 'idle' $true }
    Clamp-ToScreen
    if ($script:chatBubbleOpen) { Update-ChatBubblePosition }
    Save-PetState
}

function Start-EdgeTurn {
    param([string]$Direction)
    if ($script:motionTimer) { $script:motionTimer.Interval = [TimeSpan]::FromMilliseconds(12) }
    $script:edgeTurn = $Direction
    $script:turnAt = $script:sw.ElapsedMilliseconds
    $script:turnX = $script:edgeShift.X
    $script:turnY = $script:edgeShift.Y
    $script:turned = $false
    $edgeZ.Visibility = 'Collapsed'
}

function Get-EdgeEase {
    param([double]$T)
    if ($T -le 0) { return 0.0 }
    if ($T -ge 1) { return 1.0 }
    return $T * $T * (3 - 2 * $T)
}

function Update-EdgeTurn {
    param([long]$Elapsed)
    $span = $script:edgeSign * $win.Width
    $hidden = -1.04 * $span
    # Keep the last visible pose until it has slipped behind the edge.
    if ($Elapsed -lt 175) {
        $t = [math]::Pow($Elapsed / 175.0, 2)
        $script:edgeShift.X = $script:turnX + ($hidden - $script:turnX) * $t
        $script:edgeShift.Y = $script:turnY * (1 - $t)
        return
    }
    $inward = $script:edgeTurn -eq 'in'
    if (-not $script:turned) {
        $script:turned = $true
        $script:edgeShift.X = $hidden
        $script:edgeShift.Y = 0
        $script:edgeAngle.Angle = if ($inward) { 74 * $script:edgeSign } else { 0 }
        $img.Clip = $null
        if ($inward -and $script:skin -eq 'whale') {
            # Keep the tail behind the seam during the shallower sleepy peek.
            $body = [Windows.Media.RectangleGeometry]::new([Windows.Rect]::new(0,0,$img.Width * 0.84,$img.Height))
            $tail = [Windows.Media.RectangleGeometry]::new([Windows.Rect]::new($img.Width * 0.745,$img.Height * 0.67,$img.Width * 0.26,$img.Height * 0.34))
            $img.Clip = [Windows.Media.CombinedGeometry]::new([Windows.Media.GeometryCombineMode]::Exclude, $body, $tail)
        }
        Set-Animation 'idle' $true
    }
    # A short beat, then ease out and settle by a few pixels.
    $target = if ($inward) { -0.374 * $span } else { 0.0 }
    # Start fast while the transparent sprite margin crosses the seam.
    $progress = [math]::Min(1.0, [math]::Max(0.0, ($Elapsed - 190) / 285.0))
    $t = 1 - [math]::Pow(1 - $progress, 2)
    $settle = Get-EdgeEase (($Elapsed - 475) / 125.0)
    $script:edgeShift.X = $hidden + ($target - $hidden) * $t + 0.024 * $span * ($t - $settle)
    if ($Elapsed -ge 600) {
        $script:edgeTurn = ''
        if (-not $inward) { Exit-EdgeDock }
    }
}

# Mouse coordinates are relative to the WPF window, including when the pointer
# is outside its non-transparent pixels. No hook or global input listener.
function Get-EdgePointer {
    if (-not $win.IsVisible) { return }
    $cursor = [Windows.Forms.Cursor]::Position
    return $win.PointFromScreen([Windows.Point]::new($cursor.X, $cursor.Y))
}

function Update-EdgeProximity {
    param([long]$Now, $Point)
    if ($null -eq $Point -or $script:pressed -or $menu.IsOpen) {
        $script:edgeNearAt = $null
        return
    }
    $dx = if ($script:edgeSign -gt 0) { $Point.X } else { $win.Width - $Point.X }
    $dx -= $win.Width * 0.035
    # The off-centre tuft rotates above the midpoint on the left, below on the right.
    $dy = $Point.Y - $win.Height * (0.5 - 0.115 * $script:edgeSign)
    $radius = [math]::Max(32.0, $win.Width * 0.22)
    $distance = [math]::Sqrt($dx * $dx + $dy * $dy)
    if ($distance -gt 1.55 * $radius) { $script:edgeNearArmed = $true }
    if ($distance -gt $radius -or -not $script:edgeNearArmed) {
        $script:edgeNearAt = $null
        return
    }
    if ($null -eq $script:edgeNearAt) { $script:edgeNearAt = $Now }
    if ($Now - $script:edgeNearAt -ge 260) {
        $script:edgeCuriousAt = $Now
        $script:edgeNearAt = $null
        $script:edgeNearArmed = $false
    }
}

function Set-EdgeEyes {
    param([int]$Index)
    # The whale's idle cycle includes matching open, half-open and closed poses.
    if ($script:skin -ne 'whale' -or $script:animKey -ne 'idle' -or $script:frames.Count -le $Index) { return }
    if ($script:frame -ne $Index) {
        $script:frame = $Index
        $img.Source = Get-PetFrameBitmap $script:frames[$Index]
    }
    $script:deadline = $script:sw.ElapsedMilliseconds + 400
}

function Wake-EdgePet {
    param([long]$Now, [switch]$Click)
    if ($script:motionTimer) { $script:motionTimer.Interval = [TimeSpan]::FromMilliseconds(12) }
    $script:manualSleep = $false
    $script:lastInput = $Now
    if ($null -ne $script:edgeRiseAt -or $script:edgeTurn) { return }
    if ($null -eq $script:edgeSleepAt) {
        if ($Click -and $Now -ge $script:edgeLookUntil) { $script:edgeNext = $Now }
        return
    }
    # Continue from the exact pose being displayed, including mid-peek clicks.
    $script:edgeRiseAt = $Now
    $script:edgeRiseMs = if ($Click) { 760 } else { 450 }
    $script:edgeRiseX = $script:edgeShift.X
    $script:edgeRiseY = $script:edgeShift.Y
    $script:edgeRiseAngle = $script:edgeAngle.Angle
    $script:edgeRiseFromHair = [math]::Abs($script:edgeRiseX) -gt 0.55 * $win.Width
    $script:edgeSleepAt = $null
    $script:edgeCuriousAt = $null
    $script:edgeNearAt = $null
    $script:edgeLookUntil = 0
    $script:edgeNext = $Now + 5000
    $edgeZ.Visibility = 'Collapsed'
}

function Update-SleepyPeek {
    param([long]$Elapsed, [double]$Tip)
    # Two small flicks, a hesitant peek, one slow blink and a slower retreat.
    $wave = if ($Elapsed -lt 480) { [math]::Sin(4 * [math]::PI * $Elapsed / 480.0) } else { 0.0 }
    $amount = (Get-EdgeEase (($Elapsed - 540) / 900.0)) * (1 - (Get-EdgeEase (($Elapsed - 3450) / 1320.0)))
    $peekX = if ($script:edgeSign -gt 0) { -0.38 } else { -0.425 }
    $offset = $Tip + ($peekX - $Tip) * $amount + 0.013 * $wave
    $angle = 90 - 35 * $amount + 2.5 * $wave
    $dy = 0.022 * $wave + 0.008 * $amount * [math]::Sin($Elapsed / 440.0)
    $script:edgeShift.X = [math]::Round($offset * $win.Width * $script:edgeSign)
    $script:edgeShift.Y = [math]::Round($dy * $win.Height)
    $script:edgeAngle.Angle = $angle * $script:edgeSign
    if ($Elapsed -lt 1250 -or ($Elapsed -ge 2160 -and $Elapsed -lt 2380) -or $Elapsed -ge 3600) {
        Set-EdgeEyes 6
    } elseif ($Elapsed -lt 1700 -or ($Elapsed -ge 2040 -and $Elapsed -lt 2600) -or $Elapsed -ge 3070) {
        Set-EdgeEyes 5
    } else {
        Set-EdgeEyes 0
    }
    if ($Elapsed -ge 4770) {
        $script:edgeZStart = $script:edgeCuriousAt + 5300
        $script:edgeCuriousAt = $null
    }
}

function Update-EdgeDock {
    param([long]$Now)
    if ($script:edgeTurn) {
        Update-EdgeTurn ($Now - $script:turnAt)
        return
    }
    if ($null -ne $script:edgeRiseAt) {
        $rise = Get-EdgeEase (($Now - $script:edgeRiseAt) / $script:edgeRiseMs)
        $script:edgeShift.Y = $script:edgeRiseY * (1 - $rise)
        if ($script:edgeRiseFromHair -and $rise -lt 0.83) { Set-EdgeEyes 6 }
        elseif ($rise -lt 0.98) { Set-EdgeEyes 5 }
        else { Set-EdgeEyes 0 }
        $edgeZ.Visibility = 'Collapsed'
        $script:edgeSleepAt = $null
        $script:edgeShift.X = $script:edgeRiseX + (-0.374 * $script:edgeSign * $win.Width - $script:edgeRiseX) * $rise
        $script:edgeAngle.Angle = $script:edgeRiseAngle + (74 * $script:edgeSign - $script:edgeRiseAngle) * $rise
        if ($rise -ge 1) { $script:edgeRiseAt = $null }
        return
    }
    if (-not $script:manualSleep -and $Now -ge $script:edgeNext -and $Now - $script:lastInput -lt 180000) {
        $script:edgeLookUntil = $Now + 4200
        $script:edgeNext = $Now + (Get-Random -Minimum 15000 -Maximum 31000)
        Set-Animation 'idle-look' $false 'idle'
    }
    $left = $script:edgeLookUntil - $Now
    $peek = if ($left -gt 0) { (Get-EdgeEase ((4200 - $left) / 480.0)) * (Get-EdgeEase ($left / 620.0)) } else { 0.0 }
    $angle = 74 - 5 * $peek
    $offset = -0.374 + 0.132 * $peek
    $lift = if ($peek) { 0.014 * $peek * [math]::Sin($left / 530.0) } else { 0.0 }
    if ($script:manualSleep -or $Now - $script:lastInput -ge 180000) {
        if ($null -eq $script:edgeSleepAt) {
            $script:edgeSleepAt = $Now
            $script:edgeZStart = $Now + 1050
            $script:edgeNearAt = $null
            $script:edgeNearArmed = $false
            $script:edgeCuriousAt = $null
        }
        $elapsed = $Now - $script:edgeSleepAt
        $t = if ($elapsed -ge 1050) { 1.0 } else { Get-EdgeEase ($elapsed / 1050.0) }
        $tip = if ($script:skin -eq 'whale') { -0.732 } else { -0.84 }
        $tip += 0.008 * [math]::Sin($Now / 730.0)
        if ($t -ge 1) {
            if ($script:animKey -ne 'idle') { Set-Animation 'idle' $true }
            if ($null -eq $script:edgeCuriousAt) {
                Update-EdgeProximity $Now (Get-EdgePointer)
            }
            if ($null -ne $script:edgeCuriousAt) {
                $edgeZ.Visibility = 'Collapsed'
                Update-SleepyPeek ($Now - $script:edgeCuriousAt) $tip
                return
            }
            if ($script:frame -ne 6) { Set-EdgeEyes 6 }
            $script:deadline = $Now + 400
        }
        $offset += ($tip - $offset) * $t
        $angle += (90 - $angle) * $t
        $lift *= (1 - $t)
        $z = (($Now - $script:edgeZStart) % 6800) / 3000.0
        # Changing Margin on every tick re-measures the whole transparent window.
        if ($z -gt 0 -and $z -lt 1) {
            $edgeZ.Visibility = 'Visible'
            $edgeZ.Opacity = [math]::Sin($z * [math]::PI)
            $script:edgeZShift.X = $script:edgeSign * $win.Width * (0.09 + 0.07 * $z)
            $script:edgeZShift.Y = $win.Height * (0.24 - 0.15 * $z)
        } elseif ($edgeZ.Opacity -ne 0) {
            $edgeZ.Opacity = 0
        }
    } else {
        $script:edgeSleepAt = $null
        $edgeZ.Visibility = 'Collapsed'
    }
    $script:edgeAngle.Angle = $angle * $script:edgeSign
    $script:edgeShift.X = [math]::Round($offset * $win.Width * $script:edgeSign)
    $script:edgeShift.Y = [math]::Round($lift * $win.Height)
}
