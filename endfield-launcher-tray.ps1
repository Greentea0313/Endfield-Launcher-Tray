# Endfield Launcher Tray
#
# Starts the GRYPHLINK launcher for Arknights: Endfield, waits until the game
# window appears, then sends the launcher to the system tray by pressing its
# close button (WM_CLOSE). The launcher's close setting must be
# "Minimize to the system tray" for it to go to the tray instead of exiting.
#
# It does not touch the game process, game files or memory. It only finds the
# launcher's window and sends it the same message as clicking its X button.
#
# Runs elevated, because the launcher (Games.exe) and the game (Endfield.exe)
# both run as administrator, and Windows does not let a normal process send
# window messages to an elevated one.

$ErrorActionPreference = 'SilentlyContinue'

$DelayAfterGameWindowSec = 5     # wait after the game window appears
$GameProcName            = 'Endfield'
$LauncherProcName        = 'Games'
$LauncherWindowTitle     = 'GRYPHLINK'
$LogFile = Join-Path $PSScriptRoot 'launcher-tray.log'

function Write-Log($msg) {
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $msg" | Out-File -FilePath $LogFile -Append -Encoding utf8
}

# Keep the log small
if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 200KB) { Remove-Item $LogFile }

# Finds the GRYPHLINK install folder from its uninstall entry, else C:\GRYPHLINK
function Find-LauncherRoot {
    $keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    foreach ($e in Get-ItemProperty $keys | Where-Object { $_.DisplayName -eq 'GRYPHLINK' }) {
        $dir = $e.InstallLocation
        if (-not $dir -and $e.DisplayIcon) { $dir = Split-Path ($e.DisplayIcon -replace ',\d+$', '' -replace '"', '') }
        if ($dir -and (Test-Path (Join-Path $dir 'Launcher.exe'))) { return $dir.TrimEnd('\') + '\' }
    }
    if (Test-Path 'C:\GRYPHLINK\Launcher.exe') { return 'C:\GRYPHLINK\' }
    return $null
}

# The real launcher process (Games.exe inside the GRYPHLINK folder)
function Get-LauncherProcesses($root) {
    Get-Process -Name $LauncherProcName | Where-Object {
        $_.Path -and $_.Path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)
    }
}

# Finds the launcher's main visible window and sends it WM_CLOSE
Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class LauncherWin {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    struct RECT { public int L, T, R, B; }
    public static IntPtr FindMain(uint pid, string title) {
        IntPtr best = IntPtr.Zero; long bestArea = 0;
        EnumWindows((h, l) => {
            uint p; GetWindowThreadProcessId(h, out p);
            if (p == pid && IsWindowVisible(h)) {
                var sb = new StringBuilder(256); GetWindowText(h, sb, 256);
                if (sb.ToString() == title) {
                    RECT r; GetWindowRect(h, out r);
                    long a = (long)(r.R - r.L) * (r.B - r.T);
                    if (a > bestArea) { bestArea = a; best = h; }
                }
            }
            return true;
        }, IntPtr.Zero);
        return best;
    }
}
'@

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Log 'Not elevated: relaunching as administrator.'
    Start-Process powershell.exe -Verb RunAs -WindowStyle Minimized -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
    exit
}

$root = Find-LauncherRoot
if (-not $root) {
    Write-Log 'GRYPHLINK launcher not found. Is it installed?'
    exit 1
}

# Start the launcher through ShellExecute with an explicit "normal window"
# show state. Otherwise the hidden state of this PowerShell window is passed
# down through Launcher.exe to Games.exe and the launcher stays invisible.
Write-Log "Starting launcher from $root"
Start-Process -FilePath (Join-Path $root 'Launcher.exe') -ArgumentList '--game=endfield' -WorkingDirectory $root -Verb Open -WindowStyle Normal

$start = Get-Date
$lastLauncherSeen = Get-Date

while ($true) {
    Start-Sleep -Seconds 2

    $game = Get-Process -Name $GameProcName | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
    if ($game) {
        Write-Log "Game window detected (PID $($game.Id)). Sending launcher to tray in $DelayAfterGameWindowSec s."
        Start-Sleep -Seconds $DelayAfterGameWindowSec

        $sent = $false
        foreach ($p in Get-LauncherProcesses $root) {
            $h = [LauncherWin]::FindMain([uint32]$p.Id, $LauncherWindowTitle)
            if ($h -ne [IntPtr]::Zero) {
                [void][LauncherWin]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)   # WM_CLOSE
                Write-Log "Sent close to launcher window (PID $($p.Id))."
                $sent = $true
                Start-Sleep -Seconds 3
                if (-not (Get-Process -Id $p.Id)) {
                    Write-Log 'Launcher exited. Its close setting is probably "Exit app".'
                } elseif ([LauncherWin]::IsWindowVisible($h)) {
                    Write-Log 'Launcher window is still visible (a close-confirmation dialog may be open).'
                } else {
                    Write-Log 'Launcher is now in the system tray.'
                }
            }
        }
        if (-not $sent) { Write-Log 'No visible launcher window found (already in the tray?).' }
        break
    }

    if (Get-LauncherProcesses $root) {
        $lastLauncherSeen = Get-Date
    } elseif (((Get-Date) - $lastLauncherSeen).TotalSeconds -gt 60) {
        Write-Log 'Launcher closed without starting the game. Exiting.'
        break
    }

    # Give up after 3 hours (e.g. a long download left running)
    if (((Get-Date) - $start).TotalHours -gt 3) {
        Write-Log 'Timed out waiting for the game. Exiting.'
        break
    }
}
