"""Simge resimlerinden 24 x 24 hücrelik şekil çıkarır.

  npm i playwright @carbon/pictograms @iconify-json/fluent-emoji-flat @iconify-json/game-icons @iconify-json/mdi
  node ciz.js              # sec.txt içindeki simgeleri png/ klasörüne çizer

sec.txt: "#kategori" satırları, altında "kaynak:simge Ad". s: ozel.json içindeki elle çizilmiş şekil.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import ulkeler as U

BURASI = os.path.dirname(os.path.abspath(__file__))


def hucreler(simge, esik=.42, kalan=.85):
    a = np.array(Image.open(f"{BURASI}/png/{simge.replace(':', '_')}.png"))[..., 3] > 100
    a = nd.binary_fill_holes(nd.binary_closing(np.pad(a, 30), iterations=5))
    l, n = nd.label(a)
    boy = nd.sum(a, l, range(1, n + 1))
    a = np.isin(l, [i + 1 for i in range(n) if boy[i] > .04 * boy.max()])
    ys, xs = np.where(a)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = a.shape
    k = max(h, w) / U.N
    for kalin in range(7):  # ince yerleri kopmayacak kadar kalınlaştır
        b = nd.binary_dilation(a, iterations=int(k * .2 * kalin)) if kalin else a
        c = np.asarray(Image.fromarray((b * 255).astype("uint8")).resize((max(1, round(w / k)), max(1, round(h / k))), Image.BOX)) / 255
        s = {(x, y) for y in range(c.shape[0]) for x in range(c.shape[1]) if c[y, x] >= esik}
        if s and len(U.bagli(U.acma(s))) >= kalan * len(s):
            break
    return U.duzelt(s)


def sekiller():
    for l in open(f"{BURASI}/sec.txt", encoding="utf8").read().strip().split("\n"):
        if l[0] == "#":
            kat = l[1:]
        else:
            simge, ad = l.split(" ", 1)
            yield simge.split(":")[1].replace("--", "-"), ad, kat, hucreler(simge)
