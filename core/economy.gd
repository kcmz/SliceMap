class_name Economy
extends RefCounted
## Jeton, mağaza, günlük ödül ve görevler. Tarihi dışarıdan gün numarası olarak alır.

const KINDS: Array[String] = ["arrow", "frame", "effect"]
const DAILY: Array[int] = [20, 30, 40, 50, 60, 80, 150]
const AD_COINS: int = 30  # reklam izleyince
const AD_LIMIT: int = 3   # günde en çok
const TASKS: Array[Dictionary] = [
	{"key": "win", "text": "3 harita kazan", "goal": 3, "coins": 40},
	{"key": "combo", "text": "3'lü kombo yap", "goal": 3, "coins": 30},
	{"key": "capture", "text": "20 alan kapat", "goal": 20, "coins": 30},
	{"key": "flawless", "text": "Can kaybetmeden kazan", "goal": 1, "coins": 30},
	{"key": "star3", "text": "Bir haritada 3 yıldız al", "goal": 1, "coins": 40},
	{"key": "cut", "text": "40 kez kes", "goal": 40, "coins": 30},
]
static var SHOP: Dictionary = (load("res://data/shop.json") as JSON).data

var coins: int = 0
var earned: int = 0 # bugüne dek kazanılan; bulutta hangi cüzdanın güncel olduğunu gösterir
var owned: Dictionary = {}    # "tür/kimlik" -> true
var chosen: Dictionary = {}   # tür -> kimlik
var pack: bool = false        # "Hepsini aç" ürünü; mağaza her açılışta yeniden bildirir, kaydedilmez
var trial: Dictionary = {}    # tür -> bir oyunluk denenen kimlik
var claimed_day: int = -1     # günlük ödülün alındığı son gün
var streak: int = 0
var ad_day: int = -1
var ad_count: int = 0
var task_day: int = -1
var task_done: Dictionary = {}    # görev anahtarı -> ilerleme
var task_claimed: Dictionary = {}


func add(n: int) -> void:
	coins += n
	earned += n


func spend(n: int) -> bool:
	if n < 0 or coins < n:
		return false
	coins -= n
	return true


## Kazanılan oyunun jetonu. İlk kez kazanılan harita iki kat verir.
static func win_coins(star: int, first: bool, best_combo: int) -> int:
	return (10 + 5 * star) * (2 if first else 1) + 2 * maxi(0, best_combo - 1)


# --- mağaza ---

func item(kind: String, id: String) -> Dictionary:
	for i: Dictionary in SHOP[kind]:
		if i["id"] == id:
			return i
	return SHOP[kind][0]


func current(kind: String) -> Dictionary:
	if trial.has(kind):
		return item(kind, trial[kind])
	var id: String = chosen.get(kind, "")
	return item(kind, id if has(kind, id) else "")


func has(kind: String, id: String) -> bool:
	return item(kind, id)["price"] == 0 or pack or owned.has(kind + "/" + id)


func buy(kind: String, id: String) -> bool:
	var price: int = item(kind, id)["price"]
	if has(kind, id) or coins < price:
		return false
	coins -= price
	owned[kind + "/" + id] = true
	choose(kind, id)
	return true


func choose(kind: String, id: String) -> void:
	if has(kind, id):
		chosen[kind] = id
		trial.erase(kind)


## İlk sürümlerde denemedeki "Hepsini aç" bütün ürünleri bedava kalıcı yapıyordu; ödenmemiş tam takımı geri alır.
func drop_unpaid() -> void:
	var sum: int = 0
	for kind: String in KINDS:
		for i: Dictionary in SHOP[kind]:
			if i["price"] > 0 and not owned.has(kind + "/" + i["id"]):
				return
			sum += i["price"]
	if sum > earned - coins:
		owned.clear()


## Bugün reklamla alınabilecek jeton ödülü sayısı.
func ads_left(day: int) -> int:
	return AD_LIMIT if day > ad_day else maxi(0, AD_LIMIT - ad_count)


