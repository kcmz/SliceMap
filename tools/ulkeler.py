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

# Kıta başına 30 ülke. Satır: kaynak adı|id|ad; sondaki + yakın adaları da katar.
KITALAR = {
    "Avrupa": """France|fransa|Fransa
Spain|ispanya|İspanya
Poland|polonya|Polonya
Germany|almanya|Almanya
Portugal|portekiz|Portekiz
Finland|finlandiya|Finlandiya
United Kingdom|britanya|Britanya
Sweden|isvec|İsveç
Italy|italya|İtalya+
Turkey|turkiye|Türkiye+
Iceland|izlanda|İzlanda
Ireland|irlanda|İrlanda
Netherlands|hollanda|Hollanda+
Switzerland|isvicre|İsviçre
Belgium|belcika|Belçika
Greece|yunanistan|Yunanistan+
Ukraine|ukrayna|Ukrayna
Romania|romanya|Romanya
Bulgaria|bulgaristan|Bulgaristan
Hungary|macaristan|Macaristan
Austria|avusturya|Avusturya
Czechia|cekya|Çekya
Denmark|danimarka|Danimarka+
Norway|norvec|Norveç
Serbia|sirbistan|Sırbistan
Belarus|belarus|Belarus
Lithuania|litvanya|Litvanya
Latvia|letonya|Letonya
Estonia|estonya|Estonya+""",
    "Asya": """India|hindistan|Hindistan
China|cin|Çin
Saudi Arabia|arabistan|S. Arabistan
Iran|iran|İran
Mongolia|mogolistan|Moğolistan
Japan|japonya|Japonya+
Kazakhstan|kazakistan|Kazakistan
South Korea|guneykore|Güney Kore
Thailand|tayland|Tayland
Sri Lanka|srilanka|Sri Lanka
Pakistan|pakistan|Pakistan
Iraq|irak|Irak
Afghanistan|afganistan|Afganistan
Uzbekistan|ozbekistan|Özbekistan
Turkmenistan|turkmenistan|Türkmenistan
Oman|umman|Umman
Yemen|yemen|Yemen
Syria|suriye|Suriye
Jordan|urdun|Ürdün
Azerbaijan|azerbaycan|Azerbaycan
Georgia|gurcistan|Gürcistan
Kyrgyzstan|kirgizistan|Kırgızistan
Tajikistan|tacikistan|Tacikistan
Nepal|nepal|Nepal
Bangladesh|banglades|Bangladeş
Myanmar|myanmar|Myanmar
Vietnam|vietnam|Vietnam
Cambodia|kambocya|Kamboçya
North Korea|kuzeykore|Kuzey Kore""",
    "Afrika": """Egypt|misir|Mısır
Madagascar|madagaskar|Madagaskar
South Africa|guneyafrika|Güney Afrika
Algeria|cezayir|Cezayir
Somalia|somali|Somali
Libya|libya|Libya
Nigeria|nijerya|Nijerya
Morocco|fas|Fas
Tunisia|tunus|Tunus
Kenya|kenya|Kenya
Ethiopia|etiyopya|Etiyopya
Sudan|sudan|Sudan
Dem. Rep. Congo|kongodc|Kongo DC
Tanzania|tanzanya|Tanzanya
Namibia|namibya|Namibya
Botswana|botsvana|Botsvana
Zimbabwe|zimbabve|Zimbabve
Zambia|zambiya|Zambiya
Angola|angola|Angola
Mozambique|mozambik|Mozambik
Cameroon|kamerun|Kamerun
Ghana|gana|Gana
Côte d'Ivoire|fildisi|Fildişi Sahili
Mali|mali|Mali
Niger|nijer|Nijer
Chad|cad|Çad
Mauritania|moritanya|Moritanya
Senegal|senegal|Senegal
Uganda|uganda|Uganda""",
    "Amerika ve Okyanusya": """United States of America|abd|ABD
Brazil|brezilya|Brezilya
Australia|avustralya|Avustralya
Canada|kanada|Kanada
Mexico|meksika|Meksika
Argentina|arjantin|Arjantin
New Zealand|yenizelanda|Yeni Zelanda+
Cuba|kuba|Küba
Peru|peru|Peru
Colombia|kolombiya|Kolombiya
Venezuela|venezuela|Venezuela
Greenland|gronland|Grönland
Bolivia|bolivya|Bolivya
Paraguay|paraguay|Paraguay
Uruguay|uruguay|Uruguay
Ecuador|ekvador|Ekvador
Guyana|guyana|Guyana
Suriname|surinam|Surinam
Honduras|honduras|Honduras
Nicaragua|nikaragua|Nikaragua
Guatemala|guatemala|Guatemala
Costa Rica|kostarika|Kosta Rika
Panama|panama|Panama
Haiti|haiti|Haiti
Dominican Rep.|dominik|Dominik C.
Jamaica|jamaika|Jamaika
Papua New Guinea|papua|Papua Y. Gine
Chile|sili|Şili""",
}
# Kıtanın kendisi, kategorinin ilk haritası: kesilecek kutu (boylam, enlem) ve sınırdaki ülkeler.
KITA = {
    "Avrupa": [("avrupa", "Avrupa Kıtası", (-11, 35, 45, 72), "Turkey|Syria|Tunisia|Algeria|Morocco|Cyprus|N. Cyprus|Kazakhstan|Georgia|Azerbaijan|Armenia|Iraq|Iran|Lebanon")],
    "Asya": [("asya", "Asya Kıtası", (26, -11, 180, 78), "Egypt|Sudan|S. Sudan|Eritrea|Ethiopia|Djibouti|Somalia|Somaliland|Kenya|Uganda|Dem. Rep. Congo|Tanzania|Rwanda|Burundi|Zambia|Malawi|Mozambique|Libya|Central African Rep.|Ukraine|Belarus|Moldova|Romania|Bulgaria|Greece|Finland|Norway|Estonia|Latvia|Lithuania|Papua New Guinea|Australia|Madagascar|Seychelles|Comoros")],
    "Afrika": [("afrika", "Afrika Kıtası", (-19, -36, 52, 38), "Spain|Portugal|Italy|Greece|Malta|Turkey|Syria|Israel|Palestine|Lebanon|Jordan|Saudi Arabia|Yemen|Iraq|Iran|Kuwait|Oman|Cyprus|N. Cyprus|Madagascar|Qatar|Bahrain|United Arab Emirates|Azerbaijan")],
    "Amerika ve Okyanusya": [("kuzeyamerika", "Kuzey Amerika", (-170, 7, -52, 72), "Russia|Greenland|Iceland|Colombia|Venezuela|Guyana|Suriname|Trinidad and Tobago"),
                             ("guneyamerika", "Güney Amerika", (-82, -56, -34, 13), "Panama|Costa Rica|Nicaragua|Honduras|El Salvador")],
}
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


