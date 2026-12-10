<#
STLFLIX_EDITOR - instalador e verificador do ambiente de edição.

Uso (PowerShell, na raiz do kit):
  powershell -ExecutionPolicy Bypass -File 1-instalacao\instalar.ps1               confere e instala o que faltar
  powershell -ExecutionPolicy Bypass -File 1-instalacao\instalar.ps1 -Verificar    só confere, não instala nada
  powershell -ExecutionPolicy Bypass -File 1-instalacao\instalar.ps1 -SemModelo    instala sem baixar agora o modelo do Whisper

Instala pelo winget: Git, Node.js LTS, Python 3.12, ffmpeg. O FilmCraft vem do ArtCraft Launcher (getartcraft.com) e é
instalado pelo próprio editor; aqui só conferimos se existe e se a versão aceita o token de controle (0.13+).
-Json <arquivo> grava o resultado da conferência em JSON (usado pelo painel: stlflix painel).
Depois cria o ambiente Python em %LOCALAPPDATA%\STLFLIX_EDITOR\venv (fora do OneDrive e do git) com o pacote stlflix, cria o token do FilmCraft,
baixa o HyperFrames na versão fixa e o modelo do Whisper (large-v3-turbo, ~1,6 GB) se ele ainda não estiver no computador.
-BaixarModelo continua aceito (era o jeito antigo de pedir o modelo; agora ele é baixado por padrão).
#>
param([switch]$Verificar, [switch]$SemModelo, [switch]$BaixarModelo, [string]$Json)

$ErrorActionPreference = "Continue"
$KIT = Split-Path -Parent $PSScriptRoot
$HF_VERSAO = "0.8.176"
$FC_MIN = [version]"0.13.0"
$VENV = Join-Path $env:LOCALAPPDATA "STLFLIX_EDITOR\venv"
$VENV_PY = Join-Path $VENV "Scripts\python.exe"
$resultado = New-Object System.Collections.ArrayList
$script:instalou = $false
. (Join-Path $PSScriptRoot "comum.ps1")      # Atualizar-Path, Achar-FilmCraft
Atualizar-Path                               # o PATH desta janela pode estar velho (instalações de antes)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Tem($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }

