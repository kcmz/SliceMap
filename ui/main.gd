extends DrawKit
## Ekranlar, dokunma ve oyunun akışı. Kurallar core/, reklam ve ses services/ içinde.

enum Mode { MENU, MAPS, SHOP, DAILY, PLAY, PAUSE, DEAD, WIN, OVER, WAIT, WORD }

const DEAD_TIME: float = 0.8
const PAGE: int = 15
const RISKS: Array[String] = ["Düşük", "Orta", "Yüksek", "Çok yüksek", "Aşırı"]
const TABS: Array[Array] = [["arrow", "Oklar"], ["frame", "Temalar"], ["effect", "Efektler"]]

var state: GameState = GameState.new()
var platform: Platform = Platform.new()
var ads: AdManager = AdManager.new()
var iap: Iap = Iap.new()
var audio: AudioController = AudioController.new()
var pool: ParticlePool = ParticlePool.new()

var mode: int = Mode.MENU
var page: int = 0
var pages: Array[Vector2i] = LevelConfig.pages(PAGE)
var tab: int = 0
var picked: String = ""      # mağazada seçilen ürün
var doubled: bool = false
var spent: int = 0             # mağazada son harcanan, jetonun yanında uçar
var spent_time: float = 9.0
var after_word: Callable     # kelime oyunundan sonra nereye
var word_note: String = ""   # son denemenin karşılığı
var word_shake: float = 0.0
var account_on: bool = false
var account_name: String = ""
var banner_on: bool = false

var shown: float = 0.0       # ekrandaki yüzde
var bump: float = 0.0        # yüzde ve kombo yazısının zıplaması
var broken: float = 0.0      # son kaybedilen kalbin kırılması, 1'den 0'a
var angle: float = 0.0
var shake: float = 0.0
var flash: float = 0.0
var flash_color: Color = RED
var stars_heard: int = 0
var last_tick: int = 0
var floats: Array[Dictionary] = []
var plots: Array[Dictionary] = [] # kapanan alanların hazır çizimi
var glow: Array[Dictionary] = []  # yeni kapanan alanların parlaması
var flies: Array[Dictionary] = [] # arkada gezen ateş böcekleri
var trails: Array[PackedVector2Array] = []
var squash: Array[float] = []
var thumbs: Dictionary = {}   # harita sırası -> küçük resmi, ilk gösterimde hazırlanır
var picking: bool = false    # Haritalar ekranında kategori listesi açık
var whole: Array[Rect2] = []      # haritanın başlangıçtaki tamamı
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var origin: Vector2
var k: float = 1.0
var view: Vector2

var field: Field:
	get: return state.field


func _ready() -> void:
	randomize()
	rng.randomize()
	get_tree().quit_on_go_back = false
	state.restore()
	set_palette(state.economy.current("frame"))
	for i: int in 16:
		flies.append({"x": randf(), "y": randf(), "s": randf_range(0.4, 1.0), "p": randf() * TAU})
	add_child(audio)
	audio.muted = state.muted
	add_child(iap)
	iap.bought.connect(_on_bought)
	add_child(ads)
	ads.no_ads = state.no_ads
	ads.setup(platform)
	ads.rewarded.connect(_on_rewarded)
	platform.account_changed.connect(func(on: bool, who: String) -> void:
		account_on = on
		account_name = who)
	platform.cloud_loaded.connect(_on_cloud)
	platform.ad_running.connect(func(on: bool) -> void: audio.ducked = on)
	platform.test_mode.connect(func() -> void:
		iap.test = true
		state.progress.open_all = true)
	add_child(platform)
	_prepare()
	_set_mode(Mode.MENU)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if mode == Mode.PLAY and not ads.running:
			_set_mode(Mode.PAUSE)
		elif mode == Mode.WORD:
			state.words.pause()


## Android geri tuşu ve klavyede Esc.
func _back() -> void:
	if ads.running or ads.waiting():
		return
	match mode:
		Mode.PLAY: _set_mode(Mode.PAUSE)
		Mode.MENU:
			if OS.has_feature("android"):
				get_tree().quit()
		Mode.DEAD, Mode.WAIT: pass
		Mode.WORD:
			if state.words.phase == WordGame.Phase.RUN:
				state.words.pause()
			else:
				_action("menu")
		_: _action("menu")


# --- hesap, reklam, satın alma ---

func _save() -> void:
	state.store()
	platform.save(state.cloud_json())


func _on_cloud(json: String) -> void:
	state.merge_cloud(json)
	set_palette(state.economy.current("frame"))
	_save()


func _on_rewarded(purpose: String) -> void:
	match purpose:
		"revive":
			if mode == Mode.OVER:
				state.ad_used = true
				state.revive()
				_set_mode(Mode.PLAY)
				audio.play("win", 1.2)
		"double":
			if mode == Mode.WIN and not doubled:
				doubled = true
				state.double_coins()
				platform.save(state.cloud_json())
				audio.play("coin")
				_confetti(30)
		"coins":
			if state.economy.claim_ad(GameState.today()) > 0:
				audio.play("coin")
				_confetti(20)
				_save()
			_offer_coins()
		"word_time":
			if mode == Mode.WORD:
				state.words.extend()
				last_tick = 0
				word_note = ""
				audio.play("star", 1.2)
		"word_double":
			if mode == Mode.WORD:
				state.double_word()
				platform.save(state.cloud_json())
				audio.play("coin")
				_confetti(30)
		"try":
			if mode == Mode.SHOP and picked != "":
				state.economy.trial[TABS[tab][0]] = picked
				set_palette(state.economy.current("frame"))
				audio.play("star")


func _on_bought(product: String) -> void:
	if product == Iap.NO_ADS:
		state.no_ads = true
		ads.no_ads = true
	elif product == Iap.COSMETICS:
		state.economy.pack = true
	audio.play("win")
	_save()


# --- oyun akışı ---

func _prepare() -> void:
	state.start(rng)
	trails.clear()
	squash.clear()
	for b: Dictionary in field.balls:
		trails.append(PackedVector2Array())
		squash.append(0.0)
	whole = Field.slabs(field.poly)
	for list: Array[Dictionary] in [plots, floats, glow]:
		list.clear()
	pool.clear()
	shown = 0.0
	broken = 0.0
	doubled = false
	last_tick = 0
	angle = field.heading().angle()


func _play() -> void:
	_prepare()
	_set_mode(Mode.PLAY)
	audio.play("cut", 1.3)


func _set_mode(m: int) -> void:
	mode = m
	mode_time = 0.0
	if m == Mode.MENU:
		state.economy.trial.clear()
		set_palette(state.economy.current("frame"))
	if m == Mode.MENU or m == Mode.DAILY:
		_offer_coins()
	banner_on = false # yeri _draw belirler


func _offer_coins() -> void:
	if state.economy.ads_left(GameState.today()) > 0:
		ads.offer("coins")


## Özetten çıkış: sırası geldiyse önce geçiş reklamı.
func _leave(after: Callable) -> void:
	if ads.due(Time.get_ticks_msec() / 1000.0):
		_set_mode(Mode.WAIT)
	ads.between(after)


func _next_level() -> void:
	state.level = (state.level + 1) % LevelConfig.LIST.size()
	state.store()
	_play()


## Beş harf toplandıysa önce kelime oyunu, sonra after.
func _open_word(after: Callable) -> void:
	after_word = after
	word_note = ""
	last_tick = 0
	state.words.open(rng)
	audio.play("star", 1.2)
	_set_mode(Mode.WORD)


func _word_submit() -> void:
	var r: String = state.submit_word()
	word_note = {"short": "En az 3 harf seç", "unknown": "Bu kelime listede yok", "used": "Bunu zaten buldun", "small": "Beş harfin hepsini kullan"}.get(r, "")
	match r:
		"ok":
			audio.play("star", 1.0 + 0.15 * state.words.found.size())
			_burst(Vector2(view.x / 2.0, view.y / 2.0 - 100.0), 14, 260.0)
		"win":
			mode_time = 0.0
			audio.play("win")
			_confetti(60)
			ads.offer("word_double")
			platform.save(state.cloud_json())
		"": pass
		_:
			word_shake = 1.0
			audio.play("bounce", 0.7)


func _to(m: int) -> void:
	if m == Mode.MENU:
		_prepare()
	_set_mode(m)


