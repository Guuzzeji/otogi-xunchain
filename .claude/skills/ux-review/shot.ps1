# Start the launcher, size it to Width x Height dp, drive it with posted keys and save
# PrintWindow captures (they work with the window in the background). See SKILL.md.
param([string]$Exe, [string]$Out, [string[]]$Steps, [int]$Width = 1280, [int]$Height = 800)
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int hh, uint f);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  public struct RECT { public int L, T, R, B; }
}
"@
[W]::SetProcessDPIAware() | Out-Null
$p = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -PassThru
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 100 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100; $h = [W]::FindWindow("OtogiLauncher", [NullString]::Value) }
if ($h -eq [IntPtr]::Zero) { "no window (is a launcher already open? It is single-instance)"; exit 1 }
# Sizes in dp: the window is Width x Height times the display scale. ($h is the window: PowerShell names ignore case, so never $H.)
$s = [W]::GetDpiForWindow($h) / 96.0; $W = [int]($Width * $s); $Ht = [int]($Height * $s); "dpi scale $s"
[W]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, $W, $Ht, 0x14) | Out-Null
Start-Sleep -Milliseconds 300
$c = New-Object W+RECT; [W]::GetClientRect($h, [ref]$c) | Out-Null
Start-Sleep -Milliseconds 1500
$vk = @{ up = 0x26; down = 0x28; left = 0x25; right = 0x27; enter = 0x0D; esc = 0x1B; tab = 0x09; space = 0x20 }
foreach ($s in $Steps) {
  $k, $v = $s -split ':', 2
  switch ($k) {
    "wait" { Start-Sleep -Milliseconds ([int]$v) }
    "key" {
      $code = if ($vk.ContainsKey($v)) { $vk[$v] } else { [Convert]::ToInt32($v, 16) }
      $sc = [W]::MapVirtualKey($code, 0)
      $ext = if ($code -ge 0x25 -and $code -le 0x28) { 1 -shl 24 } else { 0 }
      [W]::PostMessage($h, 0x100, [IntPtr]$code, [IntPtr](1 -bor ($sc -shl 16) -bor $ext)) | Out-Null
      [W]::PostMessage($h, 0x101, [IntPtr]$code, [IntPtr](1 -bor ($sc -shl 16) -bor $ext -bor (3 -shl 30))) | Out-Null
      Start-Sleep -Milliseconds 350
    }
    "click" {
      $x, $y = $v -split ','; $l = [IntPtr](([int]$y -shl 16) -bor [int]$x)
      [W]::PostMessage($h, 0x200, [IntPtr]0, $l) | Out-Null
      [W]::PostMessage($h, 0x201, [IntPtr]1, $l) | Out-Null
      [W]::PostMessage($h, 0x202, [IntPtr]0, $l) | Out-Null
      Start-Sleep -Milliseconds 400
    }
    "shot" {
      [W]::GetClientRect($h, [ref]$c) | Out-Null
      $bmp = New-Object System.Drawing.Bitmap $c.R, $c.B
      $g = [System.Drawing.Graphics]::FromImage($bmp); $dc = $g.GetHdc()
      [W]::PrintWindow($h, $dc, 3) | Out-Null
      $g.ReleaseHdc($dc); $g.Dispose()
      $bmp.Save((Join-Path $Out "$v.png")); $bmp.Dispose()
    }
  }
}
if (-not $p.HasExited) { $p.Kill() }
"ok"

