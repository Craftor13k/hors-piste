class_name WebText
extends RefCounted
## Saisie de texte sur téléphone dans un navigateur : Godot n'y ouvre pas le
## clavier (surtout sur iPhone). On affiche donc un vrai champ de la page.

const PAGE := """(function(title, value, secret, max) {
	const back = document.createElement('div');
	back.style.cssText = 'position:fixed;inset:0;z-index:99;background:rgba(5,9,20,.8);display:flex;align-items:flex-start;justify-content:center;padding-top:8vh;font-family:hp,sans-serif';
	const form = document.createElement('form');
	form.style.cssText = 'display:flex;gap:8px;flex-wrap:wrap;width:min(92vw,520px);background:#1d2c55;padding:14px;border-radius:10px';
	const label = document.createElement('label');
	label.textContent = title;
	label.style.cssText = 'color:#fff;width:100%%;font-size:16px';
	const field = document.createElement('input');
	field.type = secret ? 'password' : 'text';
	field.value = value;
	field.maxLength = max;
	field.autocapitalize = 'off';
	field.autocomplete = secret ? 'current-password' : 'off';
	field.style.cssText = 'font-family:inherit;flex:1;min-width:0;font-size:18px;padding:10px;border-radius:6px;border:0';
	const button = (text, type) => {
		const b = document.createElement('button');
		b.type = type; b.textContent = text;
		b.style.cssText = 'font-family:inherit;font-size:16px;padding:10px 14px;border-radius:6px;border:0;background:' + (type === 'submit' ? '#ff7a1a' : '#8fb4f0');
		return b;
	};
	const ok = button('OK', 'submit'), no = button('Annuler', 'button');
	let done = false;
	const finish = (text) => {
		if (done) return;
		done = true;
		back.remove();
		const canvas = document.querySelector('canvas');
		if (canvas) canvas.focus();
		window.horsPisteText(text);
	};
	form.onsubmit = (e) => { e.preventDefault(); finish(field.value); };
	no.onclick = () => finish(null);
	for (const type of ['keydown', 'keyup', 'keypress', 'touchstart', 'touchmove', 'touchend', 'mousedown', 'mouseup'])
		back.addEventListener(type, (e) => e.stopPropagation());
	form.append(label, field, ok, no);
	back.append(form);
	document.body.append(back);
	field.focus();
})(%s, %s, %s, %d)"""

static var _dressed := false ## La page connaît la police du jeu.
static var _reply: JavaScriptObject ## À garder : sinon Godot libère le rappel.


static func needed() -> bool:
	return Game.on_web and Game.touch


## Donne la police du jeu à la page.
static func dress() -> void:
	if not _dressed:
		_dressed = true
		JavaScriptBridge.eval("new FontFace('hp', 'url(data:font/opentype;base64,%s)').load().then((f) => document.fonts.add(f)).catch(() => {})" % Fonts.encoded(), true)


## done.call(texte), ou done.call(null) si le joueur annule.
static func ask(title: String, value: String, secret: bool, limit: int, done: Callable) -> void:
	_reply = JavaScriptBridge.create_callback(func(args: Array) -> void: done.call(args[0]))
	JavaScriptBridge.get_interface("window").horsPisteText = _reply
	dress()
	JavaScriptBridge.eval(PAGE % [JSON.stringify(title), JSON.stringify(value), "true" if secret else "false", limit], true)


## Un appui sur ce champ ouvre la saisie de la page.
static func attach(field: LineEdit) -> void:
	field.focus_entered.connect(func() -> void:
		if needed():
			field.release_focus.call_deferred()
			ask(field.placeholder_text, field.text, field.secret, field.max_length, func(text: Variant) -> void:
				if text != null:
					field.text = str(text)
					field.text_changed.emit(field.text)))
