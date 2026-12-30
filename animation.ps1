# Keep the active clip and recent poses. Each decoded 301 x 288 frame is about 340 KiB.
$script:clipRecency = [Collections.Generic.List[string]]::new()
$script:clipLimit = 6

function Load-Bitmap([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        $bmp = [Windows.Media.Imaging.BitmapImage]::new()
        $bmp.BeginInit()
        $bmp.CacheOption = [Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.StreamSource = $stream
        $bmp.EndInit()
        $bmp.Freeze()
        return $bmp
    } finally { $stream.Dispose() }
}

# Keep metadata for the clip, but decode only the first image on a switch.
# Further ticks prepare one image at a time while there is time to spare.
function Get-AnimationFrames {
    param([string]$Key)
    if (-not $timings.$Key) { $Key = 'idle' }
    $cacheKey = $script:skin + '/' + $Key
    [void]$script:clipRecency.Remove($cacheKey)
    $script:clipRecency.Add($cacheKey)
    if ($script:clipRecency.Count -gt $script:clipLimit) {
        $script:frameCache.Remove($script:clipRecency[0])
        $script:clipRecency.RemoveAt(0)
    }
    if (-not $script:frameCache.ContainsKey($cacheKey)) {
        $dir = [IO.Path]::Combine($assetRoot, $Key)
        $script:frameCache[$cacheKey] = @(foreach ($entry in $timings.$Key) {
            @{ Path = [IO.Path]::Combine($dir, $entry.file); Dur = [Math]::Max(1, [int]$entry.dur); Img = $null }
        })
    }
    return ,$script:frameCache[$cacheKey]
}

function Get-PetFrameBitmap {
    param($Frame)
    if ($null -eq $Frame.Img) { $Frame.Img = Load-Bitmap $Frame.Path }
    return $Frame.Img
}

function Set-Animation {
    param([string]$Key, [bool]$Loop = $true, [string]$After = 'idle')
    if ($Loop -and $script:loop -and $script:animKey -eq $Key) { return }
    $frames = Get-AnimationFrames $Key
    $img.Source = Get-PetFrameBitmap $frames[0]
    $script:actionStartedAt = $script:sw.ElapsedMilliseconds
    $script:animKey = $Key
    $script:frames = $frames
    $script:frame = 0
    $script:loop = $Loop
    $script:after = $After
    $script:deadline = $script:actionStartedAt + $frames[0].Dur
    # An input event can start a new clip while the timer is waiting on a long idle frame.
    if ($script:motionTimer -and $script:motionTimer.Interval.TotalMilliseconds -gt 16) {
        $script:motionTimer.Interval = [TimeSpan]::FromMilliseconds(16)
    }
    if ($Key -eq 'idle' -and $Loop) {
        $script:nextVariation = $script:actionStartedAt + (Get-Random -Minimum 14000 -Maximum 34000)
    }
}

function Update-Animation {
    $now = $script:sw.ElapsedMilliseconds
    if ($script:edgeDocked) {
        Update-EdgeDock $now
        if ($script:edgeTurn) { return }
    }

    if ($null -eq $script:frames) { return }
    if ($now -ge $script:deadline) {
        # Use the original timeline, not the arrival time of each timer tick.
        # On resume from sleep, rebase instead of replaying a long backlog.
        if ($now - $script:deadline -gt 250) { $script:deadline = $now }
        do {
            $script:frame++
            if ($script:frame -ge $script:frames.Count) {
                if (-not $script:loop) {
                    Set-Animation $script:after $true
                    return
                }
                $script:frame = 0
            }
            $f = $script:frames[$script:frame]
            $script:deadline += $f.Dur
        } while ($now -ge $script:deadline)
        $img.Source = Get-PetFrameBitmap $f
    }

    if ($script:edgeDocked -or $script:chatBusy -or $script:dragging) { return }
    if ($script:agentState -eq 'idle' -and
        $script:animKey -eq 'idle' -and $script:loop -and $now -ge $script:nextVariation) {
        $pick = @('idle-look', 'idle-spout', 'swim', 'music') | Get-Random
        Set-Animation $pick $false 'idle'
        $script:nextVariation = $now + (Get-Random -Minimum 16000 -Maximum 38000)
        return
    }

    if ($script:agentState -eq 'idle' -and
        $script:animKey -ne 'sleeping' -and $script:animKey -ne 'waking' -and
        (($now - $script:lastInput) -gt 180000)) {
        Set-Animation 'sleeping' $true
    }
}

function Update-OverlayAnimation {

    $kind = $script:overlayKind
    $frames = $script:overlayFrames[$kind]
    $durs = $script:overlayDurs[$kind]

    $now = $script:sw.ElapsedMilliseconds
    if ($now -lt $script:overlayDeadline) { return }

    if ($now - $script:overlayDeadline -gt 250) { $script:overlayDeadline = $now }
    do {
        $script:overlayFrame = ($script:overlayFrame + 1) % $frames.Count
        $script:overlayDeadline += $durs[$script:overlayFrame]
    } while ($now -ge $script:overlayDeadline)
    if ($kind -eq 'working') { $codeImg.Source = $frames[$script:overlayFrame] }
    else { $thoughtImg.Source = $frames[$script:overlayFrame] }
}

# Share one WPF timer between the sprite, agent overlay and edge gestures.
function Update-PetMotion {
    $started = $script:sw.ElapsedMilliseconds
    Update-Animation
    $animatedOverlay = $script:overlayKind -and $script:overlayFrames[$script:overlayKind].Count -gt 1
    if ($animatedOverlay) { Update-OverlayAnimation }
    $due = $script:deadline
    if ($script:edgeTurn) { $due = $script:sw.ElapsedMilliseconds + 12 }
    if ($animatedOverlay -and $script:overlayDeadline -lt $due) { $due = $script:overlayDeadline }

    $now = $script:sw.ElapsedMilliseconds
    $limit = 500
    if ($script:edgeDocked) {
        $limit = 120
        if ($null -ne $script:edgeSleepAt) {
            $limit = if ($null -ne $script:edgeNearAt) { 30 } elseif ($edgeZ.Opacity -gt 0) { 48 } else { 75 }
        }
        if ($script:edgeTurn -or $null -ne $script:edgeRiseAt -or $null -ne $script:edgeCuriousAt -or
            $script:edgeLookUntil -gt $now -or ($null -ne $script:edgeSleepAt -and $now - $script:edgeSleepAt -lt 1050)) {
            $limit = 12
        }
    }
    if (-not $script:edgeTurn -and (-not $script:edgeDocked -or $null -eq $script:edgeSleepAt) -and $due - $now -gt 18) {
        $next = $script:frame + 1
        if ($next -lt $script:frames.Count -and $null -eq $script:frames[$next].Img) {
            [void](Get-PetFrameBitmap $script:frames[$next])
        }
    }
    # Do not let a long frame hide a wake-up, upcoming peek or idle variation.
    if ($script:edgeDocked -and $null -eq $script:edgeSleepAt -and $script:edgeNext -gt $now) {
        $due = [math]::Min([long]$due, [long]$script:edgeNext)
    } elseif (-not $script:edgeDocked -and $script:animKey -eq 'idle' -and $script:nextVariation -gt $now) {
        $due = [math]::Min([long]$due, [long]$script:nextVariation)
    }
    $delay = [Math]::Max(1L, [Math]::Min([long]$limit, ($due - $script:sw.ElapsedMilliseconds)))
    if ($script:motionTimer.Interval.TotalMilliseconds -ne $delay) {
        $script:motionTimer.Interval = [TimeSpan]::FromMilliseconds($delay)
    }

    # Report only significant stalls, not ordinary long poses, suspend or chat contents.
    $finished = $script:sw.ElapsedMilliseconds
    $late = if ($script:nextMotionAt) { $started - $script:nextMotionAt } else { 0L }
    $script:nextMotionAt = $finished + $delay
    if ((($late -ge 250 -and $late -lt 10000) -or ($finished - $started -ge 250)) -and
        $finished -gt $script:nextMotionReport -and $script:ChatDataDir) {
        $script:nextMotionReport = $finished + 60000
        try {
            $path = [IO.Path]::Combine($script:ChatDataDir,'motion-stalls.log')
            $file = [IO.FileInfo]::new($path)
            if (-not $file.Directory.Exists) { [void]$file.Directory.Create() }
            $line = '{0:s} v{1} lateMs={2} tickMs={3} lastPollMs={4} dock={5} clips={6} rows={7}' -f
                [datetime]::Now, $script:ChatVersion, $late, ($finished - $started), $script:lastAgentPollMs,
                $script:edgeDocked, $script:frameCache.Count, $script:chatRows.Count
            $line += [Environment]::NewLine
            if ($file.Exists -and $file.Length -ge 16384) { [IO.File]::WriteAllText($path,$line) }
            else { [IO.File]::AppendAllText($path,$line) }
        } catch { }
    }
}
