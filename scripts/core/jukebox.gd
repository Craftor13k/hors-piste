class_name Jukebox
extends Node
## Les seuls sons du jeu, avec celui de /screamer : les musiques et les deux bruitages
## que le propriétaire du projet a demandés (voir CLAUDE.md, règle 1).
##
## Chaque phase dit ce qu'elle veut entendre dans Level.tune() : "calme" enchaîne six
## musiques dans le désordre, "horreur" et "chasse" tournent en boucle, "" est le silence.
##
## Dans un navigateur, les musiques ne sont pas dans le jeu : elles l'alourdiraient de
## 23 Mo. Elles sont à côté de la page, dans musique/, et chargées à la demande.

const CALM: Array[String] = ["1", "2", "3", "4", "5", "6"]
const FADE := 1.2 ## Secondes pour passer d'une musique à l'autre.
const LINGER := 3000 ## Une poursuite perdue de vue garde sa musique ce temps-là, en ms.
const CLICK_AT := 0.045 ## Silence au début des deux bruitages, à sauter.
const KEY_AT := 0.055

var main: Node
var mood := "" ## Ce qu'on entend.
var track := "" ## Le fichier en cours.
var clicks := 0 ## Pour les tests.
var taps := 0
var _loud := 1.0
var _chased_at := -LINGER
var _order: Array[String] = []
var _now := AudioStreamPlayer.new()
var _before := AudioStreamPlayer.new() ## Celle qui s'éteint.
var _click := AudioStreamPlayer.new()
var _tap := AudioStreamPlayer.new()
var _streams: Dictionary[String, AudioStreamMP3] = {}
var _asking: Dictionary[String, bool] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for voice: AudioStreamPlayer in [_now, _before]:
		voice.bus = Game.MUSIC
		add_child(voice)
	for spec: Array in [[_click, "souris"], [_tap, "clavier"]]:
		var voice: AudioStreamPlayer = spec[0]
		voice.bus = Game.SFX
		voice.stream = load("res://assets/sons/%s.mp3" % spec[1])
		voice.max_polyphony = 4
		add_child(voice)
	_now.finished.connect(_next)


## Ce que veut la phase en cours.
func _wanted() -> String:
	var tune: String = main.level.tune() if main and main.level else "calme"
	var now := Time.get_ticks_msec()
	if tune == "chasse":
		_chased_at = now
	elif mood == "chasse" and tune == "horreur" and now - _chased_at < LINGER:
		return "chasse"
	return tune


func _process(dt: float) -> void:
	var wanted := _wanted()
	if wanted != mood:
		mood = wanted
		_next()
	_loud = move_toward(_loud, 1.0, dt / FADE)
	_now.volume_linear = _loud
	_before.volume_linear = 1.0 - _loud
	if _loud >= 1.0 and _before.playing:
		_before.stop()


func _next() -> void:
	match mood:
		"":
			_play("")
		"calme":
			if _order.is_empty():
				_order.assign(CALM)
				_order.shuffle()
				if _order[0] == track: # Jamais deux fois la même à la suite.
					_order.push_back(_order.pop_front())
			_play(_order.pop_front())
		_:
			_play(mood)


func _play(name: String) -> void:
	track = name
	var stream: AudioStreamMP3 = null
	if not name.is_empty():
		stream = _streams.get(name)
		if stream == null:
			if Game.on_web:
				_fetch(name)
			else:
				stream = load("res://assets/musique/%s.mp3" % name)
				_keep(name, stream)
	if _now.playing:
		var old := _before
		_before = _now
		_now = old
		_before.finished.disconnect(_next)
		_now.finished.connect(_next)
		_loud = 0.0
	_now.stop()
	_now.stream = stream
	if stream:
		_now.play()


func _keep(name: String, stream: AudioStreamMP3) -> void:
	stream.loop = name not in CALM
	if name not in CALM or not Game.on_web:
		_streams[name] = stream


## Navigateur : la musique arrive, et joue si on l'attend encore.
func _fetch(name: String) -> void:
	if _asking.has(name):
		return
	_asking[name] = true
	var http := HTTPRequest.new()
	add_child(http)
	var url := str(JavaScriptBridge.eval("new URL('musique/%s.mp3', location.href).href" % name, true))
	var answer: Array = await http.request_completed if http.request(url) == OK else []
	http.queue_free()
	_asking.erase(name)
	if answer.is_empty() or answer[1] != 200:
		return
	var stream := AudioStreamMP3.new()
	stream.data = answer[3]
	_keep(name, stream)
	if track == name and not _now.playing:
		_now.stream = stream
		_now.play()


## La souris clique, et chaque caractère écrit dans un champ se fait entendre.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.device != InputEvent.DEVICE_ID_EMULATION and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		clicks += 1
		_click.play(CLICK_AT)
	var key := event as InputEventKey
	if key and key.pressed and key.unicode >= 32 and not key.ctrl_pressed:
		var field := get_viewport().gui_get_focus_owner()
		if (field is LineEdit and (field as LineEdit).editable) or field is TextEdit:
			taps += 1
			_tap.play(KEY_AT)
