"""Acha as ferramentas do kit (ffmpeg, node, npx, git, FilmCraft) mesmo quando o PATH desta janela está velho.

O instalador põe Python, Node e ffmpeg pelo winget, e o Windows só avisa os programas abertos DEPOIS. O app do Claude,
aberto antes, continua com o PATH antigo e tudo dá "não encontrado". `atualizar_path()` relê o PATH do Windows
(máquina + usuário) e acrescenta as pastas onde o winget e os instaladores costumam pôr as ferramentas. Roda sozinho
quando o pacote stlflix é importado.

O FilmCraft vem do ArtCraft Launcher e nem sempre fica em C:\\Program Files\\FilmCraft. `filmcraft_exe()` procura
nos lugares conhecidos e no registro do Windows e guarda o que achou em %LOCALAPPDATA%\\STLFLIX_EDITOR\\filmcraft.json
(o instalador grava o mesmo arquivo). FILMCRAFT_EXE no ambiente tem prioridade.
"""
import glob
import json
import os
import sys

DADOS = os.path.join(os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "STLFLIX_EDITOR")
ARQ_FC = os.path.join(DADOS, "filmcraft.json")


def _pastas_conhecidas():
    la = os.environ.get("LOCALAPPDATA", "")
    pf = os.environ.get("ProgramFiles", r"C:\Program Files")
    pf86 = os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")
    pastas = [
        os.path.join(la, "Microsoft", "WinGet", "Links"),           # atalhos do winget (ffmpeg, etc.)
        os.path.join(DADOS, "ffmpeg", "bin"),                         # ffmpeg baixado pelo instalador sem winget
        os.path.join(pf, "nodejs"),
        os.path.join(os.environ.get("APPDATA", ""), "npm"),
        os.path.join(pf, "Git", "cmd"),
        os.path.join(la, "Programs", "Git", "cmd"),
    ]
    for base in (os.path.join(la, "Programs", "Python"), pf, pf86):
        pastas += sorted(glob.glob(os.path.join(base, "Python31[0-9]")), reverse=True)
    # ffmpeg do winget sem o atalho em Links: ...\WinGet\Packages\Gyan.FFmpeg*\ffmpeg-*\bin
    pastas += glob.glob(os.path.join(la, "Microsoft", "WinGet", "Packages", "Gyan.FFmpeg*", "*", "bin"))
    return [p for p in pastas if p and os.path.isdir(p)]


def _path_do_registro():
    try:
        import winreg
    except ImportError:
        return []
    partes = []
    for raiz, chave in ((winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
                        (winreg.HKEY_CURRENT_USER, "Environment")):
        try:
            with winreg.OpenKey(raiz, chave) as k:
                valor, _ = winreg.QueryValueEx(k, "Path")
            partes += [os.path.expandvars(p) for p in valor.split(";") if p.strip()]
        except OSError:
            pass
    return partes


def atualizar_path():
    """Junta ao PATH deste processo o PATH atual do Windows e as pastas conhecidas (sem tirar nada do que já está)."""
    if sys.platform != "win32":
        return
    atual = os.environ.get("PATH", "").split(os.pathsep)
    vistos = {os.path.normcase(p.rstrip("\\/")) for p in atual if p}
    novos = []
    for p in _path_do_registro() + _pastas_conhecidas():
        chave = os.path.normcase(p.rstrip("\\/"))
        if p and chave not in vistos and os.path.isdir(p):
            vistos.add(chave)
            novos.append(p)
    if novos:
        os.environ["PATH"] = os.pathsep.join([p for p in atual if p] + novos)


def _candidatos_filmcraft():
    la = os.environ.get("LOCALAPPDATA", "")
    pf = os.environ.get("ProgramFiles", r"C:\Program Files")
    pf86 = os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")
    yield os.path.join(pf, "FilmCraft", "filmcraft.exe")
    yield os.path.join(pf86, "FilmCraft", "filmcraft.exe")
    yield os.path.join(la, "Programs", "FilmCraft", "filmcraft.exe")
    yield os.path.join(la, "FilmCraft", "filmcraft.exe")
    for base in (os.path.join(la, "Programs"), la, os.environ.get("APPDATA", ""), pf):
        yield from glob.glob(os.path.join(base, "*[Aa]rt[Cc]raft*", "**", "filmcraft.exe"), recursive=True)
    try:
        import winreg
    except ImportError:
        return
    # App Paths e as entradas de "Adicionar ou remover programas"
    for raiz in (winreg.HKEY_CURRENT_USER, winreg.HKEY_LOCAL_MACHINE):
        try:
            with winreg.OpenKey(raiz, r"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\filmcraft.exe") as k:
                yield winreg.QueryValueEx(k, "")[0].strip('"')
        except OSError:
            pass
        for chave in (r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
                      r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"):
            try:
                with winreg.OpenKey(raiz, chave) as k:
                    for i in range(winreg.QueryInfoKey(k)[0]):
                        try:
                            with winreg.OpenKey(k, winreg.EnumKey(k, i)) as app:
                                if "filmcraft" not in str(winreg.QueryValueEx(app, "DisplayName")[0]).lower():
                                    continue
                                for campo in ("InstallLocation", "DisplayIcon"):
                                    try:
                                        v = str(winreg.QueryValueEx(app, campo)[0]).split(",")[0].strip('" ')
                                    except OSError:
                                        continue
                                    if v.lower().endswith(".exe"):
                                        v = os.path.dirname(v)
                                    if v:
                                        yield os.path.join(v, "filmcraft.exe")
                        except OSError:
                            continue
            except OSError:
                pass


def filmcraft_exe(guardar=True):
    """Caminho do filmcraft.exe deste computador, ou None se não achar."""
    env = os.environ.get("FILMCRAFT_EXE")
    if env and os.path.isfile(env):
        return env
    try:
        salvo = json.load(open(ARQ_FC, encoding="utf-8-sig")).get("exe")
        if salvo and os.path.isfile(salvo):
            return salvo
    except (OSError, ValueError):
        pass
    for c in _candidatos_filmcraft():
        if c and os.path.isfile(c):
            if guardar:
                try:
                    os.makedirs(DADOS, exist_ok=True)
                    json.dump({"exe": c}, open(ARQ_FC, "w", encoding="utf-8"), ensure_ascii=False)
                except OSError:
                    pass
            return c
    return None


if __name__ == "__main__":                      # python -m stlflix.caminhos: mostra o que o kit enxerga
    atualizar_path()
    import shutil
    for nome in ("ffmpeg", "ffprobe", "node", "npx", "git"):
        print(f"{nome:8} {shutil.which(nome) or 'NÃO ENCONTRADO'}")
    print(f"{'FilmCraft':8} {filmcraft_exe() or 'NÃO ENCONTRADO (instale pelo ArtCraft Launcher: https://getartcraft.com)'}")
