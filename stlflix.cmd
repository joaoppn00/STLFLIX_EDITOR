@echo off
rem Atalho: stlflix --projeto projetos\<VSL> <comando>  (o instalador cria este Python)
if not exist "%LOCALAPPDATA%\STLFLIX_EDITOR\venv\Scripts\python.exe" (
  echo O Python do kit ainda nao foi instalado neste computador.
  echo Rode: powershell -ExecutionPolicy Bypass -File 1-instalacao\instalar.ps1
  exit /b 1
)
"%LOCALAPPDATA%\STLFLIX_EDITOR\venv\Scripts\python.exe" -m stlflix %*
