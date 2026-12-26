// Relais de Hors-Piste (Cloudflare Workers + Durable Objects).
// Il ne connaît rien au jeu : il fait passer les messages entre les joueurs
// d'un même salon. Protocole décrit dans docs/ARCHITECTURE.md.
// tests/relay.gd parle le même protocole, pour les tests locaux.
import { DurableObject } from "cloudflare:workers";
import { Accounts, keyOf } from "./accounts.js";

export { Accounts };

const MAX_MESSAGE = 32 * 1024;
const MAX_PER_SECOND = 250;
const SILENCE_MS = 20_000; // Un hôte muet bloque les autres : au-delà, un autre prend sa place…
const REST_MS = 5 * 60_000; // … alors qu'un joueur dont l'onglet dort peut revenir,
const ALONE_MS = 30 * 60_000; // et que celui qui est seul ne gêne personne.
const GONE_MS = 12_000; // Muet depuis plus de deux « ping » : sa connexion peut être remplacée.
const LINE_MS = 30 * 60_000;
const RIGHTS_MS = 1000;
const LOWEST = 9; // Rang LT5, celui de départ.

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		const match = url.pathname.match(/^\/room\/(\d{6})$/);
		const account = url.pathname === "/account";
		const line = url.pathname.match(/^\/line\/([0-9a-f]{32})$/);
		if (!match && !account && !line) return new Response("Relais Hors-Piste : en marche.\n");
		if (request.headers.get("Upgrade") !== "websocket") {
			return new Response("WebSocket attendu", { status: 426 });
		}
		if (account) return env.ACCOUNTS.get(env.ACCOUNTS.idFromName("all")).fetch(request);
		if (line) return env.ROOMS.get(env.ROOMS.idFromName("line:" + line[1])).fetch(request);
		return env.ROOMS.get(env.ROOMS.idFromName(match[1])).fetch(request);
	},
};

