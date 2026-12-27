class_name Voice
extends Node
## Chat de proximité à la voix : on entend les joueurs proches, d'autant plus fort
## qu'ils sont près, et du côté où ils se trouvent.
##
## Le micro ne s'ouvre que quand le joueur s'en sert. Sa voix est découpée en paquets de
## 60 ms à 16 kHz, comprimés quatre fois (ADPCM), et envoyée seulement aux joueurs à
## portée : les autres ne reçoivent rien. Rien n'est jamais enregistré.
##
## Dans un navigateur, la page fait tout ce qui touche au son : micro, compression et
## écoute. Godot y serait trop lent, et n'y transporte que les paquets.

signal changed ## Quelqu'un commence ou finit de parler.

enum Mode { HOLD, OPEN, OFF }

const RATE := 16000
const FRAME := 960 ## Échantillons par paquet : 60 ms.
const PACKET := 4 + FRAME / 2 ## Octets d'un paquet comprimé.
const REACH := 25.0 ## Mètres : au-delà, on n'entend plus rien.
const FULL := 3.0 ## En deçà, la voix est à pleine force.
const MOST := 8 ## Auditeurs au plus, les plus proches : l'envoi se fait à chacun.
const QUIET := 0.012 ## Micro ouvert : en dessous, on se tait.
const TAIL := 0.4 ## Secondes envoyées après le dernier mot.
const TALK := 0.35 ## Sans paquet depuis ce temps-là, quelqu'un a fini de parler.
const DELAY := 0.12 ## Avance prise à l'écoute, contre les à-coups du réseau.
const REST := 20.0 ## Sans parler depuis ce temps-là, le micro se referme (sauf page web).
const LATE := 0.45 ## Retard au-delà duquel on saute des paquets.

const STEPS: PackedInt32Array = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const TURNS: PackedInt32Array = [-1, -1, -1, -1, 2, 4, 6, 8]

