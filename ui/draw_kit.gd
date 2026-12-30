class_name DrawKit
extends Node2D
## Çizim yardımcıları ve seçili temanın renkleri.

const LIME: Color = Color("c4f54a")
const RED: Color = Color("ff5d3d")
const HEART: Color = Color("ff4f7b")
## Geri dönen düğmeler hep bu renktedir.
const BACK: Color = Color("ffa23d")
const GOLD: Color = Color("ffd23e")
const PIECES: Array[String] = ["square", "leaf", "strip", "star"]

var bg: Color
var panel: Color
var high: Color
var line: Color
var muted_ink: Color
var crop: Color

var clock: float = 0.0
var mode_time: float = 0.0
var pressed: Dictionary = {}      # düğme -> basılma animasyonu
var buttons: Array[Dictionary] = []
var font: Font = ThemeDB.fallback_font
var _box_style: StyleBoxFlat = StyleBoxFlat.new()


func set_palette(t: Dictionary) -> void:
	bg = Color(t["bg"])
	panel = Color(t["panel"])
	high = Color(t["high"])
	line = Color(t["line"])
	muted_ink = line.lerp(high, 0.35)
	crop = Color(t["crop"])


## 0'dan 1'e, hedefi biraz aşıp geri gelen giriş hareketi.
func _pop(t: float, length: float = 0.35) -> float:
	var x: float = clampf(t / length, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x


func _scaled(center: Vector2, z: float) -> void:
	draw_set_transform(center * (1.0 - z), 0.0, Vector2(z, z))


func _text(s: String, center: Vector2, size: int, c: Color) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, center + Vector2(-w / 2.0, size * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _panel(r: Rect2, c: Color, border: Color = Color.TRANSPARENT, radius: int = 26, shadow: bool = true) -> void:
	var s: StyleBoxFlat = _box_style
	s.bg_color = c
	s.set_border_width_all(6 if border.a > 0.0 else 0)
	s.border_color = border
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 0.35 if shadow else 0.0)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 5)
	draw_style_box(s, r)


## order: ekrana giriş sırası. Basılınca kısa süre küçülür. caption: üstteki küçük yazı.
func _button(id: String, label: String, r: Rect2, on: bool, chosen: bool = false, order: int = 0, size: int = 36, caption: String = "") -> void:
	var z: float = maxf(0.01, _pop(mode_time - 0.05 * order)) * (1.0 - 0.07 * sin(pressed.get(id, 0.0) * PI))
	if id == "start":
		z *= 1.0 + 0.025 * sin(clock * 3.2)
	_scaled(r.get_center(), z)
	var back: bool = id == "menu"
	_panel(r, LIME if on else (BACK if back else high), LIME if chosen else Color.TRANSPARENT)
	var ink: Color = Color("180e28") if on or back else line
	if caption == "":
		_text(label, r.get_center(), size, ink)
	else:
		_text(caption, r.get_center() - Vector2(0, 24), 24, muted_ink)
		_text(label, r.get_center() + Vector2(0, 16), size, ink)
	draw_set_transform(Vector2.ZERO)
	buttons.append({"id": id, "rect": r})


func _heart(c: Vector2, s: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 28:
		var t: float = TAU * i / 28.0
		pts.append(c + Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * s / 16.0)
	draw_colored_polygon(pts, col)


func _star(c: Vector2, s: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 10:
		pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (s if i % 2 == 0 else s * 0.46))
	draw_colored_polygon(pts, col)


func _lock(c: Vector2) -> void:
	draw_arc(c + Vector2(0, -8), 11.0, PI, TAU, 14, line, 5.0)
	draw_rect(Rect2(c + Vector2(-17, -8), Vector2(34, 27)), line)
	draw_circle(c + Vector2(0, 5), 4.5, bg)


func _coin(c: Vector2, r: float) -> void:
	draw_circle(c, r, GOLD.darkened(0.25))
	draw_circle(c, r * 0.8, GOLD)
	draw_line(c - Vector2(0, r * 0.38), c + Vector2(0, r * 0.38), GOLD.darkened(0.35), r * 0.24)


func _coins(n: int, center: Vector2, size: int, ink: Color) -> void:
	var w: float = font.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_coin(center - Vector2(w / 2.0 + 6.0, 0), size * 0.42)
	_text(str(n), center + Vector2(size * 0.42 + 4.0, 0), size, ink)


func _poly(c: Vector2, a: float, s: float, pts: Array, col: Color) -> void:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + (p * s).rotated(a))
	draw_colored_polygon(out, col)


