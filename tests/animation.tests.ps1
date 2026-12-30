# Use a deterministic clock with actual WPF images. No visible window or session data.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$root = Split-Path -Parent $PSScriptRoot
$assetRoot = Join-Path $root 'assets'
$timings = Get-Content (Join-Path $assetRoot 'timings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$img = [Windows.Controls.Image]::new()
$thoughtImg = [Windows.Controls.Image]::new()
$script:sw = @{ ElapsedMilliseconds = 0L }
$script:frameCache = @{}
$script:skin = 'whale'
$script:motionTimer = [Windows.Threading.DispatcherTimer]::new()
$script:agentState = 'idle'
. (Join-Path $root 'animation.ps1')

function Assert-Motion($Ok, $Label) {
    if (-not $Ok) { throw "FAIL $Label" }
    Write-Host "PASS $Label"
}

Set-Animation 'smile-hearts'
$first = $img.Source
Assert-Motion ($first.IsFrozen -and $null -eq $script:frames[1].Img) 'cold switch loads one frozen frame'
Update-PetMotion
Assert-Motion ($script:frames[1].Img.IsFrozen -and $null -eq $script:frames[2].Img) 'spare time prepares only the next image'
foreach ($i in 1..30) {
    $script:sw.ElapsedMilliseconds = 100L * $i + 23
    Update-PetMotion
    if ($script:frame -ne ($i % 16) -or $script:deadline -ne 100 * ($i + 1)) { throw "drift on frame $i" }
}
Assert-Motion ($script:deadline -eq 3100) 'late ticks do not stretch loop timing'
Set-Animation 'smile-hearts'
Assert-Motion ($script:frame -eq 14) 'duplicate loop request does not restart'
$script:sw.ElapsedMilliseconds = 3210L
Update-PetMotion
Assert-Motion ($script:frame -eq 0 -and $img.Source -eq $first) 'catch up without decoding skipped poses'
$script:sw.ElapsedMilliseconds = 300000L
$script:lastInput = 300000L
Update-PetMotion
Assert-Motion ($script:frame -eq 1 -and $script:deadline -eq 300100) 'long suspend resumes without backlog'
Set-Animation 'eyes-close' $false 'doze'
foreach ($elapsed in 200,550,1000) {
    $script:sw.ElapsedMilliseconds = 300000L + $elapsed
    Update-PetMotion
}
Assert-Motion ($script:animKey -eq 'doze' -and $script:frame -eq 0) 'variable duration clip chains into sleep'
$script:overlayFrames = @{ thinking = @($first, $img.Source) }
$script:overlayDurs = @{ thinking = @(220,170) }
$script:overlayKind = 'thinking'
$script:overlayFrame = 0
$script:overlayDeadline = 301220L
$script:sw.ElapsedMilliseconds = 301241L
Update-PetMotion
Assert-Motion ($script:overlayFrame -eq 1 -and $script:overlayDeadline -eq 301390) 'overlay holds its own timeline'
$script:overlayKind = ''
$petLayer = [Windows.Controls.Grid]::new()
. (Join-Path $root 'edge.ps1')
Set-Animation 'idle'
Set-EdgeEyes 6
Assert-Motion ($img.Source -and $img.Source -eq $script:frames[6].Img) 'sleepy peek can request an uncached pose'
$count = 0
foreach ($clip in $timings.PSObject.Properties) {
    $sequence = Get-AnimationFrames $clip.Name
    if ($sequence.Count -ne $clip.Value.Count) { throw "missing frame in $($clip.Name)" }
    foreach ($sprite in $sequence) {
        $bmp = Get-PetFrameBitmap $sprite
        if ($bmp.PixelWidth -ne 301 -or $bmp.PixelHeight -ne 288 -or -not $bmp.IsFrozen) { throw $sprite.Path }
        $count++
    }
}
Assert-Motion ($count -gt 0) "$count original frames decoded and frozen"

Assert-Motion ($script:frameCache.Count -le 6 -and $script:clipRecency.Count -eq $script:frameCache.Count) 'bounded recent clip cache'
$script:edgeDocked = $false
Set-Animation 'sleeping'
Update-PetMotion
Assert-Motion ($script:motionTimer.Interval.TotalMilliseconds -eq 330) 'desk sleep timer waits for a real frame change'
Set-Animation 'drag'
Assert-Motion ($script:motionTimer.Interval.TotalMilliseconds -le 16 -and $img.Source) 'input interrupts a long frame immediately'
Set-Animation 'idle'
Set-EdgeEyes 6
Assert-Motion ($img.Source -eq $script:frames[6].Img -and $script:frameCache.Count -le 6) 'evicted pose reloads for dock wake'
