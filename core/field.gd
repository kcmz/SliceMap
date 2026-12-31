class_name Field
extends RefCounted
## Oyunun kuralları. Görüntü, ses ve dokunma bilmez; bu yüzden tek başına test edilir.
## Açık alan, kenarları yatay ve dikey olan bir çokgendir. Ok kenarda saat yönünde gezer.

const SIZE: float = 600.0
const BALL_R: float = 15.0
const BIG_R: float = 27.0
const RUSH: float = 1.05   # hızlanan top her sekişte bu kadar hızlanır
const RUSH_MAX: float = 1.8
const SUBSTEP: float = 1.0 / 240.0
const GAP: float = 1.5 # kesim bir köşenin hizasına bundan yakın olamaz

enum Cut { NONE, FORWARD, BACK }

var poly: PackedVector2Array = PackedVector2Array()
var rocks: Array[Rect2] = []
var captured: Array[PackedVector2Array] = []
var balls: Array[Dictionary] = []
var total: float = 1.0

var side: int = 0          # okun bulunduğu kenar
var along: float = 0.0     # kenarın başından uzaklık
var cut: int = Cut.NONE
var cut_from: Vector2 = Vector2.ZERO
var cut_dir: Vector2 = Vector2.ZERO
var cut_len: float = 0.0
var cut_full: float = 0.0
var cut_edge: int = 0      # çizginin varacağı kenar, kaya ise -1

var edge_speed: float = 270.0
var cut_speed: float = 420.0
var ball_rate: float = 1.0 # topların oka göre hızı
var target: float = 0.75
var lives: int = 3
var events: Array[Dictionary] = []


static func from_map(m: Dictionary, rng: RandomNumberGenerator) -> Field:
	var f: Field = Field.new()
	f.set_shape(LevelConfig.poly(m))
	f.rocks = LevelConfig.rocks(m)
	f.target = m["target"]
	f.along = minf(90.0, f.side_length(0) * 0.4)
	for b: Array in m["balls"]:
		var a: float = rng.randf_range(0.45, 1.1) + (PI / 2.0) * rng.randi_range(0, 3)
		f.add_ball(Vector2(b[0], b[1]) * LevelConfig.U, Vector2.from_angle(a) * b[2], b[3] if b.size() > 3 else "")
	return f


func set_shape(p: PackedVector2Array) -> void:
	poly = p
	total = area_of(p)


func add_ball(pos: Vector2, vel: Vector2, kind: String = "") -> void:
	balls.append({"pos": pos, "vel": vel, "kind": kind, "r": BIG_R if kind == "b" else BALL_R, "base": vel.length()})


static func area_of(p: PackedVector2Array) -> float:
	var a: float = 0.0
	for i: int in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a / 2.0


## Çokgeni yatay dilimlere böler; çizim ve test için.
static func slabs(p: PackedVector2Array) -> Array[Rect2]:
	var ys: Array[float] = []
	for v: Vector2 in p:
		if not ys.has(v.y):
			ys.append(v.y)
	ys.sort()
	var out: Array[Rect2] = []
	for i: int in ys.size() - 1:
		var xs: Array[float] = crossings(p, (ys[i] + ys[i + 1]) / 2.0)
		for j: int in range(0, xs.size() - 1, 2):
			out.append(Rect2(xs[j], ys[i], xs[j + 1] - xs[j], ys[i + 1] - ys[i]))
	return out


static func crossings(p: PackedVector2Array, y: float) -> Array[float]:
	var xs: Array[float] = []
	for i: int in p.size():
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % p.size()]
		if (a.y > y) != (b.y > y):
			xs.append(a.x)
	xs.sort()
	return xs


static func inside(p: PackedVector2Array, q: Vector2) -> bool:
	var odd: bool = false
	for x: float in crossings(p, q.y):
		if x > q.x:
			odd = not odd
	return odd


func _next(i: int) -> Vector2:
	return poly[(i + 1) % poly.size()]


func side_length(s: int) -> float:
	return poly[s].distance_to(_next(s))


func side_dir(s: int) -> Vector2:
	return poly[s].direction_to(_next(s)).round()