func _arrow(c: Vector2, a: float, s: float, skin: Dictionary) -> void:
	var col: Color = Color(skin["color"])
	var pale: Color = col.lightened(0.4)
	draw_circle(c, s * 0.95, Color(bg, 0.55))
	match skin["shape"]:
		"dart":
			_poly(c, a, s, [Vector2(1.1, 0), Vector2(-0.7, 0.85), Vector2(-0.7, -0.85)], col)
			_poly(c, a, s, [Vector2(0.55, 0), Vector2(-0.45, 0.42), Vector2(-0.45, -0.42)], bg)
		"gem":
			_poly(c, a, s, [Vector2(1.1, 0), Vector2(0, 0.8), Vector2(-0.8, 0), Vector2(0, -0.8)], col)
			_poly(c, a, s, [Vector2(1.1, 0), Vector2(0, -0.8), Vector2(0.1, 0)], pale)
			_poly(c, a, s, [Vector2(-0.8, 0), Vector2(0, 0.8), Vector2(0.1, 0)], col.darkened(0.25))
		"rocket":
			var f: float = 1.2 + 0.25 * sin(clock * 40.0)
			_poly(c, a, s, [Vector2(-0.6, 0.3), Vector2(-f, 0), Vector2(-0.6, -0.3)], GOLD)
			_poly(c, a, s, [Vector2(-0.1, 0), Vector2(-0.75, 0.85), Vector2(-0.75, -0.85)], RED)
			_poly(c, a, s, [Vector2(1.15, 0), Vector2(0.6, 0.42), Vector2(-0.65, 0.38), Vector2(-0.65, -0.38), Vector2(0.6, -0.42)], line)
			draw_circle(c + Vector2(s * 0.3, 0).rotated(a), s * 0.2, col)
		"bee":
			var w: float = 0.75 + 0.2 * sin(clock * 50.0)
			_poly(c, a, s, [Vector2(0.1, 0.3), Vector2(-0.5, 0.4 + w * 0.7), Vector2(-0.8, 0.5)], Color(1, 1, 1, 0.75))
			_poly(c, a, s, [Vector2(0.1, -0.3), Vector2(-0.5, -0.4 - w * 0.7), Vector2(-0.8, -0.5)], Color(1, 1, 1, 0.75))
			_poly(c, a, s, [Vector2(1.05, 0), Vector2(0.6, 0.48), Vector2(-0.5, 0.48), Vector2(-1.0, 0), Vector2(-0.5, -0.48), Vector2(0.6, -0.48)], col)
			for x: float in [-0.45, 0.1]:
				_poly(c, a, s, [Vector2(x, -0.48), Vector2(x + 0.26, -0.48), Vector2(x + 0.26, 0.48), Vector2(x, 0.48)], Color("2b1a08"))
		_:
			_poly(c, a, s, [Vector2(1, 0), Vector2(-0.75, 0.8), Vector2(-0.35, 0)], col)
			_poly(c, a, s, [Vector2(1, 0), Vector2(-0.35, 0), Vector2(-0.75, -0.8)], pale)


func _piece(shape: int, at: Vector2, z: float, turn: float, c: Color) -> void:
	if z < 0.8:
		return
	match shape:
		1:
			_poly(at, turn, z, [Vector2(1, 0), Vector2(0, 0.5), Vector2(-1, 0), Vector2(0, -0.5)], c)
		2:
			_poly(at, turn, z, [Vector2(-1, -0.4), Vector2(1, -0.4), Vector2(1, 0.4), Vector2(-1, 0.4)], c)
		3:
			_star(at, z, c)
		_:
			draw_rect(Rect2(at - Vector2.ONE * z / 2.0, Vector2.ONE * z), c)
