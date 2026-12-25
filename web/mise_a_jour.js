
// --- Ajouté par Hors-Piste (web/mise_a_jour.js) -----------------------------
// Sans ceci, le navigateur garde l'ancienne version du jeu tant que tous ses
// onglets ne sont pas fermés, et les joueurs ne peuvent plus se rejoindre.
let updating = false;

self.addEventListener('install', (event) => {
	event.waitUntil(caches.keys().then((keys) => {
		updating = keys.some((key) => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME);
		return self.skipWaiting();
	}));
});

self.addEventListener('activate', (event) => {
	event.waitUntil(self.clients.claim().then(() => self.clients.matchAll({ type: 'window' })).then((pages) => {
		// Première visite : rien à recharger. Pas d'attente, sinon tout se bloque.
		if (updating) pages.forEach((page) => page.navigate(page.url));
	}));
});
