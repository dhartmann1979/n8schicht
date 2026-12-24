#!/usr/bin/env python3
"""Erzeugt app/assets/katalog.json: Titel, Artikelnummern und Kategorien zu den Audiodateien.

Quelle ist allein die öffentliche Serviceseite von Ravensburger. Das Skript liest die
Übersicht und danach jede Produktseite, mit dem Abstand, den robots.txt verlangt (5 s).
Bereits geladene Seiten liegen im Zwischenspeicher und werden nicht erneut geholt.
Versionen, Größen und Adressen stehen NICHT in der Datei: die holt die App live.

    tools/katalog.py <zwischenspeicher> <ausgabe.json> [--nur-auswerten]
"""
import hashlib, html, json, re, sys, time, urllib.parse, urllib.request
from pathlib import Path

BASIS = "https://service.ravensburger.de/tiptoi%C2%AE/tiptoi%C2%AE_Audiodateien"
CSV = "https://cdn.ravensburger.de/db/tiptoi2.csv"
PAUSE = 5


def hole(url, cache, laden=True):
    f = cache / (hashlib.sha1(url.encode()).hexdigest() + ".html")
    if not f.exists():
        if not laden:
            return ""
        time.sleep(PAUSE)
        try:
            rq = urllib.request.Request(url, headers={"User-Agent": "TTAlternativ-Katalog/1.0"})
            f.write_bytes(urllib.request.urlopen(rq, timeout=60).read())
        except Exception as e:
            print("!", url, e, file=sys.stderr)
            return ""
    return f.read_text("utf-8", "replace")


def titel_und_nummern(pfad):
    t = urllib.parse.unquote(pfad.rsplit("/", 1)[1]).replace("_", " ")
    nummern = re.findall(r"(?<!\d)\d{5}(?!\d)", t)
    t = re.sub(r"\s*(und|/|,|\+)?\s*(?<!\d)\d{5}(?!\d)", "", t)
    t = re.sub(r"^(tiptoi®?\s*)?(Audiodatei(en)?\s*)?(zu\s+)?(tiptoi®?\s*)?", "", t, flags=re.I)
    t = re.sub(r"([?!])(?=[A-ZÄÖÜa-z])", r"\1 ", t)
    t = re.sub(r"/(?= und )|\s\d\d$", "", t)  # Reste zerlegter Artikelnummern
    t = re.sub(r"\s+", " ", t).strip(" -–,/")
    return t[:1].upper() + t[1:], nummern


def main():
    cache, aus = Path(sys.argv[1]), Path(sys.argv[2])
    laden = "--nur-auswerten" not in sys.argv
    cache.mkdir(parents=True, exist_ok=True)
    bekannt = {}
    for z in urllib.request.urlopen(CSV, timeout=60).read().decode("latin-1").splitlines()[3:]:
        m = re.search(r"/applications/([^,]+\.gme)", z, re.I)
        if m:
            n = urllib.parse.unquote(m[1])
            bekannt[n.lower()] = n
    seiten = {}
    start = hole(BASIS, cache, laden)
    links = lambda t: {html.unescape(u) for u in re.findall(r'href="(' + re.escape(BASIS) + r'/[^"#?]+)"', t)}
    offen = links(start)
    for u in sorted(offen):
        if u[len(BASIS):].count("/") == 1:
            offen |= links(hole(u, cache, laden))
    for u in sorted(offen):
        rest = u[len(BASIS) + 1:].split("/")
        if len(rest) < 2:
            continue
        text = hole(u, cache, laden)
        dateien = {urllib.parse.unquote(html.unescape(x)) for x in re.findall(r"/applications/([^\"'<>?#]+?\.gme)", text, re.I)}
        dateien = sorted(bekannt[d.lower()] for d in dateien if d.lower() in bekannt)
        t, nr = titel_und_nummern(u)
        kat = urllib.parse.unquote(rest[0]).replace("_", " ")
        kat = re.sub(r"^Audiodateien\s*(tiptoi®?)?\s*", "", kat).strip()
        if kat.lower().startswith("tiptoi"):
            kat = "Weitere"  # Einzelseite ohne eigene Rubrik
        if dateien:
            seiten[u] = {"titel": t, "nummern": nr, "kategorie": kat, "dateien": dateien}
    liste = sorted(seiten.values(), key=lambda p: (p["kategorie"], p["titel"], p["dateien"]))
    aus.parent.mkdir(parents=True, exist_ok=True)
    aus.write_text(json.dumps(liste, ensure_ascii=False, indent=1) + "\n")
    zu = {d for p in liste for d in p["dateien"]}
    print(f"{len(liste)} Produkte, {len(zu)} von {len(bekannt)} Dateien zugeordnet, ohne Nummer: {sum(not p['nummern'] for p in liste)}")


main()
