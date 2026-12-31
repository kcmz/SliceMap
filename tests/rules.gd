extends SceneTree
## Süre, yıldız, kilit, jeton, mağaza, günlük ve reklam kuralları.
var fails: int = 0
var checks: int = 0

func ok(c: bool, what: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL ", what)

func fresh(level: int = 0) -> GameState:
	var s: GameState = GameState.new()
	s.level = level
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = 1
	s.start(r)
	return s

func rng_of(n: int) -> RandomNumberGenerator:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = n
	return r

func spell(s: GameState, word: String) -> void:
	for c: String in word:
		for i: int in s.words.tiles.size():
			if s.words.tiles[i] == c and s.words.pick(i):
				break

func win(s: GameState, at: float) -> void:
	s.field.balls[0]["pos"] = Vector2(30, 300)
	s.field.balls[0]["vel"] = Vector2.ZERO
	s.field.along = 100.0
	s.field.start_cut()
	s.time = at
	for i: int in 200:
		if not s.field.won(): s.tick(0.01)

func _init() -> void:
	# Harita verisi
	var ids: Dictionary = {}
	for m: Dictionary in LevelConfig.LIST:
		ids[m["id"]] = true
		ok(m["stars"][0] < m["stars"][1] and m["stars"][1] < m["time"], "süre sırası " + m["name"])
		ok(Field.area_of(LevelConfig.poly(m)) > 0.0 and m["target"] > 0.3 and m["target"] < 0.9, "alan ve hedef " + m["name"])
		for b: Array in m["balls"]:
			ok(Field.inside(LevelConfig.poly(m), Vector2(b[0], b[1]) * LevelConfig.U), "top içeride " + m["name"])
	ok(ids.size() == LevelConfig.LIST.size() and ids.size() == 300, "300 ayrı harita")
	ok(LevelConfig.pages(15).size() == 20 and LevelConfig.pages(15)[3] == Vector2i(45, 15), "sayfalar kategoriye göre")
	ok(LevelConfig.PACKS.size() == 10 and LevelConfig.PACKS.all(func(p: Vector2i) -> bool: return p.y == 30), "10 kategori, 30'ar harita")
	ok(LevelConfig.pack(29) == "Basit" and LevelConfig.pack(30) == "Avrupa" and LevelConfig.pack_start(59) == 30 and LevelConfig.pack_start(60) == 60, "Avrupa 31. haritadan başlar")
	for m: Dictionary in LevelConfig.LIST:
		var p: PackedVector2Array = LevelConfig.poly(m)
		for i: int in p.size():
			var d: Vector2 = p[(i + 1) % p.size()] - p[i]
			ok((d.x == 0.0) != (d.y == 0.0) and p[i].x >= 0.0 and p[i].y >= 0.0 and p[i].x <= 600.0 and p[i].y <= 600.0, "düz kenar " + m["name"])
	# Süre ve yıldız
	var s: GameState = fresh()
	s.field.balls[0]["vel"] = Vector2.ZERO
	s.time = s.limit - 0.05
	var ev: Array[Dictionary] = s.tick(0.1)
	ok(s.lost() and ev.any(func(e: Dictionary) -> bool: return e["type"] == "timeout"), "süre bitince kaybedilir")
	s.revive()
	ok(not s.lost() and s.time_left() > 19.0 and s.field.lives == 3, "devam süre verir")
	s = fresh()
	s.field.lives = 0
	s.revive()
	ok(not s.lost() and s.field.lives == 1, "devam can verir")
	# hız
	s = fresh()
	s.rate = 2
	ok(s.speed == 1, "hız oyun sürerken değişmez")
	s.start(rng_of(1))
	s.field.balls[0]["vel"] = Vector2.ZERO
	s.tick(0.5)
	ok(s.speed == 2 and absf(s.time - 1.0) < 0.001 and absf(s.field.along + s.field.side * 600.0 - 360.0) < 1.0, "x2: saat ve ok iki kat hızlı")
	s = fresh()
	s.rate = 2
	s.start(rng_of(1))
	win(s, 1.0)
	ok(s.won_coins == 100 and s.economy.coins == 100 and s.won_stars == 3, "x2 jetonu ikiye katlar")
	s = fresh()
	s.rate = 3
	s.start(rng_of(1))
	s.field.balls[0]["pos"] = Vector2(300, 300)
	s.field.balls[0]["vel"] = Vector2(100, 0)
	s.tick(0.5)
	ok(absf(s.time - 1.0) < 0.001 and absf(s.field.along + s.field.side * 600.0 - 360.0) < 1.0 and absf(s.field.balls[0]["pos"].x - 450.0) < 1.0, "x3: ok iki, top üç kat hızlı")
	win(s, 1.0)
	ok(s.won_coins == 150, "x3 jetonu üçe katlar")
	for m: Dictionary in LevelConfig.LIST:
		ok(LevelConfig.risk(m, 1) in [1, 2, 3] and LevelConfig.risk(m, 2) == LevelConfig.risk(m, 1) + 2 and LevelConfig.risk(m, 3) >= 4, "risk " + m["name"])
	ok(LevelConfig.risk(LevelConfig.LIST[0], 1) == 1 and LevelConfig.risk(LevelConfig.LIST[7], 1) == 2 and LevelConfig.risk(LevelConfig.LIST[27], 1) == 3, "risk harita ile artar")
	# Jetonla devam
	s = fresh()
	s.economy.add(310)
	ok(not s.buy_revive() and s.economy.coins == 310, "oyun sürerken jeton gitmez")
	s.field.lives = 0
	ok(s.revive_price() == 100 and s.buy_revive() and s.economy.coins == 210 and s.field.lives == 1 and s.revived, "100 jetonla devam")
	s.field.lives = 0
	ok(s.revive_price() == 200 and s.buy_revive() and s.economy.coins == 10, "ikinci devam 200 jeton")
	s.field.lives = 0
	ok(not s.buy_revive() and s.economy.coins == 10 and s.lost(), "jeton yetmezse devam yok")
	s.start(RandomNumberGenerator.new())
	ok(s.revive_price() == 100, "yeni oyunda fiyat başa döner")
	# Can kaybı
	for c: Array in [[12, 7, 5], [3, 0, 3], [0, 0, 0]]:
		s = fresh()
		s.economy.add(c[0])
		s.field.events.append({"type": "hit"})
		s.tick(0.0)
		ok(s.economy.coins == c[1] and s.hit_coins == c[2], "can kaybı jetonu %s" % str(c))
	for c: Array in [[1.0, 3], [20.0, 2], [40.0, 1]]:
		s = fresh()
		win(s, c[0])
		ok(s.field.won() and s.won_stars == c[1], "yıldız %s" % str(c))
	ok(s.won_coins == 30 and s.economy.coins == 30, "ilk kazanma iki kat jeton")
	s.double_coins()
	ok(s.won_coins == 60 and s.economy.coins == 60, "reklamla iki kat")
	s = fresh()
	s.revive()
	win(s, 1.0)
	ok(s.won_stars == 1, "devam edince tek yıldız")
	# Sırayla açılma
	ok(s.progress.is_open(0) and s.progress.is_open(1) and not s.progress.is_open(2), "yalnız sıradaki açık")
	ok(not s.progress.is_open(30), "Avrupa kapalı başlar")
	s.progress.stars[LevelConfig.LIST[29]["id"]] = 1
	ok(s.progress.is_open(30) and not s.progress.is_open(31), "Basit bitince Avrupa açılır")
	s = fresh()
	for i: int in Progress.GATE - 1:
		s.progress.stars[LevelConfig.LIST[i]["id"]] = 1
	ok(not s.progress.is_open(30), "9 galibiyet yetmez")
	s.level = 9
	s.start(rng_of(1))
	win(s, 1.0)
	ok(s.progress.is_open(30) and not s.progress.is_open(31) and not s.progress.is_open(60) and s.opened == "Avrupa", "10 galibiyet sonraki kategoriyi açar")
	s.start(rng_of(1))
	win(s, 1.0)
	ok(s.opened == "", "kategori bir kez duyurulur")
	for m: Dictionary in LevelConfig.LIST:
		s.progress.win(m["id"], 123.45, 3)
	s.words.seen = "KALEM".repeat(WordGame.MEMORY)
	ok(s.cloud_json().length() < 30000, "dolu kayıt buluta sığar: %d" % s.cloud_json().length())
	# Kombo
	s = fresh()
	s.field.balls[0]["pos"] = Vector2(560, 560)
	s.field.balls[0]["vel"] = Vector2.ZERO
	s.field.along = 60.0
	s.field.start_cut()
	for i: int in 160: s.tick(0.01)
	ok(s.combo == 1, "kombo başlar")
	s.field.side = 0
	s.field.along = 60.0
	s.field.start_cut()
	for i: int in 160: s.tick(0.01)
	ok(s.combo == 2 and s.best_combo == 2, "kombo artar")
	for i: int in 420: s.tick(0.01)
	ok(s.combo == 0, "kombo söner")
	# Mağaza
	var e: Economy = Economy.new()
	ok(not e.buy("arrow", "dart"), "jeton yoksa alınmaz")
	e.add(130)
	ok(e.buy("arrow", "dart") and e.coins == 10 and e.current("arrow")["id"] == "dart", "alınır ve takılır")
	ok(not e.buy("arrow", "dart") and e.coins == 10, "iki kez ödenmez")
	e.choose("arrow", "ari")
	ok(e.current("arrow")["id"] == "dart", "alınmamış ürün takılmaz")
	e.trial["arrow"] = "ari"
	ok(e.current("arrow")["id"] == "ari" and not e.has("arrow", "ari"), "deneme sahiplik vermez")
	e = Economy.new()
	e.pack = true
	e.choose("arrow", "ari")
	ok(e.current("arrow")["id"] == "ari" and e.owned.is_empty(), "paket sahiplik kaydı yazmaz")
	e.pack = false
	ok(e.current("arrow")["price"] == 0, "paket gidince ilk ürüne döner")
	for kind: String in Economy.KINDS:
		for i: Dictionary in Economy.SHOP[kind]: e.owned[kind + "/" + i["id"]] = true
	e.earned = 9999
	e.drop_unpaid()
	ok(not e.owned.is_empty(), "parası ödenmiş takım kalır")
	e.earned = 300
	e.coins = 300
	e.drop_unpaid()
	ok(e.owned.is_empty() and e.coins == 300, "ödenmemiş takım geri alınır")
	e = Economy.new()
	ok(e.claim_ad(5) == 30 and e.claim_ad(5) == 30 and e.claim_ad(5) == 30 and e.claim_ad(5) == 0 and e.coins == 90, "günde üç reklam jetonu")
	ok(e.ads_left(6) == 3 and e.ads_left(4) == 0 and e.claim_ad(6) == 30, "ertesi gün yenilenir")
	# İki cihaz: birinde alınan ürünün jetonu ötekinde de düşer
	var e2: Economy = Economy.new()
	e = Economy.new()
	e.add(300)
	e2.merge(e.to_dict())
	e.buy("effect", "yaprak")
	e2.merge(e.to_dict())
	ok(e2.coins == 150 and e2.has("effect", "yaprak"), "başka cihazda harcanan jeton düşer")
	e2.add(20)
	e.merge(e2.to_dict())
	ok(e.coins == 170 and e.earned == 320, "sonra kazanılan eklenir")
	# Günlük
	e = Economy.new()
	ok(e.claim(100) == 20 and e.claim(100) == 0 and e.claim(101) == 30, "seri artar")
	ok(e.claim(103) == 20, "gün atlayınca başa döner")
	for d: int in range(104, 110): e.claim(d)
	ok(e.streak == 7 and e.claim(110) == 20, "yedinci günden sonra başa döner")
	for d: int in 6:
		var keys: Dictionary = {}
		for t: Dictionary in e.tasks(d): keys[t["key"]] = true
		ok(keys.size() == 3, "üç ayrı görev %d" % d)
	var t0: Dictionary = e.tasks(0)[0]
	e.count(0, t0["key"], t0["goal"])
	ok(e.claim_task(0, t0) == t0["coins"] and e.claim_task(0, t0) == 0, "görev bir kez alınır")
	ok(e.task_state(1, t0) == 0, "görev ertesi gün sıfırlanır")
	# Kayıt ve bulut
	s = fresh()
	s.economy.add(500)
	s.economy.buy("frame", "okyanus")
	s.progress.win("kare", 12.5, 3)
	s.hold = true
	s.store("user://test.json")
	var r2: GameState = GameState.new()
	r2.restore("user://test.json")
	ok(r2.hold and r2.economy.coins == 200 and r2.economy.current("frame")["id"] == "okyanus" and r2.progress.stars["kare"] == 3, "kayıt geri gelir")
	r2.merge_cloud(s.cloud_json())
	ok(r2.economy.coins == 200, "aynı kayıt iki kez jeton vermez")
	for bad: String in ["", "[]", "{\"economy\":5}", "{\"progress\":{\"stars\":{\"kare\":\"x\"}},\"economy\":{\"earned\":\"a\",\"owned\":[1]}}"]:
		r2.merge_cloud(bad)
	ok(r2.economy.coins == 200 and r2.progress.stars["kare"] == 3, "bozuk bulut kaydı zarar vermez")
	# Kelime oyunu verisi
	var seen: Dictionary = {}
	for w: Dictionary in WordGame.SETS:
		seen[w["word"]] = true
		var fits: bool = true
		for v: String in w["valid"]:
			var bag: String = w["mix"]
			for c: String in v:
				fits = fits and bag.contains(c)
				bag = bag.erase(maxi(0, bag.find(c)))
		ok(fits and (w["valid"] as Array).has(w["word"]) and not (w["valid"] as Array).has(w["mix"]) and w["clue"] != "", "kelime takımı " + w["word"])
	ok(seen.size() == WordGame.SETS.size() and seen.size() > WordGame.MEMORY + 50, "%d ayrı gizli kelime" % seen.size())
	# Kelime oyunu
	s = fresh()
	for i: int in 5:
		ok(not s.words.ready() and s.words.letters().length() == i, "%d harf" % i)
		s.start(rng_of(1))
		win(s, 1.0)
	ok(s.words.ready() and s.words.letters() == "MKEAL", "5 galibiyet 5 harf")
	s.words.open(rng_of(1))
	s.words.kind = WordGame.Kind.FIND
	ok(not s.words.pick(0) and not s.words.tick(99.0), "başlamadan süre işlemez")
	s.words.begin()
	ok(s.words.got == 0 and s.words.seen == "KALEM" and s.words.index != 0, "harfler başlarken harcanır")
	spell(s, "KA")
	ok(s.submit_word() == "short", "kısa kelime")
	s.words.picked.clear()
	spell(s, "KALE")
	ok(s.submit_word() == "small", "gizli kelime beş harfli")
	spell(s, "MKEAL")
	ok(not s.words.pick(0) and s.submit_word() == "unknown", "listede olmayan")
	s.words.pause()
	ok(not s.words.tick(99.0), "duraklayınca süre durur")
	s.words.begin()
	ok(s.words.got == 0 and s.words.seen == "KALEM" and not s.words.tick(20.0), "devam yeni harf harcamaz")
	var before: int = s.economy.coins
	spell(s, "KALEM")
	ok(s.submit_word() == "win" and s.economy.coins == before + 70 and s.submit_word() == "" and s.economy.coins == before + 70, "gizli kelime 20. saniyede 70 jeton, bir kez")
	ok(s.words.missed() == 10, "ilk 10 saniyeden sonraki her saniye 1 jeton kaçırır")
	s.double_word()
	s.double_word()
	ok(s.economy.coins == before + 140 and s.words.missed() == 10, "kelime ödülü bir kez ikiye katlanır")
	for kind: int in [WordGame.Kind.MAKE, WordGame.Kind.BOTH]:
		s.words.index = 0
		s.words.open(rng_of(1))
		s.words.kind = kind
		s.words.begin()
		spell(s, "KALE")
		ok(s.submit_word() == "ok", "kelime üretildi")
		spell(s, "KALE")
		ok(s.submit_word() == "used", "aynı kelime sayılmaz")
		spell(s, "ELMA")
		s.submit_word()
		spell(s, "KEL")
		ok(s.submit_word() == "win" and s.words.coins == 40 and s.words.missed() == 40, "üç kelime yarım ödül")
	for kind: int in WordGame.Kind.values():
		s.words.index = 0
		s.words.open(rng_of(1))
		s.words.kind = kind
		s.words.begin()
		spell(s, "KALEM")
		s.words.tick(9.0)
		ok(s.submit_word() == "win" and s.words.coins == 80 and s.words.missed() == 0, "hızlı bulunan gizli kelime tam ödül")
		s.words.index = 0
		s.words.open(rng_of(1))
		s.words.kind = kind
		s.words.begin()
		spell(s, "KEMAL")
		ok(s.submit_word() == "win" and s.words.coins == 40 and s.words.missed() == 40, "başka beş harfli kelime yarım ödül")
	s.words.open(rng_of(1))
	s.words.begin()
	ok(s.words.tick(31.0) and not s.words.won and s.words.coins == 0 and not s.words.pick(0), "süre bitince jeton yok")
	ok(s.words.missed() == 80, "süre bitince bütün ödül kaçar")
	s.words.offer()
	ok(s.words.phase == WordGame.Phase.OFFER, "ek süre önerilir")
	s.words.extend()
	ok(s.words.pick(0) and not s.words.tick(14.0) and s.words.tick(2.0), "ek süre 15 saniye")
	s.words.offer()
	ok(s.words.phase == WordGame.Phase.END, "ek süre bir kez")
	var wg: WordGame = WordGame.new()
	var last: Dictionary = {}
	for i: int in WordGame.MEMORY + 1:
		wg.deal()
		wg.open(rng_of(i))
		ok(wg.kind == WordGame.Kind.FIND or wg.puzzle["valid"].size() >= WordGame.RICH, "az kelimeli takımda üretme yok")
		last[wg.puzzle["word"]] = true
		wg.begin()
	ok(last.size() == WordGame.MEMORY + 1 and wg.seen.length() == WordGame.MEMORY * 5, "201 oyunda kelime yinelenmez")
	var wg2: WordGame = WordGame.new()
	wg.total = 5
	wg2.merge(wg.to_dict())
	ok(wg2.index == wg.index and wg2.seen == wg.seen, "sıradaki kelime kayıttan gelir")
	var fw: GameState = fresh()
	fw.merge_cloud(s.cloud_json())
	ok(fw.words.total == 5 and fw.words.index == s.words.index, "harfler buluttan gelir")
	fw.words.add_letter()
	fw.merge_cloud(s.cloud_json())
	ok(fw.words.got == 1 and fw.words.total == 6, "eski kayıt yeni harfi silmez")
	fw.merge_cloud("{\"words\":{\"total\":99,\"word\":7,\"seen\":[1],\"got\":77}}")
	ok(fw.words.index >= 0 and fw.words.index < WordGame.SETS.size() and fw.words.got == 5, "bozuk harf kaydı sınırlanır")
	# Reklam sıklığı
	var a: AdManager = AdManager.new()
	for i: int in 3:
		ok(not a.due(500.0), "%d oyunda reklam yok" % i)
		a.round_ended()
	ok(a.due(500.0) and not a.due(60.0), "3 oyun ve 75 saniye")
	a.last_full = 450.0
	ok(not a.due(500.0) and a.due(526.0), "son reklamdan sonra bekler")
	a.no_ads = true
	ok(not a.due(9999.0), "reklamsız alınınca geçiş reklamı yok")
	a.free()
	print("kurallar=%d hata=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)
