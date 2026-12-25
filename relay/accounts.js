// Comptes et pseudos de Hors-Piste : un seul Durable Object pour tout le jeu,
// donc un pseudo ne peut appartenir qu'à un joueur. Protocole : un message JSON
// {op, …} par WebSocket sur /account, une réponse {ok, …} ou {error}.
// Les mots de passe et les jetons ne sont jamais enregistrés en clair.
import { DurableObject } from "cloudflare:workers";

const ADMINS = new Set(["scorpion", "craftor"]);
const RESERVED = new Set(["list", "admin", "serveur", "server", "systeme", "hors-piste"]);
const NAME = /^[A-Za-zÀ-ÖØ-öø-ÿ0-9_-]{3,16}$/;
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const GUEST_LIFE = 90 * DAY; // Un pseudo d'invité inutilisé redevient libre.
const TICKET_LIFE = 60_000;
const ITERATIONS = 100_000; // Maximum accepté par Cloudflare.
const MAX_SESSIONS = 10;
const MAX_FRIENDS = 100;
const ROOM_LIFE = 60_000; // Un salon se signale toutes les 20 s.
const HERE = 75_000; // Le jeu se signale toutes les 30 s ; au-delà, il est fermé.

const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const random = (size) => hex(crypto.getRandomValues(new Uint8Array(size)));
const digest = async (text) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
/** « Éric », « eric » et « ERIC » sont le même pseudo. */
const keyOf = (name) => name.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();

async function stretch(password, salt) {
	const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
	const params = { name: "PBKDF2", hash: "SHA-256", salt: new TextEncoder().encode(salt), iterations: ITERATIONS };
	return hex(await crypto.subtle.deriveBits(params, key, 256));
}

function same(a, b) {
	if (a.length !== b.length) return false;
	let diff = 0;
	for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
	return diff === 0;
}

