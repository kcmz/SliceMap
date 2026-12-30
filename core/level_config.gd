class_name LevelConfig
extends RefCounted
## Harita verisi: data/levels.json. Birim 50 pikseldir, alan en çok 12 x 12 birim.
##   poly    köşeler, saat yönünde x,y sırasıyla
##   balls   [x, y, hız, tür]; tür yoksa normal, "b" büyük, "h" sektikçe hızlanan
##   rocks   [x, y, genişlik, yükseklik]
##   target  kapatılacak oran;  time  süre sınırı (sn)
##   stars   [üç yıldız süresi, iki yıldız süresi] (sn)
##   unlock  "free" hep açık, "previous" önceki harita kazanılınca açılır

const U: float = 50.0
static var LIST: Array[Dictionary] = _read()


static func _read() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in (load("res://data/levels.json") as JSON).data:
		out.append(m)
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


static func stars_for(m: Dictionary, time: float) -> int:
	if time <= m["stars"][0]:
		return 3
	return 2 if time <= m["stars"][1] else 1
