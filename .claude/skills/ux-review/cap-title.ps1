# Capture a window found by title prefix (WSLg windows: "Otogi XUnchain (Ubuntu)").
param([string]$Title, [string]$Out)
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class C {
  [DllImport("user32.dll")] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct RECT { public int L, T, R, B; }
}
"@
[C]::SetProcessDPIAware() | Out-Null
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 80 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100; $p = Get-Process | Where-Object { $_.MainWindowTitle -like "$Title*" } | Select-Object -First 1; if ($p) { $h = $p.MainWindowHandle; "title: $($p.MainWindowTitle)" } }
if ($h -eq [IntPtr]::Zero) { "no window"; exit 1 }
Start-Sleep -Seconds 5; $p = Get-Process | Where-Object { $_.MainWindowTitle -like "$Title*" } | Select-Object -First 1; $h = $p.MainWindowHandle
$c = New-Object C+RECT; [C]::GetClientRect($h, [ref]$c) | Out-Null
$bmp = New-Object System.Drawing.Bitmap $c.R, $c.B
$g = [System.Drawing.Graphics]::FromImage($bmp); $dc = $g.GetHdc()
[C]::PrintWindow($h, $dc, 3) | Out-Null
$g.ReleaseHdc($dc); $g.Dispose(); $bmp.Save($Out); $bmp.Dispose()
"saved $($c.R)x$($c.B)"