func inward() -> Vector2:
	var d: Vector2 = side_dir(side)
	return Vector2(-d.y, d.x)


func edge_point() -> Vector2:
	return poly[side] + side_dir(side) * along


func tip() -> Vector2:
	if cut == Cut.NONE:
		return edge_point()
	return cut_from + cut_dir * cut_len


func heading() -> Vector2:
	if cut == Cut.NONE:
		return side_dir(side)
	return cut_dir if cut == Cut.FORWARD else -cut_dir


func progress() -> float:
	return 1.0 - area_of(poly) / total


func won() -> bool:
	return progress() >= target


## Oktan içeri giden çizginin nereye varacağı: {"len", "edge"}; kayaya varırsa edge -1.
func aim(from: Vector2, dir: Vector2) -> Dictionary:
	var best: float = INF
	var edge: int = -1
	for i: int in poly.size():
		if i == side:
			continue
		var a: Vector2 = poly[i]
		var b: Vector2 = _next(i)
		if absf((b - a).dot(dir)) > 0.001:
			continue # çizgiye paralel kenar
		var t: float = (a - from).dot(dir)
		var across: Vector2 = Vector2(-dir.y, dir.x)
		var c: float = from.dot(across)
		if t > 0.001 and t < best and c > minf(a.dot(across), b.dot(across)) and c < maxf(a.dot(across), b.dot(across)):
			best = t
			edge = i
	for r: Rect2 in rocks:
		var t2: float = INF
		if dir.x != 0.0 and from.y > r.position.y and from.y < r.end.y:
			t2 = r.position.x - from.x if dir.x > 0.0 else from.x - r.end.x
		elif dir.y != 0.0 and from.x > r.position.x and from.x < r.end.x:
			t2 = r.position.y - from.y if dir.y > 0.0 else from.y - r.end.y
		if t2 > 0.0 and t2 < best:
			best = t2
			edge = -1
	return {"len": best, "edge": edge}


func start_cut() -> bool:
	if cut != Cut.NONE or won() or lives <= 0:
		return false
	var d: Vector2 = side_dir(side)
	var full: float = side_length(side)
	if along < 1.0 or along > full - 1.0:
		return false # tam köşede kesmek kenarın üstünden gitmek olurdu
	# Köşe hizasına denk gelen kesimi hizanın hemen yanına kaydır.
	for v: Vector2 in poly:
		var at: float = (v - poly[side]).dot(d)
		if absf(along - at) < GAP:
			along = at + (GAP if along >= at else -GAP)
	if along < 1.0 or along > full - 1.0:
		return false
	for v: Vector2 in poly:
		if absf(along - (v - poly[side]).dot(d)) < 0.1:
			return false
	var a: Dictionary = aim(edge_point(), inward())
	if is_inf(a["len"]):
		return false
	cut_from = edge_point()
	cut_dir = inward()
	cut_len = 0.0
	cut_full = a["len"]
	cut_edge = a["edge"]
	cut = Cut.FORWARD
	return true


func retract() -> void:
	if cut == Cut.FORWARD:
		cut = Cut.BACK


func step(dt: float) -> void:
	var left: float = dt
	while left > 0.0 and lives > 0 and not won():
		var h: float = minf(left, SUBSTEP / ball_rate)
		left -= h
		_move_balls(h * ball_rate)
		if cut == Cut.NONE:
			_move_edge(h)
		elif _hit():
			lives -= 1
			events.append({"type": "hit", "from": cut_from, "tip": tip()})
			cut = Cut.NONE
			return
		else:
			_move_cut(h)


func _move_edge(h: float) -> void:
	along += edge_speed * h
	while along >= side_length(side):
		along -= side_length(side)
		side = (side + 1) % poly.size()


