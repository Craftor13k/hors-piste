class_name Screamer
extends CanvasLayer
## /screamer : un admin choisit une image, un GIF, une vidéo ou un son, qui surgit
## en grand sur l'écran d'un joueur, par-dessus les menus.
##
## C'est le seul endroit du jeu qui joue un son, et seulement celui de ce fichier :
## le lecteur n'existe que le temps de l'entendre (voir la règle 1 de CLAUDE.md).

signal _picked(path: String)

const FILES := "*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.gif,*.mp3,*.wav,*.ogg"
const FILMS := ",*.mp4,*.m4v,*.mov,*.webm,*.mkv,*.avi,*.wmv,*.m4a,*.aac,*.flac,*.wma"
const RISE := 0.14 ## Durée du surgissement, puis de la disparition.
const LEAVE := 0.25
const LOUD := -3.0 ## Décibels.

var hud: Hud
var chooser: Callable = _choose ## Remplacé dans les tests, qui n'ont pas de fenêtre.
var reel: Reel ## Ce qu'on est en train de montrer.
var _root := Control.new()
var _night := ColorRect.new()
var _behind := TextureRect.new()
var _front := TextureRect.new()
var _voice: AudioStreamPlayer
var _began := 0
var _length := 0.0
var _index := -1
var _sending := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	_night.color = Color.BLACK
	# Derrière une image qui n'a pas la forme de l'écran, la même, en grand et sombre.
	_behind.modulate = Color(0.3, 0.3, 0.3)
	_behind.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_front.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	for part: Control in [_night, _behind, _front]:
		if part is TextureRect:
			part.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(part)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Net.parcels.arrived.connect(func(_sender: int, bytes: PackedByteArray) -> void: play(Reel.unpack(bytes)))


# --- Chez l'admin -------------------------------------------------------------

## Choisir le fichier, le préparer, puis l'envoyer. Lui seul lit ces messages.
func aim(peer: int) -> void:
	_launch(Net.title(peer), Net.parcels.send.bind(peer))


## Un joueur d'une autre partie, au bout d'une ligne directe.
func aim_far(name: String, line: String) -> void:
	if _sending:
		_tell("Un /screamer est déjà en préparation.")
		return
	var link := Direct.create(line)
	add_child(link)
	# Il doit décrocher pendant qu'on choisit le fichier.
	await _launch(name, func(bytes: PackedByteArray, progress: Callable) -> bool:
		return is_instance_valid(link) and await link.send(bytes, progress))
	if is_instance_valid(link):
		link.hang_up()


func _launch(name: String, deliver: Callable) -> void:
	if _sending:
		_tell("Un /screamer est déjà en préparation.")
		return
	_sending = true
	var made: Variant = await chooser.call("Le fichier à montrer à %s" % name)
	if made is Reel:
		Game.say("Envoi à %s…" % name)
		var gone: bool = await deliver.call(made.pack(), func(part: float) -> void: Game.say("Envoi à %s… %d %%" % [name, part * 100.0]))
		Game.say("")
		_tell("/screamer : %s le voit en ce moment." % name if gone else "%s n'est plus là, ou sa connexion est trop lente." % name)
	elif made == null:
		_tell("Fichier illisible, ou trop lourd. " + ("Essaie une image, un GIF, un son ou une vidéo mp4." if Game.on_web or WindowsFilm.possible() else "Ici : images, GIF, mp3, wav ou ogg. Pour une vidéo, passe par le jeu sur PC ou dans un navigateur."))
	_sending = false


## Une bobine, null si le fichier est illisible, faux si on a changé d'avis.
func _choose(title: String) -> Variant:
	var held := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var made: Variant = (await _from_page(title)) if Game.on_web else (await _from_disk(title))
	Game.ui_open = false
	if not hud.menu_open():
		if Game.on_web and not Game.touch:
			Game.say("Clique dans le jeu pour reprendre la souris.")
		elif held:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return made


func _from_page(title: String) -> Variant:
	var box := []
	WebFile.ask(title, func(made: Variant) -> void: box.append(made))
	while box.is_empty():
		await get_tree().process_frame
	return box[0]


func _from_disk(title: String) -> Variant:
	var films := FILMS if WindowsFilm.possible() else ""
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) or DisplayServer.file_dialog_show(title, "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, [FILES + films + ";Images, GIF, sons et vidéos"], _on_picked) != OK:
		return null
	var path: String = await _picked
	if path.is_empty():
		return false
	Game.say("Préparation du fichier…")
	return await prepare(path)


func _on_picked(chosen: bool, paths: PackedStringArray, _filter: int) -> void:
	_picked.emit.call_deferred(paths[0] if chosen and not paths.is_empty() else "")


## Lit le fichier à côté du jeu, qui continue pendant ce temps.
func prepare(path: String) -> Reel:
	var box: Array[Reel] = []
	var task := WorkerThreadPool.add_task(func() -> void: box.append(Reel.from_file(path)))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return box[0]


func _tell(text: String) -> void:
	Net.chat_received.emit("", text, Net.SYSTEM, false, Tiers.LOWEST)


# --- Chez le joueur visé ------------------------------------------------------

func play(next: Reel) -> void:
	stop()
	if next == null or next.seconds() <= 0.0:
		return
	reel = next
	_length = reel.seconds()
	_began = Time.get_ticks_msec()
	var stream := reel.voice()
	if stream:
		_voice = AudioStreamPlayer.new()
		_voice.stream = stream
		_voice.volume_db = LOUD
		_voice.bus = Game.SFX
		add_child(_voice)
		_voice.play()
	_night.visible = not reel.clear
	_behind.visible = not reel.clear
	_process(0.0)


func stop() -> void:
	reel = null
	_index = -1
	_root.visible = false
	_front.texture = null
	_behind.texture = null
	if _voice:
		_voice.queue_free()
		_voice = null


func _process(_dt: float) -> void:
	if reel == null:
		return
	var time := (Time.get_ticks_msec() - _began) / 1000.0
	var left := _length - time
	if left <= 0.0:
		stop()
		return
	if _voice:
		_voice.volume_db = LOUD + linear_to_db(clampf(left / LEAVE, 0.001, 1.0))
	if reel.frames.is_empty():
		return
	_show(reel.at(time))
	# Elle surgit, dépasse un peu, et tremble de moins en moins.
	var rise := minf(1.0, time / RISE)
	var zoom := lerpf(0.3, 1.0, 1.0 - pow(1.0 - rise, 3.0)) + 0.14 * rise * exp(-7.0 * maxf(0.0, time - RISE))
	var shiver := 30.0 * exp(-3.2 * time) + (2.5 if reel.frames.size() == 1 else 0.0)
	_front.pivot_offset = _front.size / 2.0
	_front.scale = Vector2.ONE * zoom
	_front.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shiver
	_root.modulate.a = minf(1.0, left / LEAVE)


func _show(index: int) -> void:
	if index == _index:
		return
	_index = index
	var image := reel.picture(index)
	if image == null:
		return
	var texture := _front.texture as ImageTexture
	if texture and Vector2i(texture.get_size()) == image.get_size() and texture.get_format() == image.get_format():
		texture.update(image)
	else:
		_front.texture = ImageTexture.create_from_image(image)
		_behind.texture = _front.texture
	_root.visible = true
