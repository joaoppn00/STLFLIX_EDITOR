// O PATH da janela pode estar velho (ffmpeg instalado depois que o app do Claude abriu): acrescenta as pastas
// onde o winget e o instalador do kit põem as ferramentas. Mesma lista de 4-filmcraft/stlflix/caminhos.py.
import fs from "node:fs";
import path from "node:path";

export function atualizarPath() {
  if (process.platform !== "win32") return;
  const la = process.env.LOCALAPPDATA || "";
  const pastas = [
    path.join(la, "Microsoft", "WinGet", "Links"),
    path.join(la, "STLFLIX_EDITOR", "ffmpeg", "bin"),
    path.join(process.env.ProgramFiles || "C:\\Program Files", "nodejs"),
    path.join(process.env.APPDATA || "", "npm"),
    path.dirname(process.execPath),
  ];
  const pacotes = path.join(la, "Microsoft", "WinGet", "Packages");
  try {
    for (const p of fs.readdirSync(pacotes).filter((n) => n.startsWith("Gyan.FFmpeg")))
      for (const d of fs.readdirSync(path.join(pacotes, p))) pastas.push(path.join(pacotes, p, d, "bin"));
  } catch {}
  const chave = Object.keys(process.env).find((k) => k.toLowerCase() === "path") || "Path";
  const atual = (process.env[chave] || "").split(";").filter(Boolean);
  const vistos = new Set(atual.map((p) => p.toLowerCase().replace(/[\\/]+$/, "")));
  for (const p of pastas) {
    const k = p.toLowerCase().replace(/[\\/]+$/, "");
    if (!vistos.has(k) && fs.existsSync(p)) { vistos.add(k); atual.push(p); }
  }
  process.env[chave] = atual.join(";");
}
