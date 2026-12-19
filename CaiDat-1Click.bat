@echo off
rem agent-office: bam dup file nay de cai dat va chay (co Docker hoac khong Docker).
rem Chi bat lai office da cai: CaiDat-1Click.bat -Start
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\one-click.ps1" %*
if errorlevel 1 (
  echo.
  echo Co loi o tren. Chup man hinh cua so nay de duoc ho tro.
)
pause
