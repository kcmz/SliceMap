class_name AudioController
extends Node
## Sesler kodla üretilir, dosya yoktur. Çalıcılar baştan açılır, oyun sırasında yenisi yaratılmaz.

var muted: bool = false: set = set_muted
var ducked: bool = false: set = set_ducked # reklam sürerken
var _players: Array[AudioStreamPlayer] = []
var _sounds: Dictionary = {}


func _ready() -> void:
	for i: int in 8:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sounds = {
		"cut": _tone([[330.0, 520.0]], 0.09, 0.22, 0.0),
		"bounce": _tone([[150.0, 120.0]], 0.05, 0.10, 0.0),
		"capture": _tone([[392.0, 392.0], [494.0, 494.0], [587.0, 587.0]], 0.38, 0.34, 0.0),
		"hit": _tone([[210.0, 45.0]], 0.45, 0.42, 0.6),
		"win": _tone([[523.0, 523.0], [659.0, 659.0], [784.0, 784.0], [1046.0, 1046.0]], 0.9, 0.4, 0.0),
		"star": _tone([[880.0, 1175.0]], 0.22, 0.3, 0.0),
		"coin": _tone([[988.0, 988.0], [1319.0, 1319.0]], 0.3, 0.3, 0.0),
		"tick": _tone([[700.0, 700.0]], 0.05, 0.16, 0.0),
	}


func set_muted(v: bool) -> void:
	muted = v
	AudioServer.set_bus_mute(0, muted or ducked)


func set_ducked(v: bool) -> void:
	ducked = v
	AudioServer.set_bus_mute(0, muted or ducked)


func play(id: String, pitch: float = 1.0) -> void:
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			p.stream = _sounds[id]
			p.pitch_scale = pitch
			p.play()
			return


func _tone(waves: Array, length: float, volume: float, noise: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(length * rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phases: PackedFloat32Array = PackedFloat32Array()
	phases.resize(waves.size())
	for i: int in count:
		var t: float = float(i) / count
		var v: float = 0.0
		for w: int in waves.size():
			# akorun sesleri art arda girer
			if t < 0.12 * w:
				continue
			phases[w] += lerpf(waves[w][0], waves[w][1], t) / rate
			v += sin(phases[w] * TAU) + 0.25 * sin(phases[w] * TAU * 2.0)
		v /= waves.size()
		v = lerpf(v, randf_range(-1.0, 1.0), noise * (1.0 - t))
		v *= minf(1.0, i / 90.0) * pow(1.0 - t, 1.8) * volume
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var s: AudioStreamWAV = AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	return s