func _input(e: InputEvent) -> void:
	if ads.running:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(e.position)
		else:
			_release()
	elif e is InputEventKey and not e.echo:
		if e.keycode == KEY_SPACE:
			if e.pressed:
				_press(Vector2(-1, -1))
			else:
				_release()
		elif e.keycode == KEY_ESCAPE and e.pressed:
			_back()


func _release() -> void:
	if state.hold and mode == Mode.PLAY and field.cut == Field.Cut.FORWARD:
		field.retract()
		audio.play("cut", 0.7)


func _press(p: Vector2) -> void:
	for b: Dictionary in buttons:
		if (b["rect"] as Rect2).has_point(p):
			_action(b["id"])
			return
	if mode == Mode.PLAY:
		if field.start_cut():
			audio.play("cut")
			_burst(field.cut_from, 6, 130.0)
			state.economy.count(GameState.today(), "cut")
			Input.vibrate_handheld(12)
	elif p.x < 0.0:
		match mode:
			Mode.WIN: _action("next")
			Mode.MENU, Mode.OVER: _action("start")
			Mode.PAUSE: _action("resume")


func _action(id: String) -> void:
	if mode == Mode.DEAD or mode == Mode.WAIT:
		return
	if mode_time < 0.6 and (mode == Mode.WIN or mode == Mode.OVER):
		return # son dokunuş yanlışlıkla düğmeye basmasın
	pressed[id] = 1.0
	var word_over: bool = mode == Mode.WORD and state.words.phase == WordGame.Phase.END
	if word_over and mode_time < 0.6:
		return
	var summary: bool = mode == Mode.WIN or mode == Mode.OVER or word_over
	match id.get_slice(":", 0):
		"control":
			state.hold = not state.hold
			state.store()
			audio.play("cut")
		"speed":
			var want: String = id.get_slice(":", 1)
			state.rate = want.to_int() if id.contains(":") else state.rate % 3 + 1
			state.store()
			audio.play("cut", [1.0, 1.4, 1.8][state.rate - 1])
		"sound":
			state.muted = not state.muted
			audio.muted = state.muted
			state.store()
			audio.play("cut")
		"start":
			if state.words.ready():
				_open_word(_play)
			elif summary:
				_leave(_play)
			else:
				_play()
		"next":
			if state.words.ready():
				_open_word(_next_level)
			else:
				_leave(_next_level)
		"word":
			if state.words.phase == WordGame.Phase.INTRO:
				ads.offer("word_time")
			state.words.begin()
			state.store()
			platform.save(state.cloud_json())
			audio.play("cut", 1.3)
		"letter":
			var i: int = id.get_slice(":", 1).to_int()
			if state.words.pick(i):
				word_note = ""
				audio.play("cut", 1.0 + 0.1 * state.words.picked.size())
				if state.words.picked.size() == WordGame.LETTERS:
					_word_submit()
		"undo":
			state.words.undo()
			audio.play("cut", 0.8)
		"mix":
			state.words.mix(rng)
			audio.play("cut", 1.1)
		"submit": _word_submit()
		"word_end":
			state.words.give_up()
			mode_time = 0.0
		"word_done": _leave(after_word)
		"pause":
			field.retract()
			_set_mode(Mode.PAUSE)
		"resume": _set_mode(Mode.PLAY)
		"menu":
			audio.play("cut", 0.8)
			if summary:
				_leave(_to.bind(Mode.MENU))
			else:
				_to(Mode.MENU)
		"reward": ads.show_reward()
		"revive":
			if mode != Mode.OVER or ads.running:
				return
			if state.buy_revive():
				platform.save(state.cloud_json())
				_set_mode(Mode.PLAY)
				audio.play("win", 1.2)
			else:
				audio.play("bounce", 0.7)
		"info":
			audio.play("cut", 0.9)
			platform.open_info()
		"account":
			audio.play("cut", 0.9)
			platform.open_account()
		"maps":
			page = _page_of(state.level)
			picking = false
			audio.play("cut", 0.9)
			if summary:
				_leave(_to.bind(Mode.MAPS))
			else:
				_to(Mode.MAPS)
		"page":
			page = _other_page()
			mode_time = 0.0
			audio.play("cut")
		"packs":
			picking = true
			mode_time = 0.0
			audio.play("cut", 0.9)
		"pack":
			var first: int = LevelConfig.PACKS[id.get_slice(":", 1).to_int()].x
			if state.progress.is_open(first):
				picking = false
				page = _page_of(first)
				mode_time = 0.0
				audio.play("cut")
			else:
				audio.play("bounce", 0.7)
		"map":
			var i: int = id.get_slice(":", 1).to_int()
			if not state.progress.is_open(i):
				audio.play("bounce", 0.7)
				return
			state.level = i
			state.store()
			audio.play("cut", 1.1)
			_to(Mode.MENU)
		"shop":
			audio.play("cut", 0.9)
			picked = state.economy.chosen.get(TABS[tab][0], Economy.SHOP[TABS[tab][0]][0]["id"])
			_to(Mode.SHOP)
			ads.offer("try")
		"tab":
			tab = id.get_slice(":", 1).to_int()
			picked = state.economy.chosen.get(TABS[tab][0], Economy.SHOP[TABS[tab][0]][0]["id"])
			mode_time = 0.0
			audio.play("cut")
		"item":
			picked = id.get_slice(":", 1)
			audio.play("cut", 1.1)
		"buy": _buy()
		"iap": iap.buy(id.get_slice(":", 1))
		"daily":
			audio.play("cut", 0.9)
			_to(Mode.DAILY)
		"claim": _got(state.economy.claim(GameState.today()))
		"task": _got(state.economy.claim_task(GameState.today(), state.economy.tasks(GameState.today())[id.get_slice(":", 1).to_int()]))


func _got(n: int) -> void:
	if n > 0:
		audio.play("coin")
		_confetti(25)
		_save()


func _buy() -> void:
	var kind: String = TABS[tab][0]
	if state.economy.has(kind, picked):
		state.economy.choose(kind, picked)
		audio.play("cut", 1.2)
	elif state.economy.buy(kind, picked):
		spent = state.economy.item(kind, picked)["price"]
		spent_time = 0.0
		audio.play("win")
		_confetti(30)
	else:
		audio.play("bounce", 0.7)
		return
	set_palette(state.economy.current("frame"))
	_save()


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	clock += dt
	mode_time += dt
	if mode == Mode.PLAY and not ads.running:
		_events(state.tick(dt))
		for i: int in field.balls.size():
			trails[i].append(field.balls[i]["pos"])
			if trails[i].size() > 14:
				trails[i].remove_at(0)
		var left: int = int(ceilf(state.time_left()))
		if mode == Mode.PLAY and left <= 10 and left != last_tick:
			last_tick = left
			audio.play("tick", 1.0 if left > 3 else 1.3)
	elif mode == Mode.DEAD and mode_time > DEAD_TIME:
		if state.lost():
			ads.round_ended()
			_set_mode(Mode.OVER)
			if not state.ad_used:
				ads.offer("revive")
		else:
			_set_mode(Mode.PLAY)
	elif mode == Mode.WIN:
		var due: int = clampi(int((mode_time - 0.15) / 0.28), 0, state.won_stars)
		if due > stars_heard:
			stars_heard = due
			audio.play("star", 1.0 + 0.12 * due)
	elif mode == Mode.WORD and not ads.running:
		var timed_out: bool = state.words.tick(dt)
		var sec: int = ceili(state.words.left)
		if timed_out:
			mode_time = 0.0
			audio.play("hit")
			if ads.can_show("word_time"):
				state.words.offer()
		elif state.words.phase == WordGame.Phase.RUN and sec <= 10 and sec != last_tick:
			last_tick = sec
			audio.play("tick", 1.0 if sec > 3 else 1.3)
	word_shake = move_toward(word_shake, 0.0, dt * 3.0)
	angle = lerp_angle(angle, field.heading().angle(), 1.0 - exp(-22.0 * dt))
	shown = lerpf(shown, field.progress(), 1.0 - exp(-9.0 * dt))
	shake = move_toward(shake, 0.0, dt * 45.0)
	flash = move_toward(flash, 0.0, dt * 2.2)
	bump = move_toward(bump, 0.0, dt * 3.0)
	broken = move_toward(broken, 0.0, dt * 1.4)
	for i: int in squash.size():
		squash[i] = move_toward(squash[i], 0.0, dt * 5.0)
	for id: String in pressed:
		pressed[id] = move_toward(pressed[id], 0.0, dt * 4.0)
	for list: Array[Dictionary] in [floats, glow]:
		for i: int in range(list.size() - 1, -1, -1):
			list[i]["life"] -= dt / float(list[i]["span"])
			if list[i]["life"] <= 0.0:
				list.remove_at(i)
	spent_time += dt
	pool.step(dt)
	queue_redraw()


