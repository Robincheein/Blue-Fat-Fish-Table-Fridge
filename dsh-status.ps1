# Legacy workingActivity and current DSH Desktop/Web/Headless session projections.
$script:dshSnapshots = @{}

function ConvertFrom-DshRows {
    param($Rows, [long]$Modified)
    if (-not $Rows) { return }
    $a = $Rows.workingActivity.val
    $ts = $Modified
    $state = 'idle'
    $tool = ''
    $pending = $Rows.sessionStats.val.pendingCalls
    if ($a.updatedAt -gt 0) { $ts = [long]$a.updatedAt }
    if ($Rows.userQuestions.val.questions.active -or $a.tracker.waitingReason -or $Rows.approvalState.val.pending) {
        $state = 'waiting'
    } elseif ($a.tracker.phase -eq 'tool') {
        $state = 'working'
        foreach ($item in $a.tracker.activeTools) { $tool += ' ' + $item.name + ' ' + $item.detail }
    } elseif ($a.tracker.phase -in @('thinking','waiting','streaming')) {
        $state = 'thinking'
    } elseif ($null -ne $Rows.turnBoundary.val.openTurnStartSeq -or $Rows.approvalState.val.turnOpen) {
        if ($pending -and @($pending.PSObject.Properties).Count -gt 0) { $state = 'working' }
        else { $state = 'thinking' }
    } elseif (-not $a -and -not $Rows.turnBoundary -and -not $Rows.approvalState) { return }
    return @{ state = $state; ts = $ts; source = 'dsh'; tool = $tool; file = ''; turn = $Rows.turnBoundary.val.lastTurn }
}

function Get-DshStatus {
    if (-not [IO.Directory]::Exists($dshCacheDir)) { return }
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $best = $null
    $recent = @{}
    try { $files = ([IO.DirectoryInfo]$dshCacheDir).GetFiles('*.json') } catch { return }
    foreach ($file in $files) {
        $ts = ([DateTimeOffset]$file.LastWriteTimeUtc).ToUnixTimeMilliseconds()
        if ($now - $ts -gt 600000) { continue }
        $old = $script:dshSnapshots[$file.Name]
        $item = $old
        if (-not $old -or $old.Stamp -ne $file.LastWriteTimeUtc.Ticks) {
            try {
                $data = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($file.FullName)) -ErrorAction Stop
                $status = ConvertFrom-DshRows $data.record.rows $ts
                # Short turns can finish between two projection writes.
                if ($status -and $status.state -eq 'idle' -and $status.turn -gt 0 -and
                    $status.turn -ne $old.Status.turn -and $now - $ts -lt 2500) { $status.state = 'done' }
                $item = @{ Stamp = $file.LastWriteTimeUtc.Ticks; Status = $status }
            } catch { } # Retry a partial write on the next poll.
        }
        if (-not $item) { continue }
        $recent[$file.Name] = $item
        $s = $item.Status
        if (-not $s -or $now - $s.ts -gt 600000 -or $s.state -eq 'idle') { continue }
        if ($s.state -eq 'done' -and $now - $s.ts -gt 3200) { continue }
        if (-not $best -or ($best.state -eq 'done' -and $s.state -ne 'done') -or
            (($best.state -eq 'done') -eq ($s.state -eq 'done') -and $s.ts -gt $best.ts)) { $best = $s }
    }
    $script:dshSnapshots = $recent
    return $best
}