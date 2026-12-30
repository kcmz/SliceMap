#!/usr/bin/env python3
"""Ülke sınırlarından oyun haritası çıkarır (kenarlar yatay/dikey, 0,5 birim adım, en az 1 birim kalınlık).

  npm i world-atlas topojson-client      # Natural Earth verisi, kamu malı
  node -e 'const t=require("topojson-client"),w=require("world-atlas/countries-50m.json");
    require("fs").writeFileSync("c.json",JSON.stringify(t.feature(w,w.objects.countries).features.map(x=>({n:x.properties.name,g:x.geometry}))))'
  pip install shapely
  python3 tools/ulkeler.py c.json data/levels.json

Aynı id'li harita varsa şekli yenilenir, süre ve yıldızları korunur.
"""
import json, math, sys
from shapely.geometry import shape, box
from shapely.affinity import scale, translate
from shapely.ops import unary_union

# kaynak adı: (id, ad, kategori, toplar [hız, tür], hedef, yakın adaları kat)
ULKE = [
    ("France", "fransa", "Fransa", "Avrupa", [[225, ""]], 0.78, 0),
    ("Spain", "ispanya", "İspanya", "Avrupa", [[250, ""]], 0.75, 0),
    ("Poland", "polonya", "Polonya", "Avrupa", [[205, ""], [205, ""]], 0.65, 0),
    ("Germany", "almanya", "Almanya", "Avrupa", [[215, "b"]], 0.8, 0),
    ("Portugal", "portekiz", "Portekiz", "Avrupa", [[240, ""]], 0.82, 0),
    ("Finland", "finlandiya", "Finlandiya", "Avrupa", [[210, "h"]], 0.82, 0),
    ("United Kingdom", "britanya", "Britanya", "Avrupa", [[240, ""]], 0.85, 0),
    ("Sweden", "isvec", "İsveç", "Avrupa", [[205, ""], [205, ""]], 0.6, 0),
    ("Italy", "italya", "İtalya", "Avrupa", [[215, ""], [205, ""]], 0.6, 1),
    ("Turkey", "turkiye", "Türkiye", "Avrupa", [[215, ""], [200, "h"]], 0.65, 1),
]
N, M = 24, 2  # 12 birim = 24 hücre; 1 birim = 2 hücre


def acma(s):
    out = set()
    for x in range(-M, N + M):
        for y in range(-M, N + M):
            q = {(x + i, y + j) for i in range(M) for j in range(M)}
            if q <= s:
                out |= q
    return out


def bagli(s):
    best, left = set(), set(s)
    while left:
        q = [left.pop()]
        c = set(q)
        while q:
            x, y = q.pop()
            for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if p in left:
                    left.remove(p); c.add(p); q.append(p)
        if len(c) > len(best):
            best = c
    return best


def hucreler(g, adalar):
    g = g.buffer(0)
    if g.geom_type == "MultiPolygon":
        big = max(g.geoms, key=lambda p: p.area)
        g = big if not adalar else unary_union([p for p in g.geoms if p.area > big.area * .02 and p.distance(big) < 1.5]).buffer(.15)
    mid = (g.bounds[1] + g.bounds[3]) / 2
    g = scale(g, math.cos(math.radians(mid)), -1, origin=(0, 0))
    a, b, c, d = g.bounds
    k = N / max(c - a, d - b)
    g = scale(translate(g, -a, -b), k, k, origin=(0, 0))
    s = {(x, y) for x in range(N) for y in range(N) if box(x, y, x + 1, y + 1).intersection(g).area >= .45}
    hepsi = {(x, y) for x in range(-3, N + 3) for y in range(-3, N + 3)}
    s = hepsi - acma(hepsi - s)          # dar girintileri doldur
    s = {p for p in s if 0 <= p[0] < N and 0 <= p[1] < N}
    s = bagli(acma(s))                   # dar çıkıntıları at, tek parça bırak
    s = s | (hepsi - bagli(hepsi - s))   # delikleri kapat
    w, h = max(x for x, _ in s) + 1, max(y for _, y in s) + 1
    x0, y0 = min(x for x, _ in s), min(y for _, y in s)
    dx, dy = (N - w - x0) // 2, (N - h - y0) // 2
    return {(x + dx, y + dy) for x, y in s}


def cokgen(s):
    nxt = {}
    for x, y in s:  # ekranda saat yönünde
        for p, a, b in (((x, y - 1), (x, y), (x + 1, y)), ((x + 1, y), (x + 1, y), (x + 1, y + 1)),
                        ((x, y + 1), (x + 1, y + 1), (x, y + 1)), ((x - 1, y), (x, y + 1), (x, y))):
            if p not in s:
                assert a not in nxt, "köşeden değen parça"
                nxt[a] = b
    start = min(nxt, key=lambda p: (p[1], p[0]))
    pts, p = [start], nxt[start]
    while p != start:
        pts.append(p); p = nxt[p]
    assert len(pts) == len(nxt), "birden çok çevre"
    n = len(pts)
    pts = [p for i, p in enumerate(pts) if not (pts[i - 1][0] == p[0] == pts[(i + 1) % n][0] or pts[i - 1][1] == p[1] == pts[(i + 1) % n][1])]
    return [v / 2 if v % 2 else v // 2 for p in pts for v in p]


def top_yerleri(s, adet):
    def bos(p):
        return min(max(abs(p[0] - x - .5), abs(p[1] - y - .5)) for x in range(-1, N + 1) for y in range(-1, N + 1) if (x, y) not in s)
    aday = sorted(s, key=lambda p: (-bos(p), p))
    out = [aday[0]]
    while len(out) < adet:
        uygun = [p for p in aday if bos(p) >= 2]
        out.append(max(uygun, key=lambda p: min(math.dist(p, q) for q in out)))
    return [[v / 2 for v in p] for p in out]


if __name__ == "__main__":
    dunya = {c["n"]: shape(c["g"]) for c in json.load(open(sys.argv[1]))}
    liste = json.load(open(sys.argv[2], encoding="utf8"))
    eski = {m["id"]: m for m in liste}
    for kaynak, id_, ad, kat, toplar, hedef, adalar in ULKE:
        s = hucreler(dunya[kaynak], adalar)
        yer = top_yerleri(s, len(toplar))
        m = {"id": id_, "name": ad, "pack": kat, "poly": cokgen(s), "balls": [[*p, v] + ([t] if t else []) for p, (v, t) in zip(yer, toplar)],
             "target": hedef, "time": 90, "stars": [30, 55], "unlock": "previous"}
        if id_ in eski:
            m["time"], m["stars"] = eski[id_]["time"], eski[id_]["stars"]
            eski[id_].clear(); eski[id_].update(m)
        else:
            liste.append(m)
        print(f"{ad:12s} köşe {len(m['poly']) // 2:3d} alan %{len(s) / N / N * 100:.0f} toplar {m['balls']}")
    open(sys.argv[2], "w", encoding="utf8").write("[\n" + ",\n".join("  " + json.dumps(m, ensure_ascii=False, separators=(",", ":")) for m in liste) + "\n]\n")
