#!/usr/bin/env python3
"""Ülke ve simge şekillerinden data/levels.json'u tamamlar, zorluğu deneme oyuncusuyla ayarlar.

  python3 tools/haritalar.py c.json      # c.json için ulkeler.py, simgeler için sekiller/sekiller.py başına bak

"Basit" haritalar ve kayıtlı eski haritalar olduğu gibi kalır. Yeni haritada deneme oyuncusu beş oyunun
beşini kazanana kadar hedef düşer, gerekirse top azalır; süre ve yıldızlar onun ortalamasından gelir.
"""
import json, os, re, subprocess, sys
KOK = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path[:0] = [KOK + "/tools", KOK + "/tools/sekiller"]
import sekiller, ulkeler

VERI = KOK + "/data/levels.json"
# Kategori içinde sırayla dönen düzenler: top türleri, hedef
DUZEN = [([""], .78), ([""], .8), (["b"], .78), (["", ""], .64), (["h"], .8),
         ([""], .82), (["", ""], .66), (["b"], .8), (["", "h"], .62), (["", "b"], .6)]
SON = {19: (["", "", ""], .5), 29: (["", "", "h"], .5)}


def toplar(m):
    try:
        yer = ulkeler.top_yerleri(m["hucre"], len(m["tur"]))
    except ValueError:  # ince haritada ikinci topa yer yok
        m["tur"], m["target"] = m["tur"][:1], .78
        yer = ulkeler.top_yerleri(m["hucre"], 1)
    m["balls"] = [[*p, m["hiz"] - (10 if t else 0) - 8 * (len(yer) - 1)] + ([t] if t else []) for p, t in zip(yer, m["tur"])]


def yaz(liste):
    alan = ("id", "name", "pack", "poly", "rocks", "balls", "target", "time", "stars", "unlock")
    open(VERI, "w", encoding="utf8").write("[\n" + ",\n".join("  " + json.dumps({k: m[k] for k in alan if k in m}, ensure_ascii=False, separators=(",", ":")) for m in liste) + "\n]\n")


def olc(idler):
    """Deneme oyuncusu: id -> (kazanma, ortalama saniye)"""
    is_ = [subprocess.Popen(["godot", "--headless", "--path", KOK, "-s", "tools/olc.gd", "--", *idler[i::6]], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for i in range(6)]
    out = "".join(p.communicate()[0] for p in is_)
    return {a: (int(b), float(c)) for a, b, c in re.findall(r"^OLC (\S+) (\d) ([\d.]+)$", out, re.M)}


if __name__ == "__main__":
    eski = {m["id"]: m for m in json.load(open(VERI, encoding="utf8"))}
    liste = [m for m in eski.values() if "pack" not in m]
    yeni, sira = [], {}
    kaynak = list(ulkeler.ulkeler(sys.argv[1]))
    for id_, ad, kat, s in [*kaynak, *sekiller.sekiller()]:
        n = sira[kat] = sira.get(kat, -1) + 1
        if id_ in eski:
            liste.append(eski[id_])
            continue
        tur, hedef = SON.get(n, DUZEN[n % 10])
        m = {"id": id_, "name": ad, "pack": kat, "poly": ulkeler.cokgen(s), "target": hedef, "time": 90, "stars": [30, 55], "unlock": "previous",
             "hucre": s, "tur": list(tur), "hiz": 210 + n}
        toplar(m)
        liste.append(m); yeni.append(m)
    assert len({m["id"] for m in liste}) == len(liste), "aynı id"
    bekleyen = yeni
    for tur in range(14):
        yaz(liste)
        r = olc([m["id"] for m in bekleyen])
        kalan = []
        for m in bekleyen:
            kazanma, ort = r[m["id"]]
            if kazanma == 5:
                m["time"] = 45 + 5 * round(max(3, min(ort, 18)))
                m["stars"] = [round(m["time"] * .265), round(m["time"] * .53)]
                continue
            kalan.append(m)
            if m["target"] > (.6 if len(m["tur"]) == 1 else .5 if len(m["tur"]) == 2 else .4):
                m["target"] = round(m["target"] - .04, 2)
            elif len(m["tur"]) > 1:
                m["tur"].pop(); m["target"] = .78 if len(m["tur"]) == 1 else .6
                toplar(m)
            else:
                m["tur"] = [""]; m["hiz"] -= 15
                toplar(m)
        print(f"tur {tur}: {len(bekleyen) - len(kalan)} tamam, kalan", *[m["id"] for m in kalan], flush=True)
        bekleyen = kalan
        if not kalan:
            break
    yaz(liste)
    print(len(liste), "harita", "" if not bekleyen else "AYARLANAMADI")
