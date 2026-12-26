class_name WebFile
extends RefCounted
## Choix d'un fichier dans un navigateur, qui n'ouvre sa fenêtre qu'après un clic :
## on affiche donc un vrai bouton de la page. C'est aussi le navigateur qui découpe
## une vidéo en images et décode un son, puisque lui sait les lire.

const PAGE := """(function(title, rate, longest, wide, heavy) {
	const back = document.createElement('div');
	back.style.cssText = 'position:fixed;inset:0;z-index:99;background:rgba(5,9,20,.8);display:flex;align-items:center;justify-content:center;font-family:hp,sans-serif';
	const box = document.createElement('div');
	box.style.cssText = 'display:flex;gap:10px;flex-wrap:wrap;width:min(92vw,520px);background:#1d2c55;padding:16px;border-radius:10px;color:#fff;font-size:16px';
	const label = document.createElement('div');
	label.textContent = title;
	label.style.cssText = 'width:100%';
	const note = document.createElement('div');
	note.textContent = 'Image, GIF, son ou vidéo. Les 10 premières secondes sont gardées.';
	note.style.cssText = 'width:100%;opacity:.8;font-size:14px;overflow-wrap:anywhere';
	const field = document.createElement('input');
	field.type = 'file';
	field.id = 'hors-piste-fichier';
	field.accept = 'image/*,audio/*,video/*';
	field.style.display = 'none';
	const button = (text, color) => {
		const b = document.createElement('button');
		b.type = 'button'; b.textContent = text;
		b.style.cssText = 'font-family:inherit;font-size:16px;padding:10px 14px;border-radius:6px;border:0;background:' + color;
		return b;
	};
	const ok = button('Choisir un fichier', '#ff7a1a'), no = button('Annuler', '#8fb4f0');
	let done = false;
	const finish = (...answer) => {
		if (done) return;
		done = true;
		back.remove();
		const canvas = document.querySelector('canvas');
		if (canvas) canvas.focus();
		window.horsPisteFile(...answer);
	};
	const song = async (file) => {
		if (file.size > heavy) throw new Error('trop lourd');
		const Maker = window.OfflineAudioContext || window.webkitOfflineAudioContext;
		const heard = await new Maker(1, 44100, 44100).decodeAudioData(await file.arrayBuffer());
		const pitch = 44100, count = Math.max(1, Math.floor(Math.min(heard.duration, longest) * pitch));
		const mixer = new Maker(2, count, pitch);
		const source = mixer.createBufferSource();
		source.buffer = heard;
		source.connect(mixer.destination);
		source.start();
		const made = await mixer.startRendering();
		const left = made.getChannelData(0), right = made.getChannelData(1);
		const wave = new DataView(new ArrayBuffer(44 + count * 4));
		const write = (at, text) => { for (let i = 0; i < text.length; i++) wave.setUint8(at + i, text.charCodeAt(i)); };
		write(0, 'RIFF'); wave.setUint32(4, 36 + count * 4, true); write(8, 'WAVEfmt ');
		wave.setUint32(16, 16, true); wave.setUint16(20, 1, true); wave.setUint16(22, 2, true);
		wave.setUint32(24, pitch, true); wave.setUint32(28, pitch * 4, true);
		wave.setUint16(32, 4, true); wave.setUint16(34, 16, true);
		write(36, 'data'); wave.setUint32(40, count * 4, true);
		for (let i = 0; i < count; i++) {
			wave.setInt16(44 + i * 4, Math.max(-1, Math.min(1, left[i])) * 32767, true);
			wave.setInt16(46 + i * 4, Math.max(-1, Math.min(1, right[i])) * 32767, true);
		}
		return wave.buffer;
	};
	const film = async (file) => {
		const url = URL.createObjectURL(file);
		const video = document.createElement('video');
		video.muted = true; video.playsInline = true; video.preload = 'auto';
		try {
			await new Promise((ready, failed) => {
				video.onloadeddata = ready;
				video.onerror = () => failed(new Error('vidéo illisible'));
				setTimeout(() => failed(new Error('délai')), 20000);
				video.src = url;
				video.load();
			});
			if (!video.videoWidth) return false;
			// iPhone : rien ne se dessine tant que la vidéo n'a pas démarré une fois.
			await Promise.race([video.play().catch(() => {}), new Promise((ready) => setTimeout(ready, 1500))]);
			video.pause();
			const last = Math.min(Number.isFinite(video.duration) ? video.duration : longest, longest);
			const zoom = Math.min(1, wide / Math.max(video.videoWidth, video.videoHeight));
			const sheet = document.createElement('canvas');
			sheet.width = Math.max(2, Math.round(video.videoWidth * zoom));
			sheet.height = Math.max(2, Math.round(video.videoHeight * zoom));
			const pen = sheet.getContext('2d');
			const parts = [], count = Math.max(1, Math.floor(last * rate)), began = performance.now();
			// Un téléphone lent s'arrête en route : la vidéo est plus courte, c'est tout.
			for (let i = 0; i < count && !done && performance.now() - began < 25000; i++) {
				const reached = await new Promise((ready) => {
					const late = setTimeout(() => ready(false), 4000);
					video.onseeked = () => { clearTimeout(late); ready(true); };
					video.currentTime = i / rate;
				});
				if (!reached) break;
				pen.drawImage(video, 0, 0, sheet.width, sheet.height);
				// Et non toBlob, qui attend que la page soit au repos : le jeu tourne derrière.
				const text = atob(sheet.toDataURL('image/jpeg', 0.6).split(',')[1]);
				parts.push(Uint8Array.from(text, (letter) => letter.charCodeAt(0)));
				note.textContent = 'Préparation de la vidéo… ' + Math.round(100 * (i + 1) / count) + ' %';
			}
			if (!parts.length) return false;
			const voice = await song(file).catch(() => new ArrayBuffer(0));
			finish('film', await new Blob(parts).arrayBuffer(), JSON.stringify(parts.map((part) => part.length)), voice);
			return true;
		} finally {
			URL.revokeObjectURL(url);
		}
	};
	const read = async (file) => {
		const type = file.type, name = file.name.toLowerCase();
		if (type.startsWith('video/') || /\\.(mp4|m4v|mov|webm|mkv|avi)$/.test(name)) {
			if (await film(file)) return;
		}
		if (file.size > heavy) throw new Error('trop lourd');
		if (/^(image\\/(png|jpe?g|gif|webp|bmp)|audio\\/(mpeg|mp3|wav|x-wav|wave|vnd.wave))$/.test(type)) {
			finish('file', await file.arrayBuffer());
		} else if (type.startsWith('image/')) {
			const picture = await createImageBitmap(file);
			const sheet = document.createElement('canvas');
			sheet.width = picture.width; sheet.height = picture.height;
			sheet.getContext('2d').drawImage(picture, 0, 0);
			const text = atob(sheet.toDataURL('image/png').split(',')[1]);
			finish('file', Uint8Array.from(text, (letter) => letter.charCodeAt(0)));
		} else {
			finish('film', new ArrayBuffer(0), '[]', await song(file));
		}
	};
	no.onclick = () => finish('cancel');
	ok.onclick = () => field.click();
	field.onchange = () => {
		if (!field.files[0]) return;
		ok.style.display = 'none';
		note.textContent = 'Préparation de ' + field.files[0].name + '…';
		read(field.files[0]).catch(() => finish('unreadable'));
	};
	for (const type of ['keydown', 'keyup', 'keypress', 'touchstart', 'touchmove', 'touchend', 'mousedown', 'mouseup'])
		back.addEventListener(type, (e) => e.stopPropagation());
	box.append(label, note, field, ok, no);
	back.append(box);
	document.body.append(back);
	ok.focus();
})"""

