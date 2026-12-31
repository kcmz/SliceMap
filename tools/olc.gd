extends SceneTree
## tools/haritalar.py için: verilen haritaları deneme oyuncusuyla oynar.
const Bot = preload("res://tests/bot.gd")


func _init() -> void:
	for m: Dictionary in LevelConfig.LIST:
		if OS.get_cmdline_user_args().has(m["id"]):
			var r: Vector2 = Bot.play(m)
			print("OLC %s %d %.2f" % [m["id"], int(r.x), r.y])
	quit()