# Sem winget (Windows sem o "Instalador de Aplicativo"): baixa o instalador oficial e roda sem perguntas.
function Baixar($url, $arquivo) {
    $destino = Join-Path $env:TEMP $arquivo
    Write-Host "    baixando $url ..."
    try { Invoke-WebRequest -Uri $url -OutFile $destino -UseBasicParsing -ErrorAction Stop; return $destino }
    catch { Write-Host "    não consegui baixar: $($_.Exception.Message)"; return $null }
}
function Instalar-Direto($nome) {
    switch ($nome) {
        "Python 3.12" {
            $f = Baixar "https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe" "python-3.12.10-amd64.exe"
            if ($f) { Start-Process $f -ArgumentList "/quiet", "InstallAllUsers=0", "PrependPath=1", "Include_launcher=1", "Include_test=0" -Wait }
        }
        "Node.js LTS" {
            try {
                $lista = (Invoke-WebRequest "https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt" -UseBasicParsing).Content
                $msi = [regex]::Match($lista, "node-v[\d.]+-x64\.msi").Value
                $f = Baixar "https://nodejs.org/dist/latest-v22.x/$msi" $msi
                if ($f) { Start-Process msiexec.exe -ArgumentList "/i", "`"$f`"", "/qn", "/norestart" -Wait -Verb RunAs }
            } catch { Write-Host "    não consegui baixar o Node.js: $($_.Exception.Message)" }
        }
        "ffmpeg" {
            $f = Baixar "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip" "ffmpeg-essentials.zip"
            if ($f) {
                $pasta = Join-Path $env:LOCALAPPDATA "STLFLIX_EDITOR\ffmpeg"
                $tmp = Join-Path $env:TEMP "ffmpeg-stlflix"
                Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
                Expand-Archive $f $tmp -Force
                $bin = Get-ChildItem $tmp -Recurse -Filter ffmpeg.exe | Select-Object -First 1
                if ($bin) {
                    New-Item -ItemType Directory -Force (Join-Path $pasta "bin") | Out-Null
                    Copy-Item (Join-Path $bin.DirectoryName "*.exe") (Join-Path $pasta "bin") -Force
                    $user = [Environment]::GetEnvironmentVariable("Path", "User")
                    if ($user -notlike "*STLFLIX_EDITOR\ffmpeg\bin*") { [Environment]::SetEnvironmentVariable("Path", ($user.TrimEnd(";") + ";" + (Join-Path $pasta "bin")), "User") }
                }
            }
        }
        default { Write-Host "    instale $nome manualmente" }
    }
}
function Anotar($ok, $item, $detalhe, $essencial = $true) {
    [void]$resultado.Add([pscustomobject]@{ ok = $ok; item = $item; detalhe = $detalhe; essencial = $essencial })
    $marca = if ($ok) { "[ok]" } elseif ($essencial) { "[FALTA]" } else { "[aviso]" }
    Write-Host ("  {0,-8} {1,-22} {2}" -f $marca, $item, $detalhe)
}
function Instalar($id, $nome) {
    if ($Verificar) { return $false }
    $script:instalou = $true
    if (Tem winget) {
        Write-Host "    instalando $nome pelo winget..."
        winget install --id $id -e --silent --source winget --accept-source-agreements --accept-package-agreements | Out-Host
    } else {
        Write-Host "    winget indisponível neste Windows: baixando $nome direto do site oficial..."
        Instalar-Direto $nome
    }
    Atualizar-Path
    return $true
}
function Versao($texto) {
    $m = [regex]::Match([string]$texto, "(\d+)\.(\d+)(?:\.(\d+))?")
    if ($m.Success) { return [version]$m.Value } else { return $null }
}

Write-Host ""
Write-Host "STLFLIX_EDITOR - ambiente de edição ($KIT)"
Write-Host ""
Write-Host "Ferramentas"

# Git
if (-not (Tem git)) { [void](Instalar "Git.Git" "Git") }
if (Tem git) { Anotar $true "Git" (git --version) } else { Anotar $false "Git" "instale: https://git-scm.com" }

# Node.js (HyperFrames)
$node = if (Tem node) { Versao (node -v) } else { $null }
if (-not $node -or $node.Major -lt 20) { [void](Instalar "OpenJS.NodeJS.LTS" "Node.js LTS"); $node = if (Tem node) { Versao (node -v) } else { $null } }
if ((-not $node -or $node.Major -lt 20) -and -not $Verificar -and (Tem winget)) { Instalar-Direto "Node.js LTS"; Atualizar-Path; $node = if (Tem node) { Versao (node -v) } else { $null } }
if ($node -and $node.Major -ge 20) { Anotar $true "Node.js" "v$node" } else { Anotar $false "Node.js" "precisa da versão 20 ou mais nova: https://nodejs.org" }

# Python 3.12 (transcrição e scripts)
function Python312 {
    if (Tem py) { $v = py -3.12 -V 2>$null; if ($LASTEXITCODE -eq 0 -and $v -match "3\.12") { return @("py", "-3.12") } }
    # o "python" de WindowsApps é só um atalho para a Microsoft Store: não serve
    $p = Get-Command python -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notmatch "WindowsApps" } | Select-Object -First 1
    if ($p) { $v = & $p.Source -V 2>$null; if ($v -match "3\.1[1-3]") { return ,@($p.Source) } }
    foreach ($exe in @(
        (Join-Path $env:LOCALAPPDATA "Programs\Python\Python312\python.exe"),
        (Join-Path $env:ProgramFiles "Python312\python.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Python\Python313\python.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Python\Python311\python.exe"))) {
        if (Test-Path $exe) { return ,@($exe) }
    }
    return $null
}
$py = Python312
if (-not $py) { [void](Instalar "Python.Python.3.12" "Python 3.12"); $py = Python312 }
if (-not $py -and -not $Verificar -and (Tem winget)) { Instalar-Direto "Python 3.12"; Atualizar-Path; $py = Python312 }
if ($py) { Anotar $true "Python" ((& $py[0] $py[1..9] -V) -join "") } else { Anotar $false "Python" "instale o Python 3.12: https://www.python.org/downloads/" }

# ffmpeg
if (-not (Tem ffmpeg)) { [void](Instalar "Gyan.FFmpeg" "ffmpeg") }
if (-not (Tem ffmpeg) -and -not $Verificar -and (Tem winget)) { Instalar-Direto "ffmpeg"; Atualizar-Path }
if (Tem ffmpeg) { Anotar $true "ffmpeg" ((ffmpeg -version | Select-Object -First 1) -replace "Copyright.*", "") } else { Anotar $false "ffmpeg" "instale: winget install Gyan.FFmpeg" }

# FilmCraft (ArtCraft Launcher)
$FC_EXE = Achar-FilmCraft
if ($FC_EXE) {
    $fv = Versao (Get-Item $FC_EXE).VersionInfo.ProductVersion
    if (-not $fv) { $fv = Versao (& $FC_EXE --version 2>$null) }
    if (-not $fv) { Anotar $true "FilmCraft" "$FC_EXE (versão não identificada: precisa ser 0.13 ou mais nova)" }
    elseif ($fv -ge $FC_MIN) { Anotar $true "FilmCraft" "versão $fv em $(Split-Path $FC_EXE)" }
    else { Anotar $false "FilmCraft" "versão ${fv}: atualize pelo ArtCraft Launcher (o kit precisa da $FC_MIN ou mais nova)" }
} else {
    Anotar $false "FilmCraft" "não encontrado: instale pelo ArtCraft Launcher (https://getartcraft.com). Se já instalou em outra pasta: setx FILMCRAFT_EXE `"<pasta>\filmcraft.exe`""
    if (-not $Verificar) { Start-Process "https://getartcraft.com" }
}

# GPU NVIDIA (opcional) e Google Drive (opcional)
$gpu = Tem nvidia-smi
if ($gpu) { Anotar $true "Placa NVIDIA" ((nvidia-smi --query-gpu=name --format=csv,noheader) | Select-Object -First 1) $false }
else { Anotar $false "Placa NVIDIA" "sem GPU: a transcrição funciona, só que mais devagar" $false }
# o Drive para computador costuma ser G:, mas a letra muda de máquina para máquina (o kit acha sozinho: stlflix/midia.py)
$drive = $null
foreach ($l in [char[]]"GHIJKLMNOPQRSTUVWXYZDEF") {
    foreach ($n in @("Drives compartilhados", "Shared drives", "Meu Drive", "My Drive")) {
        if (Test-Path -LiteralPath "${l}:\$n") { $drive = "${l}:"; break }
    }
    if ($drive) { break }
}
if ($drive) { Anotar $true "Google Drive" "conectado em $drive" $false }
else { Anotar $false "Google Drive" "não encontrado: brutos e entregas ficam no Drive compartilhado" $false }

Write-Host ""
Write-Host "Ambiente do kit"

# ambiente Python com o pacote stlflix (o atalho stlflix.cmd na raiz do kit usa este Python)
if (-not (Test-Path $VENV_PY) -and $py -and -not $Verificar) {
    Write-Host "    criando o ambiente Python em $VENV..."
    & $py[0] $py[1..9] -m venv $VENV
}
if ((Test-Path $VENV_PY) -and -not $Verificar) {
    $extra = if ($gpu) { "[gpu]" } else { "" }
    Write-Host "    instalando o pacote stlflix$extra (faster-whisper$(if ($gpu) { ' + CUDA' }))..."
    & $VENV_PY -m pip install --upgrade pip --quiet --disable-pip-version-check
    & $VENV_PY -m pip install --quiet --disable-pip-version-check -e ((Join-Path $KIT "4-filmcraft") + $extra)
}
if (Test-Path $VENV_PY) {
    & $VENV_PY -c "import stlflix, faster_whisper" 2>$null
    if ($LASTEXITCODE -eq 0) { Anotar $true "Python do kit" "$VENV" }
    else { Anotar $false "Python do kit" "ambiente incompleto: rode o instalador sem -Verificar" }
} else { Anotar $false "Python do kit" "ainda não criado: rode o instalador sem -Verificar" }

# Token de controle do FilmCraft (0.13+ só liga o controle com ele)
$TOKEN = Join-Path $env:USERPROFILE ".config\filmcraft\control_token"
if (-not (Test-Path $TOKEN) -and (Test-Path $VENV_PY) -and -not $Verificar) {
    & $VENV_PY -c "from stlflix.fc import token; token(create=True)"
}
if (Test-Path $TOKEN) { Anotar $true "Token do FilmCraft" $TOKEN } else { Anotar $false "Token do FilmCraft" "não criado" }

# HyperFrames (motions) na versão fixa
if ($node -and -not $Verificar) {
    Write-Host "    preparando o HyperFrames $HF_VERSAO (primeira vez baixa da internet)..."
    cmd /d /s /c "npx --yes hyperframes@$HF_VERSAO --version" | Out-Null
}
if ($node) {
    $hv = cmd /d /s /c "npx --yes hyperframes@$HF_VERSAO --version 2>nul"
    if ($LASTEXITCODE -eq 0) { Anotar $true "HyperFrames" "$HF_VERSAO" } else { Anotar $false "HyperFrames" "não foi possível rodar npx hyperframes@$HF_VERSAO" }
}

# App STLFLIX EDITOR (o painel numa janela própria, com o ícone da marca): atalho na área de trabalho e no menu Iniciar.
# Refeito a cada instalação, para acompanhar o kit se ele mudar de pasta. Tira o atalho antigo "Painel STLFLIX".
$ATALHO = Join-Path ([Environment]::GetFolderPath("Desktop")) "STLFLIX EDITOR.lnk"
if ((Test-Path $VENV_PY) -and -not $Verificar) {
    & $VENV_PY -m stlflix atalhos | Out-Null
}
if (Test-Path $ATALHO) {
    $alvo = (New-Object -ComObject WScript.Shell).CreateShortcut($ATALHO).WorkingDirectory
    if ($alvo -eq $KIT) { Anotar $true "App STLFLIX EDITOR" "ícone na área de trabalho e no menu Iniciar" $false }
    else { Anotar $false "App STLFLIX EDITOR" "o ícone aponta para outra pasta do kit: rode o instalador sem -Verificar" $false }
}
else { Anotar $false "App STLFLIX EDITOR" "rode o instalador sem -Verificar para criar o ícone" $false }

# Modelo do Whisper (transcrição): baixado aqui se ainda não estiver no computador. Se faltar mesmo assim,
# a primeira transcrição baixa sozinha (stlflix/transcrever.py: garantir_modelo).
if (Test-Path $VENV_PY) {
    $temModelo = { & $VENV_PY -c "import sys; from stlflix.transcrever import modelo_baixado; sys.exit(0 if modelo_baixado('large-v3-turbo') else 1)" 2>$null; $LASTEXITCODE -eq 0 }
    $ok = & $temModelo
    if (-not $ok -and -not $Verificar -and -not $SemModelo) {
        Write-Host "    baixando o modelo do Whisper large-v3-turbo (~1,6 GB, só na primeira vez)..."
        & $VENV_PY -c "from stlflix.transcrever import garantir_modelo; garantir_modelo('large-v3-turbo')"
        $ok = & $temModelo
    }
    if ($ok) { Anotar $true "Modelo do Whisper" "large-v3-turbo no computador" $false }
    else { Anotar $false "Modelo do Whisper" "ainda não baixado (~1,6 GB): rode o instalador, ou ele baixa sozinho na primeira transcrição" $false }
}

Write-Host ""
if ($Json) { ConvertTo-Json -InputObject @($resultado) | Out-File -FilePath $Json -Encoding utf8 }
$faltam = @($resultado | Where-Object { -not $_.ok -and $_.essencial })
$reabrir = "IMPORTANTE: feche o app do Claude por completo (inclusive na bandeja, perto do relógio) e abra de novo, numa conversa nova na pasta do kit. Só assim ele enxerga o que acabou de ser instalado."
if ($faltam.Count -eq 0) {
    Write-Host "Tudo pronto. Próximo passo: criar a pasta da VSL (veja COMECE-AQUI.md)."
    if ($script:instalou) { Write-Host $reabrir }
    exit 0
}
Write-Host ("Falta resolver: " + (($faltam | ForEach-Object { $_.item }) -join ", "))
if ($script:instalou -or ($faltam | Where-Object { $_.item -in @("Git", "Node.js", "Python", "ffmpeg") })) {
    Write-Host $reabrir
    Write-Host "Depois rode o instalador de novo para conferir."
}
exit 1