static var _reply: JavaScriptObject ## À garder : sinon Godot libère le rappel.


## done.call(bobine) : null si le fichier est illisible. done.call(false) si le
## joueur a changé d'avis.
static func ask(title: String, done: Callable) -> void:
	_reply = JavaScriptBridge.create_callback(func(answer: Array) -> void: done.call(_read(answer)))
	JavaScriptBridge.get_interface("window").horsPisteFile = _reply
	WebText.dress()
	JavaScriptBridge.eval(PAGE + "(%s, %s, %s, %d, %d)" % [JSON.stringify(title), Reel.RATE, Reel.LONGEST, Reel.WIDE, Reel.HEAVY], true)


static func _read(answer: Array) -> Variant:
	match str(answer[0]):
		"cancel":
			return false
		"file":
			return Reel.from_bytes(JavaScriptBridge.js_buffer_to_packed_byte_array(answer[1]))
		"film":
			return Reel.from_film(cut(JavaScriptBridge.js_buffer_to_packed_byte_array(answer[1]), JSON.parse_string(str(answer[2]))), Reel.RATE, JavaScriptBridge.js_buffer_to_packed_byte_array(answer[3]))
	return null


## Les images arrivent bout à bout, avec la taille de chacune.
static func cut(all: PackedByteArray, sizes: Array) -> Array[PackedByteArray]:
	var pictures: Array[PackedByteArray] = []
	var at := 0
	for size: float in sizes:
		pictures.append(all.slice(at, at + int(size)))
		at += int(size)
	return pictures
