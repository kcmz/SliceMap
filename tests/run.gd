extends SceneTree
const F = preload("res://core/field.gd")
var fails: int = 0
var checks: int = 0

func ok(c: bool, what: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", what)

func make(pos: Vector2, vel: Vector2 = Vector2.ZERO) -> F:
	var f: F = F.new()
	f.set_shape(PackedVector2Array([Vector2(0, 0), Vector2(600, 0), Vector2(600, 600), Vector2(0, 600)]))
	f.add_ball(pos, vel)
	return f

func has(f: F, t: String) -> bool:
	return f.events.any(func(e: Dictionary) -> bool: return e["type"] == t)

func _init() -> void:
	# Kenarda gezinme
	var f: F = make(Vector2(300, 300))
	f.step(600.0 / f.edge_speed + 0.1)
	ok(f.side == 1 and absf(f.along - 27.0) < 0.5, "saat yönünde köşe döner")
	# Sağ taraf kapanır, ok yeni kenarda devam eder
	f = make(Vector2(100, 300))
	f.along = 400.0
	ok(f.start_cut(), "kesim başlar")
	ok(not f.start_cut(), "kesim sürerken yenisi başlamaz")
	f.step(600.0 / f.cut_speed + 0.01)
	ok(box(f) == Rect2(0, 0, 400, 600), "topsuz sağ taraf kapanır")
	ok(absf(f.progress() - 1.0 / 3.0) < 0.001, "oran üçte bir")
	ok(f.tip().distance_to(Vector2(400, 600)) < 6.0 and f.side_dir(f.side) == Vector2.LEFT, "ok alt sağ köşeden sola gider")
	# Sol taraf kapanır
	f = make(Vector2(500, 300))
	f.along = 400.0
	f.start_cut()
	f.step(600.0 / f.cut_speed + 0.01)
	ok(box(f) == Rect2(400, 0, 200, 600), "topsuz sol taraf kapanır")
	ok(f.tip().distance_to(Vector2(400, 600)) < 6.0 and f.side_dir(f.side) == Vector2.UP, "ok yeni sol kenarda yukarı gider")
	# Dört kenardan kesim
	for s: int in 4:
		f = make(Vector2(300, 300))
		f.side = s
		f.along = 150.0
		f.start_cut()
		f.step(600.0 / f.cut_speed + 0.01)
		ok(absf(f.progress() - 0.25) < 0.001, "kenar %d çeyrek kapatır" % s)
	# Çarpma
	f = make(Vector2(300, 300))
	f.along = 300.0
	f.start_cut()
	f.step(2.0)
	ok(has(f, "hit") and f.lives == 2 and f.progress() == 0.0, "çarpınca can gider, alan kalır")
	ok(f.cut == F.Cut.NONE and f.tip() == Vector2(300, 0), "ok çıktığı yerde belirir")
	# Geri çekme
	f = make(Vector2(50, 300))
	f.along = 300.0
	f.start_cut()
	f.step(0.3)
	f.retract()
	f.step(0.5)
	ok(has(f, "back") and f.lives == 3 and f.progress() == 0.0, "bırakınca geri döner")
	# İki yanda da top
	f = make(Vector2(100, 300))
	f.add_ball(Vector2(500, 300), Vector2.ZERO)
	f.along = 300.0
	f.start_cut()
	f.step(600.0 / f.cut_speed + 0.01)
	ok(has(f, "split") and f.progress() == 0.0 and f.lives == 3 and f.side == 2, "iki yanda top varsa alan yok")
	# Kaya çizgiyi durdurur, can gitmez
	f = make(Vector2(50, 300))
	f.rocks = [Rect2(250, 250, 100, 100)]
	f.along = 300.0
	f.start_cut()
	f.step(1.5)
	ok(has(f, "rock") and f.lives == 3 and f.progress() == 0.0, "kaya çizgiyi geri çevirir")
	# Girintili alanda çizgi ilk kenarda biter
	f = make(Vector2(100, 500))
	f.set_shape(LevelConfig.poly(LevelConfig.LIST[2]))
	f.along = 200.0
	f.start_cut()
	ok(f.cut_full == 600.0, "köşe: sol kol boyunca")
	# Büyük top daha uzaktan çarpar
	for kind: String in ["", "b"]:
		f = make(Vector2.ZERO)
		f.balls.clear()
		f.add_ball(Vector2(320, 300), Vector2.ZERO, kind)
		f.along = 300.0
		f.start_cut()
		f.step(1.6)
		ok(has(f, "hit") == (kind == "b"), "top boyu " + kind)
	# Hızlanan top sekince hızlanır, sınırı aşmaz, alan kapanınca sakinleşir
	f = make(Vector2.ZERO)
	f.balls.clear()
	f.add_ball(Vector2(100, 300), Vector2(0, 200), "h")
	f.step(60.0)
	ok(absf(f.balls[0]["vel"].length() - 360.0) < 1.0, "hız sınırı")
	f.side = 0
	f.along = 400.0
	f.start_cut()
	f.step(600.0 / f.cut_speed + 0.01)
	ok(f.balls[0]["vel"].length() < 215.0, "alan kapanınca sakinleşir")
	var part: int = OS.get_cmdline_user_args()[0].to_int() if OS.get_cmdline_user_args().size() > 0 else -1
	var first: int = OS.get_cmdline_user_args()[1].to_int() if OS.get_cmdline_user_args().size() > 1 else 0 # yalnız bu haritadan sonrası
	for mi: int in range(first, LevelConfig.LIST.size()):
		if part < 0 or mi % 8 == part:
			fuzz(mi)
			bot(mi)
	print("kontrol=%d hata=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)

func box(f: F) -> Rect2:
	var r: Rect2 = Rect2(f.poly[0], Vector2.ZERO)
	for v: Vector2 in f.poly: r = r.expand(v)
	return r

func fuzz(mi: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for g: int in 20:
		rng.seed = g * 100 + mi
		var f: F = F.from_map(LevelConfig.LIST[mi], rng)
		f.lives = 12
		for t: int in 2500:
			if f.lives <= 0 or f.won(): break
			if rng.randf() < 0.05: f.start_cut()
			if rng.randf() < 0.002: f.retract()
			f.step(rng.randf_range(0.004, 0.05))
			var name: String = "%s tohum %d adım %d" % [LevelConfig.LIST[mi]["name"], g, t]
			var area: float = F.area_of(f.poly)
			for c: PackedVector2Array in f.captured: area += F.area_of(c)
			if absf(area - f.total) > 5.0: ok(false, "alan toplamı " + name); break
			var bad: bool = false
			for b: Dictionary in f.balls:
				if not F.inside(f.poly, b["pos"]): bad = true
				for r: Rect2 in f.rocks:
					if r.grow(-0.1).has_point(b["pos"]): bad = true
			if bad: ok(false, "top alan dışında " + name); break
			for i: int in f.poly.size():
				var d: Vector2 = f.poly[i] - f.poly[(i + 1) % f.poly.size()]
				if d.x != 0.0 and d.y != 0.0: bad = true
			if bad: ok(false, "eğik kenar " + name); break

## Önce denemeyi hayalde oynayan oyuncu: her haritanın kazanılabildiğini gösterir.
func bot(mi: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var wins: int = 0
	var sum: float = 0.0
	for g: int in 5:
		rng.seed = g + 7
		var f: F = F.from_map(LevelConfig.LIST[mi], rng)
		var time: float = 0.0
		while time < 120.0 and f.lives > 0 and not f.won():
			if f.cut == F.Cut.NONE:
				var c: F = copy(f)
				if c.start_cut():
					var was: float = c.progress()
					while c.cut != F.Cut.NONE and c.lives == f.lives and not c.won(): c.step(1.0 / 60.0)
					if c.progress() - was > 0.03: f.start_cut()
			f.step(0.1)
			time += 0.1
		if f.won():
			wins += 1
			sum += time
	print("%-10s kazanma %d/5 ortalama %.0f sn" % [LevelConfig.LIST[mi]["name"], wins, sum / maxi(wins, 1)])
	ok(wins == 5, "kazanılabilir: " + LevelConfig.LIST[mi]["name"])

func copy(f: F) -> F:
	var c: F = F.new()
	c.poly = f.poly.duplicate()
	c.total = f.total
	c.rocks = f.rocks
	c.target = f.target
	c.side = f.side
	c.along = f.along
	c.lives = f.lives
	for b: Dictionary in f.balls: c.balls.append(b.duplicate())
	return c
