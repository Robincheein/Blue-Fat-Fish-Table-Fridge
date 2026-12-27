# Offline WPF tests. No desktop window, user input, or pet state file is required.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$win = [Windows.Window]::new()
$win.Width = 226
$win.Height = 216
$petLayer = [Windows.Controls.Grid]::new()
$img = [Windows.Controls.Image]::new()
$img.Width = $win.Width
$img.Height = $win.Height
$script:bob = [Windows.Media.TranslateTransform]::new()
$script:skin = 'whale'
$script:sw = [Diagnostics.Stopwatch]::StartNew()
function Set-Animation($Key) { $script:animKey = $Key }
function Set-AgentOverlay {}
function Set-StatusBubble {}
function Clamp-ToScreen {}
function Save-PetState {}
function Assert-Edge($Ok, $Reason) { if (-not $Ok) { throw $Reason } }
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'edge.ps1')

$work = [Windows.SystemParameters]::WorkArea
foreach ($scale in 1.0,1.25,1.5,2.0) {
    $script:dpi = $scale
    foreach ($side in 'Left','Right') {
        $sign = if ($side -eq 'Left') { 1 } else { -1 }
        $wall = if ($side -eq 'Left') { $work.Left } else { $work.Right }
        $edge = if ($side -eq 'Left') { $work.Left } else { $work.Right - $win.Width }
        foreach ($fraction in 0.2,0.5,0.8) {
            $script:startLeft = $work.Left + 0.5 * ($work.Width - $win.Width)
            $script:startTop = $work.Top + 100
            $script:startCursor = [Windows.Point]::new(($script:startLeft + $fraction * $win.Width) * $scale, 200)
            $script:dragging = $false
            $last = [Windows.Point]::new(($wall + $sign * 4) * $scale, 200)
            $candidate = Move-PetDrag $last
            Assert-Edge ($candidate -eq $side -and [math]::Abs($win.Left - $edge) -lt 0.1) "missed $side at $scale, grip $fraction"
            Assert-Edge ($script:dragShift.X * $sign -lt 0) 'sprite must slide out as window reaches the edge'
            Complete-PetDrag $last
            Assert-Edge ($script:edgeDocked -and $script:edgeSide -eq $side) 'release must dock'
            $at = $script:turnAt
            Update-EdgeDock ($at + 120)
            Assert-Edge ($script:edgeAngle.Angle -eq 0) 'rotation started while visible'
            Update-EdgeDock ($at + 190)
            Assert-Edge ([math]::Abs($script:edgeShift.X) -gt $win.Width) 'turn must happen behind the edge'
            Update-EdgeDock ($at + 601)
            Assert-Edge ($script:edgeAngle.Angle -eq 74 * $sign -and $script:dragShift.X -eq 0) 'rest pose'
            Update-EdgeDock ($at + 6000)
            Update-EdgeDock ($at + 7100)
            Assert-Edge ([math]::Abs($script:edgeShift.X) -lt 0.3 * $win.Width) 'peek pose'
            Update-EdgeDock ($at + 181000)
            Update-EdgeDock ($at + 183000)
            Assert-Edge ($script:edgeAngle.Angle -eq 90 * $sign -and $edgeZ.Opacity -gt 0) 'hair and Zzz'
            Exit-EdgeDock -Animate
            Update-EdgeDock ($script:turnAt + 601)
            Assert-Edge (-not $script:edgeDocked -and $img.RenderTransform -eq $script:bob) 'restore full pet'
        }
    }
    Write-Host "PASS $scale x DPI, both sides and three grips"
}
$box = [Windows.Rect]::new(50,20,1600,900)
Assert-Edge ((Get-EdgePlacement -63 112 226 $box).Side -eq 'Left') 'half past left'
Assert-Edge ((Get-EdgePlacement 1537 1582 226 $box).Side -eq 'Right') 'half past right'
Assert-Edge (-not (Get-EdgePlacement 40 130 226 $box).Side) 'slight overlap should not dock'
Assert-Edge (-not (Get-EdgePlacement 1428 1580 226 $box).Side) 'slight right overlap should not dock'
Enter-EdgeDock 'Right' -Restore
Assert-Edge ($script:edgeSign -eq -1 -and -not $script:edgeTurn) 'restore saved right side'
Exit-EdgeDock
Enter-EdgeDock -Restore
Assert-Edge ($script:edgeSign -eq 1 -and -not $script:edgeTurn) 'legacy dock defaults left'
Write-Host 'PASS thresholds, work-area offset, restore and legacy position'
# Inject positions instead of moving the user's actual mouse.
function Get-EdgePointer { return $script:testPointer }
foreach ($side in 'Left','Right') {
    Exit-EdgeDock
    Enter-EdgeDock $side -Restore
    $sign = $script:edgeSign
    $near = if ($side -eq 'Left') { [Windows.Point]::new(16,82) } else { [Windows.Point]::new(210,134) }
    $far = [Windows.Point]::new(112,105)
    $script:testPointer = $far
    $script:manualSleep = $true
    Update-EdgeDock 1000
    Update-EdgeDock 2200
    $script:testPointer = $near
    Update-EdgeDock 2300
    $script:testPointer = $far
    Update-EdgeDock 2400
    Assert-Edge ($null -eq $script:edgeCuriousAt) 'fast pass woke her'
    $script:testPointer = $near
    Update-EdgeDock 2500
    Update-EdgeDock 2800
    Assert-Edge ($script:edgeCuriousAt -eq 2800) 'dwell did not trigger'
    foreach ($peak in 60,180,300,420) {
        Update-EdgeDock (2800+$peak)
        $direction = if ($peak -in 60,300) { 1 } else { -1 }
        Assert-Edge ($script:edgeShift.Y * $direction -gt 0) 'two flicks'
    }
    Update-EdgeDock 4600
    Assert-Edge ($script:edgeAngle.Angle -eq 55 * $sign -and $script:manualSleep) 'one eye'
    Update-EdgeDock 7800
    Update-EdgeDock 9400
    Assert-Edge ($null -eq $script:edgeCuriousAt -and $script:edgeAngle.Angle -eq 90 * $sign -and $edgeZ.Opacity -gt 0) 'sleep resumed without retrigger'
    $script:testPointer = $far
    Update-EdgeDock 9700
    $script:testPointer = $near
    Update-EdgeDock 10000
    Update-EdgeDock 10300
    Update-EdgeDock 11800
    Assert-Edge ($script:edgeCuriousAt -eq 10300) 'rearm on leave'
    $from = $script:edgeShift.X
    Wake-EdgePet 11800 -Click
    Update-EdgeDock 11800
    Assert-Edge ($script:edgeShift.X -eq $from) 'mid-peek click jumped'
    Update-EdgeDock 12600
    Assert-Edge ($script:edgeDocked -and $script:edgeAngle.Angle -eq 74 * $sign) 'peek click undocked'
    $script:lastInput = 13000
    Update-EdgeDock 193001
    Update-EdgeDock 195000
    $script:dpi = 1.5
    $script:startCursor = [Windows.Point]::new(100,200)
    $script:startLeft = $win.Left
    $script:startTop = $win.Top
    $script:pressed = $true
    Complete-PetDrag ([Windows.Point]::new((100 + 7*$sign),207))
    Assert-Edge ($script:edgeDocked -and $null -ne $script:edgeRiseAt -and -not $script:edgeTurn) 'hair click or small jitter caused full exit'
    $start = $script:edgeRiseAt
    Update-EdgeDock ($start + 380)
    Assert-Edge ([math]::Abs($script:edgeAngle.Angle) -gt 74 -and [math]::Abs($script:edgeAngle.Angle) -lt 90) 'wake transition'
    Update-EdgeDock ($start + 800)
    Assert-Edge ($script:edgeDocked -and $null -eq $script:edgeSleepAt -and $script:edgeAngle.Angle -eq 74*$sign) 'wake on edge'
    [void](Move-PetDrag ([Windows.Point]::new((100+40*$sign),200)))
    Assert-Edge (-not $script:edgeDocked -and $script:dragging) 'intentional pull did not undock'
    $script:dragging = $false
    Write-Host "PASS $side slow approach, two flicks, retreat, rearm, hair click, mid-peek wake and drag"
}
