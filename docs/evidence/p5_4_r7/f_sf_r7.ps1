$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$adb = "D:\dev\android-sdk\platform-tools\adb.exe"
$dir = "C:\pt\p5_4_r7"

function EvTap([int]$x, [int]$y) { & $adb shell input tap $x $y 2>$null | Out-Null }
function EvDown([int]$x, [int]$y) { & $adb shell input motionevent DOWN $x $y 2>$null | Out-Null }
function EvMove([int]$x, [int]$y) { & $adb shell input motionevent MOVE $x $y 2>$null | Out-Null }
function EvCancel([int]$x, [int]$y) { & $adb shell input motionevent CANCEL $x $y 2>$null | Out-Null }

$listLine = (& $adb shell "dumpsys SurfaceFlinger --list | grep 'SurfaceView\[com.m3catvod/com.m3catvod.MainActivity\]@0(BLAST)' | head -1" 2>$null) | Out-String
$layer = [regex]::Match($listLine, 'SurfaceView\[com\.m3catvod/com\.m3catvod\.MainActivity\]@0\(BLAST\)#\d+').Value
Write-Host "layer=$layer"

function Latency([string]$file, [int]$n) {
  Remove-Item $file -ErrorAction SilentlyContinue
  for ($i = 0; $i -lt $n; $i++) {
    $o = & $adb shell "dumpsys SurfaceFlinger --latency '$layer'" 2>$null
    Add-Content -Path $file -Value ("### " + [DateTime]::UtcNow.ToString("o"))
    Add-Content -Path $file -Value $o
    Start-Sleep -Milliseconds 160
  }
}

& $adb shell "dumpsys meminfo com.m3catvod | grep 'TOTAL PSS' | head -1" 2>$null

# S1: playing, HUD hidden
Start-Sleep -Milliseconds 3600
Latency "$dir\sf_s1.txt" 22

# S2: HUD shown via drag hold (high glass)
EvTap 928 1650; Start-Sleep -Milliseconds 320
EvDown 900 1945; Start-Sleep -Milliseconds 100
EvMove 920 1945; Start-Sleep -Milliseconds 100
EvMove 960 1945; Start-Sleep -Milliseconds 300
Latency "$dir\sf_s2.txt" 22
EvCancel 960 1945
Start-Sleep -Milliseconds 3700

& $adb shell "dumpsys meminfo com.m3catvod | grep 'TOTAL PSS' | head -1" 2>$null
& $adb shell "dumpsys meminfo com.m3catvod | grep -E 'Pss Total|Graphics|GL|Unknown' | head -6" 2>$null
Write-Host "done"