export class Accounts extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.sql = ctx.storage.sql;
		this.sql.exec(`
			CREATE TABLE IF NOT EXISTS players (key TEXT PRIMARY KEY, name TEXT, kind TEXT, salt TEXT, hash TEXT, created INTEGER, seen INTEGER);
			CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, key TEXT, created INTEGER);
			CREATE TABLE IF NOT EXISTS tickets (ticket TEXT PRIMARY KEY, key TEXT, expires INTEGER);
			CREATE TABLE IF NOT EXISTS limits (key TEXT PRIMARY KEY, count INTEGER, expires INTEGER);
			CREATE TABLE IF NOT EXISTS ops (key TEXT PRIMARY KEY, active INTEGER, author TEXT, changed INTEGER);
			CREATE TABLE IF NOT EXISTS friends (a TEXT, b TEXT, accepted INTEGER, created INTEGER, PRIMARY KEY (a, b));
			CREATE INDEX IF NOT EXISTS friends_b ON friends (b);
			CREATE TABLE IF NOT EXISTS presence (key TEXT PRIMARY KEY, room TEXT, seen INTEGER);
			CREATE TABLE IF NOT EXISTS rooms (room TEXT PRIMARY KEY, players TEXT, phase TEXT, seen INTEGER);
			CREATE TABLE IF NOT EXISTS doing (key TEXT PRIMARY KEY, kind TEXT, phase TEXT);
		`);
	}

	one(query, ...args) {
		return [...this.sql.exec(query, ...args)][0];
	}

	async fetch(request) {
		const { 0: client, 1: server } = new WebSocketPair();
		// L'adresse ne sert qu'à limiter les abus : hachée, effacée après une heure.
		const ip = (await digest("ip:" + (request.headers.get("CF-Connecting-IP") ?? "local"))).slice(0, 24);
		let left = 5;
		server.accept();
		const timer = setTimeout(() => server.close(1000, "bye"), 20_000);
		server.addEventListener("close", () => clearTimeout(timer));
		server.addEventListener("message", async ({ data }) => {
			let answer = { error: "server" };
			try {
				if (left-- > 0 && typeof data === "string" && data.length < 2000) answer = await this.handle(JSON.parse(data), ip);
			} catch {}
			try {
				server.send(JSON.stringify(answer));
			} catch {}
		});
		return new Response(null, { status: 101, webSocket: client });
	}

	async handle(ask, ip) {
		const text = (field, max) => (typeof ask[field] === "string" ? ask[field].slice(0, max) : "");
		const token = text("token", 128) && (await digest(text("token", 128)));
		switch (ask.op) {
			case "guest":
				return this.guest(text("name", 40), token, ip);
			case "register":
				return this.register(text("name", 40), text("password", 200), token, ip);
			case "login":
				return this.login(text("name", 40), text("password", 200), ip);
			case "check":
				return this.check(token);
			case "logout":
				this.sql.exec("DELETE FROM sessions WHERE token = ?", token);
				return { ok: true };
			case "ticket":
				return this.ticket(token);
			case "op":
			case "deop":
				return this.setRights(token, keyOf(text("name", 40)), ask.op === "op");
			case "ops":
				return this.listAdmins(token);
			case "rooms":
				return this.listGames(this.owner(token));
			case "friends":
				return this.friends(this.owner(token), text("room", 6), text("doing", 20));
			case "friend":
				return this.befriend(this.owner(token), keyOf(text("name", 40)), text("room", 6));
			case "unfriend":
				return this.unfriend(this.owner(token), keyOf(text("name", 40)), text("room", 6));
			case "redeem":
				return (await this.redeem(text("ticket", 128))) ?? { error: "session" };
		}
		return { error: "server" };
	}

	/** Vrai tant que la limite n'est pas dépassée. */
	allow(key, max) {
		const now = Date.now();
		this.sql.exec("DELETE FROM limits WHERE expires < ?", now);
		this.sql.exec("INSERT INTO limits VALUES (?, 1, ?) ON CONFLICT (key) DO UPDATE SET count = count + 1", key, now + HOUR);
		return this.one("SELECT count FROM limits WHERE key = ?", key).count <= max;
	}

	owner(token) {
		return token && this.one("SELECT p.* FROM sessions s JOIN players p ON p.key = s.key WHERE s.token = ?", token);
	}

	describe(player) {
		return { ok: true, name: player.name, kind: player.kind, admin: this.isAdmin(player) };
	}

	/** Seul un compte peut être admin : un pseudo d'invité change de main. */
	isAdmin(player) {
		if (player?.kind !== "account") return false;
		return ADMINS.has(player.key) || this.one("SELECT active FROM ops WHERE key = ?", player.key)?.active === 1;
	}

	/** /op et /deop. La ligne est gardée après un retrait : /op list montre les anciens. */
	setRights(token, key, active) {
		const author = this.owner(token);
		if (!author) return { error: "session" };
		if (!this.isAdmin(author)) return { error: "admin" };
		if (ADMINS.has(key)) return { error: active ? "already" : "protected" };
		const player = this.one("SELECT * FROM players WHERE key = ?", key);
		if (!player) return { error: "unknown" };
		if (player.kind !== "account") return { error: "guest" };
		if (this.isAdmin(player) === active) return { error: active ? "already" : "never" };
		this.sql.exec(
			"INSERT INTO ops VALUES (?, ?, ?, ?) ON CONFLICT (key) DO UPDATE SET active = excluded.active, author = excluded.author, changed = excluded.changed",
			key, active ? 1 : 0, author.key, Date.now(),
		);
		return { ok: true, name: player.name };
	}

	listAdmins(token) {
		if (!this.isAdmin(this.owner(token))) return { error: "admin" };
		const first = [...ADMINS].map((key) => ({ name: this.one("SELECT name FROM players WHERE key = ?", key)?.name ?? key[0].toUpperCase() + key.slice(1), active: true }));
		const others = [...this.sql.exec("SELECT p.name, o.active FROM ops o JOIN players p ON p.key = o.key ORDER BY o.active DESC, o.changed DESC LIMIT 50")];
		return { ok: true, list: [...first, ...others.map((o) => ({ name: o.name, active: o.active === 1 }))] };
	}

	/** Appelé par les salons, pour des pseudos de comptes déjà vérifiés. */
	rights(names) {
		return names.map((name) => this.isAdmin(this.one("SELECT * FROM players WHERE key = ?", keyOf(name))));
	}

	/** Appelé par un salon à chaque changement, puis toutes les 20 s. */
	room(room, now) {
		if (now) {
			this.sql.exec(
				"INSERT INTO rooms VALUES (?, ?, ?, ?) ON CONFLICT (room) DO UPDATE SET players = excluded.players, phase = excluded.phase, seen = excluded.seen",
				room, JSON.stringify(now.players), now.phase, Date.now(),
			);
		} else this.sql.exec("DELETE FROM rooms WHERE room = ?", room);
	}

	/** Toutes les parties : salons par internet, puis parties en solo ou en Wi-Fi. */
	listGames(mine) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		const now = Date.now();
		this.sql.exec("DELETE FROM rooms WHERE seen < ?", now - ROOM_LIFE);
		const rooms = [...this.sql.exec("SELECT * FROM rooms ORDER BY room LIMIT 100")];
		const alone = [...this.sql.exec(
			`SELECT p.name, d.kind, d.phase FROM doing d JOIN players p ON p.key = d.key
			JOIN presence s ON s.key = d.key WHERE s.seen > ? ORDER BY p.key LIMIT 100`,
			now - HERE,
		)];
		return {
			ok: true,
			list: [
				...rooms.map((r) => ({ kind: "net", room: r.room, players: JSON.parse(r.players), phase: r.phase })),
				...alone.map((d) => ({ kind: d.kind, room: "", players: [d.name], phase: d.phase })),
			],
		};
	}

	/** Note que le joueur est là, puis renvoie ses amis. Le salon n'est dit qu'à eux. */
	friends(mine, room, doing = null) {
		if (!mine) return { error: "session" };
		const now = Date.now();
		if (doing !== null) {
			const game = doing.match(/^(solo|wifi):([a-z]{1,10})$/);
			if (game) this.sql.exec("INSERT INTO doing VALUES (?, ?, ?) ON CONFLICT (key) DO UPDATE SET kind = excluded.kind, phase = excluded.phase", mine.key, game[1], game[2]);
			else this.sql.exec("DELETE FROM doing WHERE key = ?", mine.key);
		}
		this.sql.exec(
			"INSERT INTO presence VALUES (?, ?, ?) ON CONFLICT (key) DO UPDATE SET room = excluded.room, seen = excluded.seen",
			mine.key, /^\d{6}$/.test(room) ? room : "", now,
		);
		const rows = [...this.sql.exec(
			`SELECT p.name, f.a = ? AS sent, f.accepted, s.room, s.seen FROM friends f
			JOIN players p ON p.key = CASE WHEN f.a = ? THEN f.b ELSE f.a END
			LEFT JOIN presence s ON s.key = p.key
			WHERE f.a = ? OR f.b = ? ORDER BY f.accepted, p.key LIMIT 300`,
			mine.key, mine.key, mine.key, mine.key,
		)];
		return {
			ok: true,
			list: rows.map((r) => {
				const state = r.accepted ? "friend" : r.sent ? "sent" : "received";
				const online = state === "friend" && now - (r.seen ?? 0) < HERE;
				return { name: r.name, state, online, room: online ? r.room : "" };
			}),
		};
	}

	countFriends(key) {
		return this.one("SELECT COUNT(*) AS n FROM friends WHERE a = ? OR b = ?", key, key).n;
	}

	/** Demande un ami, ou accepte sa demande si elle existe déjà. */
	befriend(mine, key, room) {
		if (!mine) return { error: "session" };
		if (key === mine.key) return { error: "self" };
		const theirs = this.one("SELECT accepted FROM friends WHERE a = ? AND b = ?", key, mine.key);
		const ours = this.one("SELECT accepted FROM friends WHERE a = ? AND b = ?", mine.key, key);
		if (theirs?.accepted || ours?.accepted) return { error: "friend" };
		if (ours) return { error: "asked" };
		if (theirs) this.sql.exec("UPDATE friends SET accepted = 1 WHERE a = ? AND b = ?", key, mine.key);
		else {
			if (!this.allow("friend:" + mine.key, 40)) return { error: "busy" };
			if (!this.one("SELECT key FROM players WHERE key = ?", key)) return { error: "unknown" };
			if (this.countFriends(mine.key) >= MAX_FRIENDS || this.countFriends(key) >= MAX_FRIENDS * 2) return { error: "many" };
			this.sql.exec("INSERT INTO friends VALUES (?, ?, 0, ?)", mine.key, key, Date.now());
		}
		return this.friends(mine, room);
	}

	/** Retire un ami, refuse une demande ou annule la sienne. */
	unfriend(mine, key, room) {
		if (!mine) return { error: "session" };
		this.sql.exec("DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)", mine.key, key, key, mine.key);
		return this.friends(mine, room);
	}

	forget(key) {
		for (const table of ["players", "sessions", "tickets", "presence", "doing"]) this.sql.exec(`DELETE FROM ${table} WHERE key = ?`, key);
		this.sql.exec("DELETE FROM friends WHERE a = ? OR b = ?", key, key);
	}

	/** Un invité change de pseudo ou crée un compte : ses amis le suivent. */
	replace(old, key) {
		const bonds = [...this.sql.exec("SELECT * FROM friends WHERE a = ? OR b = ?", old, old)];
		this.forget(old);
		for (const f of bonds) this.sql.exec("INSERT OR IGNORE INTO friends VALUES (?, ?, ?, ?)", f.a === old ? key : f.a, f.b === old ? key : f.b, f.accepted, f.created);
	}

	/** Le pseudo est pris par quelqu'un d'autre que `mine` ? */
	taken(key, mine) {
		const other = this.one("SELECT * FROM players WHERE key = ?", key);
		if (!other || other.key === mine?.key) return false;
		if (other.kind === "guest" && Date.now() - other.seen > GUEST_LIFE) {
			this.forget(key);
			return false;
		}
		return true;
	}

	/** Enregistre le joueur ; un invité qui change de pseudo libère l'ancien. */
	async open(player, mine, fresh) {
		const token = random(32);
		const hash = await digest(token);
		// À partir d'ici, plus aucune attente : deux joueurs ne peuvent pas passer ensemble.
		if (fresh) {
			if (this.taken(player.key, mine)) return { error: "taken" };
			if (mine?.kind === "guest") this.replace(mine.key, player.key);
			const now = Date.now();
			this.sql.exec("INSERT INTO players VALUES (?, ?, ?, ?, ?, ?, ?)", player.key, player.name, player.kind, player.salt, player.hash, now, now);
		}
		this.sql.exec("INSERT INTO sessions VALUES (?, ?, ?)", hash, player.key, Date.now());
		this.sql.exec(
			"DELETE FROM sessions WHERE key = ? AND token NOT IN (SELECT token FROM sessions WHERE key = ? ORDER BY created DESC, rowid DESC LIMIT ?)",
			player.key, player.key, MAX_SESSIONS,
		);
		return { ...this.describe(player), token };
	}

	async guest(name, token, ip) {
		const key = keyOf(name);
		if (!NAME.test(name)) return { error: "name" };
		if (ADMINS.has(key) || RESERVED.has(key)) return { error: "reserved" };
		const mine = this.owner(token);
		if (this.taken(key, mine?.kind === "guest" ? mine : null)) return { error: "taken" };
		if (!this.allow("new:" + ip, 30)) return { error: "busy" };
		return this.open({ key, name, kind: "guest", salt: "", hash: "" }, mine?.kind === "guest" ? mine : null, true);
	}

	async register(name, password, token, ip) {
		const key = keyOf(name);
		if (!NAME.test(name)) return { error: "name" };
		if (password.length < 8 || password.length > 128) return { error: "password" };
		if (RESERVED.has(key)) return { error: "reserved" };
		// Scorpion et Craftor reviennent au premier qui crée le compte.
		const owner = this.owner(token);
		const mine = owner?.kind === "guest" ? owner : null;
		if (this.taken(key, mine)) return { error: "taken" };
		if (!this.allow("new:" + ip, 30)) return { error: "busy" };
		const salt = random(16);
		return this.open({ key, name, kind: "account", salt, hash: await stretch(password, salt) }, mine, true);
	}

	async login(name, password, ip) {
		const key = keyOf(name);
		if (!this.allow(`login:${ip}`, 60) || !this.allow(`login:${ip}:${key}`, 12) || !this.allow(`login:${key}`, 200)) return { error: "busy" };
		const player = this.one("SELECT * FROM players WHERE key = ? AND kind = 'account'", key);
		// Même calcul si le compte n'existe pas : le délai ne le révèle pas.
		const hash = await stretch(password, player?.salt ?? "aucun");
		if (!player || !same(hash, player.hash)) return { error: "login" };
		return this.open(player, null, false);
	}

	check(token) {
		const player = this.owner(token);
		if (!player) return { error: "session" };
		if (Date.now() - player.seen > DAY) this.sql.exec("UPDATE players SET seen = ? WHERE key = ?", Date.now(), player.key);
		return this.describe(player);
	}

	/** Billet à usage unique : le jeton de session ne passe jamais dans une adresse. */
	async ticket(token) {
		const ticket = random(24);
		const hash = await digest(ticket);
		const player = this.owner(token);
		if (!player) return { error: "session" };
		this.sql.exec("DELETE FROM tickets WHERE expires < ?", Date.now());
		this.sql.exec("INSERT INTO tickets VALUES (?, ?, ?)", hash, player.key, Date.now() + TICKET_LIFE);
		return { ok: true, ticket };
	}

	/** Appelé par les salons et par l'hôte d'une partie en Wi-Fi local. */
	async redeem(ticket) {
		const hash = await digest(ticket);
		const found = this.one("SELECT p.* FROM tickets t JOIN players p ON p.key = t.key WHERE t.ticket = ? AND t.expires > ?", hash, Date.now());
		this.sql.exec("DELETE FROM tickets WHERE ticket = ?", hash);
		return found ? this.describe(found) : null;
	}
}
