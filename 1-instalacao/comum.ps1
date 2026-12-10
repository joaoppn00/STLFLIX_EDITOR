# Funções usadas pelo instalador e pelas boas-vindas (carregadas com: . "$PSScriptRoot\comum.ps1").
# Mesma lógica de 4-filmcraft/stlflix/caminhos.py: achar as ferramentas mesmo com o PATH desta janela velho
# (o Windows só avisa os programas abertos DEPOIS de uma instalação) e achar o FilmCraft fora de C:\Program Files.

$DADOS_KIT = Join-Path $env:LOCALAPPDATA "STLFLIX_EDITOR"
$ARQ_FC = Join-Path $DADOS_KIT "filmcraft.json"

function Pastas-Conhecidas {
    $la = $env:LOCALAPPDATA; $pf = $env:ProgramFiles; $pf86 = ${env:ProgramFiles(x86)}
    $p = @(
        (Join-Path $la "Microsoft\WinGet\Links"),
        (Join-Path $DADOS_KIT "ffmpeg\bin"),
        (Join-Path $pf "nodejs"),
        (Join-Path $env:APPDATA "npm"),
        (Join-Path $pf "Git\cmd"),
        (Join-Path $la "Programs\Git\cmd")
    )
    foreach ($base in @((Join-Path $la "Programs\Python"), $pf, $pf86)) {
        if ($base -and (Test-Path $base)) {
            $p += @(Get-ChildItem $base -Directory -Filter "Python31*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { $_.FullName })
        }
    }
    $p += @(Get-ChildItem (Join-Path $la "Microsoft\WinGet\Packages") -Directory -Filter "Gyan.FFmpeg*" -ErrorAction SilentlyContinue |
        ForEach-Object { Get-ChildItem $_.FullName -Directory -ErrorAction SilentlyContinue } |
        ForEach-Object { Join-Path $_.FullName "bin" })
    $p | Where-Object { $_ -and (Test-Path $_) }
}

# Relê o PATH do Windows (máquina + usuário) e acrescenta as pastas conhecidas, sem tirar o que já está.
function Atualizar-Path {
    $partes = @($env:Path -split ";") +
        @([Environment]::GetEnvironmentVariable("Path", "Machine") -split ";") +
        @([Environment]::GetEnvironmentVariable("Path", "User") -split ";") +
        @(Pastas-Conhecidas)
    $vistos = @{}; $final = @()
    foreach ($x in $partes) {
        if (-not $x) { continue }
        $k = $x.TrimEnd("\").ToLower()
        if (-not $vistos.ContainsKey($k)) { $vistos[$k] = $true; $final += $x }
    }
    $env:Path = $final -join ";"
}

# Caminho do filmcraft.exe (ou $null). Guarda o que achou em %LOCALAPPDATA%\STLFLIX_EDITOR\filmcraft.json.
function Achar-FilmCraft {
    if ($env:FILMCRAFT_EXE -and (Test-Path -LiteralPath $env:FILMCRAFT_EXE)) { return $env:FILMCRAFT_EXE }
    try { $s = (Get-Content $ARQ_FC -Raw -ErrorAction Stop | ConvertFrom-Json).exe; if ($s -and (Test-Path -LiteralPath $s)) { return $s } } catch {}
    $la = $env:LOCALAPPDATA; $pf = $env:ProgramFiles; $pf86 = ${env:ProgramFiles(x86)}
    $cand = @(
        (Join-Path $pf "FilmCraft\filmcraft.exe"),
        (Join-Path $pf86 "FilmCraft\filmcraft.exe"),
        (Join-Path $la "Programs\FilmCraft\filmcraft.exe"),
        (Join-Path $la "FilmCraft\filmcraft.exe")
    )
    foreach ($r in @("HKCU", "HKLM")) {
        $ap = Get-ItemProperty "${r}:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\filmcraft.exe" -ErrorAction SilentlyContinue
        if ($ap) { $cand += $ap."(default)".Trim('"') }
        foreach ($u in @("SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*")) {
            Get-ItemProperty "${r}:\$u" -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match "FilmCraft" } | ForEach-Object {
                foreach ($v in @($_.InstallLocation, $_.DisplayIcon)) {
                    if (-not $v) { continue }
                    $v = ($v -split ",")[0].Trim('" ')
                    if ($v -match "\.exe$") { $v = Split-Path $v }
                    $cand += (Join-Path $v "filmcraft.exe")
                }
            }
        }
    }
    foreach ($base in @((Join-Path $la "Programs"), $la, $env:APPDATA, $pf)) {
        Get-ChildItem $base -Directory -Filter "*ArtCraft*" -ErrorAction SilentlyContinue | ForEach-Object {
            $cand += @(Get-ChildItem $_.FullName -Recurse -Filter "filmcraft.exe" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        }
    }
    # atalho do menu Iniciar
    $ws = New-Object -ComObject WScript.Shell
    foreach ($m in @("$env:APPDATA\Microsoft\Windows\Start Menu\Programs", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs")) {
        Get-ChildItem $m -Recurse -Filter "*FilmCraft*.lnk" -ErrorAction SilentlyContinue | ForEach-Object { $cand += $ws.CreateShortcut($_.FullName).TargetPath }
    }
    foreach ($c in $cand) {
        if ($c -and (Test-Path -LiteralPath $c)) {
            New-Item -ItemType Directory -Force $DADOS_KIT | Out-Null
            @{ exe = $c } | ConvertTo-Json | Set-Content -Encoding UTF8 $ARQ_FC
            return $c
        }
    }
    return $null
}