func _events(list: Array[Dictionary]) -> void:
	for e: Dictionary in list:
		match e["type"]:
			"bounce":
				audio.play("bounce", randf_range(0.9, 1.15))
				for i: int in field.balls.size():
					if (field.balls[i]["pos"] as Vector2).distance_to(e["pos"]) < 30.0:
						squash[i] = 1.0
			"rock":
				audio.play("bounce", 0.6)
				_burst(e["pos"], 10, 170.0, [muted_ink])
			"split": audio.play("bounce", 0.7)
			"hit":
				shake = 16.0
				broken = 1.0
				var a: Vector2 = e["from"]
				var b: Vector2 = e["tip"]
				for i: int in 12:
					_burst(a.lerp(b, i / 11.0), 2, 190.0, [LIME, RED])
				_burst(b, 14, 330.0, [line])
				_fail()
			"timeout": _fail()
			"capture": _on_capture(e["poly"])
			"win": _on_win()


func _fail() -> void:
	flash = 1.0
	flash_color = RED
	audio.play("hit")
	Input.vibrate_handheld(90)
	_set_mode(Mode.DEAD)


func _on_capture(p: PackedVector2Array) -> void:
	var fill: Array[Rect2] = Field.slabs(p)
	var big: Rect2 = fill[0]
	for r: Rect2 in fill:
		if r.get_area() > big.get_area():
			big = r
	plots.append(_make_plot(p, fill))
	audio.play("capture", pow(2.0, minf(state.combo - 1, 7) / 6.0))
	bump = 1.0
	shake = maxf(shake, 4.0)
	Input.vibrate_handheld(30)
	glow.append({"fill": fill, "life": 1.0, "span": 0.55})
	floats.append({"pos": big.get_center(), "text": "+%%%d" % roundi(Field.area_of(p) / field.total * 100.0), "life": 1.0, "span": 1.1})
	for i: int in 18:
		_burst(Vector2(randf_range(big.position.x, big.end.x), randf_range(big.position.y, big.end.y)), 1, 120.0)


func _on_win() -> void:
	flash = 0.8
	flash_color = LIME
	stars_heard = 0
	ads.round_ended()
	platform.save(state.cloud_json())
	_confetti(70)
	audio.play("win")
	_set_mode(Mode.WIN)
	ads.offer("double")


## Seçili kesim efektinin parçacıkları; colors verilirse o renklerle.
func _burst(at: Vector2, n: int, speed: float, colors: Array = []) -> void:
	var fx: Dictionary = state.economy.current("effect")
	var from: Array = colors if not colors.is_empty() else fx["colors"]
	var shape: int = PIECES.find(fx["piece"]) if colors.is_empty() else 0
	for i: int in n:
		pool.add(at, Vector2.from_angle(randf() * TAU) * speed * randf_range(0.3, 1.0), Color(from[randi() % from.size()]), randf_range(4.0, 9.0) * (1.0 if shape == 0 else 1.3), randf_range(0.35, 0.8), shape)


func _confetti(n: int) -> void:
	var colors: Array[Color] = [LIME, crop, GOLD, HEART, line]
	for i: int in n:
		pool.add(Vector2(randf() * view.x, randf_range(-500.0, -10.0)), Vector2(randf_range(-50.0, 50.0), randf_range(280.0, 540.0)), colors[i % 5], 9.0, randf_range(2.6, 4.2), 2, true)


# --- çizim ---

func _at(p: Vector2) -> Vector2:
	return origin + p * k


func _box(r: Rect2) -> Rect2:
	return Rect2(_at(r.position), r.size * k)


## Çentik ve alt çubuk payları, oyun biriminde: x üst, y alt.
func _insets() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO # tarayıcı payları kendisi bırakır
	var screen: Vector2 = Vector2(DisplayServer.screen_get_size())
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	return Vector2(safe.position.y, screen.y - safe.end.y) * view.y / maxf(1.0, screen.y)


func _draw() -> void:
	view = get_viewport_rect().size
	var inset: Vector2 = _insets()
	var tall: float = view.y - inset.x - inset.y
	var side: float = minf(view.x - 72.0, tall - 660.0)
	k = side / Field.SIZE
	origin = Vector2((view.x - side) / 2.0, inset.x + tall * 0.5 - side * 0.5 - 30.0)
	buttons.clear()
	_draw_back()
	match mode:
		Mode.MAPS: _draw_maps()
		Mode.SHOP: _draw_shop()
		Mode.DAILY: _draw_daily()
		Mode.WORD: _draw_word()
		_: _draw_game()
	for i: int in ParticlePool.SIZE:
		if pool.life[i] > 0.0 and pool.falling[i] == 1:
			_piece(2, pool.pos[i], pool.size[i], clock * 5.0 + i, Color(pool.color[i], minf(1.0, pool.life[i] * 3.0)))
	if mode == Mode.MENU and not banner_on:
		banner_on = true
		ads.banner(true, (view.y - inset.y - (origin.y + side + 330.0)) / view.y)
	elif mode != Mode.MENU and mode_time < 0.1:
		ads.banner(false)


func _draw_game() -> void:
	_draw_hud()
	var off: Vector2 = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	var z: float = 1.0
	if mode == Mode.MENU or (mode == Mode.PLAY and state.time < 0.3):
		z = 0.9 + 0.1 * _pop(mode_time, 0.3) # harita ekrana zıplayarak gelir
	var mid: Vector2 = _at(Vector2(300, 300))
	draw_set_transform(off + mid * (1.0 - z), 0.0, Vector2(z, z))
	_draw_field()
	draw_set_transform(Vector2.ZERO)
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(flash_color, flash * 0.28))
	_draw_panel()


func _draw_back() -> void:
	draw_rect(Rect2(Vector2.ZERO, view), bg)
	# Yavaşça kayan büyük tarlalar: tepeden görünen parsel hissi
	for i: int in 7:
		var x: float = fposmod(i * 260.0 + clock * (6.0 + i), view.x + 500.0) - 250.0
		var y: float = fposmod(i * 397.0, view.y)
		var w: float = 170.0 + 40.0 * (i % 3)
		draw_set_transform(Vector2(x, y), 0.35 + i)
		draw_rect(Rect2(-w / 2.0, -w / 2.0, w, w), Color(panel, 0.35))
		draw_rect(Rect2(-w / 2.0, -w / 2.0, w, w), Color(high, 0.35), false, 3.0)
	draw_set_transform(Vector2.ZERO)
	for f: Dictionary in flies:
		var p: Vector2 = Vector2(f["x"] * view.x + sin(clock * 0.5 * f["s"] + f["p"]) * 60.0, fposmod(f["y"] * view.y - clock * 14.0 * f["s"], view.y))
		var a: float = 0.5 + 0.5 * sin(clock * 2.0 * f["s"] + f["p"])
		draw_circle(p, 9.0 * f["s"], Color(LIME, 0.06 * a))
		draw_circle(p, 3.0 * f["s"], Color(LIME, 0.5 * a))