## La même chose, dans la page. Les paquets y entrent et en sortent en base 64.
const PAGE := """
window.horsPisteVoix = window.horsPisteVoix || (() => {
	const STEPS = [%s];
	const TURNS = [-1, -1, -1, -1, 2, 4, 6, 8];
	const RATE = %d, FRAME = %d, DELAY = %f, LATE = %f;
	const context = new (window.AudioContext || window.webkitAudioContext)();
	const people = {};
	let stream = null, asking = false, on = false, last = 0, index = 0;
	const encode = (samples) => {
		const out = new Uint8Array(4 + FRAME / 2);
		const first = Math.round(last);
		out[0] = first & 255; out[1] = (first >> 8) & 255; out[2] = index;
		for (let i = 0; i < FRAME; i++) {
			const step = STEPS[index];
			let gap = Math.max(-32767, Math.min(32767, samples[i] * 32767)) - last;
			let code = 0;
			if (gap < 0) { code = 8; gap = -gap; }
			code |= Math.min(7, Math.floor(gap * 4 / step));
			const jump = Math.floor((2 * (code & 7) + 1) * step / 8);
			last = Math.max(-32767, Math.min(32767, last + (code & 8 ? -jump : jump)));
			index = Math.max(0, Math.min(88, index + TURNS[code & 7]));
			out[4 + (i >> 1)] |= i & 1 ? code << 4 : code;
		}
		return out;
	};
	const decode = (data) => {
		const out = new Float32Array(FRAME);
		let value = data[0] | (data[1] << 8);
		if (value > 32767) value -= 65536;
		let at = Math.min(88, data[2]);
		for (let i = 0; i < FRAME; i++) {
			const code = (data[4 + (i >> 1)] >> (i & 1 ? 4 : 0)) & 15;
			const jump = Math.floor((2 * (code & 7) + 1) * STEPS[at] / 8);
			value = Math.max(-32767, Math.min(32767, value + (code & 8 ? -jump : jump)));
			at = Math.max(0, Math.min(88, at + TURNS[code & 7]));
			out[i] = value / 32767;
		}
		return out;
	};
	const WORKLET = `registerProcessor('hors-piste-micro', class extends AudioWorkletProcessor {
		constructor() { super(); this.out = new Float32Array(${FRAME}); this.n = 0; this.sum = 0; this.count = 0; this.due = 0; }
		process(inputs) {
			const input = inputs[0][0];
			if (!input) return true;
			for (const value of input) {
				this.sum += value; this.count++; this.due += ${RATE};
				if (this.due < sampleRate) continue;
				this.due -= sampleRate;
				this.out[this.n++] = this.sum / this.count;
				this.sum = 0; this.count = 0;
				if (this.n === ${FRAME}) { this.port.postMessage(this.out.slice()); this.n = 0; }
			}
			return true;
		}
	});`;
	const me = {
		heard: null, state: null,
		pack: (samples) => btoa(String.fromCharCode(...encode(samples))),
		unpack: (text) => decode(Uint8Array.from(atob(text), (c) => c.charCodeAt(0))),
		people,
		start: async () => {
			if (stream || asking) return;
			asking = true;
			try {
				if (!navigator.mediaDevices || !context.audioWorklet) throw new Error('absent');
				stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
				await context.resume();
				const url = URL.createObjectURL(new Blob([WORKLET], { type: 'text/javascript' }));
				await context.audioWorklet.addModule(url);
				URL.revokeObjectURL(url);
				const node = new AudioWorkletNode(context, 'hors-piste-micro', { numberOfOutputs: 1, channelCount: 1, channelCountMode: 'explicit' });
				node.port.onmessage = (e) => {
					if (!on) return;
					let power = 0;
					for (const v of e.data) power += v * v;
					me.heard(me.pack(e.data), Math.sqrt(power / FRAME));
				};
				context.createMediaStreamSource(stream).connect(node);
				const mute = context.createGain();
				mute.gain.value = 0;
				node.connect(mute).connect(context.destination);
				me.state('on');
			} catch (error) {
				if (stream) for (const track of stream.getTracks()) track.stop();
				stream = null;
				me.state(error.name === 'NotAllowedError' ? 'refused' : 'none');
			}
			asking = false;
		},
		listen: (value) => { on = value; if (stream) for (const track of stream.getTracks()) track.enabled = value; },
		stop: () => {
			on = false;
			if (stream) for (const track of stream.getTracks()) track.stop();
			stream = null;
		},
		hear: (peer, text) => {
			if (context.state !== 'running') { context.resume(); return; }
			let who = people[peer];
			if (!who) {
				const gain = context.createGain();
				const pan = context.createStereoPanner();
				gain.gain.value = 0;
				gain.connect(pan).connect(context.destination);
				who = people[peer] = { gain, pan, next: 0, played: 0 };
			}
			const now = context.currentTime;
			if (who.next < now + 0.01) who.next = now + DELAY;
			else if (who.next > now + LATE) return;
			const buffer = context.createBuffer(1, FRAME, RATE);
			buffer.copyToChannel(me.unpack(text), 0);
			const source = context.createBufferSource();
			source.buffer = buffer;
			source.connect(who.gain);
			source.start(who.next);
			who.next += FRAME / RATE;
			who.played++;
		},
		place: (peer, volume, side) => {
			const who = people[peer];
			if (!who) return;
			who.gain.gain.setTargetAtTime(volume, context.currentTime, 0.05);
			who.pan.pan.setTargetAtTime(side, context.currentTime, 0.05);
		},
		forget: (peer) => {
			if (people[peer]) people[peer].pan.disconnect();
			delete people[peer];
		},
	};
	for (const type of ['pointerup', 'touchend', 'mousedown', 'keydown'])
		window.addEventListener(type, () => { if (context.state !== 'running') context.resume(); }, true);
	return me;
})();
"""

var talking := false ## Ma voix part en ce moment.
var level := 0.0 ## Force de ma voix, de 0 à 1, pour l'affichage.
var _gape := 0.0
var sent := 0 ## Pour les tests.
var heard := 0 ## Paquets arrivés, écoutés ou non.
var _speakers: Dictionary[int, Dictionary] = {} ## Ceux qu'on entend : {left, player, playback}
var _open := false ## Le micro est ouvert.
var _asking := false ## Android : la question est posée, sa réponse n'est pas arrivée.
var _wanted := false
var _idle := 0.0
var _listened := false ## Ce qu'on a dit en dernier à la page.
var _left := 0.0 ## Micro ouvert : ce qu'il reste à envoyer après un mot.
var _state := [0, 0] ## Compression : dernière valeur, pas.
var _samples := PackedFloat32Array() ## Reste d'un paquet, à 16 kHz.
var _raw := PackedVector2Array() ## Reste du micro, à sa fréquence.
var _at := 0.0
var _loudest := 0.2 ## Crête récente de ma voix, pour la remonter si le micro est faible.
var _page: JavaScriptObject
var _on_heard: JavaScriptObject ## À garder : la page les appelle.
var _on_state: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Net.peer_left.connect(_forget)
	get_tree().on_request_permissions_result.connect(_allowed)
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval(PAGE % [", ".join(Array(STEPS).map(func(step: int) -> String: return str(step))), RATE, FRAME, DELAY, LATE], true)
	_page = JavaScriptBridge.get_interface("horsPisteVoix")
	_on_heard = JavaScriptBridge.create_callback(func(args: Array) -> void:
		_speak(Marshalls.base64_to_raw(str(args[0])), float(args[1])))
	_on_state = JavaScriptBridge.create_callback(func(args: Array) -> void: _answer(str(args[0])))
	if _page:
		_page.heard = _on_heard
		_page.state = _on_state


