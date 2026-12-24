#!/usr/bin/env python3
"""Macht aus docs/Handbuch.md und docs/Anleitung.md gestaltete PDFs.

    tools/pdf.py        braucht das Python-Paket markdown und Chrome oder Chromium
"""
import re, shutil, subprocess, sys, tempfile
from pathlib import Path
import markdown

W = Path(__file__).resolve().parent.parent
D = W / "docs"
VERSION = re.search(r"^version: ([\d.]+)", (W / "app/pubspec.yaml").read_text(), re.M)[1]
CHROME = next((c for c in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome") if shutil.which(c)), None) or sys.argv[1]
F = (W / "app/assets/fonts").as_uri()
CSS = f"""
@font-face{{font-family:Exo2;src:url({F}/Exo2-800-italic.ttf);font-weight:800;font-style:italic}}
@font-face{{font-family:Plex;src:url({F}/IBMPlexSans-400.ttf)}}
@font-face{{font-family:Plex;src:url({F}/IBMPlexSans-600.ttf);font-weight:600 900}}
@page{{size:A4;margin:18mm 17mm 18mm}}
@page titel{{margin:0}}
*{{box-sizing:border-box}}
body{{font:11pt/1.5 Plex,sans-serif;color:#141a33;margin:0}}
.titel{{page:titel;height:296mm;background:#04051a url({(W / 'app/assets/himmel.png').as_uri()}) center/cover;color:#f4f8ff;break-after:page;-webkit-print-color-adjust:exact}}
.titel>img{{width:100%;display:block}}
.titel div{{padding:22mm 20mm}}
.titel h1{{color:#fff;font-size:40pt;margin:0 0 5mm}}
.titel p{{font-size:14pt;color:#b0b5c4;margin:0 0 3mm}}
h1,h2,h3{{font-family:Exo2;font-weight:800;font-style:italic;line-height:1.2;break-after:avoid}}
h2{{font-size:20pt;color:#1450d2;margin:11mm 0 3mm;padding-bottom:1.5mm;border-bottom:.6mm solid #38c6ff}}
h3{{font-size:14pt;color:#7a2bc4;margin:7mm 0 2mm}}
p,li{{orphans:3;widows:3}}
a{{color:#1450d2;text-decoration:none}}
code{{font-size:9.5pt;background:#eef2fb;padding:.3mm 1mm;overflow-wrap:anywhere}}
pre{{background:#eef2fb;padding:3mm;white-space:pre-wrap}}
blockquote{{margin:4mm 0;padding:3mm 5mm;background:#f3ecfb;border-left:1.2mm solid #b02bff;break-inside:avoid}}
blockquote p{{margin:0}}
table{{border-collapse:collapse;width:100%;font-size:10pt;margin:4mm 0}}
tr{{break-inside:avoid}}
th{{text-align:left;background:#0a1030;color:#fff;-webkit-print-color-adjust:exact}}
th,td{{padding:2mm 2.5mm;border-bottom:.2mm solid #c9d2ea;vertical-align:top}}
figure{{margin:4mm 0;text-align:center;break-inside:avoid}}
figure img{{max-height:112mm;max-width:100%;border:.3mm solid #c9d2ea}}
.zeile{{display:flex;gap:8mm;align-items:flex-start;break-inside:avoid;margin:3mm 0 6mm}}
.zeile>div{{flex:1;min-width:0}}
.zeile>div>:first-child{{margin-top:0}}
figure.paar{{flex:none;width:52mm;margin:0}}
figcaption{{font-size:9pt;color:#5a6280;margin-top:1.5mm}}
nav a{{display:block;padding:1mm 0;color:#141a33}}
"""


def bau(name, titel, unter):
    t = (D / f"{name}.md").read_text()
    t = re.sub(r"\A# .*\n", "", t)
    h = markdown.markdown(t, extensions=["tables", "fenced_code", "toc", "sane_lists"])
    def bild(m):
        quer = any(x in m[2] for x in ("tablet", "bogen"))
        return f'<figure{"" if quer else " class=paar"}><img src="{m[2]}"><figcaption>{m[1]}</figcaption></figure>'
    h = re.sub(r'<p><img alt="([^"]*)" src="([^"]*)" ?/></p>', bild, h)
    # Bild und zugehörigen Text nebeneinander halten
    h = re.sub(r'(<figure class=paar>.*?</figure>)(.*?)(?=<figure|<h[23]|<table|\Z)', r'<div class="zeile"><div>\2</div>\1</div>', h, flags=re.S)
    h = h.replace('href="Handbuch.md"', 'href="https://github.com/dhartmann1979/n8schicht/blob/main/ttalternativ/docs/Handbuch.md"')
    inhalt = "".join(f'<a href="#{i}">{x}</a>' for i, x in re.findall(r'<h2 id="([^"]+)">(.*?)</h2>', h)) if name == "Handbuch" else ""
    if inhalt:
        h = f'<h2>Inhalt</h2><nav>{inhalt}</nav><div style="break-after:page"></div>' + h
    seite = f'<!doctype html><html lang="de"><meta charset="utf-8"><title>TTAlternativ – {titel}</title><style>{CSS}</style><section class="titel"><img src="../marke/vorschau.png"><div><h1>{titel}</h1><p>{unter}</p></div></section>{h}'
    f = D / f".{name}.html"
    f.write_text(seite)
    try:
        subprocess.run([CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--allow-file-access-from-files", "--no-pdf-header-footer", f"--user-data-dir={tempfile.mkdtemp()}", f"--print-to-pdf={D / f'{name}.pdf'}", f.as_uri()], check=True, stderr=subprocess.DEVNULL, timeout=180)
    finally:
        f.unlink()


bau("Handbuch", "Handbuch", f"Version {VERSION} für Android, Linux und macOS")
bau("Anleitung", "Kurzanleitung", "In fünf Minuten vom leeren Stift zum ersten Buch")
