class_name Jukebox
extends Node
## Les seuls sons du jeu, avec celui de /screamer : les musiques et les deux bruitages
## que le propriétaire du projet a demandés (voir CLAUDE.md, règle 1).
##
## Chaque phase dit ce qu'elle veut entendre dans Level.tune() : "calme" enchaîne six
## musiques dans le désordre, "horreur" et "chasse" tournent en boucle, "" est le silence.
##
## Dans un navigateur, c'est lui qui joue les musiques, à côté de la page, dans musique/.
## Godot, lui, y décode un morceau entier d'un seul bloc avant de le jouer : le jeu se
## figeait plusieurs secondes, et la vue sautait. Et le jeu pèse 23 Mo de moins.

const CALM: Array[String] = ["1", "2", "3", "4", "5", "6"]
const FADE := 1.2 ## Secondes pour passer d'une musique à l'autre.
const LINGER := 3000 ## Une poursuite perdue de vue garde sa musique ce temps-là, en ms.
const CLICK_AT := 0.045 ## Silence au début des deux bruitages, à sauter.
const KEY_AT := 0.055
## Lecteur de la page. Le volume passe par un nœud de gain : l'iPhone ignore celui de la
## balise audio. Un navigateur ne joue rien avant le premier geste, d'où « wake ».
const PLAYER := """
window.horsPisteMusique = window.horsPisteMusique || (() => {
	const context = new (window.AudioContext || window.webkitAudioContext)();
	const master = context.createGain();
	master.connect(context.destination);
	let now = null;
	const start = () => { if (now && !now.el.ended) now.el.play().catch(() => {}); };
	const ramp = (gain, to, fade) => {
		gain.cancelScheduledValues(context.currentTime);
		gain.setValueAtTime(gain.value, context.currentTime);
		gain.linearRampToValueAtTime(to, context.currentTime + fade);
	};
	const me = {
		ended: null,
		volume: (value) => { master.gain.value = value; },
		play: (name, loop, fade) => {
			const old = now;
			now = null;
			if (old) {
				old.el.onended = null;
				ramp(old.gain.gain, 0, fade);
				setTimeout(() => { old.el.pause(); old.el.removeAttribute('src'); old.gain.disconnect(); }, fade * 1000);
			}
			if (!name) return;
			const el = new Audio(new URL('musique/' + name + '.mp3', location.href).href);
			const gain = context.createGain();
			el.loop = loop;
			el.onended = () => { if (me.ended) me.ended(); };
			gain.gain.value = old ? 0 : 1;
			context.createMediaElementSource(el).connect(gain);
			gain.connect(master);
			now = { el, gain };
			if (old) ramp(gain.gain, 1, fade);
			if (!document.hidden) start();
		},
	};
	const wake = () => {
		if (context.state !== 'running') context.resume();
		if (now && now.el.paused) start();
	};
	for (const type of ['pointerup', 'touchend', 'mousedown', 'keydown']) window.addEventListener(type, wake, true);
	document.addEventListener('visibilitychange', () => {
		if (!document.hidden) wake();
		else if (now) now.el.pause();
	});
	return me;
})();
"""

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
var _page: JavaScriptObject ## Le lecteur de la page, dans un navigateur.
var _on_end: JavaScriptObject ## À garder : la page l'appelle à la fin d'un morceau.
var _volume := -1.0 ## Ce que la page a reçu.
var _asked := [] ## Dernière musique demandée à la page.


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
	if Game.on_web:
		JavaScriptBridge.eval(PLAYER, true)
		_page = JavaScriptBridge.get_interface("horsPisteMusique")
		_on_end = JavaScriptBridge.create_callback(func(_args: Array) -> void: _next())
		if _page:
			_page.ended = _on_end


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
	if _page:
		if _volume != Game.music:
			_volume = Game.music
			_page.volume(_volume * Game.LOUDEST)
		return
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
	if Game.on_web:
		_asked = [name, name not in CALM]
		if _page:
			_page.play(name, name not in CALM, FADE)
		return
	var stream: AudioStreamMP3 = null
	if not name.is_empty():
		stream = _streams.get(name)
		if stream == null:
			stream = load("res://assets/musique/%s.mp3" % name)
			stream.loop = name not in CALM
			_streams[name] = stream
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
