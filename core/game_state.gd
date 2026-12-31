class_name GameState
extends RefCounted
## Tek oyunun durumu (süre, kombo, devam hakkı) ve kalıcı kayıt. Görüntü bilmez.

const SAVE: String = "user://slicemap.json"
const OLD_SAVE: String = "user://prototip.cfg"
const COMBO_GAP: float = 4.0  # iki kapatma arası bundan kısaysa kombo sürer
const REVIVE_PRICE: int = 100
const HIT_COST: int = 5 # can kaybında giden jeton; cüzdan sıfırın altına inmez
const EXTRA_TIME: float = 20.0

var progress: Progress = Progress.new()
var economy: Economy = Economy.new()
var words: WordGame = WordGame.new()
var level: int = 0
var rate: int = 1        # seçilen hız: 1, 2, 3
var speed: int = 1       # süren oyunun hızı, jetonu da bu kadar katlar
var hold: bool = false
var muted: bool = false
var no_ads: bool = false # yalnız bu cihazda; mağaza "geri yükle" ile yeniden verir

var field: Field
var time: float = 0.0
var limit: float = 60.0
var combo: int = 0
var best_combo: int = 0
var combo_left: float = 0.0
var revived: bool = false
var ad_used: bool = false # reklamla devam oyunda bir kez
var hit_coins: int = 0     # son can kaybında giden jeton
var bought_lives: int = 0  # jetonla devam sayısı, her seferinde fiyat ikiye katlanır
var won_stars: int = 0
var won_coins: int = 0
var new_best: bool = false
var opened: String = ""   # bu galibiyetin açtığı kategori


static func today() -> int:
	return int(Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system()) / 86400.0)


func config() -> Dictionary:
	return LevelConfig.LIST[level]


func start(rng: RandomNumberGenerator) -> void:
	field = Field.from_map(config(), rng)
	speed = rate
	field.ball_rate = 1.5 if speed == 3 else 1.0
	time = 0.0
	limit = config()["time"]
	combo = 0
	best_combo = 0
	combo_left = 0.0
	revived = false
	ad_used = false
	bought_lives = 0
	won_stars = 0
	won_coins = 0
	new_best = false


func time_left() -> float:
	return maxf(0.0, limit - time)


func lost() -> bool:
	return not field.won() and (field.lives <= 0 or time_left() <= 0.0)


## Oyunu ilerletir ve görüntünün işleyeceği olayları döndürür.
## x2 hızda top, ok ve saat birlikte hızlanır; x3 hızda ok ve saat iki, toplar üç kat hızlıdır. Yıldız süreleri ve rekorlar bu yüzden karşılaştırılabilir kalır.
func tick(real: float) -> Array[Dictionary]:
	var dt: float = real * mini(speed, 2)
	time += dt
	combo_left = maxf(0.0, combo_left - dt)
	if combo_left <= 0.0:
		combo = 0
	field.step(dt)
	var out: Array[Dictionary] = field.events.duplicate()
	field.events.clear()
	for e: Dictionary in out:
		match e["type"]:
			"capture":
				combo += 1
				combo_left = COMBO_GAP
				best_combo = maxi(best_combo, combo)
				economy.count(today(), "capture")
				economy.count(today(), "combo", combo)
			"hit":
				combo = 0
				hit_coins = mini(HIT_COST, economy.coins)
				economy.spend(hit_coins)
				store()
			"win":
				_win()
	if lost() and field.lives > 0:
		field.cut = Field.Cut.NONE
		out.append({"type": "timeout"})
	return out


func _win() -> void:
	won_stars = 1 if revived else LevelConfig.stars_for(config(), time)
	var first: bool = not progress.stars.has(config()["id"])
	var next_pack: int = LevelConfig.pack_of(level) + 1
	var was_open: bool = next_pack >= LevelConfig.PACKS.size() or progress.is_open(LevelConfig.PACKS[next_pack].x)
	new_best = progress.win(config()["id"], time, won_stars)
	opened = LevelConfig.pack(LevelConfig.PACKS[next_pack].x) if not was_open and progress.is_open(LevelConfig.PACKS[next_pack].x) else ""
	won_coins = Economy.win_coins(won_stars, first, best_combo) * speed
	economy.add(won_coins)
	words.add_letter()
	var day: int = today()
	economy.count(day, "win")
	if field.lives == 3 and not revived:
		economy.count(day, "flawless")
	if won_stars == 3:
		economy.count(day, "star3")
	store()


## Ödüllü reklamla bir kez kaldığı yerden devam.
func revive() -> void:
	revived = true
	field.lives = maxi(1, field.lives)
	field.events.clear()
	limit = maxf(limit, time + EXTRA_TIME)


func revive_price() -> int:
	return REVIVE_PRICE << bought_lives


## Jetonla devam. Yetmiyorsa hiçbir şey değişmez.
func buy_revive() -> bool:
	if not lost() or not economy.spend(revive_price()):
		return false
	bought_lives += 1
	revive()
	store()
	return true


## Ödüllü reklamla bölüm sonu jetonunu ikiye katlar.
func double_coins() -> void:
	economy.add(won_coins)
	won_coins *= 2
	store()


## Kelime oyununda seçilen harfleri dener; kazandırırsa jetonu ekler.
func submit_word() -> String:
	var r: String = words.submit()
	if r == "win":
		economy.add(words.coins)
		store()
	return r


func double_word() -> void:
	if words.won and not words.doubled:
		words.doubled = true
		economy.add(words.coins)
		store()


# --- kayıt ---

func cloud_json() -> String:
	return JSON.stringify({"v": 2, "progress": progress.to_dict(), "economy": economy.to_dict(), "words": words.to_dict()})


func merge_cloud(json: String) -> void:
	var d: Variant = JSON.parse_string(json) if json != "" else null
	if d is Dictionary:
		if d.get("progress") is Dictionary:
			progress.merge(d["progress"])
		if d.get("economy") is Dictionary:
			economy.merge(d["economy"])
		if d.get("words") is Dictionary:
			words.merge(d["words"])


func store(path: String = SAVE) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"level": level, "hold": hold, "rate": rate, "muted": muted, "no_ads": no_ads, "cloud": cloud_json()}))


func restore(path: String = SAVE) -> void:
	words.deal() # kayıtta kelime yoksa rastgele başlar
	if FileAccess.file_exists(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			hold = d.get("hold") == true
			rate = clampi(Economy._num(d, "rate"), 1, 3) if d.has("rate") else 2 if d.get("fast") == true else 1
			muted = d.get("muted") == true
			no_ads = d.get("no_ads") == true
			level = Economy._num(d, "level")
			merge_cloud(str(d.get("cloud", "")))
			economy.drop_unpaid()
	else:
		var old: ConfigFile = ConfigFile.new() # ilk prototiplerin kaydı
		if old.load(OLD_SAVE) == OK:
			hold = old.get_value("p", "hold", false)
			progress.merge({"bests": old.get_value("p", "bests", {})})
	level = clampi(level, 0, LevelConfig.LIST.size() - 1)
	while not progress.is_open(level):
		level -= 1
