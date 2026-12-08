# 제거: 바탕화면 바로가기와 %LOCALAPPDATA%\EndfieldLauncherTray 폴더를 지웁니다.
param(
    [string]$InstallDir  = (Join-Path $env:LOCALAPPDATA 'EndfieldLauncherTray'),
    [string]$ShortcutDir = [Environment]::GetFolderPath('Desktop')
)

$lnkPath = Join-Path $ShortcutDir '엔드필드 (런처 트레이).lnk'

if (Test-Path $lnkPath)    { Remove-Item $lnkPath -Force;              Write-Host "삭제함: $lnkPath" }
if (Test-Path $InstallDir) { Remove-Item $InstallDir -Recurse -Force;  Write-Host "삭제함: $InstallDir" }

Write-Host ''
Write-Host '제거가 끝났습니다. 런처의 닫기 설정은 그대로이니 필요하면 직접 바꿔 주세요.' -ForegroundColor Green
