$ErrorActionPreference = 'Continue'
$adb = 'D:\dev\android-sdk\platform-tools\adb.exe'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$csv = Join-Path $root 'p15fr1_stability.csv'
$status = Join-Path $root 'p15fr1_stability.status.txt'
$meta = Join-Path $root 'p15fr1_stability_meta.txt'
$start = Get-Date
"STABILITY_STATUS=RUNNING`nSTART=$($start.ToString('yyyy-MM-dd HH:mm:ss'))`nSAMPLES=31 (0..30 every 60s, 30 min span)`nDEVICE=Fold6 SM-W9025 inner 1856x2160 420dpi`nAPP=com.m3catvod build 2596 (versionCode 4596)`nMETHOD=real Bilibili VOD playback via UnifiedDetail continue; SurfaceFlinger --latency parsed for last frame window; meminfo/battery/top activity sampled each minute; KEYCODE_WAKEUP each sample`n" | Set-Content -Encoding UTF8 $meta
$header = 'sample,time,level,battery_temp_c,mem_total_pss_kb,frame_count,fps,lat_avg_ms,lat_max_ms,gap_avg_ms,gap_max_ms,gaps_gt33,top_activity,wakefulness,layer_event'
$header | Set-Content -Encoding UTF8 $csv
'STABILITY_STATUS=RUNNING' | Set-Content -Encoding UTF8 $status

for ($i = 0; $i -le 30; $i++) {
    $time = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    & $adb shell input keyevent KEYCODE_WAKEUP 2>$null | Out-Null
    $batteryText = (& $adb shell dumpsys battery 2>$null) -join "`n"
    $level = if ($batteryText -match 'level:\s*(\d+)') { $Matches[1] } else { '' }
    $temp = if ($batteryText -match 'temperature:\s*(\d+)') { [math]::Round(([int]$Matches[1]) / 10.0, 1) } else { '' }
    $memText = (& $adb shell dumpsys meminfo com.m3catvod 2>$null) -join "`n"
    $mem = if ($memText -match '(?m)^\s*TOTAL\s+(\d+)') { $Matches[1] } else { '' }
    $topLine = ((& $adb shell "dumpsys activity activities | grep topResumedActivity | head -1" 2>$null) -join ' ').Trim()
    $top = if ($topLine -match 'com\.m3catvod/\.MainActivity') { 'com.m3catvod/.MainActivity' } elseif ($topLine.Length -gt 0) { 'other' } else { '' }
    $powerText = (& $adb shell dumpsys power 2>$null) -join "`n"
    $wake = if ($powerText -match 'mWakefulness=(\w+)') { $Matches[1] } else { '' }
    $layerLine = ((& $adb shell "dumpsys SurfaceFlinger --list | grep m3catvod | grep 'BLAST' | head -1" 2>$null) -join ' ').Trim()
    $layer = $layerLine -replace '^RequestedLayerState\{', '' -replace ' parentId=.*$', ''
    $frameCount = 0; $fps = ''; $latAvg = ''; $latMax = ''; $gapAvg = ''; $gapMax = ''; $gt33 = 0; $event = ''
    if ($layer.Length -gt 0) {
        $latText = (& $adb shell "dumpsys SurfaceFlinger --latency '$layer'" 2>$null)
        $rows = @()
        if ($latText -and $latText.Count -gt 1) {
            $rows = $latText | Select-Object -Skip 1
        }
        $valid = @()
        foreach ($r in $rows) {
            if (-not $r) { continue }
            $p = ($r -split '\s+') | Where-Object { $_ -ne '' }
            if ($p.Count -lt 2) { continue }
            $desired = 0.0; $actual = 0.0
            if (-not [double]::TryParse($p[0], [ref]$desired)) { continue }
            if (-not [double]::TryParse($p[1], [ref]$actual)) { continue }
            if ($desired -le 0 -or $actual -le 0) { continue }
            $d = $actual - $desired
            if ($d -lt 0 -or $d -ge 1000000000) { continue }
            $valid += [pscustomobject]@{ Desired = $desired; Actual = $actual; Lat = $d }
        }
        if ($valid.Count -gt 0) {
            $ordered = $valid | Sort-Object Actual
            $frameCount = $ordered.Count
            $latVals = @($ordered | ForEach-Object { $_.Lat / 1000000.0 })
            $latAvg = [math]::Round((($latVals | Measure-Object -Average).Average), 2)
            $latMax = [math]::Round((($latVals | Measure-Object -Maximum).Maximum), 2)
            if ($ordered.Count -ge 2) {
                $spanNs = $ordered[-1].Actual - $ordered[0].Actual
                if ($spanNs -gt 0) { $fps = [math]::Round((($ordered.Count - 1) * 1000000000.0 / $spanNs), 1) }
                $gaps = @()
                for ($j = 1; $j -lt $ordered.Count; $j++) {
                    $gaps += ($ordered[$j].Actual - $ordered[$j - 1].Actual) / 1000000.0
                }
                if ($gaps.Count -gt 0) {
                    $gapAvg = [math]::Round((($gaps | Measure-Object -Average).Average), 2)
                    $gapMax = [math]::Round((($gaps | Measure-Object -Maximum).Maximum), 2)
                    $gt33 = @($gaps | Where-Object { $_ -gt 33.3 }).Count
                }
            }
            $event = 'frames'
        } else { $event = 'no-valid-frames' }
    } else { $event = 'no-layer' }
    $line = "$i,$time,$level,$temp,$mem,$frameCount,$fps,$latAvg,$latMax,$gapAvg,$gapMax,$gt33,$top,$wake,$event"
    Add-Content -Encoding UTF8 $csv $line
    if ($i -lt 30) {
        $next = $start.AddSeconds(($i + 1) * 60)
        $delayMs = [int][math]::Max(0, ($next - (Get-Date)).TotalMilliseconds)
        Start-Sleep -Milliseconds $delayMs
    }
}
"STABILITY_STATUS=DONE`nEND=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Set-Content -Encoding UTF8 $status
