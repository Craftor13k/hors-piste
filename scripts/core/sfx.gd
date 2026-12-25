extends Node
## Tous les sons sont synthétisés au démarrage : aucun fichier audio tiers.

const RATE := 16000

var streams: Dictionary[String, AudioStreamWAV] = {}
var _music := AudioStreamPlayer.new()
var _pool: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	add_child(_music)
	for i in 8:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)
	streams["chill"] = _synth(8.0, _chill, true)
	streams["horror"] = _synth(8.0, _horror, true)
	streams["chase"] = _synth(2.0, _chase, true)
	streams["engine"] = _synth(1.0, _engine, true)
	streams["wind"] = _synth(4.0, _wind, true)
	streams["slam"] = _synth(1.3, _slam)
	streams["step"] = _synth(0.12, func(t: float) -> float: return randf_range(-1, 1) * exp(-45.0 * t) * 0.35)
	streams["thump"] = _synth(0.4, func(t: float) -> float: return sin(TAU * (120.0 - 130.0 * t) * t) * exp(-11.0 * t) * 0.8 + randf_range(-1, 1) * exp(-20.0 * t) * 0.4)
	streams["heart"] = _synth(0.5, _heart)
	streams["boom"] = _synth(1.4, func(t: float) -> float: return randf_range(-1, 1) * exp(-5.0 * t) * 0.7 + sin(TAU * (70.0 - 25.0 * t) * t) * exp(-3.5 * t) * 0.9)
	streams["bell"] = _synth(0.6, func(t: float) -> float: return (sin(TAU * 2150 * t) + 0.6 * sin(TAU * 3370 * t)) * exp(-9.0 * t) * 0.25)
	streams["pickup"] = _synth(0.35, func(t: float) -> float: return sin(TAU * (520.0 if t < 0.12 else 780.0) * t) * exp(-7.0 * t) * 0.4)
	streams["caught"] = _synth(1.2, func(t: float) -> float: return (fposmod(t * (190.0 - 90.0 * t), 1.0) - 0.5 + randf_range(-0.3, 0.3)) * exp(-2.0 * t) * 0.8)


func _synth(duration: float, wave: Callable, loop := false) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var sample: float = wave.call(float(i) / RATE)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	return stream


## Quatre accords de deux secondes, arpégés doucement.
func _chill(t: float) -> float:
	const CHORDS := [[50, 57, 61, 66], [47, 54, 57, 62], [43, 50, 54, 59], [45, 52, 57, 61]]
	const ORDER := [0, 2, 1, 3, 2, 3, 1, 2]
	var chord: Array = CHORDS[int(t / 2.0) % 4]
	var local := fmod(t, 0.25)
	var note: int = chord[ORDER[int(t / 0.25) % 8]] + 12
	var out := sin(TAU * _hz(note) * local) * exp(-7.0 * local) * 0.28
	var pad := sin(PI * fmod(t, 2.0) / 2.0)
	for n: int in chord:
		out += sin(TAU * _hz(n) * t) * pad * 0.05
	return out


## Fréquences multiples de 1/8 Hz : la boucle de 8 s est sans raccord audible.
func _horror(t: float) -> float:
	var swell := 0.6 + 0.4 * sin(TAU * t / 8.0)
	var out := sin(TAU * 41.0 * t) * 0.35 + sin(TAU * 43.625 * t) * 0.3
	out += sin(TAU * 116.0 * t) * 0.09 * swell + sin(TAU * 123.25 * t) * 0.09 * swell
	return out + sin(TAU * 1244.0 * t) * 0.012 * maxf(0.0, sin(TAU * t / 4.0))


func _chase(t: float) -> float:
	var beat := fmod(t, 0.25)
	var low := sin(TAU * 55.0 * beat) * exp(-14.0 * beat) * 0.8
	var stab := signf(sin(TAU * (220.0 if fmod(t, 1.0) < 0.5 else 233.0) * t)) * 0.06
	return low + stab


## Deux coups sourds : « boum-boum ».
func _heart(t: float) -> float:
	var out := 0.0
	for beat: Array in [[0.0, 1.0], [0.17, 0.7]]:
		var u: float = t - beat[0]
		if u > 0.0:
			out += sin(TAU * (78.0 - 90.0 * u) * u) * exp(-17.0 * u) * beat[1]
	return out


func _engine(t: float) -> float:
	return (fposmod(t * 70.0, 1.0) - 0.5) * 0.35 + sin(TAU * 35.0 * t) * 0.25


func _wind(t: float) -> float:
	return randf_range(-1, 1) * (0.06 + 0.04 * sin(TAU * t / 4.0))


## Claquement de porte puis verrou.
func _slam(t: float) -> float:
	var out := randf_range(-1, 1) * exp(-22.0 * t) * 0.8 + sin(TAU * 58.0 * t) * exp(-8.0 * t) * 0.9
	for start: float in [0.62, 0.78]:
		if t > start:
			var u := t - start
			out += (sin(TAU * 1450.0 * u) + randf_range(-1, 1)) * exp(-60.0 * u) * 0.6
	return out


func _hz(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


func music(track: String, volume_db := -8.0) -> void:
	if track.is_empty():
		_music.stop()
		return
	if _music.playing and _music.stream == streams[track]:
		return
	_music.stream = streams[track]
	_music.volume_db = volume_db
	_music.play()


func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	var player := _pool[_next]
	_next = (_next + 1) % _pool.size()
	player.stream = streams[sound]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


## Source sonore attachée à un objet du monde.
func emitter(parent: Node3D, sound: String, volume_db := 0.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = streams[sound]
	player.volume_db = volume_db
	player.unit_size = 5.0
	player.max_distance = 45.0
	parent.add_child(player)
	return player
