# agent-office: cai dat va chay bang 1 click tren Windows.
# Goi tu CaiDat-1Click.bat (bam dup), hoac:
#   powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1                 hoi chon Docker / khong Docker
#   powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1 -Mode docker    chay bang Docker Desktop
#   powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1 -Mode native    chay khong Docker (qua WSL2)
#   powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1 -Start          chi bat lai office da cai
# Script nay khong can quyen admin, tru lan dau cai WSL2 (che do native).
param(
  [ValidateSet('', 'docker', 'native')][string]$Mode = '',
  [switch]$Start,
  [switch]$NoBrowser,
  [string]$Distro = 'Ubuntu',
  [string]$RepoUrl = 'https://github.com/nhauyen201444/agent-office.git'
)
$ErrorActionPreference = 'Stop'
$Url = 'http://localhost:2704'
$StateFile = Join-Path $env:LOCALAPPDATA 'agent-office\one-click.json'

function Say($m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Ok($m) { Write-Host "OK  $m" -ForegroundColor Green }
function Warn($m) { Write-Host "!   $m" -ForegroundColor Yellow }
function Have($c) { [bool](Get-Command $c -ErrorAction SilentlyContinue) }
function Ask($q) { (Read-Host "$q [Y/n]") -notmatch '^(n|no|k|khong)$' }

function Wait-Office([int]$Minutes) {
  Say "Cho office mo o $Url (toi da $Minutes phut)"
  $until = (Get-Date).AddMinutes($Minutes)
  while ((Get-Date) -lt $until) {
    try {
      $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 "$Url/"
      if ($r.StatusCode -lt 500) { Write-Host ''; return $true }
    } catch { }
    Write-Host -NoNewline '.'
    Start-Sleep -Seconds 5
  }
  Write-Host ''
  return $false
}

function Open-Office {
  Ok "agent-office dang chay: $Url  (dang nhap lan dau: admin / admin, roi dat email va mat khau)"
  Ok "Van phong 3D: $Url/office3d"
  if (-not $NoBrowser) { Start-Process $Url }
}

function Install-WithWinget($id, $name) {
  if (-not (Have winget)) { throw "Thieu $name. Cai tay roi chay lai script nay." }
  if (-not (Ask "Thieu $name. Cai bang winget ngay bay gio?")) { throw "Can $name de tiep tuc." }
  & winget install -e --id $id --accept-source-agreements --accept-package-agreements
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

# --- Ma nguon: dung repo chua script, hoac tai ve %USERPROFILE%\agent-office ---
function Get-Repo {
  $here = (Resolve-Path "$PSScriptRoot\..").Path
  if (Test-Path (Join-Path $here 'docker-compose.yml')) { return $here }
  $dst = Join-Path $env:USERPROFILE 'agent-office'
  if (-not (Have git)) { Install-WithWinget 'Git.Git' 'Git' }
  if (Test-Path (Join-Path $dst '.git')) {
    Say "Cap nhat ma nguon o $dst"
    & git -C $dst pull --ff-only
  } else {
    Say "Tai ma nguon ve $dst"
    & git clone $RepoUrl $dst
    if ($LASTEXITCODE -ne 0) { throw 'git clone that bai' }
  }
  return $dst
}

function Save-State($mode, $repo) {
  New-Item -ItemType Directory -Force -Path (Split-Path $StateFile) | Out-Null
  @{ mode = $mode; repo = $repo; distro = $Distro } | ConvertTo-Json | Set-Content -Encoding UTF8 $StateFile
}

function New-Shortcut($repo) {
  try {
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Agent Office.lnk'
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
    $s.TargetPath = 'powershell.exe'
    $s.Arguments = "-ExecutionPolicy Bypass -File `"$repo\scripts\one-click.ps1`" -Start"
    $s.WorkingDirectory = $repo
    $s.Save()
    Ok "Da tao loi tat 'Agent Office' tren Desktop (bam de bat lai office)"
  } catch { Warn "Khong tao duoc loi tat Desktop: $_" }
}

# --- Docker ---------------------------------------------------------------------
function Start-DockerEngine {
  if (-not (Have docker)) {
    Install-WithWinget 'Docker.DockerDesktop' 'Docker Desktop'
    Warn 'Docker Desktop vua cai xong: dang xuat/khoi dong lai Windows neu duoc hoi, mo Docker Desktop mot lan, roi chay lai script nay.'
    exit 0
  }
  & docker info *> $null
  if ($LASTEXITCODE -eq 0) { return }
  $exe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
  if (Test-Path $exe) {
    Say 'Bat Docker Desktop'
    Start-Process $exe
  }
  $until = (Get-Date).AddMinutes(4)
  while ((Get-Date) -lt $until) {
    Start-Sleep -Seconds 5
    & docker info *> $null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Host -NoNewline '.'
  }
  throw 'Docker chua chay. Mo Docker Desktop, cho bieu tuong ca voi dung yen, roi chay lai.'
}

function Run-Docker($repo, [bool]$Build) {
  Start-DockerEngine
  Push-Location $repo
  try {
    if (-not (Test-Path '.env')) {
      Copy-Item '.env.example' '.env'
      Ok 'Da tao file .env tu .env.example (sua cong, mui gio, LLM_API_KEY o day neu can)'
    }
    if ($Build) {
      Say 'Dung va bat office bang Docker (lan dau mat 5-20 phut de tai image va build)'
      & docker compose up -d --build
    } else {
      Say 'Bat office bang Docker'
      & docker compose up -d
    }
    if ($LASTEXITCODE -ne 0) { throw 'docker compose up that bai (xem loi o tren)' }
  } finally { Pop-Location }
  if (Wait-Office 30) { Open-Office } else { throw "Office chua mo. Xem log: docker compose -f `"$repo\docker-compose.yml`" logs --tail 100" }
}

# --- Khong Docker (WSL2) ----------------------------------------------------------
function Test-Distro {
  $names = @(& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
  return ($names -contains $Distro)
}

function Run-Native($repo, [bool]$Build) {
  if (-not (Have wsl.exe)) { throw 'Thieu WSL: can Windows 10 ban 2004 tro len hoac Windows 11.' }
  $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  if ($Build -and -not (Test-Distro) -and -not $admin) {
    Say "Lan dau can cai WSL2 + ${Distro}: mo lai script voi quyen admin (Windows se hoi)"
    Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Mode', 'native', '-Distro', $Distro)
    exit 0
  }
  if ($Build) {
    Say 'Cai Go, Node, pnpm va build office trong WSL2 (scripts\install.ps1)'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repo 'scripts\install.ps1') -Distro $Distro
    if ($LASTEXITCODE -ne 0) { throw 'scripts\install.ps1 that bai (xem loi o tren)' }
    # install.ps1 thoat som (exit 0) khi vua cai WSL: chua co ban build thi dung lai
    & wsl.exe -d $Distro -e sh -c 'test -x ~/agent-office/bin/office'
    if ($LASTEXITCODE -ne 0) { Warn 'WSL2 vua duoc cai: khoi dong lai Windows neu duoc hoi, mo Ubuntu mot lan de tao user, roi chay lai script nay.'; exit 0 }
  }
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 "$Url/"; if ($r.StatusCode -lt 500) { Open-Office; return } } catch { }
  Say 'Bat office trong WSL2 (cua so "agent-office" mo rieng, dong cua so do la tat office)'
  $dst = (& wsl.exe -d $Distro -e sh -c 'echo $HOME/agent-office').Trim()
  Start-Process -WindowStyle Minimized wsl.exe -ArgumentList @('-d', $Distro, '--cd', $dst, '--', 'bash', '-lc', 'exec ./bin/office run')
  if (Wait-Office 5) { Open-Office } else { throw "Office chua mo. Chay tay de xem loi: wsl -d $Distro --cd $dst ./bin/office run" }
}

# --- Main -------------------------------------------------------------------------
Write-Host ''
Write-Host '  agent-office: cai dat 1 click' -ForegroundColor White
Write-Host ''

if ($Start) {
  if (-not (Test-Path $StateFile)) { throw 'Chua cai lan nao: chay CaiDat-1Click.bat truoc.' }
  $st = Get-Content $StateFile -Raw | ConvertFrom-Json
  $Distro = $st.distro
  if ($st.mode -eq 'docker') { Run-Docker $st.repo $false } else { Run-Native $st.repo $false }
  exit 0
}

if (-not $Mode) {
  $dockerReady = (Have docker)
  Write-Host '  1) Docker      (can Docker Desktop; de cai nhat, chay tach biet)'
  Write-Host '  2) Khong Docker (chay qua WSL2; agent dung duoc Claude Code / Codex da dang nhap)'
  $def = if ($dockerReady) { '1' } else { '2' }
  $c = Read-Host "Chon 1 hoac 2 (Enter = $def)"
  if (-not $c) { $c = $def }
  $Mode = if ($c -eq '1') { 'docker' } else { 'native' }
}

$repo = Get-Repo
Save-State $Mode $repo
if ($Mode -eq 'docker') { Run-Docker $repo $true } else { Run-Native $repo $true }
New-Shortcut $repo