func claim_ad(day: int) -> int:
	if ads_left(day) == 0:
		return 0
	ad_count = 1 if day > ad_day else ad_count + 1
	ad_day = maxi(day, ad_day)
	add(AD_COINS)
	return AD_COINS


# --- günlük ---

func can_claim(day: int) -> bool:
	return day > claimed_day


## Bugün alınırsa serinin kaçıncı günü olur (0'dan).
func daily_index(day: int) -> int:
	return streak % DAILY.size() if day == claimed_day + 1 else 0


func claim(day: int) -> int:
	if not can_claim(day):
		return 0
	var i: int = daily_index(day)
	streak = i + 1
	claimed_day = day
	add(DAILY[i])
	return DAILY[i]


func tasks(day: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j: int in 3:
		out.append(TASKS[(day + j * 2 + (1 if j == 2 else 0)) % TASKS.size()])
	return out


func _roll(day: int) -> void:
	if day != task_day:
		task_day = day
		task_done.clear()
		task_claimed.clear()


func count(day: int, key: String, n: int = 1) -> void:
	_roll(day)
	task_done[key] = maxi(n, task_done.get(key, 0)) if key == "combo" else int(task_done.get(key, 0)) + n


func task_state(day: int, t: Dictionary) -> int:
	_roll(day)
	return mini(task_done.get(t["key"], 0), t["goal"])


func task_ready(day: int, t: Dictionary) -> bool:
	return task_state(day, t) >= t["goal"] and not task_claimed.has(t["key"])


func claim_task(day: int, t: Dictionary) -> int:
	if not task_ready(day, t):
		return 0
	task_claimed[t["key"]] = true
	add(t["coins"])
	return t["coins"]


func anything_ready(day: int) -> bool:
	return can_claim(day) or tasks(day).any(func(t: Dictionary) -> bool: return task_ready(day, t))


# --- kayıt ---

func to_dict() -> Dictionary:
	return {"coins": coins, "earned": earned, "owned": owned, "chosen": chosen, "claimed_day": claimed_day, "streak": streak, "ad_day": ad_day, "ad_count": ad_count, "task_day": task_day, "task_done": task_done, "task_claimed": task_claimed}


## Alınan ürünler birleşir. Cüzdanda kazanılanın ve harcananın büyüğü geçerlidir: başka cihazda harcanan jeton geri gelmez.
## Günlük durum daha çok kazanılmış kayıttan gelir.
func merge(d: Dictionary) -> void:
	var o: Variant = d.get("owned")
	if o is Dictionary:
		for kind: String in KINDS:
			for i: Dictionary in SHOP[kind]:
				if o.has(kind + "/" + i["id"]):
					owned[kind + "/" + i["id"]] = true
	var other: int = maxi(0, _num(d, "earned"))
	var used: int = maxi(earned - coins, other - clampi(_num(d, "coins"), 0, other))
	var newer: bool = other > earned
	earned = maxi(earned, other)
	coins = maxi(0, earned - used)
	if not newer:
		return
	claimed_day = _num(d, "claimed_day", -1)
	streak = clampi(_num(d, "streak"), 0, DAILY.size())
	ad_day = _num(d, "ad_day", -1)
	ad_count = maxi(0, _num(d, "ad_count"))
	task_day = _num(d, "task_day", -1)
	for pair: Array in [["task_done", task_done], ["task_claimed", task_claimed]]:
		pair[1].clear()
		if d.get(pair[0]) is Dictionary:
			for t: Dictionary in TASKS:
				if d[pair[0]].has(t["key"]):
					pair[1][t["key"]] = int(d[pair[0]][t["key"]])
	if d.get("chosen") is Dictionary:
		for kind: String in KINDS:
			choose(kind, str(d["chosen"].get(kind, "")))


static func _num(d: Dictionary, key: String, other: int = 0) -> int:
	return int(d[key]) if d.get(key) is float or d.get(key) is int else other