func _draw_hud() -> void:
	var cx: float = view.x / 2.0
	var y: float = origin.y - 150.0
	var title: String = "%d. %s" % [state.level - LevelConfig.pack_start(state.level) + 1, state.config()["name"]]
	_text(title + ("  x%d" % state.speed if state.speed > 1 and mode != Mode.MENU else ""), Vector2(cx, y - 74.0), 36, muted_ink)
	if mode == Mode.WIN or mode == Mode.OVER: # sonraki oyunun hızı
		_button("speed", "Hız x%d" % state.rate, Rect2(origin.x, y - 114.0, 150, 78), false, state.rate > 1, 1, 30)
	# Jeton hep sağ üstte; can kaybında kızarır, giden miktar üstünde uçar.
	var hurt: float = broken if state.hit_coins > 0 else 0.0
	var purse: Vector2 = Vector2(origin.x + Field.SIZE * k - 62.0, y - 74.0)
	_coins(state.economy.coins, purse, 34, line.lerp(RED, hurt))
	if hurt > 0.0:
		_text("-%d" % state.hit_coins, purse + Vector2(0, -32.0 - 14.0 * (1.0 - hurt)), 34, Color(RED, minf(1.0, hurt * 2.0)))
	_scaled(Vector2(cx, y), 1.0 + 0.22 * sin(bump * PI))
	_text("%%%d" % roundi(shown * 100.0), Vector2(cx, y), 84, line.lerp(LIME, bump))
	draw_set_transform(Vector2.ZERO)
	var bar: Rect2 = Rect2(origin.x, origin.y - 78.0, Field.SIZE * k, 20.0)
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.set_corner_radius_all(10)
	s.bg_color = high
	draw_style_box(s, bar)
	s.bg_color = LIME
	if shown > 0.02:
		draw_style_box(s, Rect2(bar.position, Vector2(bar.size.x * minf(1.0, shown), bar.size.y)))
	var tx: float = bar.position.x + bar.size.x * field.target
	draw_line(Vector2(tx, bar.position.y - 8.0), Vector2(tx, bar.end.y + 8.0), line, 4.0)
	var info: bool = mode == Mode.MENU and platform.has_info()
	if info: # menüde kalplerin yerinde
		_button("info", "Bilgi", Rect2(origin.x, y - 26.0, 150, 78), false, false, 1, 30)
	for i: int in (0 if info else 3):
		var c: Vector2 = Vector2(origin.x + 24.0 + i * 54.0, y)
		if i < field.lives:
			# Son can kalınca kalp hızlı atar.
			var beat: float = pow(maxf(0.0, sin(clock * (9.0 if field.lives == 1 else 3.6) - i * 0.5)), 6.0)
			_heart(c, 20.0 * (1.0 + 0.16 * beat), HEART)
			draw_circle(c + Vector2(-8, -7), 3.6, Color(1, 1, 1, 0.6))
		else:
			_heart(c, 20.0, high)
			if i == field.lives and broken > 0.0:
				var q: float = 1.0 - broken
				_heart(c + Vector2(0, -30.0 * q), 20.0 * (1.0 + 1.2 * q), Color(HEART, broken))
	# Süre geri sayar, son on saniyede kızarıp atar.
	var left: float = state.time_left()
	var hurry: bool = mode == Mode.PLAY and left < 10.0
	var at: Vector2 = Vector2(origin.x + Field.SIZE * k - 50.0, y)
	_scaled(at, 1.0 + (0.12 * absf(sin(clock * 6.0)) if hurry else 0.0))
	_text("%d:%02d" % [int(ceilf(left)) / 60, int(ceilf(left)) % 60], at, 44, RED if hurry else line)
	draw_set_transform(Vector2.ZERO)
	if state.combo > 1 and mode == Mode.PLAY:
		var c: Vector2 = Vector2(cx, origin.y + Field.SIZE * k + 70.0)
		_scaled(c, 1.0 + 0.3 * sin(bump * PI))
		_text("Kombo x%d" % state.combo, c, 50, GOLD)
		draw_set_transform(Vector2.ZERO)
		var w: float = 200.0 * state.combo_left / GameState.COMBO_GAP
		draw_rect(Rect2(cx - w / 2.0, c.y + 34.0, w, 6.0), GOLD)


func _draw_field() -> void:
	for r: Rect2 in whole:
		draw_rect(_box(r), panel)
	for p: Dictionary in plots:
		_plot(p)
	for g: Dictionary in glow:
		for r: Rect2 in g["fill"]:
			draw_rect(_box(r), Color(LIME, 0.85 * g["life"] * g["life"]))
	for r: Rect2 in field.rocks:
		_rock(_box(r))
	_outline(field.poly, 20.0, Color(line, 0.12))
	_outline(field.poly, 7.0, line)
	var cut_color: Color = Color(state.economy.current("arrow")["color"])
	if field.cut != Field.Cut.NONE:
		var a: Vector2 = _at(field.cut_from)
		var b: Vector2 = _at(field.tip())
		draw_line(a, b, Color(cut_color, 0.22), 22.0 + 5.0 * sin(clock * 30.0))
		draw_line(a, b, cut_color, 7.0)
	for i: int in field.balls.size():
		_ball(i)
	if mode != Mode.DEAD and mode != Mode.OVER:
		var tip: Vector2 = _at(field.tip())
		if field.cut == Field.Cut.NONE and mode == Mode.PLAY:
			var guide: float = field.aim(field.tip(), field.inward())["len"]
			if is_inf(guide):
				guide = 0.0
			# nereye kesileceğini gösteren silik kılavuz
			draw_dashed_line(tip, tip + field.inward() * guide * k, Color(LIME, 0.28), 3.0, 14.0)
		draw_circle(tip, 34.0 + 4.0 * sin(clock * 5.0), Color(LIME, 0.13))
		_arrow(tip, angle, 25.0, state.economy.current("arrow"))
	for i: int in ParticlePool.SIZE:
		if pool.life[i] > 0.0 and pool.falling[i] == 0:
			_piece(pool.piece[i], _at(pool.pos[i]), pool.size[i] * pool.life[i], clock * 3.0 + i, Color(pool.color[i], pool.life[i]))
	for f: Dictionary in floats:
		_text(f["text"], _at(f["pos"]) + Vector2(0, -60.0 * (1.0 - f["life"])), 52, Color(line, minf(1.0, f["life"] * 2.0)))


func _outline(p: PackedVector2Array, w: float, c: Color) -> void:
	# Kenarlar köşelerde üst üste binmesin diye her biri yalnız bitişine doğru uzar.
	for i: int in p.size():
		var a: Vector2 = _at(p[i])
		var b: Vector2 = _at(p[(i + 1) % p.size()])
		var d: Vector2 = a.direction_to(b) * w / 2.0
		draw_line(a + d, b + d, c, w)


## Kapanan parsel: ekili tarla gibi sıra sıra, üstünde sırayla çıkan filizler. Yerler bir kez hesaplanır.
func _make_plot(p: PackedVector2Array, fill: Array[Rect2]) -> Dictionary:
	var rows: PackedVector2Array = PackedVector2Array()
	var sprouts: PackedVector2Array = PackedVector2Array()
	var y: float = 10.0
	var n: int = 0
	while y < Field.SIZE:
		var xs: Array[float] = Field.crossings(p, y + 0.01)
		for j: int in range(0, xs.size() - 1, 2):
			if xs[j + 1] - xs[j] > 18.0:
				rows.append(Vector2(xs[j] + 8.0, y))
				rows.append(Vector2(xs[j + 1] - 8.0, y))
			if n % 3 == 1:
				var x: float = xs[j] + 28.0 + 30.0 * (n % 2)
				while x < xs[j + 1] - 20.0:
					sprouts.append(Vector2(x, y))
					x += 62.0
		y += 20.0
		n += 1
	return {"poly": p, "fill": fill, "rows": rows, "sprouts": sprouts, "born": clock}


func _plot(p: Dictionary) -> void:
	for r: Rect2 in p["fill"]:
		draw_rect(_box(r), crop.darkened(0.35))
	var rows: PackedVector2Array = p["rows"]
	for i: int in range(0, rows.size(), 2):
		draw_line(_at(rows[i]), _at(rows[i + 1]), Color(crop, 0.75), 6.0 * k)
	var sprouts: PackedVector2Array = p["sprouts"]
	for i: int in sprouts.size():
		var z: float = _pop(clock - p["born"] - 0.25 - 0.018 * i, 0.4) * k
		if z < 0.1:
			continue
		var c: Vector2 = _at(sprouts[i])
		var lean: float = 0.12 * sin(clock * 2.0 + sprouts[i].x * 0.02)
		var up: Vector2 = Vector2(0, -15.0 * z).rotated(lean)
		draw_line(c, c + up, LIME.darkened(0.15), 3.0 * z)
		for s: float in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([c + up * 0.55, c + up * 1.25 + Vector2(6.0 * s * z, 0), c + up * 0.85 + Vector2(13.0 * s * z, 0)]), LIME)
	_outline(p["poly"], 3.0, crop)


