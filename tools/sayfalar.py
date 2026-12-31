#!/usr/bin/env python3
"""web/sayfalar içindeki metinleri ortak başlık ve altlıkla birleştirip verilen klasöre yazar.
Metin dosyası: ilk satır başlık, ikinci satır açıklama, kalanı HTML gövde.
İletişim e-postası ve veri sorumlusunun adı web/sayfalar/ayar.json içindedir."""
import html, json, pathlib, shutil, sys

KAYNAK = pathlib.Path(__file__).resolve().parent.parent / "web" / "sayfalar"
SIRA = ["hakkimizda", "nasil-oynanir", "iletisim", "gizlilik", "kvkk", "cerez"]
KISA = {"gizlilik": "Gizlilik", "kvkk": "KVKK", "cerez": "Çerezler", "nasil-oynanir": "Nasıl oynanır"}

hedef = pathlib.Path(sys.argv[1])
ayar = json.loads((KAYNAK / "ayar.json").read_text("utf-8"))
eposta, sorumlu = html.escape(ayar["iletisim"].strip()), html.escape(ayar["sorumlu"].strip())
bag = f'<a href="mailto:{eposta}">{eposta}</a>' if eposta else ""
yerine = {
    "{{eposta}}": f"<strong>{bag}</strong>" if eposta else "E-posta adresimiz yakında burada olacak.",
    "{{sorumlu}}": (sorumlu or "sliceMap'in geliştiricisi") + (f", {bag}" if eposta else ""),
}
metin = {}
for ad in SIRA:
    baslik, aciklama, govde = (KAYNAK / f"{ad}.html").read_text("utf-8").split("\n", 2)
    for k, v in yerine.items():
        govde = govde.replace(k, v)
    assert "{{" not in govde, ad
    metin[ad] = baslik, aciklama, govde
menu = "".join(f'<a href="{ad}.html">{KISA.get(ad, metin[ad][0])}</a>' for ad in SIRA)
for ad, (baslik, aciklama, govde) in metin.items():
    tarih = f"<p>Son güncelleme: {ayar['guncelleme']}</p>" if ad in ("gizlilik", "kvkk", "cerez") else ""
    (hedef / f"{ad}.html").write_text(f"""<!DOCTYPE html>
<html lang="tr"><head><meta charset="utf-8">
<title>{baslik} | sliceMap</title>
<meta name="description" content="{html.escape(aciklama)}">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="theme-color" content="#180e28">
<link rel="icon" href="icon-180.png"><link rel="stylesheet" href="sayfa.css">
</head><body>
<header><a class="ad" href="index.html"><img src="icon-180.png" alt="" width="44" height="44">sliceMap</a><a class="oyna" href="index.html">Oyna</a></header>
<main><h1>{baslik}</h1>
{govde.strip()}
{tarih}</main>
<footer><nav>{menu}<a href="lisanslar.txt">Kaynaklar</a></nav>sliceMap</footer>
</body></html>
""", "utf-8")
shutil.copy(KAYNAK / "sayfa.css", hedef)
if not (eposta and sorumlu):
    print("Uyarı: web/sayfalar/ayar.json içinde iletişim e-postası ya da veri sorumlusu boş.", file=sys.stderr)
