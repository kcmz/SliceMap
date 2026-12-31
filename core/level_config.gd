class_name LevelConfig
extends RefCounted
## Harita verisi: data/levels.json. Birim 50 pikseldir, alan en çok 12 x 12 birim.
##   poly    köşeler, saat yönünde x,y sırasıyla
##   balls   [x, y, hız, tür]; tür yoksa normal, "b" büyük, "h" sektikçe hızlanan
##   rocks   [x, y, genişlik, yükseklik]
##   target  kapatılacak oran;  time  süre sınırı (sn)
##   stars   [üç yıldız süresi, iki yıldız süresi] (sn)
##   pack    kategori adı; yoksa "Basit"
##   unlock  "free" hep açık, "previous" önceki harita kazanılınca açılır;
##           kategorinin ilk haritası önceki kategoride Progress.GATE harita kazanılınca da açılır

const U: float = 50.0
static var LIST: Array[Dictionary] = _read()
static var PACKS: Array[Vector2i] = _packs() # kategoriler: [ilk harita, adet]


static func _read() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in (load("res://data/levels.json") as JSON).data:
		out.append(m)
	return out


static func pack(i: int) -> String:
	return LIST[i].get("pack", "Basit")


static func _packs() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in LIST.size():
		if out.is_empty() or pack(i) != pack(i - 1):
			out.append(Vector2i(i, 0))
		out[-1].y += 1
	return out


## Haritanın kategorisi, PACKS içindeki sırası.
static func pack_of(i: int) -> int:
	var n: int = 0
	while n < PACKS.size() - 1 and PACKS[n + 1].x <= i:
		n += 1
	return n


## Kategorinin ilk haritası.
static func pack_start(i: int) -> int:
	return PACKS[pack_of(i)].x


## Harita ekranının sayfaları: [ilk, adet]. Sayfada tek kategori durur.
static func pages(size: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: Vector2i in PACKS:
		for i: int in range(p.x, p.x + p.y, size):
			out.append(Vector2i(i, mini(size, p.x + p.y - i)))
	return out


static func poly(m: Dictionary) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: Array = m["poly"]
	for i: int in range(0, n.size(), 2):
		out.append(Vector2(n[i], n[i + 1]) * U)
	return out


static func rocks(m: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Array in m.get("rocks", []):
		out.append(Rect2(r[0] * U, r[1] * U, r[2] * U, r[3] * U))
	return out


## Oyuncuya gösterilen risk, 1-5: topların sayısı, hızı ve türü, kayalar; x2 hız iki, x3 hız üç basamak ekler.
static func risk(m: Dictionary, rate: int) -> int:
	var r: float = 0.12 * m.get("rocks", []).size()
	for b: Array in m["balls"]:
		r += b[2] / 215.0 * (1.3 if b.size() > 3 else 1.0)
	return mini(5, (1 if r < 1.25 else 2 if r < 1.9 else 3) + [0, 2, 3][rate - 1])


static func stars_for(m: Dictionary, time: float) -> int:
	if time <= m["stars"][0]:
		return 3
	return 2 if time <= m["stars"][1] else 1