func _rock(r: Rect2) -> void:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = Color("6d5c8c")
	s.border_color = Color("8f7db3")
	s.border_width_top = 7
	s.set_corner_radius_all(9)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 5
	draw_style_box(s, r)
	var z: Vector2 = Vector2.ONE * minf(r.size.x, r.size.y)
	var a: Vector2 = r.get_center() - z * 0.5
	draw_line(a + z * Vector2(0.3, 0.45), a + z * Vector2(0.55, 0.7), Color("4d3e69"), 4.0)
	draw_line(a + z * Vector2(0.55, 0.7), a + z * Vector2(0.75, 0.6), Color("4d3e69"), 4.0)


func _ball(i: int) -> void:
	var b: Dictionary = field.balls[i]
	var v: Vector2 = b["vel"]
	var r: float = b["r"] * k
	var heat: float = clampf((v.length() / maxf(1.0, b["base"]) - 1.0) / 0.8, 0.0, 1.0)
	var col: Color = RED
	if b["kind"] == "b":
		col = Color("e0508f")
	elif b["kind"] == "h":
		col = GOLD.lerp(RED, heat)
	var tr: PackedVector2Array = trails[i]
	for j: int in tr.size():
		var q: float = float(j) / tr.size()
		draw_circle(_at(tr[j]), r * q * 0.85, Color(col, (0.16 + 0.2 * heat) * q))
	var c: Vector2 = _at(b["pos"])
	var sq: float = 0.22 * sin(squash[i] * PI)
	# Ezilme yalnız topun kendisinde; dönüşüm alanın sarsıntısını korusun diye elle uygulanır.
	var wide: Vector2 = Vector2(1.0 + sq, 1.0 - sq)
	for n: int in 8:
		var a: float = clock * (2.6 + 5.0 * heat) + n * TAU / 8.0
		draw_colored_polygon(PackedVector2Array([c + Vector2.from_angle(a) * r * 1.45 * wide, c + Vector2.from_angle(a + 0.36) * r * 0.9 * wide, c + Vector2.from_angle(a - 0.36) * r * 0.9 * wide]), col.darkened(0.2))
	var body: PackedVector2Array = PackedVector2Array()
	for n: int in 24:
		body.append(c + Vector2.from_angle(n * TAU / 24.0) * r * wide)
	draw_colored_polygon(body, col)
	# Gözler gittiği yöne bakar, ara sıra kırpar.
	var look: Vector2 = v.normalized() * r * 0.13
	var blink: bool = fposmod(clock + i * 1.3, 3.1) < 0.12
	for s: float in [-1.0, 1.0]:
		var eye: Vector2 = c + Vector2(s * r * 0.36, -r * 0.1) + look
		if blink:
			draw_line(eye - Vector2(r * 0.2, 0), eye + Vector2(r * 0.2, 0), bg, 2.5)
		else:
			draw_circle(eye, r * 0.29, Color.WHITE)
			draw_circle(eye + look * 0.8, r * 0.15, bg)


func _page_of(i: int) -> int:
	var n: int = 0
	while n < pages.size() - 1 and pages[n + 1].x <= i:
		n += 1
	return n


func _draw_maps() -> void:
	if picking:
		_draw_packs()
		return
	var here: Vector2i = pages[page]
	var pack: String = LevelConfig.pack(here.x)
	_text(pack, Vector2(view.x / 2.0, 90.0), 56, line)
	var w: float = 208.0
	var h: float = minf(196.0, (view.y - 400.0) / 5.0)
	var x0: float = view.x / 2.0 - (w * 3.0 + 28.0) / 2.0
	var y0: float = (view.y - 5.0 * h - 56.0) / 2.0 + 10.0
	var n_pack: int = LevelConfig.pack_of(here.x)
	var start: int = LevelConfig.PACKS[n_pack].x
	var sum: String = "%d / %d" % [state.progress.pack_stars(n_pack), LevelConfig.PACKS[n_pack].y * 3]
	_star(Vector2(view.x / 2.0 - 70.0, y0 - 38.0), 17.0, GOLD)
	_text(sum, Vector2(view.x / 2.0 + 14.0, y0 - 38.0), 34, muted_ink)
	for n: int in here.y:
		var i: int = here.x + n
		var m: Dictionary = LevelConfig.LIST[i]
		var r: Rect2 = Rect2(x0 + (n % 3) * (w + 14.0), y0 + floorf(n / 3.0) * (h + 14.0), w, h)
		var open: bool = state.progress.is_open(i)
		var got: int = state.progress.stars.get(m["id"], 0)
		_button("map:%d" % i, "", r, false, i == state.level, n / 3)
		_scaled(r.get_center(), maxf(0.01, _pop(mode_time - 0.05 * floorf(n / 3.0))))
		var z: float = (h - 84.0) / Field.SIZE
		var at: Vector2 = Vector2(r.get_center().x - Field.SIZE * z / 2.0, r.position.y + 14.0)
		for q: Rect2 in _thumb(i)["fill"]:
			draw_rect(Rect2(at + q.position * z, q.size * z).grow(0.5), Color(crop if got > 0 else muted_ink, 1.0 if open else 0.25))
		for q: Rect2 in _thumb(i)["rocks"]:
			draw_rect(Rect2(at + q.position * z, q.size * z), panel)
		if open:
			for b: Array in m["balls"]:
				var kind: String = b[3] if b.size() > 3 else ""
				draw_circle(at + Vector2(b[0], b[1]) * LevelConfig.U * z, 9.0 if kind == "b" else 6.0, GOLD if kind == "h" else RED)
		else:
			_lock(Vector2(r.get_center().x, at.y + Field.SIZE * z / 2.0))
		_text(m["name"], Vector2(r.get_center().x, r.end.y - 48.0), 28 if str(m["name"]).length() < 13 else 23, line if open else muted_ink)
		for s: int in 3:
			_star(Vector2(r.get_center().x + (s - 1) * 30.0, r.end.y - 19.0), 11.0, GOLD if s < got else Color(muted_ink, 0.3))
		draw_set_transform(Vector2.ZERO)
	var y: float = y0 + 5.0 * h + 76.0
	_button("menu", "Geri", Rect2(x0, y, w, 110), false)
	_button("packs", "Kategoriler", Rect2(x0 + w + 14.0, y, w, 110), false, false, 0, 32)
	var other: Vector2i = pages[_other_page()]
	if other != here:
		_button("page", "%d-%d" % [other.x - start + 1, other.x - start + other.y], Rect2(x0 + 2.0 * (w + 14.0), y, w, 110), false)


## Aynı kategorinin sonraki sayfası.
func _other_page() -> int:
	var n: int = page + 1
	return n if n < pages.size() and LevelConfig.pack_of(pages[n].x) == LevelConfig.pack_of(pages[page].x) else _page_of(LevelConfig.pack_start(pages[page].x))


func _thumb(i: int) -> Dictionary:
	if not thumbs.has(i):
		var m: Dictionary = LevelConfig.LIST[i]
		thumbs[i] = {"fill": Field.slabs(LevelConfig.poly(m)), "rocks": LevelConfig.rocks(m)}
	return thumbs[i]


