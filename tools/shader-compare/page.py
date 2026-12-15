"""Build index.html for scripts/shader-compare.sh from its options file and img/ folder."""
import html
import os
import sys

opts_path, out = sys.argv[1], sys.argv[2]
rows = [l.rstrip("\n").split("\t") for l in open(opts_path, encoding="utf-8") if l.strip() and not l.startswith("#")]
game = next(r for r in rows if r[0] == "game")
frames = next(r for r in rows if r[0] == "frames")
options = [r for r in rows if r[0] == "option"]
cards = []
for i, (_, preset, label) in enumerate(options):
    n = f"{i:02d}"
    cards.append(f"""<section id="o{i}"><h2><span>{i}</span> {html.escape(label)}</h2>
<p class="file">{html.escape(preset)}</p>
<div class="row"><a href="img/{n}-full.png"><img class="full" src="img/{n}-full.png" alt="Option {i}, full image"></a>
<img class="crop" src="img/{n}-crop.png" alt="Option {i}, 100% crop"></div></section>""")
nav = " ".join(f'<a href="#o{i}">{i}</a>' for i in range(len(options)))
doc = f"""<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><title>Shaders: {html.escape(game[3])}</title><style>
body{{background:#111;color:#ddd;font:15px -apple-system,sans-serif;margin:24px}}
h1{{font-size:20px}} h2{{font-size:17px;margin:0 0 4px}}
h2 span{{display:inline-block;min-width:1.6em;background:#ddd;color:#111;text-align:center;border-radius:4px;margin-right:6px}}
section{{border-top:1px solid #333;padding:18px 0}} .file{{color:#888;margin:0 0 10px;font-size:13px}}
.row{{display:flex;gap:16px;align-items:flex-start}} .full{{width:min(60vw,1100px);height:auto}}
.crop{{image-rendering:pixelated}} nav a{{color:#9cf;margin-right:10px}}
</style></head><body><h1>{html.escape(game[3])}: opciones de shader</h1>
<p>Izquierda: cuadro {html.escape(frames[1])}. Derecha: recorte al 100 % del cuadro {html.escape(frames[2])}.
Clic en la imagen grande para verla a tamaño real.</p><nav>{nav}</nav>{"".join(cards)}</body></html>"""
with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
    f.write(doc)
