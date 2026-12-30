class_name AdManager
extends Node
## Reklam kuralları. Hangi reklam ağının kullanıldığını bilmez; o iş Platform'da.
## Android/iOS'ta Platform'a AdMob ve UMP rıza akışı bağlanır, buradaki kurallar değişmez.

signal rewarded(purpose: String)
signal offer_changed

const EVERY: int = 3        # en az bu kadar oyun bitince
const MIN_GAP: float = 75.0 # ve son tam ekran reklamdan bu kadar saniye sonra

var platform: Platform
var no_ads: bool = false
var running: bool = false
var purpose: String = ""    # hazır bekleyen ödüllü teklif
var ready_offer: bool = false
var rounds: int = 0
var last_full: float = 0.0  # oyun açılır açılmaz reklam çıkmaz
var _after: Callable
var _waiting: bool = false


func setup(p: Platform) -> void:
	platform = p
	p.reward_ready.connect(func(ok: bool) -> void:
		ready_offer = ok
		offer_changed.emit())
	p.rewarded.connect(_on_rewarded)
	p.break_done.connect(_on_break_done)
	p.ad_running.connect(func(on: bool) -> void:
		running = on
		if not on:
			last_full = _now())


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Ödüllü reklam ister; hazır olunca ready_offer true olur. Reklamı oyuncu kendi başlatır.
func offer(what: String) -> void:
	purpose = what
	ready_offer = false
	platform.ask_reward()


func can_show(what: String) -> bool:
	return ready_offer and purpose == what


func show_reward() -> void:
	if ready_offer:
		ready_offer = false
		platform.show_reward()


func _on_rewarded() -> void:
	rewarded.emit(purpose)


func round_ended() -> void:
	rounds += 1


func due(now: float) -> bool:
	return not no_ads and rounds >= EVERY and now - last_full >= MIN_GAP


## Özet ekranından çıkarken çağrılır. Sırası geldiyse reklam, sonra her durumda after.
func between(after: Callable) -> void:
	if _waiting:
		return
	if not due(_now()):
		after.call()
		return
	rounds = 0
	_after = after
	_waiting = true
	platform.map_break()


func waiting() -> bool:
	return _waiting


func _on_break_done() -> void:
	if _waiting:
		_waiting = false
		_after.call()


func banner(on: bool, free: float = 0.0) -> void:
	platform.banner(on and not no_ads, free)