func _draw_packs() -> void:
	_text("Kategoriler", Vector2(view.x / 2.0, 90.0), 56, line)
	var x0: float = view.x / 2.0 - 326.0
	var h: float = minf(180.0, (view.y - 366.0) / 5.0)
	var y0: float = (view.y - 5.0 * h - 56.0) / 2.0 + 10.0
	var now: int = LevelConfig.pack_of(state.level)
	for n: int in LevelConfig.PACKS.size():
		var p: Vector2i = LevelConfig.PACKS[n]
		var r: Rect2 = Rect2(x0 + (n % 2) * 333.0, y0 + floorf(n / 2.0) * (h + 14.0), 319, h)
		var open: bool = state.progress.is_open(p.x)
		_button("pack:%d" % n, "", r, false, n == now, n / 2)
		var c: Vector2 = r.get_center()
		_scaled(c, maxf(0.01, _pop(mode_time - 0.05 * floorf(n / 2.0))))
		var z: float = (h - 90.0) / Field.SIZE
		var at: Vector2 = Vector2(c.x - Field.SIZE * z / 2.0, r.position.y + 12.0)
		for q: Rect2 in _thumb(p.x + (6 if n == 0 else 0))["fill"]:
			draw_rect(Rect2(at + q.position * z, q.size * z).grow(0.5), Color(crop if open else muted_ink, 1.0 if open else 0.25))
		if not open:
			_lock(at + Vector2.ONE * Field.SIZE * z / 2.0)
		var name: String = LevelConfig.pack(p.x)
		_text(name, Vector2(c.x, r.end.y - 54.0), 24 if name.length() > 16 else 30, line if open else muted_ink)
		if open:
			_star(Vector2(c.x - 50.0, r.end.y - 22.0), 11.0, GOLD)
			_text("%d / %d" % [state.progress.pack_stars(n), p.y * 3], Vector2(c.x + 12.0, r.end.y - 22.0), 26, muted_ink)
		else:
			_text("Önceki kategoride %d / %d" % [mini(state.progress.pack_wins(n - 1), Progress.GATE), Progress.GATE], Vector2(c.x, r.end.y - 22.0), 22, muted_ink)
		draw_set_transform(Vector2.ZERO)
	_button("menu", "Geri", Rect2(x0, y0 + 5.0 * h + 76.0, 652, 110), false)


func _draw_panel() -> void:
	var cx: float = view.x / 2.0
	var x: float = cx - 300.0
	var y: float = origin.y + Field.SIZE * k + 40.0
	if mode == Mode.PLAY or mode == Mode.DEAD:
		if field.captured.is_empty():
			_text("Basılı tut: kes. Bırak: geri çekil." if state.hold else "Ekrana dokun, ok içeri dönüp kessin.", Vector2(cx, y + 30.0), 34, muted_ink)
		if mode == Mode.PLAY:
			_button("pause", "Duraklat", Rect2(cx - 110.0, y + 150.0, 220, 90), false, false, 0, 32)
		return
	var fade: float = minf(1.0, mode_time * 4.0)
	var mid: Vector2 = Vector2(cx, _at(Vector2(300, 300)).y)
	var main_button: Rect2 = Rect2(mid.x - 190.0, mid.y - 65.0, 380, 130)
	var target: int = roundi(field.target * 100.0)
	if mode == Mode.MENU:
		_button("start", "Başla", main_button, true)
		_speed_choice(mid)
		if state.economy.ads_left(GameState.today()) > 0 and ads.can_show("coins"):
			var gift: Rect2 = Rect2(origin.x, origin.y - 264.0, 170, 78)
			_button("reward", "+%d" % Economy.AD_COINS, gift, false, false, 1, 34, "Reklam izle")
		_text("Hedef %%%d. Çizgini topa değdirme." % target, Vector2(cx, y + 4.0), 32, line)
		_row(x, y + 44.0, [["maps", "Haritalar", ""], ["shop", "Mağaza", ""], ["daily", "Günlük", ""]], 1)
		if state.economy.anything_ready(GameState.today()):
			draw_circle(Vector2(x + 584.0, y + 56.0), 15.0 + 2.0 * sin(clock * 5.0), HEART)
		var row: Array = [["control", "Basılı tut" if state.hold else "Dokun", "Kontrol"], ["sound", "Kapalı" if state.muted else "Açık", "Ses"]]
		if account_on:
			row.append(["account", "Giriş yap" if account_name == "" else "Hesabım", "Hesap"])
		_row(x, y + 170.0, row, 2)
		return
	draw_rect(_box(Rect2(-20, -20, Field.SIZE + 40, Field.SIZE + 40)), Color(bg, 0.82 * fade))
	match mode:
		Mode.WAIT:
			_text("Hazırlanıyor", mid, 44, line)
		Mode.PAUSE:
			_text("Duraklatıldı", mid - Vector2(0, 150), 62, line)
			_button("resume", "Devam et", main_button, true)
			_button("menu", "Menü", Rect2(cx - 145.0, y + 24.0, 290, 110), false, false, 1)
		Mode.WIN:
			for i: int in 3:
				var c: Vector2 = mid + Vector2((i - 1) * 124.0, -246.0 if i == 1 else -226.0)
				_star(c, 50.0, high)
				if i < state.won_stars:
					var z: float = _pop(mode_time - 0.15 - 0.28 * (i + 1), 0.35)
					if z > 0.05:
						_star(c, 50.0 * z, GOLD)
			_text("Tarla senin!", mid - Vector2(0, 118), 66, Color(LIME, fade))
			_coins(state.won_coins, mid + Vector2(0, 122), 52, GOLD)
			_text(("Yeni rekor: %.1f sn" if state.new_best else "%.1f sn") % state.time, mid + Vector2(0, 186), 36, Color(line, fade))
			var goal: Array = state.config()["stars"]
			if state.opened != "":
				_text("Yeni kategori: %s" % state.opened, mid + Vector2(0, 240), 32, Color(GOLD, fade))
			else:
				_text("3 yıldız %d sn, 2 yıldız %d sn" % [goal[0], goal[1]], mid + Vector2(0, 240), 30, Color(muted_ink, fade))
			_letter_row(mid + Vector2(0, 284), 44.0)
			_button("next", "Kelime oyunu" if state.words.ready() else _next_label(), main_button, true)
			var low: float = _offer("double", "Reklam izle: +%d jeton" % state.won_coins, x, y + 24.0) if not doubled else y + 24.0
			_button("start", "Tekrar", Rect2(x, low, 290, 110), false, false, 1)
			_button("menu", "Menü", Rect2(x + 310.0, low, 290, 110), false, false, 2)
		Mode.OVER:
			_text("Süre bitti" if field.lives > 0 else "Canların bitti", mid - Vector2(0, 170), 68, Color(RED, fade))
			_text("%%%d kapattın, hedef %%%d" % [roundi(field.progress() * 100.0), target], mid + Vector2(0, 130), 38, Color(line, fade))
			_button("start", "Tekrar oyna", main_button, true)
			_continue_choices(x, y + 24.0)
			var low: float = y + 150.0
			_button("maps", "Haritalar", Rect2(x, low, 290, 110), false, false, 2)
			_button("menu", "Menü", Rect2(x + 310.0, low, 290, 110), false, false, 2)


## Ödüllü reklam hazırsa düğmesini koyar; altındaki satırın yerini döndürür.
func _offer(purpose: String, label: String, x: float, y: float) -> float:
	if not ads.can_show(purpose):
		return y
	_button("reward", label, Rect2(x, y, 600, 110), false, true, 1)
	_coin(Vector2(x + 62.0, y + 55.0), 20.0)
	return y + 126.0


## Canlar ya da süre bitince: jetonla devam, hazırsa reklamla devam.
func _continue_choices(x: float, y: float) -> void:
	var ad: bool = not state.ad_used and ads.can_show("revive")
	var w: float = 290.0 if ad else 600.0
	var price: int = state.revive_price()
	var enough: bool = state.economy.coins >= price
	_button("revive", "%d jeton" % price, Rect2(x, y, w, 110), false, enough, 1, 36, "Devam et" if enough else "Jetonun yetmiyor: %d" % state.economy.coins)
	if ad:
		_button("reward", "Reklam izle", Rect2(x + 310.0, y, 290, 110), false, true, 1, 36, "Devam et")


## x1 / x2 / x3 seçimi ve seçilen haritanın riski.
func _speed_choice(mid: Vector2) -> void:
	for i: int in 3:
		_button("speed:%d" % (i + 1), ["x1 Normal", "x2 Hızlı", "x3 Çılgın"][i], Rect2(mid.x - 290.0 + i * 196.0, mid.y + 84.0, 188, 110), false, state.rate == i + 1, 1, 30, "Jeton %d kat" % (i + 1))
	var risk: int = LevelConfig.risk(state.config(), state.rate)
	var tone: Color = LIME if risk == 1 else GOLD if risk == 2 else BACK if risk == 3 else RED
	_panel(Rect2(mid.x - 290.0, mid.y + 208.0, 580, 78), Color(bg, 0.85), Color.TRANSPARENT, 26, false)
	_text("Risk: %s" % RISKS[risk - 1], Vector2(mid.x - 110.0, mid.y + 247.0), 34, tone)
	for i: int in 5:
		draw_circle(Vector2(mid.x + 90.0 + i * 42.0, mid.y + 247.0), 14.0, tone if i < risk else high)


