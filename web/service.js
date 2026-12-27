// « Service worker » du site : garde le jeu sur l'appareil pour jouer hors ligne,
// sans jamais retarder une nouvelle version.
//
// La page est redemandée au site à chaque visite. Les gros fichiers portent un nom
// tiré de leur contenu (tools/site.sh) : le même nom est toujours le même fichier,
// on peut donc le garder, et une copie périmée ne peut pas passer pour la nouvelle.
const STORE = 'hors-piste-fichiers';
const OLD = 'Hors-Piste-sw-cache-'; // Jusqu'à la version 22.
const PAGE = 'index.html';
const NAMED = /^index\.[0-9a-f]{12}\.(js|pck|wasm)$/;
const SMALL = ['index.icon.png', 'index.apple-touch-icon.png', 'index.audio.worklet.js', 'index.audio.position.worklet.js'];
const PATIENCE = 5000; // Sans réponse du site au bout de ce temps-là, la page gardée suffit.

const address = (name) => new URL(name, self.registration.scope).href;

let updating = false;

self.addEventListener('install', (event) => {
	event.waitUntil(caches.keys().then((keys) => {
		updating = keys.some((key) => key.startsWith(OLD));
		return self.skipWaiting();
	}));
});

self.addEventListener('activate', (event) => {
	event.waitUntil((async () => {
		const keys = await caches.keys();
		await Promise.all(keys.filter((key) => key.startsWith(OLD)).map((key) => caches.delete(key)));
		if (self.registration.navigationPreload) {
			await self.registration.navigationPreload.disable();
		}
		await self.clients.claim();
		// L'ancien mécanisme vient d'ouvrir une page périmée : on la recharge. Pas d'attente, sinon tout se bloque.
		if (updating) {
			(await self.clients.matchAll({ type: 'window' })).forEach((page) => page.navigate(page.url));
		}
	})());
});

async function keep(name, response) {
	const store = await caches.open(STORE);
	const kind = NAMED.exec(name);
	if (kind) { // La version d'avant ne sert plus.
		for (const request of await store.keys()) {
			const other = NAMED.exec(request.url.slice(self.registration.scope.length));
			if (other && other[1] === kind[1] && other[0] !== name) {
				await store.delete(request);
			}
		}
	}
	await store.put(address(name), response);
}

// Le site d'abord ; ce qu'on a gardé s'il ne répond pas.
async function fresh(event, name) {
	const kept = await (await caches.open(STORE)).match(address(name));
	const asked = fetch(address(name), { cache: 'no-cache' }).then((response) => {
		if (response.ok) {
			event.waitUntil(keep(name, response.clone()).catch(() => {}));
		}
		return response;
	});
	if (!kept) {
		return asked;
	}
	const late = new Promise((resolve) => setTimeout(resolve, PATIENCE, kept));
	return Promise.race([asked.then((response) => (response.ok ? response : kept), () => kept), late]);
}

async function named(event, name) {
	const store = await caches.open(STORE);
	const kept = await store.match(address(name));
	if (kept) {
		return kept;
	}
	const response = await fetch(address(name));
	if (response.ok) {
		event.waitUntil(keep(name, response.clone()).catch(() => {}));
	}
	return response;
}

self.addEventListener('fetch', (event) => {
	const scope = self.registration.scope;
	const url = event.request.url.split(/[?#]/)[0];
	if (event.request.method !== 'GET' || !url.startsWith(scope)) {
		return;
	}
	const name = url.slice(scope.length);
	if (name === '' || name === PAGE) {
		event.respondWith(fresh(event, PAGE));
	} else if (NAMED.test(name)) {
		event.respondWith(named(event, name));
	} else if (SMALL.includes(name)) {
		event.respondWith(fresh(event, name));
	}
});
