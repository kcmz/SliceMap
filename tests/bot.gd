extends RefCounted
const F = preload("res://core/field.gd")

## Önce denemeyi hayalde oynayan oyuncu: her haritanın kazanılabildiğini gösterir.
## Dönen: kazanılan oyun sayısı ve ortalama süre.
static func play(m: Dictionary) -> Vector2:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var wins: int = 0
	var sum: float = 0.0
	for g: int in 5:
		rng.seed = g + 7
		var f: F = F.from_map(m, rng)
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
	return Vector2(wins, sum / maxi(wins, 1))

static func copy(f: F) -> F:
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