func _next_label() -> String:
	var n: int = state.level + 1
	if n == LevelConfig.LIST.size():
		return "Başa dön"
	return "Sonraki harita" if LevelConfig.pack(n) == LevelConfig.pack(state.level) else "Sonraki kategori"


## Toplanan harfler; yeni gelen zıplayarak belirir.
func _letter_row(c: Vector2, s: float) -> void:
	var have: String = state.words.letters()
	for i: int in WordGame.LETTERS:
		var at: Vector2 = c + Vector2((i - 2) * (s + 10.0), 0)
		var z: float = _pop(mode_time - 0.9, 0.35) if i == have.length() - 1 else 1.0
		draw_rect(Rect2(at - Vector2(s, s) / 2.0, Vector2(s, s)), high, false, 3.0)
		if i < have.length() and z > 0.05:
			_tile(have[i], at, s * z)


func _tile(letter: String, c: Vector2, s: float) -> void:
	_panel(Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), GOLD, Color.TRANSPARENT, int(s * 0.22), s > 60.0)
	_text(letter, c, maxi(1, int(s * 0.62)), Color("180e28"))


func _draw_word() -> void:
	var w: WordGame = state.words
	var cx: float = view.x / 2.0
	var x: float = cx - 326.0
	var y: float = maxf(70.0, view.y / 2.0 - 500.0)
	var rule: String = ["Gizli kelimeyi bul", "%d kelime ya da %d harfli kelime bul" % [WordGame.NEED, WordGame.LETTERS], "Gizli kelimeyi bul ya da %d kelime üret" % WordGame.NEED][w.kind]
	match w.phase:
		WordGame.Phase.INTRO:
			_text("Kelime oyunu", Vector2(cx, y), 60, line)
			_text("5 harfi topladın!", Vector2(cx, y + 90.0), 38, LIME)
			for i: int in w.tiles.size():
				var z: float = _pop(mode_time - 0.1 * i, 0.35)
				if z > 0.05:
					_tile(w.tiles[i], Vector2(cx + (i - 2) * 130.0, y + 230.0), 116.0 * z)
			_text(rule, Vector2(cx, y + 390.0), 38, line)
			_text("%d saniyen var" % int(WordGame.TIME), Vector2(cx, y + 450.0), 34, muted_ink)
			_text("Gizli kelime %d, başka kelimeler %d jeton" % [WordGame.best(), WordGame.best() / 2], Vector2(cx, y + 500.0), 28, muted_ink)
			_button("word", "Başla", Rect2(cx - 190.0, y + 580.0, 380, 130), true)
			_button("menu", "Menü", Rect2(cx - 145.0, y + 740.0, 290, 110), false, false, 1)
		WordGame.Phase.PAUSE:
			_text("Duraklatıldı", Vector2(cx, y), 60, line)
			_text("Harfler sen dönene kadar gizli", Vector2(cx, y + 90.0), 34, muted_ink)
			_button("word", "Devam et", Rect2(cx - 190.0, y + 380.0, 380, 130), true)
			_button("menu", "Menü", Rect2(cx - 145.0, y + 540.0, 290, 110), false, false, 1)
		WordGame.Phase.RUN:
			var hurry: bool = w.left <= 10.0
			_text("%d" % ceili(w.left), Vector2(cx, y), 72, RED if hurry else line)
			_coins(w.prize(w.kind != WordGame.Kind.MAKE), Vector2(cx + 262.0, y), 38, GOLD)
			_panel(Rect2(x, y + 56.0, 652, 18), panel, Color.TRANSPARENT)
			_panel(Rect2(x, y + 56.0, maxf(18.0, 652.0 * w.left / WordGame.TIME), 18), RED if hurry else LIME, Color.TRANSPARENT)
			_text(rule, Vector2(cx, y + 130.0), 36, line)
			if w.kind != WordGame.Kind.MAKE:
				_text("İpucu: %s" % w.puzzle["clue"], Vector2(cx, y + 182.0), 30, GOLD)
			var dx: float = sin(word_shake * 30.0) * 14.0 * word_shake
			for i: int in WordGame.LETTERS:
				var c: Vector2 = Vector2(cx + (i - 2) * 130.0 + dx, y + 290.0)
				_panel(Rect2(c - Vector2(58, 58), Vector2(116, 116)), panel, high)
				if i < w.picked.size():
					_tile(w.tiles[w.picked[i]], c, 104.0)
			_text(word_note, Vector2(cx, y + 385.0), 30, RED)
			for i: int in w.tiles.size():
				var r: Rect2 = Rect2(cx + (i - 2) * 130.0 - 60.0, y + 430.0, 120, 120)
				if w.picked.has(i):
					_panel(r, Color(high, 0.35), Color.TRANSPARENT)
				else:
					_button("letter:%d" % i, w.tiles[i], r, false, false, i, 68)
			_button("mix", "Karıştır", Rect2(x, y + 580.0, 208, 110), false, false, 1, 34)
			_button("undo", "Sil", Rect2(x + 222.0, y + 580.0, 208, 110), false, false, 1, 34)
			_button("submit", "Onayla", Rect2(x + 444.0, y + 580.0, 208, 110), true, false, 1, 34)
			if w.kind != WordGame.Kind.FIND:
				_text("Üretilen kelime: %d / %d" % [w.found.size(), WordGame.NEED], Vector2(cx, y + 750.0), 34, muted_ink)
				_text("  ".join(w.found), Vector2(cx, y + 805.0), 40, LIME)
		WordGame.Phase.OFFER:
			_text("Süre bitti", Vector2(cx, y), 72, RED)
			_text("Kelimeyi hâlâ bulabilirsin", Vector2(cx, y + 100.0), 36, line)
			for i: int in w.tiles.size():
				_tile(w.tiles[i], Vector2(cx + (i - 2) * 130.0, y + 230.0), 116.0)
			if ads.can_show("word_time"):
				_button("reward", "Reklam izle: +%d saniye" % int(WordGame.EXTRA), Rect2(x, y + 370.0, 652, 120), false, true, 1)
			_button("word_end", "Sonucu gör", Rect2(cx - 190.0, y + 510.0, 380, 110), false, false, 2)
		WordGame.Phase.END:
			_text("Harika!" if w.won else "Süre bitti", Vector2(cx, y), 72, LIME if w.won else RED)
			_text("Gizli kelime", Vector2(cx, y + 110.0), 34, muted_ink)
			for i: int in WordGame.LETTERS:
				var z: float = _pop(mode_time - 0.1 * i, 0.35)
				if z > 0.05:
					_tile(str(w.puzzle["word"])[i], Vector2(cx + (i - 2) * 130.0, y + 220.0), 116.0 * z)
			if not w.found.is_empty():
				_text("Bulduğun: %s" % ", ".join(w.found), Vector2(cx, y + 345.0), 34, line)
			for side: int in 2:
				var r: Rect2 = Rect2(x + side * 333.0, y + 395.0, 319, 130)
				_panel(r, panel, Color.TRANSPARENT, 26, false)
				_text(["Kazandığın", "Kaçırdığın"][side], r.position + Vector2(159.5, 36), 28, muted_ink)
				_coins([w.coins * (2 if w.doubled else 1), w.missed()][side], r.position + Vector2(159.5, 86), 50, [GOLD, BACK][side])
			var tip: String = "5 oyun daha kazan, yeni harflerle dene"
			if w.won and not w.secret:
				tip = "Gizli kelimeyi bulsaydın %d jeton alırdın" % w.top
			elif w.won:
				tip = "İlk %d saniyede bulsaydın %d jeton alırdın" % [int(WordGame.GRACE), w.top] if w.missed() > 0 else "En yüksek ödülü aldın!"
			_text(tip, Vector2(cx, y + 565.0), 30, muted_ink)
			_button("word_done", "Devam", Rect2(cx - 190.0, y + 610.0, 380, 130), true)
			var low: float = y + 760.0
			if w.won and not w.doubled:
				low = _offer("word_double", "Reklam izle: +%d jeton" % w.coins, cx - 300.0, low)
			_button("menu", "Menü", Rect2(cx - 145.0, low, 290, 110), false, false, 1)


