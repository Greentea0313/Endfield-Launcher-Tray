# 설치: 스크립트를 %LOCALAPPDATA%\EndfieldLauncherTray 에 복사하고
# 바탕화면에 관리자 권한으로 실행되는 바로가기를 만듭니다.
param(
    [string]$InstallDir  = (Join-Path $env:LOCALAPPDATA 'EndfieldLauncherTray'),
    [string]$ShortcutDir = [Environment]::GetFolderPath('Desktop')
)

$ErrorActionPreference = 'Stop'
$ShortcutName = '엔드필드 (런처 트레이).lnk'
$ScriptName   = 'endfield-launcher-tray.ps1'

try {
    $src = Join-Path $PSScriptRoot $ScriptName
    if (-not (Test-Path $src)) { throw "$ScriptName 파일을 찾을 수 없습니다. install.ps1과 같은 폴더에 있어야 합니다." }

    # 스크립트 복사
    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $dst = Join-Path $InstallDir $ScriptName
    Copy-Item $src $dst -Force
    Unblock-File $dst -ErrorAction SilentlyContinue

    # 바로가기 아이콘: 엔드필드 실행 파일, 없으면 GRYPHLINK 런처
    $icon = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe,0"
    $keys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    $entry = Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq 'GRYPHLINK' } | Select-Object -First 1
    $root = if ($entry -and $entry.InstallLocation) { $entry.InstallLocation } else { 'C:\GRYPHLINK' }
    if (Test-Path (Join-Path $root 'Launcher.exe')) {
        $icon = (Join-Path $root 'Launcher.exe') + ',0'
        $game = Get-ChildItem (Join-Path $root 'games') -Filter 'Endfield.exe' -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($game) { $icon = $game.FullName + ',0' }
    } else {
        Write-Warning "GRYPHLINK 설치 폴더를 찾지 못했습니다. 바로가기는 만들지만, 실행 시 런처를 찾지 못하면 로그에 기록됩니다."
    }

    # 바로가기 만들기
    $lnkPath = Join-Path $ShortcutDir $ShortcutName
    $sh  = New-Object -ComObject WScript.Shell
    $lnk = $sh.CreateShortcut($lnkPath)
    $lnk.TargetPath       = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dst`""
    $lnk.WorkingDirectory = $InstallDir
    $lnk.IconLocation     = $icon
    $lnk.WindowStyle      = 7   # 최소화 상태로 시작
    $lnk.Description      = '엔드필드를 실행하고, 게임이 켜지면 GRYPHLINK 런처를 트레이로 보냅니다'
    $lnk.Save()

    # "관리자 권한으로 실행" 표시 (LinkFlags의 RunAsUser 비트)
    $bytes = [IO.File]::ReadAllBytes($lnkPath)
    $bytes[0x15] = $bytes[0x15] -bor 0x20
    [IO.File]::WriteAllBytes($lnkPath, $bytes)

    Write-Host ''
    Write-Host '설치가 끝났습니다.' -ForegroundColor Green
    Write-Host "  스크립트 : $dst"
    Write-Host "  바로가기 : $lnkPath"
    Write-Host ''
    Write-Host '마지막으로 GRYPHLINK 런처에서 [설정 > 닫기 설정]을 "시스템 트레이로 최소화"로 바꿔 주세요.'
    Write-Host '그렇지 않으면 런처가 트레이로 가지 않고 완전히 종료됩니다.'
}
catch {
    Write-Host ''
    Write-Host "설치하지 못했습니다: $($_.Exception.Message)" -ForegroundColor Red
}