# --- Compression ----------------------------------------------------------------

## state : [dernière valeur, pas], gardé d'un paquet à l'autre. Chaque paquet le répète
## au début : un paquet perdu n'abîme pas les suivants.
static func encode(samples: PackedFloat32Array, state: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(PACKET)
	var last: int = state[0]
	var index: int = state[1]
	out.encode_s16(0, last)
	out[2] = index
	for i in FRAME:
		var step := STEPS[index]
		var gap := int(clampf(samples[i], -1.0, 1.0) * 32767.0) - last
		var code := 0
		if gap < 0:
			code = 8
			gap = -gap
		var part := mini(7, gap * 4 / step)
		var jump := (2 * part + 1) * step / 8
		last = clampi(last - jump if code == 8 else last + jump, -32767, 32767)
		index = clampi(index + TURNS[part], 0, 88)
		code |= part
		out[4 + (i >> 1)] |= code << 4 if i & 1 else code
	state[0] = last
	state[1] = index
	return out


static func decode(data: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	if data.size() != PACKET:
		return out
	out.resize(FRAME)
	var value := data.decode_s16(0)
	var index := mini(data[2], 88)
	for i in FRAME:
		var code := (data[4 + (i >> 1)] >> (4 if i & 1 else 0)) & 15
		var jump := (2 * (code & 7) + 1) * STEPS[index] / 8
		value = clampi(value - jump if code & 8 else value + jump, -32767, 32767)
		index = clampi(index + TURNS[code & 7], 0, 88)
		out[i] = Vector2.ONE * (value / 32767.0)
	return out


## De combien une voix ouvre la bouche, de 0 à 1 : à peine en chuchotant, en grand quand
## on crie. L'oreille compte en rapports, pas en différences.
static func gape(power: float) -> float:
	return clampf(log(maxf(power, 0.0001) / 0.01) / log(0.28 / 0.01), 0.0, 1.0)


## La bouche de ce joueur, en ce moment.
func mouth(peer: int) -> float:
	if peer == Net.me():
		return _gape if talking else 0.0
	var who: Dictionary = _speakers.get(peer, {})
	if who.is_empty() or who.left <= 0.0:
		return 0.0
	# Le son part un peu après l'arrivée du paquet : la bouche aussi.
	var now := Time.get_ticks_msec()
	while who.words.size() > 1 and who.words[1][0] <= now:
		who.words.pop_front()
	return who.words[0][1] if not who.words.is_empty() and who.words[0][0] <= now else 0.0


## Force d'une voix à cette distance, de 0 à 1.
static func loudness(distance: float) -> float:
	if distance >= REACH:
		return 0.0
	var far := clampf((distance - FULL) / (REACH - FULL), 0.0, 1.0)
	return (1.0 - far) * (1.0 - far)


# --- Parler -------------------------------------------------------------------------

## Le mode enregistré. Jusqu'à la 22, « maintenir » était le réglage par défaut : qui n'avait
## pas choisi sa propre touche passe à « ouvert dès que je parle ». À lire après les touches.
static func chosen(settings: ConfigFile) -> Mode:
	var saved: Variant = settings.get_value("son", "micro", Mode.OPEN)
	var mode := (int(saved) if saved is int and int(saved) in Mode.values() else int(Mode.OPEN)) as Mode
	var version: Variant = settings.get_value("controls", "version", 1)
	if mode == Mode.HOLD and version is int and version < 7 and Controls.keys.talk.is_empty():
		return Mode.OPEN
	return mode


func is_mute() -> bool:
	return Game.muted or Game.mic == Mode.OFF


## Coupe ou rétablit mon micro. Rétablir un micro réglé sur « coupé » le remet
## sur « ouvert dès que je parle », le réglage par défaut.
func mute(on: bool) -> void:
	Game.muted = on
	_asking = false
	if not on and Game.mic == Mode.OFF:
		Game.mic = Mode.OPEN
	Game.save_settings()
	changed.emit()


## Il y a quelqu'un à qui parler, et on n'est pas dans un menu.
func _may_talk() -> bool:
	return Net.online and Net.playing and not is_mute() and not get_tree().paused


func _process(dt: float) -> void:
	_wanted = _may_talk() and (Game.mic == Mode.OPEN or (Game.mic == Mode.HOLD and not Game.ui_open and Input.is_action_pressed("talk")))
	if _wanted and not _open and not _asking:
		_start()
	_idle = 0.0 if _wanted else _idle + dt
	if _open and (not _may_talk() or (_idle > REST and not _page)):
		_stop()
	if _page and _open and _wanted != _listened:
		_listened = _wanted
		_page.listen(_wanted)
	if _open and not _page:
		_drain()
	if talking:
		_left -= dt
		if _left <= 0.0 or not _wanted:
			talking = false
			level = 0.0
			changed.emit()
	_follow(dt)


func _start() -> void:
	_open = true
	_listened = false
	if _page:
		Game.say("Autorise le micro pour parler aux joueurs proches.")
		_page.start()
		return
	if OS.has_feature("android") and "android.permission.RECORD_AUDIO" not in OS.get_granted_permissions():
		OS.request_permission("android.permission.RECORD_AUDIO")
		Game.say("Autorise le micro, puis parle.")
		_open = false
		_asking = true # Sinon la question reviendrait à chaque image.
		return
	if AudioServer.set_input_device_active(true) != OK:
		_answer("none")


func _stop() -> void:
	_open = false
	_samples.clear()
	_raw.clear()
	if _page:
		_page.stop()
	else:
		AudioServer.set_input_device_active(false)


## Android : la réponse du joueur. Accordé, le micro s'ouvre à la prochaine image.
func _allowed(permission: String, granted: bool) -> void:
	if permission.ends_with("RECORD_AUDIO") and _asking:
		_asking = false
		if not granted:
			_answer("refused")


## Le micro est prêt, refusé ou absent.
func _answer(what: String) -> void:
	if what == "on":
		return
	Game.mic = Mode.OFF
	_open = false
	Game.say("Le micro est refusé. Autorise-le dans les réglages du %s, puis remets-le dans Contrôles." % ("navigateur" if _page else "téléphone") if what == "refused" else "Aucun micro disponible.")


## PC et Android : vide le micro, et le ramène à 16 kHz.
func _drain() -> void:
	var count := AudioServer.get_input_frames_available()
	if count <= 0:
		return
	var frames := AudioServer.get_input_frames(count)
	if _wanted:
		take(frames, AudioServer.get_input_mix_rate())
	else:
		_samples.clear()
		_raw.clear()


## Des échantillons du micro, à cette fréquence.
func take(frames: PackedVector2Array, rate: float) -> void:
	_raw.append_array(frames)
	var ratio := rate / RATE
	var from := 0
	while _at + ratio <= _raw.size():
		from = int(_at)
		var to := maxi(from + 1, int(_at + ratio))
		var sum := 0.0
		for i in range(from, to):
			sum += _raw[i].x + _raw[i].y
		_samples.append(sum / (2.0 * (to - from)))
		_at += ratio
	var used := int(_at)
	_raw = _raw.slice(used)
	_at -= used
	while _samples.size() >= FRAME:
		var piece := _samples.slice(0, FRAME)
		_samples = _samples.slice(FRAME)
		var peak := 0.0
		var power := 0.0
		for value in piece:
			peak = maxf(peak, absf(value))
			power += value * value
		_loudest = maxf(peak, lerpf(_loudest, 0.08, 0.02))
		var gain := clampf(0.6 / _loudest, 1.0, 5.0)
		for i in FRAME:
			piece[i] *= gain
		_speak(encode(piece, _state), sqrt(power / FRAME))


## Un paquet prêt à partir. power : sa force moyenne.
func _speak(data: PackedByteArray, power: float) -> void:
	if not _wanted or data.size() != PACKET:
		return
	if Game.mic == Mode.HOLD or power > QUIET:
		_left = TAIL
		if not talking:
			talking = true
			changed.emit()
	if not talking:
		return
	level = clampf(power * 6.0, 0.0, 1.0)
	_gape = gape(power)
	var close := Net.nearby(REACH)
	close.sort_custom(func(a: int, b: int) -> bool: return Net.distance_to(a) < Net.distance_to(b))
	Net.speak(close.slice(0, MOST), data)
	sent += 1


# --- Écouter --------------------------------------------------------------------------

func speaking() -> Array[int]:
	var now: Array[int] = []
	for peer: int in _speakers:
		if _speakers[peer].left > 0.0 and Net.distance_to(peer) < REACH:
			now.append(peer)
	return now


## Un paquet arrive d'un autre joueur, déjà vérifié par Net.
func hear(peer: int, data: PackedByteArray) -> void:
	heard += 1
	if data.size() != PACKET or Game.voices <= 0.0 or Net.distance_to(peer) >= REACH:
		return
	if not _speakers.has(peer):
		_speakers[peer] = {"left": 0.0, "words": []}
		if not _page:
			_give_mouth(peer)
	var who := _speakers[peer]
	if who.left <= 0.0:
		who.left = TALK
		changed.emit()
	who.left = TALK
	var frames := decode(data)
	var power := 0.0
	for i in range(0, frames.size(), 2):
		power += frames[i].x * frames[i].x
	if who.words.size() < 12:
		who.words.append([Time.get_ticks_msec() + int(DELAY * 1000.0), gape(sqrt(power * 2.0 / FRAME))])
	if _page:
		_page.hear(peer, Marshalls.raw_to_base64(data))
	else:
		_play(who, frames)
	_place(peer)


func _give_mouth(peer: int) -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
	stream.mix_rate = RATE
	stream.buffer_length = LATE + 0.2
	var mouth := AudioStreamPlayer3D.new()
	mouth.stream = stream
	# Le volume suit loudness() ; la 3D ne sert qu'à savoir de quel côté on parle.
	mouth.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	mouth.attenuation_filter_cutoff_hz = 20500.0
	add_child(mouth)
	mouth.play()
	_speakers[peer].merge({"mouth": mouth, "room": 0})
	var playback := mouth.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		_speakers[peer].room = playback.get_frames_available()


func _play(who: Dictionary, frames: PackedVector2Array) -> void:
	var mouth: AudioStreamPlayer3D = who.mouth
	if not mouth.playing:
		mouth.play()
	var playback := mouth.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var waiting: int = who.room - playback.get_frames_available()
	if waiting > LATE * RATE:
		return # Trop de retard : on saute ce paquet pour le rattraper.
	if waiting < FRAME / 8: # Il reprend la parole : un peu d'avance contre les à-coups.
		var pause := PackedVector2Array()
		pause.resize(int(DELAY * RATE))
		playback.push_buffer(pause)
	if playback.can_push_buffer(frames.size()):
		playback.push_buffer(frames)


## Volume et côté d'une voix, là où se trouve celui qui parle.
func _place(peer: int) -> void:
	var there := Net.where(peer)
	var here := Net.where(Net.me())
	var volume := loudness(here.distance_to(there)) * Game.voices if there.is_finite() and here.is_finite() else 0.0
	if _page:
		var camera := get_viewport().get_camera_3d()
		var side := 0.0
		if camera and there.is_finite() and here.distance_to(there) > 0.5:
			side = clampf((there - here).normalized().dot(camera.global_basis.x), -1.0, 1.0) * 0.8
		_page.place(peer, volume, side)
		return
	var mouth: AudioStreamPlayer3D = _speakers[peer].mouth
	mouth.volume_linear = volume
	if there.is_finite():
		mouth.global_position = there + Vector3.UP * 1.6


func _follow(dt: float) -> void:
	for peer: int in _speakers:
		var who := _speakers[peer]
		if who.left <= 0.0:
			continue
		who.left -= dt
		_place(peer)
		if who.left <= 0.0:
			changed.emit()


func _forget(peer: int) -> void:
	if not _speakers.has(peer):
		return
	if _page:
		_page.forget(peer)
	else:
		_speakers[peer].mouth.queue_free()
	_speakers.erase(peer)
	changed.emit()