func _row(x: float, y: float, items: Array, order: int) -> void:
	var w: float = (600.0 - 15.0 * (items.size() - 1)) / items.size()
	for i: int in items.size():
		_button(items[i][0], items[i][1], Rect2(x + i * (w + 15.0), y, w, 110), false, false, order, 32, items[i][2])


func _draw_shop() -> void:
	var cx: float = view.x / 2.0
	var x: float = cx - 326.0
	var y0: float = maxf(60.0, view.y / 2.0 - 590.0)
	_text("Mağaza", Vector2(cx, y0), 56, line)
	_coins(state.economy.coins, Vector2(cx + 250.0, y0), 36, line)
	if spent_time < 1.6:
		_text("-%d" % spent, Vector2(cx + 250.0, y0 - 44.0), 34, Color(RED, minf(1.0, (1.6 - spent_time) * 2.0)))
	for i: int in TABS.size():
		_button("tab:%d" % i, TABS[i][1], Rect2(x + i * 222.0, y0 + 60.0, 208, 90), false, i == tab, 0, 32)
	var kind: String = TABS[tab][0]
	var list: Array = Economy.SHOP[kind]
	for i: int in list.size():
		var it: Dictionary = list[i]
		var r: Rect2 = Rect2(x + (i % 2) * 333.0, y0 + 174.0 + floorf(i / 2.0) * 216.0, 319, 202)
		_button("item:" + it["id"], "", r, false, it["id"] == picked, 1 + i / 2)
		_scaled(r.get_center(), maxf(0.01, _pop(mode_time - 0.05 * (1 + i / 2))))
		_preview(kind, it, Vector2(r.get_center().x, r.position.y + 66.0))
		_text(it["name"], Vector2(r.get_center().x, r.end.y - 66.0), 32, line)
		var at: Vector2 = Vector2(r.get_center().x, r.end.y - 26.0)
		if state.economy.current(kind)["id"] == it["id"]:
			_text("Deneniyor" if state.economy.trial.has(kind) else "Kullanılıyor", at, 28, LIME)
		elif state.economy.has(kind, it["id"]):
			_text("Senin", at, 28, muted_ink)
		else:
			_coins(it["price"], at, 28, muted_ink)
		draw_set_transform(Vector2.ZERO)
	var y: float = y0 + 838.0
	var price: int = Economy.SHOP[kind].filter(func(q: Dictionary) -> bool: return q["id"] == picked)[0]["price"]
	if state.economy.has(kind, picked):
		_button("buy", "Kullan", Rect2(x, y, 652, 104), true, false, 3)
	elif state.economy.coins >= price:
		_button("buy", "Satın al: %d jeton" % price, Rect2(x, y, 652, 104), true, false, 3)
	elif ads.can_show("try"):
		_button("reward", "Reklam izle, 1 oyun dene", Rect2(x, y, 652, 104), false, true, 3)
	else:
		_text("%d jeton daha gerekiyor" % (price - state.economy.coins), Vector2(cx, y + 52.0), 34, muted_ink)
	y += 118.0
	if iap.available():
		if not state.no_ads:
			_button("iap:" + Iap.NO_ADS, "Reklamları kaldır", Rect2(x, y, 319, 104), false, false, 4, 32)
		_button("iap:" + Iap.COSMETICS, "Hepsini aç (deneme)", Rect2(x + 333.0, y, 319, 104), false, false, 4, 28)
		y += 118.0
	if state.economy.trial.is_empty():
		_button("menu", "Geri", Rect2(x, y, 652, 104), false, false, 4)
	else:
		_button("start", "Denemeye başla", Rect2(x, y, 420, 104), true, false, 4)
		_button("menu", "Geri", Rect2(x + 434.0, y, 218, 104), false, false, 4)


func _preview(kind: String, it: Dictionary, c: Vector2) -> void:
	match kind:
		"arrow":
			_arrow(c, sin(clock * 1.5) * 0.5 - PI / 4.0, 36.0, it)
		"frame":
			var r: Rect2 = Rect2(c - Vector2(62, 42), Vector2(124, 84))
			draw_rect(r.grow(8.0), Color(it["bg"]))
			draw_rect(r, Color(it["panel"]))
			draw_rect(Rect2(r.position, Vector2(46, 84)), Color(it["crop"]))
			draw_rect(r, Color(it["line"]), false, 5.0)
		"effect":
			for i: int in 9:
				var t: float = fposmod(clock * 0.8 + i * 0.13, 1.0)
				_piece(PIECES.find(it["piece"]), c + Vector2.from_angle(i * 2.4) * t * 56.0, 15.0 * (1.0 - t), clock * 3.0 + i, Color(it["colors"][i % it["colors"].size()]))


func _draw_daily() -> void:
	var cx: float = view.x / 2.0
	var x: float = cx - 326.0
	var y0: float = maxf(60.0, view.y / 2.0 - 560.0)
	var day: int = GameState.today()
	var eco: Economy = state.economy
	_text("Günlük", Vector2(cx, y0), 56, line)
	_coins(eco.coins, Vector2(cx + 250.0, y0), 36, line)
	var open: bool = eco.can_claim(day)
	var now: int = eco.daily_index(day) if open else eco.streak - 1
	for i: int in Economy.DAILY.size():
		var wide: bool = i == 6
		var r: Rect2 = Rect2(x + (i % 4) * 166.0, y0 + 70.0 + (i / 4) * 164.0, 320.0 if wide else 154.0, 150)
		var z: float = 1.0 + (0.03 * sin(clock * 5.0) if open and i == now else 0.0)
		_scaled(r.get_center(), maxf(0.01, _pop(mode_time - 0.03 * i)) * z)
		var done: bool = i < now or (i == now and not open)
		_panel(r, crop.darkened(0.3) if done else high, LIME if i == now else Color.TRANSPARENT)
		_text("%d. gün" % (i + 1), r.get_center() - Vector2(0, 36), 28, line)
		_coins(Economy.DAILY[i], r.get_center() + Vector2(0, 20), 36, GOLD)
		draw_set_transform(Vector2.ZERO)
	var y: float = y0 + 410.0
	if open:
		_button("claim", "Bugünün ödülünü al", Rect2(x, y, 652, 110), true, false, 2)
	else:
		_text("Yarın yine gel, seri sürsün.", Vector2(cx, y + 55.0), 34, muted_ink)
	y += 160.0
	_text("Bugünün görevleri", Vector2(cx, y), 40, line)
	y += 44.0
	var list: Array[Dictionary] = eco.tasks(day)
	for i: int in list.size():
		var t: Dictionary = list[i]
		var r: Rect2 = Rect2(x, y + i * 134.0, 652, 120)
		var n: int = eco.task_state(day, t)
		_panel(r, high)
		draw_string(font, r.position + Vector2(28, 50), t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 32, line)
		_panel(Rect2(r.position + Vector2(28, 76), Vector2(300, 16)), panel, Color.TRANSPARENT, 8, false)
		if n > 0:
			_panel(Rect2(r.position + Vector2(28, 76), Vector2(300.0 * n / t["goal"], 16)), LIME, Color.TRANSPARENT, 8, false)
		draw_string(font, r.position + Vector2(344, 96), "%d/%d" % [n, t["goal"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, muted_ink)
		if eco.task_ready(day, t):
			_button("task:%d" % i, "Al", Rect2(r.end.x - 164.0, r.position.y + 14.0, 150, 92), true, false, 0, 34)
		elif eco.task_claimed.has(t["key"]):
			_text("Alındı", Vector2(r.end.x - 90.0, r.get_center().y), 32, LIME)
		else:
			_coins(t["coins"], Vector2(r.end.x - 90.0, r.get_center().y), 36, GOLD)
	var left: int = eco.ads_left(day)
	if left > 0 and ads.can_show("coins"):
		_button("reward", "%d jeton" % Economy.AD_COINS, Rect2(x, y + 420.0, 319, 104), false, true, 3, 34, "Reklam izle, %d hak" % left)
		_button("menu", "Geri", Rect2(x + 333.0, y + 420.0, 319, 104), false, false, 3)
	else:
		_button("menu", "Geri", Rect2(x, y + 420.0, 652, 104), false, false, 3)