def hucreler(g, adalar, kalan=.9):
    """Coğrafi şekli 24 x 24 hücreye çevirir."""
    g = g.buffer(0)
    if g.geom_type == "MultiPolygon":
        big = max(g.geoms, key=lambda p: p.area)
        g = big if not adalar else unary_union([p for p in g.geoms if p.area > big.area * .02 and p.distance(big) < 1.5]).buffer(.15)
    mid = (g.bounds[1] + g.bounds[3]) / 2
    g = scale(g, math.cos(math.radians(mid)), -1, origin=(0, 0))
    a, b, c, d = g.bounds
    k = N / max(c - a, d - b)
    g = scale(translate(g, -a, -b), k, k, origin=(0, 0))
    for kalin in range(9):               # ince ülkeyi kopmayacak kadar kalınlaştır
        q = g.buffer(kalin * .2)
        s = {(x, y) for x in range(N) for y in range(N) if box(x, y, x + 1, y + 1).intersection(q).area >= .45}
        if s and len(bagli(acma(s))) >= kalan * len(s):
            break
    return duzelt(s)


def duzelt(s):
    """Tek parça, deliksiz, en az 1 birim kalın ve ortalanmış şekil."""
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


def ulkeler(kaynak):
    dunya = {c["n"]: shape(c["g"]) for c in json.load(open(kaynak))}
    for kat, satirlar in KITALAR.items():
        for id_, ad, kutu, disi in KITA[kat]:
            parca = [g.buffer(0).intersection(box(*kutu)) for n, g in dunya.items() if n not in disi.split("|")]
            yield id_, ad, kat, hucreler(unary_union([p for p in parca if not p.is_empty]).buffer(.4), False)
        for l in satirlar.split("\n"):
            ad0, id_, ad = l.split("|")
            yield id_, ad.rstrip("+"), kat, hucreler(dunya[ad0], ad.endswith("+"), .7 if kat == "Avrupa" else .9)
