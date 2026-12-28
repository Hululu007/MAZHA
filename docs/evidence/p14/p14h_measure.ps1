param(
  [string]$Label = 'standard',
  [int]$Seconds = 5,
  [string]$Layer = 'SurfaceView[com.m3catvod/com.m3catvod.MainActivity]@0(BLAST)#30769'
)
$ErrorActionPreference = 'Stop'
$adb = 'D:\dev\android-sdk\platform-tools\adb.exe'
$serial = 'RFCX61NMQQM'
$actual = New-Object 'System.Collections.Generic.HashSet[long]'
$refreshNs = 0L
$samples = 0
$deadline = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $deadline) {
  $out = & $adb -s $serial shell "dumpsys SurfaceFlinger --latency '$Layer'"
  $samples++
  foreach ($line in $out) {
    $s = "$line".Trim()
    if (-not $s) { continue }
    $parts = $s -split '\s+'
    if ($parts.Count -eq 1 -and $parts[0] -match '^\d+$') {
      if ($refreshNs -eq 0L) { $refreshNs = [long]$parts[0] }
      continue
    }
    if ($parts.Count -ge 3 -and $parts[0] -match '^\d+$' -and $parts[1] -match '^\d+$') {
      $a = [long]$parts[1]
      # SurfaceFlinger reports Int64.MaxValue as the actualPresentTime of a
      # queued-but-not-yet-presented buffer; exclude it from cadence stats.
      if ($a -gt 0L -and $a -lt 9223372036854775807L) { [void]$actual.Add($a) }
    }
  }
  Start-Sleep -Milliseconds 160
}
$times = @($actual | Sort-Object)
if ($times.Count -lt 2) { throw "Not enough frames captured for $Label (count=$($times.Count))" }
$intervals = New-Object System.Collections.Generic.List[double]
for ($i = 1; $i -lt $times.Count; $i++) {
  $intervals.Add(([double]($times[$i] - $times[$i-1])) / 1000000.0)
}
$sorted = @($intervals | Sort-Object)
$n = $sorted.Count
$p50 = $sorted[[math]::Min($n - 1, [math]::Floor(($n - 1) * 0.50))]
$p95 = $sorted[[math]::Min($n - 1, [math]::Floor(($n - 1) * 0.95))]
$p99 = $sorted[[math]::Min($n - 1, [math]::Floor(($n - 1) * 0.99))]
$sum = 0.0
$over167 = 0
$over33 = 0
foreach ($v in $sorted) {
  $sum += $v
  if ($v -gt 16.7) { $over167++ }
  if ($v -gt 33.4) { $over33++ }
}
$avg = $sum / $n
$durationSec = ([double]($times[$times.Count-1] - $times[0])) / 1000000000.0
$fps = [double]($times.Count - 1) / $durationSec
$refreshMs = [double]$refreshNs / 1000000.0
$summary = @(
  "P14H_FRAMES label=$Label"
  "layer=$Layer"
  "refresh_period_ns=$refreshNs refresh_ms=$refreshMs nominal_hz=$([math]::Round(1000.0 / $refreshMs, 2))"
  "dumpsys_samples=$samples seconds_requested=$Seconds"
  "frames=$($times.Count) intervals=$n span_s=$([math]::Round($durationSec, 3)) produced_fps=$([math]::Round($fps, 2))"
  "interval_ms avg=$([math]::Round($avg, 3)) p50=$([math]::Round($p50, 3)) p95=$([math]::Round($p95, 3)) p99=$([math]::Round($p99, 3)) max=$([math]::Round($sorted[$n-1], 3))"
  "intervals_gt_16_7ms=$over167 intervals_gt_33_4ms=$over33"
)
$summary | Set-Content -Encoding utf8 "..\_p13\p14h_frames_$Label.txt"
$csv = New-Object System.Collections.Generic.List[string]
$csv.Add('frame_index,actual_present_ns,interval_ms')
for ($i = 0; $i -lt $times.Count; $i++) {
  $delta = if ($i -eq 0) { '' } else { ([string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0:F3}', ([double]($times[$i] - $times[$i-1])) / 1000000.0)) }
  $csv.Add("$i,$($times[$i]),$delta")
}
$csv | Set-Content -Encoding ascii "..\_p13\p14h_frames_$Label.csv"
$summary | ForEach-Object { Write-Output $_ }
