// La mise à jour du site, dans un faux navigateur : node tests/site.mjs [service.js]
// Il garde comme un vrai ce que le site lui a donné depuis moins de dix minutes.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const file = process.argv[2] ?? new URL('../web/service.js', import.meta.url);
const old = process.argv.includes('--ancien'); // Fichiers sans nom propre, comme jusqu'à la 22.
const SCOPE = 'https://site.test/jeu/';
let failures = 0;
const check = (good, what) => {
	console.log(good ? '  ok    ' : '  ECHEC ', what);
	failures += good ? 0 : 1;
};

let site = {};
let online = true;
let slow = false;
const asked = [];
function publish(version, engine) {
	const [js, pck, wasm] = [engine, version, engine].map((text, i) => old ? 'index.' + ['js', 'pck', 'wasm'][i] : `index.${text.repeat(12)}.${['js', 'pck', 'wasm'][i]}`);
	site = { 'index.html': [version, js, pck, wasm].join(' '), 'index.offline.html': 'x', [js]: engine, [pck]: version, [wasm]: engine };
	for (const name of ['index.icon.png', 'index.apple-touch-icon.png', 'index.audio.worklet.js', 'index.audio.position.worklet.js']) site[name] = version;
}

const recent = new Map(); // Ce que le navigateur garde de lui-même.
async function fetchNow(what, options = {}) {
	const url = new URL(typeof what === 'string' ? what : what.url, SCOPE).href;
	const name = url.slice(SCOPE.length) || 'index.html';
	const careful = ['no-cache', 'no-store', 'reload'].includes(options.cache);
	if (!careful && recent.has(name)) return new Response(recent.get(name));
	if (slow) await new Promise(() => {});
	if (!online) throw new TypeError('hors ligne');
	asked.push(name);
	if (!(name in site)) return new Response('', { status: 404 });
	recent.set(name, site[name]);
	return new Response(site[name]);
}

const stores = new Map();
class Store {
	map = new Map();
	key = (what) => new URL(typeof what === 'string' ? what : what.url, SCOPE).href;
	async match(what) { return this.map.get(this.key(what))?.clone(); }
	async put(what, response) { this.map.set(this.key(what), response); }
	async delete(what) { return this.map.delete(this.key(what)); }
	async keys() { return [...this.map.keys()].map((url) => ({ url })); }
	async addAll(names) { for (const name of names) await this.put(name, await fetchNow(name)); }
}
const caches = {
	async open(name) { if (!stores.has(name)) stores.set(name, new Store()); return stores.get(name); },
	async keys() { return [...stores.keys()]; },
	async delete(name) { return stores.delete(name); },
	async match(what) { for (const store of stores.values()) { const found = await store.match(what); if (found) return found; } },
};

let reloads = 0;
let serve = null;
// Installe un service worker, comme le navigateur quand son texte a changé.
async function install(source) {
	const heard = { install: [], activate: [], fetch: [], message: [] };
	const self = {
		registration: { scope: SCOPE }, origin: 'https://site.test', fetch: fetchNow, skipWaiting: async () => {},
		addEventListener: (kind, act) => heard[kind].push(act),
		clients: { claim: async () => {}, matchAll: async () => [{ url: SCOPE, navigate: () => { reloads += 1; } }] },
	};
	const quick = (act, _time, ...rest) => setTimeout(act, 30, ...rest);
	vm.runInNewContext(source, { self, caches, fetch: fetchNow, URL, Response, Headers, console, setTimeout: quick });
	const fire = async (kind) => {
		const waits = [];
		heard[kind].forEach((act) => act({ waitUntil: (work) => waits.push(work) }));
		await Promise.all(waits);
	};
	await fire('install');
	await fire('activate');
	serve = async (name, mode = 'cors') => {
		let answer = null;
		const waits = [];
		const event = { request: { url: SCOPE + name, mode, method: 'GET', referrer: mode === 'navigate' ? '' : SCOPE }, respondWith: (work) => { answer ??= work; }, waitUntil: (work) => waits.push(work) };
		heard.fetch.forEach((act) => act(event));
		const response = await (answer ?? fetchNow(name));
		const text = await response.text();
		if (!slow) await Promise.all(waits);
		await new Promise((resolve) => setTimeout(resolve, 0));
		return text;
	};
}
// Ouvre la page comme un joueur : la version de la page, et celle du jeu qu'elle charge.
async function visit() {
	const [page, js, pck, wasm] = (await serve('', 'navigate')).split(' ');
	await serve(js);
	await serve(wasm);
	return page + (await serve(pck));
}

const source = readFileSync(file, 'utf8');
publish('a', 'e');
await install(source);
check(reloads === 0, 'première visite : rien à recharger');
check(await visit() === 'aa' && await visit() === 'aa', 'le jeu se charge');
publish('b', 'e');
asked.length = 0;
const seen = await visit();
check(seen === 'bb', `une actualisation juste après la publication donne la nouvelle version (${seen})`);
check(!asked.some((name) => name.endsWith('.wasm')), 'sans reprendre le moteur, qui n\'a pas changé');
if (!old) {
	const files = await (await caches.open('hors-piste-fichiers')).keys();
	check(files.filter((request) => request.url.endsWith('.pck')).length === 1, 'la version d\'avant est effacée de l\'appareil');
	online = false;
	recent.clear();
	check(await visit() === 'bb', 'hors ligne, le jeu gardé se lance');
	online = true;
	slow = true;
	check(await visit() === 'bb', 'site qui ne répond pas : pareil');
	slow = false;
	// Un joueur qui vient de la version 22.
	await (await caches.open('Hors-Piste-sw-cache-1')).put('index.html', new Response('vieux'));
	await install(source);
	check(reloads === 1 && !stores.has('Hors-Piste-sw-cache-1') && await visit() === 'bb', 'l\'ancien mécanisme est effacé et la page rechargée une fois');
}
console.log('ECHECS :', failures);
process.exit(failures ? 1 : 0);
