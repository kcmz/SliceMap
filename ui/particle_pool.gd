class_name ParticlePool
extends RefCounted
## Sabit sayıda parçacık. Hepsi baştan ayrılır; yer kalmazsa en eskisinin yerine yazılır.

const SIZE: int = 320

var pos: PackedVector2Array = PackedVector2Array()
var vel: PackedVector2Array = PackedVector2Array()
var color: PackedColorArray = PackedColorArray()
var size: PackedFloat32Array = PackedFloat32Array()
var life: PackedFloat32Array = PackedFloat32Array() # 1'den 0'a; 0 boş
var span: PackedFloat32Array = PackedFloat32Array()
var piece: PackedInt32Array = PackedInt32Array()
var falling: PackedByteArray = PackedByteArray()    # ekranda düşen konfeti
var _next: int = 0


func _init() -> void:
	pos.resize(SIZE)
	vel.resize(SIZE)
	color.resize(SIZE)
	size.resize(SIZE)
	life.resize(SIZE)
	span.resize(SIZE)
	piece.resize(SIZE)
	falling.resize(SIZE)


func add(at: Vector2, v: Vector2, c: Color, z: float, seconds: float, shape: int = 0, fall: bool = false) -> void:
	pos[_next] = at
	vel[_next] = v
	color[_next] = c
	size[_next] = z
	life[_next] = 1.0
	span[_next] = seconds
	piece[_next] = shape
	falling[_next] = 1 if fall else 0
	_next = (_next + 1) % SIZE


func clear() -> void:
	life.fill(0.0)


func step(dt: float) -> void:
	var drag: float = exp(-3.0 * dt)
	for i: int in SIZE:
		if life[i] <= 0.0:
			continue
		life[i] = maxf(0.0, life[i] - dt / span[i])
		pos[i] += vel[i] * dt
		if falling[i] == 0:
			vel[i] *= drag