export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.rates = new Map();
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	accounts() {
		return this.env.ACCOUNTS.get(this.env.ACCOUNTS.idFromName("all"));
	}

	/** Ce que voient les admins dans « Parties en cours ». Null si le salon est vide. */
	summary() {
		const all = this.players().map((ws) => ws.deserializeAttachment()).sort((a, b) => a.since - b.since);
		const host = all.find((o) => o.host);
		// Un admin caché (vanish) n'y figure pas ; s'il est seul, sa partie n'est pas publique.
		const seen = all.filter((o) => !o.vanish);
		return host ? { players: seen.map((o) => o.name), phase: host.phase ?? "", host: host.uid ?? "", open: !!host.open && !host.white && seen.length > 0 } : null;
	}

	/** Exclus et liste blanche. Gardés avec le salon : ils survivent au départ de l'hôte. */
	async door() {
		this.rules ??= (await this.ctx.storage.get("door")) ?? { banned: {}, white: false, since: 0 };
		return this.rules;
	}

	saveDoor(rules) {
		this.rules = rules;
		return this.ctx.storage.put("door", rules);
	}

	/**
	 * Deux invités peuvent avoir le même pseudo : le second devient « Bob_2 ».
	 * Un compte garde toujours le sien. Renvoie vrai si un pseudo a changé.
	 */
	sortNames(players = this.players()) {
		const used = new Set();
		const all = players.map((ws) => ({ ws, who: ws.deserializeAttachment() }));
		all.sort((a, b) => b.who.account - a.who.account || a.who.since - b.who.since);
		let changed = false;
		for (const { ws, who } of all) {
			const base = who.base ?? who.name;
			let name = base;
			for (let i = 2; name && used.has(keyOf(name)); i++) name = `${base}_${i}`;
			used.add(keyOf(name));
			if (name === who.name) continue;
			ws.serializeAttachment({ ...who, base, name });
			changed = true;
		}
		return changed;
	}

	tellNames(players = this.players()) {
		const who = players.map((ws) => ws.deserializeAttachment()).map((o) => ({ id: o.id, admin: o.admin, name: o.name, tier: o.tier ?? LOWEST }));
		for (const ws of players) ws.send(JSON.stringify({ t: "rights", who }));
	}

	report(room) {
		this.ctx.waitUntil(this.accounts().room(room, this.summary()).catch(() => {}));
	}

	players() {
		return this.ctx.getWebSockets().filter((ws) => ws.readyState === WebSocket.OPEN && ws.deserializeAttachment()?.id);
	}

	/** Dernier signe de vie, « ping » compris. */
	heard(ws) {
		return this.ctx.getWebSocketAutoResponseTimestamp(ws)?.getTime() ?? ws.deserializeAttachment()?.since ?? 0;
	}

	/** Appelé par les comptes : un admin veut une ligne directe avec ce joueur. Vrai s'il est prévenu. */
	call(uid, { line, what }) {
		const target = this.players().find((ws) => ws.deserializeAttachment().uid === uid);
		if (!target) return false;
		try {
			target.send(JSON.stringify({ t: "call", line, what }));
			// Son hôte doit accepter que son inventaire change.
			const { id } = target.deserializeAttachment();
			if (what === "invsee") for (const ws of this.players()) if (ws.deserializeAttachment().host) ws.send(JSON.stringify({ t: "grant", id }));
		} catch {
			return false;
		}
		return true;
	}

	/** Une ligne directe : deux jeux, pas un de plus, et tout ce que dit l'un va à l'autre. */
	async line() {
		const { 0: client, 1: server } = new WebSocketPair();
		const ends = this.ends();
		if (ends.length >= 2) {
			server.accept();
			server.close(4000, "full");
			return new Response(null, { status: 101, webSocket: client });
		}
		this.ctx.acceptWebSocket(server);
		server.serializeAttachment({ line: ends.length + 1, since: Date.now() });
		if (ends.length === 1) for (const ws of [...ends, server]) ws.send("ready");
		await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
		return new Response(null, { status: 101, webSocket: client });
	}

	ends() {
		return this.ctx.getWebSockets().filter((ws) => ws.readyState === WebSocket.OPEN && ws.deserializeAttachment()?.line);
	}

	hangUp() {
		for (const ws of this.ends()) {
			ws.serializeAttachment({});
			try {
				ws.close(1000, "bye");
			} catch {}
		}
	}

	async fetch(request) {
		if (new URL(request.url).pathname.startsWith("/line/")) return this.line();
		const params = new URL(request.url).searchParams;
		const { 0: client, 1: server } = new WebSocketPair();
		const ticket = params.get("ticket");
		// Pseudo et droits garantis par le serveur, jamais par le joueur.
		const who = ticket ? await this.accounts().redeem(ticket) : null;
		const base = who?.name ?? "";
		const uid = who?.uid ?? "";
		const admin = who?.admin ?? false;
		const account = who?.kind === "account";
		const tier = who?.tier ?? LOWEST;
		const room = new URL(request.url).pathname.slice(-6);
		const hosting = params.get("host") === "1";
		const door = await this.door();
		// Un admin entre toujours ; les autres doivent être invités si la liste blanche est active.
		const welcome = hosting || admin || !door.white || (uid && (await this.accounts().invited(uid, room, door.since)));
		// À partir d'ici, plus aucune attente : deux joueurs ne peuvent pas prendre la même place.
		// Le même joueur qui revient, alors que son ancienne connexion ne répond plus.
		const ghost = uid && this.players().find((ws) => ws.deserializeAttachment().uid === uid);
		if (ghost && Date.now() - this.heard(ghost) > GONE_MS) this.drop(ghost);
		const players = this.players();
		const host = players.find((ws) => ws.deserializeAttachment().host);
		const version = (params.get("v") ?? "").slice(0, 40);
		let refusal = "";
		if (ticket && !who) refusal = "identity";
		else if (hosting) {
			if (players.length > 0) refusal = "taken";
		} else if (!host) refusal = "none";
		else if (host.deserializeAttachment().version !== version) refusal = "version";
		else if (host.deserializeAttachment().locked) refusal = "playing";
		else if (uid && !admin && door.banned[uid]) refusal = "banned";
		else if (!welcome) refusal = "white";
		else if (uid && players.some((ws) => ws.deserializeAttachment().uid === uid)) refusal = "twin";
		if (refusal) {
			server.accept();
			server.close(4000, refusal);
			return new Response(null, { status: 101, webSocket: client });
		}
		const id = hosting ? 1 : 2 + (crypto.getRandomValues(new Uint32Array(1))[0] % 2_000_000_000);
		this.ctx.acceptWebSocket(server);
		// heir : ce jeu sait devenir l'hôte si celui-ci part (depuis la version 0.7).
		server.serializeAttachment({ id, uid, base, name: base, admin, tier, account, version, room, host: hosting, heir: params.get("heir") === "1", open: hosting && params.get("open") === "1", locked: false, since: Date.now() });
		// Une nouvelle partie n'hérite pas des règles de la précédente au même code.
		if (hosting) this.saveDoor({ banned: {}, white: false, since: Date.now() - 5000 });
		const renamed = this.sortNames([...players, server]);
		const { name } = server.deserializeAttachment();
		const others = players.map((ws) => ws.deserializeAttachment());
		server.send(JSON.stringify({ t: "hi", id, name, admin, tier, host: hosting ? id : host.deserializeAttachment().id, peers: others.map((o) => o.id), who: others.map((o) => ({ id: o.id, name: o.name, admin: o.admin, tier: o.tier ?? LOWEST })) }));
		for (const ws of players) ws.send(JSON.stringify({ t: "join", id, name, admin, tier }));
		if (renamed) this.tellNames([...players, server]);
		await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
		this.report(room);
		return new Response(null, { status: 101, webSocket: client });
	}

	async webSocketMessage(ws, message) {
		const me = ws.deserializeAttachment();
		if (me?.line) {
			if (this.tooFast("line" + me.line) || (message.byteLength ?? message.length) > MAX_MESSAGE) return this.hangUp();
			for (const other of this.ends()) if (other !== ws) other.send(message);
			return;
		}
		if (!me?.id || this.tooFast(me.id)) return this.drop(ws);
		if (typeof message === "string") {
			if (message === "rights") return this.refreshRights(true);
			if (me.admin && (message === "vanish:1" || message === "vanish:0")) {
				ws.serializeAttachment({ ...me, vanish: message === "vanish:1" });
				this.report(me.room);
				return;
			}
			// Seul l'hôte peut expulser, fermer ou rouvrir son salon.
			if (me.host && message.startsWith("kick:")) {
				const out = this.players().find((other) => other !== ws && other.deserializeAttachment().id === Number(message.slice(5)));
				if (out) this.drop(out, 4000, "kicked");
			}
			if (me.host && message.startsWith("ban:")) {
				const out = this.players().find((other) => other !== ws && other.deserializeAttachment().id === Number(message.slice(4)));
				const who = out?.deserializeAttachment();
				if (!who || who.admin) return;
				this.drop(out, 4000, "banned");
				const door = await this.door();
				if (who.uid && Object.keys(door.banned).length < 200) await this.saveDoor({ ...door, banned: { ...door.banned, [who.uid]: who.name } });
				return;
			}
			if (me.host && message.startsWith("unban:")) {
				const door = await this.door();
				const key = keyOf(message.slice(6, 60));
				await this.saveDoor({ ...door, banned: Object.fromEntries(Object.entries(door.banned).filter(([, name]) => keyOf(name) !== key)) });
				return;
			}
			if (me.host && (message === "white:1" || message === "white:0")) {
				await this.saveDoor({ ...(await this.door()), white: message === "white:1" });
				// Réservée aux invités, une partie publique quitte la liste.
				ws.serializeAttachment({ ...ws.deserializeAttachment(), white: message === "white:1" });
				this.report(me.room);
				return;
			}
			// Versions 0.6 et avant : personne n'entre quand la partie est commencée.
			if (me.host && (message === "lock" || message === "unlock")) {
				ws.serializeAttachment({ ...me, locked: message === "lock" });
			}
			if (me.host && /^phase:[a-z]{0,10}$/.test(message)) {
				ws.serializeAttachment({ ...me, phase: message.slice(6) });
				this.report(me.room);
			}
			return;
		}
		if (message.byteLength < 5 || message.byteLength > MAX_MESSAGE) return this.drop(ws);
		// En-tête : destinataire (0 = tous, -n = tous sauf n), remplacé par l'expéditeur.
		const view = new DataView(message);
		const target = view.getInt32(0, true);
		view.setInt32(0, me.id, true);
		for (const other of this.players()) {
			const id = other.deserializeAttachment().id;
			if (id === me.id || (target > 0 && id !== target) || (target < 0 && id === -target)) continue;
			try {
				other.send(message);
			} catch {}
		}
	}

	/** Relit auprès des comptes les droits et les pseudos, après un /op ou un /pseudo. */
	async refreshRights(asked) {
		if (asked) {
			if (this.rightsTimer) return;
			const early = RIGHTS_MS - (Date.now() - (this.lastRights ?? 0));
			if (early > 0) {
				// Trop tôt après la précédente : retardée, jamais perdue.
				this.rightsTimer = true;
				await new Promise((done) => setTimeout(done, early));
				this.rightsTimer = false;
			}
		}
		this.lastRights = Date.now();
		const uids = this.players().map((ws) => ws.deserializeAttachment().uid).filter(Boolean);
		if (uids.length === 0) return;
		const found = await this.accounts().rights(uids);
		let changed = false;
		for (const ws of this.players()) {
			const who = ws.deserializeAttachment();
			const now = who.uid && found[uids.indexOf(who.uid)];
			const account = now?.kind === "account";
			if (!now || (who.admin === now.admin && who.base === now.name && who.account === account && who.tier === now.tier)) continue;
			ws.serializeAttachment({ ...who, admin: now.admin, tier: now.tier, vanish: !!who.vanish && now.admin, base: now.name, account, name: who.base === now.name ? who.name : now.name });
			changed = true;
		}
		if (this.sortNames() || changed) {
			this.tellNames();
			const room = this.players()[0]?.deserializeAttachment().room;
			if (room) this.report(room);
		}
	}

	tooFast(id) {
		const second = Math.floor(Date.now() / 1000);
		const rate = this.rates.get(id);
		if (!rate || rate.second !== second) {
			this.rates.set(id, { second, count: 1 });
			return false;
		}
		return ++rate.count > MAX_PER_SECOND;
	}

	webSocketClose(ws) {
		if (ws.deserializeAttachment()?.line) return this.hangUp();
		this.drop(ws);
	}

	webSocketError(ws) {
		if (ws.deserializeAttachment()?.line) return this.hangUp();
		this.drop(ws);
	}

	// Un téléphone qui perd le réseau ne prévient pas : on vérifie les « ping ».
	async alarm() {
		const ends = this.ends();
		if (ends.length > 0) {
			if (ends.some((ws) => Date.now() - this.heard(ws) > SILENCE_MS || Date.now() - ws.deserializeAttachment().since > LINE_MS)) this.hangUp();
			else await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
			return;
		}
		for (const ws of this.players()) {
			const limit = this.players().length === 1 ? ALONE_MS : ws.deserializeAttachment().host ? SILENCE_MS : REST_MS;
			if (Date.now() - this.heard(ws) > limit) this.drop(ws);
		}
		// Un /deop tapé dans une autre partie finit aussi par s'appliquer ici.
		try {
			await this.refreshRights(false);
		} catch {}
		const left = this.players();
		if (left.length === 0) return;
		this.report(left[0].deserializeAttachment().room);
		await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
	}

	drop(ws, code = 1000, reason = "bye") {
		const me = ws.deserializeAttachment();
		if (!me?.id) return;
		ws.serializeAttachment({ id: 0 });
		this.rates.delete(me.id);
		try {
			ws.close(code, reason);
		} catch {}
		const others = this.players().sort((a, b) => a.deserializeAttachment().since - b.deserializeAttachment().since);
		// L'hôte part : le plus ancien joueur prend sa place, annoncé avant le départ.
		const heir = me.host && others[0]?.deserializeAttachment().heir ? others[0] : null;
		if (heir) heir.serializeAttachment({ ...heir.deserializeAttachment(), host: true, phase: me.phase, open: me.open, white: me.white });
		for (const other of others) {
			if (me.host && !heir) {
				// Une ancienne version ne sait pas continuer sans son hôte.
				other.serializeAttachment({ id: 0 });
				other.close(4001, "host");
				continue;
			}
			try {
				if (heir) other.send(JSON.stringify({ t: "host", id: heir.deserializeAttachment().id }));
				other.send(JSON.stringify({ t: "leave", id: me.id }));
			} catch {}
		}
		this.report(me.room);
	}
}
