class_name WordGame
extends RefCounted
## Her kazanılan oyun bir harf verir; beş harf bir kelime oyunu açar. Görüntü bilmez.
## data/words.json: word gizli kelime, mix harflerin geliş sırası, clue ipucu, valid geçerli kelimeler.

enum Kind { FIND, MAKE, BOTH } # gizli kelimeyi bul, kelime üret, ikisinden biri
enum Phase { INTRO, RUN, PAUSE, OFFER, END } # OFFER: süre bitti, kelime gizli, ek süre önerilir

const LETTERS: int = 5
const TIME: float = 30.0
const EXTRA: float = 15.0 # reklamla bir kez
const NEED: int = 3    # üretilecek kelime sayısı
const SHORTEST: int = 3
const RICH: int = 8    # daha az geçerli kelimesi olan takımda kelime üretme istenmez
const MEMORY: int = 200 # son bu kadar gizli kelime yeniden gelmez
const REWARD: int = 50 # artı kalan her saniye için 1 jeton; gizli kelime dışındaki yollar yarısını verir
const GRACE: float = 10.0 # ilk saniyelerde ödül azalmaz
static var SETS: Array = (load("res://data/words.json") as JSON).data

var index: int = 0     # sıradaki harf takımı
var seen: String = ""  # son gizli kelimeler, beşer harf, bitişik
var got: int = 0       # toplanan harf
var total: int = 0     # bugüne kadar kazanılan harf; kayıtları birleştirirken büyük olan geçerli

var kind: int = Kind.FIND
var phase: int = Phase.INTRO
var puzzle: Dictionary = {}
var tiles: Array[String] = []
var picked: Array[int] = [] # seçilen taşların sırası
var found: Array[String] = []
var left: float = TIME
var won: bool = false
var coins: int = 0
var top: int = 0       # sonuçta alınabilecek en yüksek jeton
var secret: bool = false # gizli kelimenin kendisi bulundu
var extended: bool = false
var doubled: bool = false


func add_letter() -> void:
	if got < LETTERS:
		got += 1
		total += 1


## Son gelenler dışından rastgele bir harf takımı seçer.
func deal() -> void:
	var pool: Array[int] = []
	for i: int in SETS.size():
		if not _was_seen(SETS[i]["word"]):
			pool.append(i)
	index = pool.pick_random()


func _was_seen(word: String) -> bool:
	for i: int in range(0, seen.length(), LETTERS):
		if seen.substr(i, LETTERS) == word:
			return true
	return false


func ready() -> bool:
	return got >= LETTERS


## Toplanan harfler, geliş sırasıyla.
func letters() -> String:
	return str(SETS[index]["mix"]).left(got)


func open(rng: RandomNumberGenerator) -> void:
	puzzle = SETS[index]
	kind = rng.randi_range(0, 2) if (puzzle["valid"] as Array).size() >= RICH else Kind.FIND
	phase = Phase.INTRO
	tiles.clear()
	for c: String in puzzle["mix"]:
		tiles.append(c)
	picked.clear()
	found.clear()
	left = TIME
	won = false
	coins = 0
	top = best()
	secret = false
	extended = false
	doubled = false


## Süreyi başlatır. Harfler burada harcanır, yarıda bırakmak yeni süre kazandırmaz.
func begin() -> void:
	if phase == Phase.INTRO:
		got = 0
		seen = (seen + str(puzzle["word"])).right(MEMORY * LETTERS)
		deal()
	if phase == Phase.INTRO or phase == Phase.PAUSE:
		phase = Phase.RUN


func pause() -> void:
	if phase == Phase.RUN:
		phase = Phase.PAUSE


## Süre bu adımda bittiyse true.
func tick(dt: float) -> bool:
	if phase != Phase.RUN:
		return false
	left = maxf(0.0, left - dt)
	if left > 0.0:
		return false
	phase = Phase.END
	return true


func offer() -> void:
	if phase == Phase.END and not won and not extended:
		phase = Phase.OFFER


func extend() -> void:
	if phase == Phase.OFFER:
		extended = true
		left = EXTRA
		phase = Phase.RUN


func give_up() -> void:
	if phase == Phase.OFFER:
		phase = Phase.END


func current() -> String:
	var s: String = ""
	for i: int in picked:
		s += tiles[i]
	return s


func pick(i: int) -> bool:
	if phase != Phase.RUN or i < 0 or i >= tiles.size() or picked.has(i):
		return false
	picked.append(i)
	return true


static func best() -> int:
	return REWARD + int(TIME)


## Şu an kazanılsa verilecek jeton. Gizli kelime tam, başka kelimeler yarım ödül.
func prize(hidden: bool) -> int:
	var full: int = REWARD + int(left if extended else minf(TIME, left + GRACE))
	return full if hidden else full / 2


## Sonuçta kaçan jeton. Başka kelimeyle kazanınca o an gizli kelimenin vereceğine göre sayılır.
func missed() -> int:
	return top - coins


func undo() -> void:
	picked.pop_back()


func mix(rng: RandomNumberGenerator) -> void:
	picked.clear()
	for i: int in range(tiles.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: String = tiles[i]
		tiles[i] = tiles[j]
		tiles[j] = t


## Seçilen harfleri dener. Dönen: "short", "unknown", "used", "small", "ok" ya da "win".
func submit() -> String:
	if phase != Phase.RUN:
		return ""
	var w: String = current()
	if w.length() < SHORTEST:
		return "short"
	picked.clear()
	if not (puzzle["valid"] as Array).has(w):
		return "unknown"
	if found.has(w):
		return "used"
	if kind == Kind.FIND and w.length() < LETTERS:
		return "small"
	found.append(w)
	# Beş harfi de kullanan kelime her türde kazandırır; gizli kelimeyle aynı olması gerekmez.
	if w.length() == LETTERS or (kind != Kind.FIND and found.size() >= NEED):
		won = true
		secret = w == str(puzzle["word"])
		coins = prize(secret)
		top = best() if secret else prize(true)
		phase = Phase.END
		return "win"
	return "ok"


func to_dict() -> Dictionary:
	return {"word": SETS[index]["word"], "seen": seen, "got": got, "total": total}


func merge(d: Dictionary) -> void:
	if Economy._num(d, "total") > total:
		total = Economy._num(d, "total")
		seen = str(d.get("seen", "")).right(MEMORY * LETTERS)
		deal()
		for i: int in SETS.size():
			if SETS[i]["word"] == str(d.get("word", "")):
				index = i
		got = clampi(Economy._num(d, "got"), 0, LETTERS)