func _move_balls(h: float) -> void:
	for b: Dictionary in balls:
		b["pos"] += b["vel"] * h
		var old: Vector2 = b["vel"]
		for i: int in poly.size():
			var a: Vector2 = poly[i]
			var c: Vector2 = Geometry2D.get_closest_point_to_segment(b["pos"], a, _next(i))
			var d: Vector2 = side_dir(i)
			var n: Vector2 = Vector2(-d.y, d.x)
			if ((b["pos"] as Vector2) - a).dot(n) > 0.0 or (c != a and c != _next(i)):
				_bounce(b, c, n)
		for r: Rect2 in rocks:
			_bounce(b, (b["pos"] as Vector2).clamp(r.position, r.end), Vector2.ZERO)
		if b["vel"] != old:
			if b["kind"] == "h":
				b["vel"] = (b["vel"] as Vector2).normalized() * minf(old.length() * RUSH, b["base"] * RUSH_MAX)
			events.append({"type": "bounce", "pos": b["pos"]})


func _bounce(b: Dictionary, wall: Vector2, n: Vector2) -> void:
	var away: Vector2 = (b["pos"] as Vector2) - wall
	if away.length() >= b["r"]:
		return
	if away.length() < 0.001 or away.dot(n) < 0.0:
		away = n # merkez duvarı az geçti
	away = away.normalized()
	b["pos"] = wall + away * b["r"]
	# Köşeden de eksen boyunca seker; topun hızı ve eğimi böylece hiç bozulmaz.
	var v: Vector2 = b["vel"]
	if absf(away.x) >= absf(away.y):
		v.x = absf(v.x) * signf(away.x)
	else:
		v.y = absf(v.y) * signf(away.y)
	b["vel"] = v


func _hit() -> bool:
	var a: Vector2 = cut_from
	var t: Vector2 = tip()
	for b: Dictionary in balls:
		var p: Vector2 = b["pos"]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, t)) < b["r"]:
			return true
	return false


func _move_cut(h: float) -> void:
	if cut == Cut.BACK:
		cut_len -= cut_speed * 1.6 * h
		if cut_len <= 0.0:
			cut = Cut.NONE
			events.append({"type": "back"})
		return
	cut_len += cut_speed * h
	if cut_len >= cut_full:
		cut_len = cut_full
		if _hit():
			return # aynı anda çarptı: bir sonraki adım canı düşürür
		if cut_edge < 0:
			cut = Cut.BACK
			events.append({"type": "rock", "pos": tip()})
			return
		_finish_cut()


## p noktasından (from_edge üstünde) q noktasına (to_edge üstünde) kenar boyunca gidip çizgiyle kapanan parça.
func _piece(p: Vector2, from_edge: int, q: Vector2, to_edge: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([p])
	var i: int = from_edge
	while i != to_edge:
		i = (i + 1) % poly.size()
		out.append(poly[i])
	out.append(q)
	return out


func _finish_cut() -> void:
	# Yuvarlama hatası birikmesin: uç tam olarak vardığı kenarın üstündedir.
	var end: Vector2 = Vector2(poly[cut_edge].x, cut_from.y) if cut_dir.x != 0.0 else Vector2(cut_from.x, poly[cut_edge].y)
	# İki parça da çizginin ucundan (end) başlar; ok hep oradan devam eder.
	var ahead: PackedVector2Array = _piece(end, cut_edge, cut_from, side)
	var back: PackedVector2Array = _piece(cut_from, side, end, cut_edge)
	back.insert(0, back[back.size() - 1])
	back.remove_at(back.size() - 1)
	var in_ahead: bool = false
	var in_back: bool = false
	for ball: Dictionary in balls:
		if inside(ahead, ball["pos"]):
			in_ahead = true
		else:
			in_back = true
	cut = Cut.NONE
	if in_ahead and in_back:
		side = cut_edge
		along = poly[side].distance_to(end)
		events.append({"type": "split", "from": cut_from, "tip": end})
		return
	var gain: PackedVector2Array = back if in_ahead else ahead
	poly = ahead if in_ahead else back
	for ball: Dictionary in balls:
		if ball["kind"] == "h": # alan kapatmak hızlanan topu sakinleştirir
			ball["vel"] = (ball["vel"] as Vector2).normalized() * ball["base"]
	captured.append(gain)
	side = 0
	along = 0.0
	events.append({"type": "capture", "poly": gain, "from": cut_from, "tip": end})
	if won():
		events.append({"type": "win"})
