class_name Progress
extends RefCounted
## Oyuncunun kaydı: harita başına en iyi süre ve yıldız. Cihazda durur, girişte hesaptakiyle birleşir.

var bests: Dictionary = {}
var stars: Dictionary = {}
var open_all: bool = false # yalnız deneme modunda, kaydedilmez


## Kazanılan oyunu işler; yeni rekorsa true döner.
func win(id: String, time: float, star: int) -> bool:
	var record: bool = not bests.has(id) or time < bests[id]
	if record:
		bests[id] = snappedf(time, 0.01)
	stars[id] = maxi(star, stars.get(id, 0))
	return record


func is_open(i: int) -> bool:
	var m: Dictionary = LevelConfig.LIST[i]
	return i == 0 or open_all or m["unlock"] == "free" or stars.has(m["id"]) or stars.has(LevelConfig.LIST[i - 1]["id"])


func pack_stars(name: String) -> int:
	var n: int = 0
	for i: int in LevelConfig.LIST.size():
		if LevelConfig.pack(i) == name:
			n += stars.get(LevelConfig.LIST[i]["id"], 0)
	return n


func to_dict() -> Dictionary:
	return {"bests": bests, "stars": stars}


## Başka kayıtla birleştirir: her haritada iyi olan kalır. Bozuk veriyi yok sayar.
func merge(d: Dictionary) -> void:
	var b: Variant = d.get("bests", {})
	var s: Variant = d.get("stars", {})
	for m: Dictionary in LevelConfig.LIST:
		var id: String = m["id"]
		if b is Dictionary and (b.get(id) is float or b.get(id) is int) and b[id] > 0.0:
			bests[id] = minf(b[id], bests.get(id, INF))
			stars[id] = maxi(1, stars.get(id, 0))
		if s is Dictionary and (s.get(id) is float or s.get(id) is int) and s[id] > 0:
			stars[id] = clampi(maxi(int(s[id]), stars.get(id, 0)), 1, 3)
