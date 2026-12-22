# Screenshot the Crossrunner window to a PNG.
#
#   powershell -ExecutionPolicy Bypass -File snap.ps1 -Out shot.png [-Wait 13] [-ProcessId N]
#
# Waits for the window to appear (of process N, or any Crossrunner), moves it
# onto the main screen if it's off screen (Crossrunner remembers positions
# from a monitor that may be gone), brings it to the front, waits -Wait
# seconds (boot takes about 13), then captures the window as it is on screen.

param(
    [Parameter(Mandatory = $true)][string]$Out,
    [double]$Wait = 0,
    [int]$ProcessId = 0
)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class SnapWin {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int ht, bool repaint);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    public struct RECT { public int L, T, R, B; }
}
'@
[SnapWin]::SetProcessDPIAware() | Out-Null     # real pixels, not scaled ones

function Find-Crossrunner {
    if ($ProcessId) { Get-Process -Id $ProcessId -ErrorAction SilentlyContinue }
    else { Get-Process Crossrunner -ErrorAction SilentlyContinue | Select-Object -First 1 }
}

$p = $null
for ($i = 0; $i -lt 80; $i++) {                 # up to 20 s for the window
    $p = Find-Crossrunner
    if ($p -and $p.MainWindowHandle -ne 0) { break }
    Start-Sleep -Milliseconds 250
}
if (-not $p -or $p.MainWindowHandle -eq 0) { Write-Error "no Crossrunner window"; exit 1 }
$h = $p.MainWindowHandle

$r = New-Object SnapWin+RECT
[SnapWin]::GetWindowRect($h, [ref]$r) | Out-Null
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
if ($r.L -lt 0 -or $r.T -lt 0 -or $r.R -gt $screen.Width -or $r.B -gt $screen.Height) {
    $w = [Math]::Min($r.R - $r.L, $screen.Width - 60)
    $ht = [Math]::Min($r.B - $r.T, $screen.Height - 60)
    [SnapWin]::MoveWindow($h, 30, 30, $w, $ht, $true) | Out-Null
}
[SnapWin]::SetForegroundWindow($h) | Out-Null

if ($Wait -gt 0) { Start-Sleep -Milliseconds ([int]($Wait * 1000)) }

[SnapWin]::GetWindowRect($h, [ref]$r) | Out-Null
$w = $r.R - $r.L; $ht = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap $w, $ht
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size)
$bmp.Save([System.IO.Path]::GetFullPath($Out), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
"snap: $Out (${w}x${ht})"
