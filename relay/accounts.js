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
const GUEST_LIFE = 90 * DAY; // Un invité qui ne revient pas est oublié.
const INVITE_LIFE = 10 * 60_000; // Durée d'affichage d'une invitation.
const LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // Sans lettre ambiguë, pour dicter un code.
const TICKET_LIFE = 60_000;
const ITERATIONS = 100_000; // Maximum accepté par Cloudflare.
const MAX_PAUSE = 8_000; // Attente la plus longue avant un essai de mot de passe.
const MAX_SESSIONS = 10;
const MAX_FRIENDS = 100;
const ROOM_LIFE = 60_000; // Un salon se signale toutes les 20 s.
const TIERS = 10; // HT1, LT1, HT2, LT2… LT5, du plus fort au plus faible.
const LOWEST = TIERS - 1; // LT5 : là où tout le monde commence.
const CALL_LIFE = 45_000; // Un appel d'admin attend son joueur le temps que son jeu se signale.
const HERE = 75_000; // Le jeu se signale toutes les 30 s ; au-delà, il est fermé.

const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const random = (size) => hex(crypto.getRandomValues(new Uint8Array(size)));
const BAG_SLOTS = 27;
const digest = async (text) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
/** « Éric », « eric » et « ERIC » sont le même pseudo. */
export const keyOf = (name) => name.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
/** Un invité ne réserve pas son pseudo : sa clé est tirée au hasard. */
const guestKey = () => "~" + random(8);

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
		this.lanes = new Map(); // Essais de mot de passe qui attendent leur tour.
		this.sql.exec(`
			CREATE TABLE IF NOT EXISTS players (key TEXT PRIMARY KEY, name TEXT, kind TEXT, salt TEXT, hash TEXT, created INTEGER, seen INTEGER);
			CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, key TEXT, created INTEGER);
			CREATE TABLE IF NOT EXISTS tickets (ticket TEXT PRIMARY KEY, key TEXT, expires INTEGER);
			CREATE TABLE IF NOT EXISTS limits (key TEXT PRIMARY KEY, count INTEGER, expires INTEGER);
			CREATE TABLE IF NOT EXISTS ops (key TEXT PRIMARY KEY, active INTEGER, author TEXT, changed INTEGER);
			CREATE TABLE IF NOT EXISTS friends (a TEXT, b TEXT, accepted INTEGER, created INTEGER, PRIMARY KEY (a, b));
			CREATE INDEX IF NOT EXISTS friends_b ON friends (b);
			CREATE TABLE IF NOT EXISTS presence (key TEXT PRIMARY KEY, room TEXT, seen INTEGER);
			CREATE TABLE IF NOT EXISTS parties (room TEXT PRIMARY KEY, players TEXT, phase TEXT, seen INTEGER, host TEXT);
			CREATE TABLE IF NOT EXISTS doing (key TEXT PRIMARY KEY, kind TEXT, phase TEXT);
			CREATE TABLE IF NOT EXISTS invites (key TEXT, room TEXT, author TEXT, created INTEGER, PRIMARY KEY (key, room));
			CREATE TABLE IF NOT EXISTS frozen (key TEXT PRIMARY KEY, author TEXT, changed INTEGER);
			CREATE TABLE IF NOT EXISTS resets (key TEXT PRIMARY KEY, author TEXT, changed INTEGER);
			CREATE TABLE IF NOT EXISTS tiers (key TEXT PRIMARY KEY, tier INTEGER, author TEXT, changed INTEGER);
			CREATE TABLE IF NOT EXISTS calls (line TEXT PRIMARY KEY, key TEXT, what TEXT, created INTEGER);
			CREATE TABLE IF NOT EXISTS bags (uid TEXT PRIMARY KEY, data TEXT, rev INTEGER);
			CREATE TABLE IF NOT EXISTS founders (origin TEXT PRIMARY KEY, key TEXT);
		`);
		this.upgrade();
	}

	/** Depuis la 0.8 : un numéro qui suit le joueur quand il change de pseudo, et des invités sans pseudo réservé. */
	upgrade() {
		// Depuis la 0.9 : les parties publiques.
		try {
			this.one("SELECT open FROM parties LIMIT 1");
		} catch {
			this.sql.exec("ALTER TABLE parties ADD COLUMN open INTEGER DEFAULT 0");
		}
		try {
			this.one("SELECT uid FROM players LIMIT 1");
			return;
		} catch {}
		this.ctx.storage.transactionSync(() => {
			this.sql.exec("ALTER TABLE players ADD COLUMN uid TEXT");
			for (const player of [...this.sql.exec("SELECT key, kind FROM players")]) {
				this.sql.exec("UPDATE players SET uid = ? WHERE key = ?", random(8), player.key);
				if (player.kind === "guest") this.move(player.key, guestKey());
			}
		});
	}

	/** Change la clé d'un joueur partout. Des restes d'un ancien joueur ne doivent pas l'arrêter en chemin. */
	move(old, key) {
		for (const table of ["players", "sessions", "tickets", "presence", "doing", "ops", "invites", "frozen", "resets", "tiers", "calls", "founders"]) {
			if (!["players", "founders", "calls"].includes(table)) this.sql.exec(`DELETE FROM ${table} WHERE key = ?`, key);
			this.sql.exec(`UPDATE ${table} SET key = ? WHERE key = ?`, key, old);
		}
		this.sql.exec("UPDATE friends SET a = ? WHERE a = ?", key, old);
		this.sql.exec("UPDATE friends SET b = ? WHERE b = ?", key, old);
		this.sql.exec("UPDATE invites SET author = ? WHERE author = ?", key, old);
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
			case "rename":
				return this.rename(this.owner(token), text("name", 40));
			case "pseudo":
				return this.renameOther(this.owner(token), text("name", 80), text("room", 6));
			case "freeze":
				return this.freeze(this.owner(token), keyOf(text("name", 40)), text("room", 6), ask.active === true);
			case "password":
				return this.changePassword(token, text("old", 200), text("password", 200), ip);
			case "reset":
				return this.reset(this.owner(token), keyOf(text("name", 40)));
			case "invite":
				return this.invite(this.owner(token), keyOf(text("name", 40)), text("room", 6));
			case "call":
				return this.call(this.owner(token), keyOf(text("name", 40)), text("what", 20), text("room", 6));
			case "bag":
				return this.bag(this.owner(token), ask.rev, ask.items);
			case "ops":
				return this.listAdmins(token);
			case "rooms":
				return this.listGames(this.owner(token));
			case "public":
				return this.listPublic(this.owner(token));
			case "ranking":
				return this.ranking(this.owner(token));
			case "tier":
				return this.setTier(this.owner(token), text("id", 40), ask.tier);
			case "players":
				return this.listPlayers(this.owner(token));
			case "friends":
				return this.friends(this.owner(token), text("room", 6), text("doing", 20));
			case "friend":
				return this.befriend(this.owner(token), keyOf(text("name", 40)), text("room", 6));
			case "unfriend":
				return this.unfriend(this.owner(token), keyOf(text("name", 40)), text("room", 6));
			case "redeem": {
				const { uid, ...who } = (await this.redeem(text("ticket", 128))) ?? { error: "session" };
				return who;
			}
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

	/** Nombre d'échecs de cette sorte depuis une heure. */
	misses(key) {
		return this.one("SELECT count FROM limits WHERE key = ? AND expires > ?", key, Date.now())?.count ?? 0;
	}

	/** Attend. Les essais automatiques remplacent cette fonction. */
	pause(ms) {
		return new Promise((done) => setTimeout(done, ms));
	}

	/** Attend son tour dans une file : le délai double à chaque échec de trop. */
	async hold(lane, extra) {
		if (extra <= 0) return true;
		const now = Date.now();
		if (this.lanes.size > 500) for (const [name, until] of this.lanes) if (until < now) this.lanes.delete(name);
		const start = Math.max(now, this.lanes.get(lane) ?? 0) + Math.min(MAX_PAUSE, 250 * 2 ** extra);
		if (start - now > 2 * MAX_PAUSE) return false;
		this.lanes.set(lane, start);
		await this.pause(start - now);
		return true;
	}

	/**
	 * Se tromper de mot de passe ne bloque jamais personne. Après quelques échecs
	 * dans l'heure, chaque essai attend seulement un peu plus, jusqu'à huit
	 * secondes, et ceux d'un même joueur passent l'un après l'autre : essayer des
	 * milliers de mots de passe reste impossible. Faux si trop d'essais attendent
	 * déjà en même temps.
	 */
	async patience(ip, who) {
		const all = this.misses("miss:" + who) > 200 ? 4 : 0; // On s'acharne sur ce compte, de partout.
		return (await this.hold(ip, this.misses("miss:" + ip) - 60)) && (await this.hold(`${ip}:${who}`, Math.max(this.misses(`miss:${ip}:${who}`) - 6, all)));
	}

	/** Un mauvais mot de passe. */
	missed(ip, who) {
		for (const key of ["miss:" + ip, "miss:" + who, `miss:${ip}:${who}`]) this.allow(key, 0);
		return { error: "login" };
	}

	/** Le bon : ce joueur repart de zéro. */
	entered(ip, who) {
		this.sql.exec("DELETE FROM limits WHERE key = ?", `miss:${ip}:${who}`);
	}

	owner(token) {
		return token && this.one("SELECT p.* FROM sessions s JOIN players p ON p.key = s.key WHERE s.token = ?", token);
	}

	describe(player) {
		const renew = !!this.one("SELECT key FROM resets WHERE key = ?", player.key);
		return { ok: true, name: player.name, kind: player.kind, admin: this.isAdmin(player), tier: this.tierOf(player.key), renew };
	}

	/** Rang dans le classement, de 0 (HT1) à 9 (LT5). */
	tierOf(key) {
		return this.one("SELECT tier FROM tiers WHERE key = ?", key)?.tier ?? LOWEST;
	}

	/** Le classement de tous les joueurs, les meilleurs d'abord. Seuls les admins reçoivent de quoi le changer. */
	ranking(mine) {
		if (!mine) return { error: "session" };
		const boss = this.isAdmin(mine);
		const rows = [...this.sql.exec(
			`SELECT p.key, p.uid, p.name, p.kind, COALESCE(t.tier, ?) AS tier FROM players p LEFT JOIN tiers t ON t.key = p.key
			ORDER BY tier, p.kind, p.seen DESC LIMIT 1000`,
			LOWEST,
		)];
		return {
			ok: true,
			total: this.one("SELECT COUNT(*) AS n FROM players").n,
			list: rows.map((p) => ({ name: p.name, tier: p.tier, admin: this.isAdmin(p), me: p.key === mine.key, ...(boss ? { id: p.uid } : {}) })),
		};
	}

	/** Un admin range un joueur. Par son numéro : deux invités peuvent avoir le même pseudo. */
	setTier(mine, uid, tier) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		if (!Number.isInteger(tier) || tier < 0 || tier >= TIERS) return { error: "server" };
		const player = uid && this.one("SELECT * FROM players WHERE uid = ?", uid);
		if (!player) return { error: "unknown" };
		this.sql.exec("INSERT OR REPLACE INTO tiers VALUES (?, ?, ?, ?)", player.key, tier, mine.key, Date.now());
		return { ok: true, name: player.name, tier };
	}

	/** Seul un compte peut être admin : un pseudo d'invité change de main. */
	isAdmin(player) {
		if (player?.kind !== "account") return false;
		return this.isFounder(player.key) || this.one("SELECT active FROM ops WHERE key = ?", player.key)?.active === 1;
	}

	/** Scorpion et Craftor, même après avoir changé de pseudo. */
	isFounder(key) {
		if (this.one("SELECT key FROM founders WHERE key = ?", key)) return true;
		return ADMINS.has(key) && !this.one("SELECT key FROM founders WHERE origin = ?", key);
	}

	/** Un pseudo de fondateur abandonné ne donne aucun droit : personne d'autre ne peut le prendre. */
	reserved(key, mine) {
		if (!ADMINS.has(key)) return RESERVED.has(key);
		return (this.one("SELECT key FROM founders WHERE origin = ?", key)?.key ?? key) !== mine;
	}

	/** Un admin a bloqué le pseudo de ce joueur. */
	stuck(player, name) {
		return !!player && keyOf(player.name) !== keyOf(name) && !!this.one("SELECT key FROM frozen WHERE key = ?", player.key);
	}

	/** Un compte, sinon un invité connecté : de préférence dans ce salon, et sans hésitation possible. */
	find(key, room = "") {
		const account = this.one("SELECT * FROM players WHERE key = ? AND kind = 'account'", key);
		if (account) return account;
		const here = [...this.sql.exec(
			"SELECT p.*, s.room FROM players p JOIN presence s ON s.key = p.key WHERE p.kind = 'guest' AND s.seen > ? LIMIT 2000",
			Date.now() - HERE,
		)].filter((p) => keyOf(p.name) === key);
		const close = here.filter((p) => room && p.room === room);
		return close.length === 1 ? close[0] : here.length === 1 ? here[0] : null;
	}

	/** Le joueur d'une amitié, ou d'une demande, qui porte ce pseudo. */
	bond(mine, key) {
		const all = [...this.sql.exec(
			"SELECT p.key, p.name FROM friends f JOIN players p ON p.key = CASE WHEN f.a = ? THEN f.b ELSE f.a END WHERE f.a = ? OR f.b = ?",
			mine.key, mine.key, mine.key,
		)];
		return all.find((p) => p.key === key) ?? all.find((p) => keyOf(p.name) === key);
	}

	/** Changer son propre pseudo. */
	rename(mine, name) {
		if (!mine) return { error: "session" };
		if (this.stuck(mine, name)) return { error: "frozen" };
		if (!this.allow("rename:" + mine.uid, 10)) return { error: "busy" };
		return this.setName(mine, name);
	}

	setName(player, name) {
		const key = keyOf(name);
		if (!NAME.test(name)) return { error: "name" };
		if (this.reserved(key, player.key)) return { error: "reserved" };
		if (this.taken(key, player.key)) return { error: "taken" };
		if (player.kind === "account" && key !== player.key) {
			// Tout ou rien : un changement à moitié fait enlèverait ses droits à un fondateur.
			this.ctx.storage.transactionSync(() => {
				// Il les garde, attachés à son premier pseudo.
				if (ADMINS.has(player.key) && this.isFounder(player.key)) this.sql.exec("INSERT OR IGNORE INTO founders VALUES (?, ?)", player.key, player.key);
				this.move(player.key, key);
			});
		}
		const now = player.kind === "account" ? key : player.key;
		this.sql.exec("UPDATE players SET name = ? WHERE key = ?", name, now);
		return this.describe(this.one("SELECT * FROM players WHERE key = ?", now));
	}

	/** /pseudo ancien_nouveau. Un pseudo peut contenir « _ » : on essaie chaque coupure. */
	renameOther(mine, pair, room) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		for (let i = pair.length - 1; i > 0; i--) {
			if (!/[_\s]/.test(pair[i])) continue;
			const player = this.find(keyOf(pair.slice(0, i)), room);
			if (!player) continue;
			if (this.isAdmin(player) && player.key !== mine.key) return { error: "op" };
			const answer = this.setName(player, pair.slice(i + 1).trim());
			return answer.ok ? { ok: true, old: player.name, name: answer.name } : answer;
		}
		return { error: "unknown" };
	}

	/** /pseudo block : bloque le changement de pseudo d'un joueur ; refait, il le débloque. */
	freeze(mine, key, room, active) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		const player = this.find(key, room);
		if (!player) return { error: "unknown" };
		if (this.isAdmin(player)) return { error: "op" };
		const on = active && !this.one("SELECT key FROM frozen WHERE key = ?", player.key);
		if (on) this.sql.exec("INSERT OR REPLACE INTO frozen VALUES (?, ?, ?)", player.key, mine.key, Date.now());
		else this.sql.exec("DELETE FROM frozen WHERE key = ?", player.key);
		return { ok: true, name: player.name, active: on };
	}

	/** L'ancien mot de passe est exigé, et les autres appareils sont déconnectés. */
	async changePassword(token, old, password, ip) {
		if (password.length < 8 || password.length > 128) return { error: "password" };
		const asked = this.owner(token);
		if (!asked) return { error: "session" };
		if (asked.kind !== "account") return { error: "guest" };
		if (!(await this.patience(ip, asked.key))) return { error: "wait" };
		if (!same(await stretch(old, asked.salt), asked.hash)) return this.missed(ip, asked.key);
		this.entered(ip, asked.key);
		const salt = random(16);
		const hash = await stretch(password, salt);
		// Relu après l'attente : le compte a pu changer entre-temps.
		const mine = this.owner(token);
		if (!mine || mine.hash !== asked.hash) return { error: "session" };
		this.sql.exec("UPDATE players SET salt = ?, hash = ? WHERE key = ?", salt, hash, mine.key);
		this.sql.exec("DELETE FROM resets WHERE key = ?", mine.key);
		this.sql.exec("DELETE FROM sessions WHERE key = ? AND token <> ?", mine.key, token);
		this.sql.exec("DELETE FROM tickets WHERE key = ?", mine.key);
		return this.describe(mine);
	}

	/**
	 * /reset : enlève le mot de passe d'un compte. Sans rien à la place, n'importe
	 * qui entrerait avec le seul pseudo : l'admin reçoit donc un code provisoire à
	 * donner au joueur, qui choisit ensuite son nouveau mot de passe.
	 */
	async reset(mine, key) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		if (!this.allow("reset:" + mine.uid, 20)) return { error: "busy" };
		const code = [...crypto.getRandomValues(new Uint8Array(10))].map((b) => LETTERS[b % LETTERS.length]).join("");
		const salt = random(16);
		const hash = await stretch(code, salt);
		const player = this.one("SELECT * FROM players WHERE key = ? AND kind = 'account'", key);
		if (!player) return { error: "unknown" };
		if (this.isAdmin(player)) return { error: "op" };
		this.sql.exec("UPDATE players SET salt = ?, hash = ? WHERE key = ?", salt, hash, key);
		this.sql.exec("INSERT OR REPLACE INTO resets VALUES (?, ?, ?)", key, mine.key, Date.now());
		this.sql.exec("DELETE FROM sessions WHERE key = ?", key);
		this.sql.exec("DELETE FROM tickets WHERE key = ?", key);
		return { ok: true, name: player.name, code };
	}

	/** Invite un joueur : il le verra dans son jeu, et passera une liste blanche. */
	invite(mine, key, room) {
		if (!mine) return { error: "session" };
		const party = this.one("SELECT host FROM parties WHERE room = ? AND seen > ?", room, Date.now() - ROOM_LIFE);
		if (!party) return { error: "room" };
		if (party.host !== mine.uid && !this.isAdmin(mine)) return { error: "host" };
		const known = this.bond(mine, key);
		const player = known ? this.one("SELECT * FROM players WHERE key = ?", known.key) : this.find(key);
		if (!player) return { error: "unknown" };
		if (player.key === mine.key) return { error: "self" };
		if (!this.allow("invite:" + mine.uid, 60)) return { error: "busy" };
		this.sql.exec("DELETE FROM invites WHERE created < ?", Date.now() - DAY);
		this.sql.exec("INSERT OR REPLACE INTO invites VALUES (?, ?, ?, ?)", player.key, room, mine.key, Date.now());
		const seen = this.one("SELECT seen FROM presence WHERE key = ?", player.key)?.seen ?? 0;
		return { ok: true, name: player.name, online: Date.now() - seen < HERE };
	}

	/**
	 * /invsee et /screamer sur un joueur d'une autre partie : une ligne directe,
	 * connue d'eux seuls, est ouverte entre les deux jeux (voir Room.line). Son
	 * salon le prévient tout de suite ; sans salon, il l'apprend avec ses amis.
	 */
	async call(mine, key, what, room) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		if (!["invsee", "screamer"].includes(what)) return { error: "server" };
		const player = this.find(key, room);
		if (!player) return { error: "unknown" };
		if (player.key === mine.key) return { error: "self" };
		const here = this.one("SELECT room, seen FROM presence WHERE key = ?", player.key);
		if (Date.now() - (here?.seen ?? 0) > HERE) return { error: "away" };
		if (!this.allow("call:" + mine.uid, 300)) return { error: "busy" };
		const line = random(16);
		const told = here.room && (await this.env.ROOMS.get(this.env.ROOMS.idFromName(here.room)).call(player.uid, { line, what }).catch(() => false));
		this.sql.exec("DELETE FROM calls WHERE created < ?", Date.now() - CALL_LIFE);
		if (!told) this.sql.exec("INSERT INTO calls VALUES (?, ?, ?, ?)", line, player.key, what, Date.now());
		return { ok: true, name: player.name, line, told: !!told };
	}

	/** Le sac de conversion, qui suit le joueur de partie en partie : le plus récent gagne. */
	bag(mine, rev, items) {
		if (!mine) return { error: "session" };
		const saved = this.one("SELECT data, rev FROM bags WHERE uid = ?", mine.uid);
		if (items !== undefined) {
			const fine = Number.isSafeInteger(rev) && rev > 0 && Array.isArray(items) && items.length === BAG_SLOTS && items.every((slot) => slot === null || (Array.isArray(slot) && slot.length === 2 && typeof slot[0] === "string" && slot[0].length > 0 && slot[0].length <= 40 && Number.isInteger(slot[1]) && slot[1] > 0 && slot[1] <= 64));
			if (!fine) return { error: "server" };
			if (rev > (saved?.rev ?? 0)) {
				this.sql.exec("INSERT INTO bags VALUES (?, ?, ?) ON CONFLICT (uid) DO UPDATE SET data = excluded.data, rev = excluded.rev", mine.uid, JSON.stringify(items), rev);
				return { ok: true, rev };
			}
		}
		return saved ? { ok: true, rev: saved.rev, items: JSON.parse(saved.data) } : { ok: true, rev: 0 };
	}

	/** Les appels qui attendent ce joueur. Chacun n'est dit qu'une fois. */
	callsFor(mine) {
		const list = [...this.sql.exec("SELECT line, what FROM calls WHERE key = ? AND created > ?", mine.key, Date.now() - CALL_LIFE)];
		if (list.length > 0) this.sql.exec("DELETE FROM calls WHERE key = ?", mine.key);
		return list.map((c) => ({ line: c.line, what: c.what }));
	}

	/** Appelé par un salon à liste blanche. `since` : ouverture de ce salon. */
	invited(uid, room, since) {
		return !!this.one("SELECT i.key FROM invites i JOIN players p ON p.key = i.key WHERE p.uid = ? AND i.room = ? AND i.created >= ?", uid, room, since);
	}

	/** Invitations récentes, pour des parties encore ouvertes. */
	invitesFor(mine) {
		const now = Date.now();
		return [...this.sql.exec(
			`SELECT i.room, i.created, p.name FROM invites i JOIN players p ON p.key = i.author JOIN parties r ON r.room = i.room
			WHERE i.key = ? AND i.created > ? AND r.seen > ? ORDER BY i.created DESC LIMIT 5`,
			mine.key, now - INVITE_LIFE, now - ROOM_LIFE,
		)].map((i) => ({ room: i.room, from: i.name, id: `${i.room}-${i.created}` }));
	}

	/** /op et /deop. La ligne est gardée après un retrait : /op list montre les anciens. */
	setRights(token, key, active) {
		const author = this.owner(token);
		if (!author) return { error: "session" };
		if (!this.isAdmin(author)) return { error: "admin" };
		if (this.isFounder(key)) return { error: active ? "already" : "protected" };
		const player = this.find(key);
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
		const first = [...ADMINS].map((origin) => {
			const key = this.one("SELECT key FROM founders WHERE origin = ?", origin)?.key ?? origin;
			return { name: this.one("SELECT name FROM players WHERE key = ?", key)?.name ?? key[0].toUpperCase() + key.slice(1), active: true };
		});
		const others = [...this.sql.exec("SELECT p.name, o.active FROM ops o JOIN players p ON p.key = o.key ORDER BY o.active DESC, o.changed DESC LIMIT 50")];
		return { ok: true, list: [...first, ...others.map((o) => ({ name: o.name, active: o.active === 1 }))] };
	}

	/** Appelé par les salons : pseudo et droits actuels de joueurs déjà vérifiés. */
	rights(uids) {
		return uids.map((uid) => {
			const player = this.one("SELECT * FROM players WHERE uid = ?", uid);
			return player ? { name: player.name, admin: this.isAdmin(player), kind: player.kind, tier: this.tierOf(player.key) } : null;
		});
	}

	/** Appelé par un salon à chaque changement, puis toutes les 20 s. */
	room(room, now) {
		if (now) {
			this.sql.exec(
				"INSERT INTO parties (room, players, phase, seen, host, open) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (room) DO UPDATE SET players = excluded.players, phase = excluded.phase, seen = excluded.seen, host = excluded.host, open = excluded.open",
				room, JSON.stringify(now.players), now.phase, Date.now(), now.host, now.open ? 1 : 0,
			);
		} else this.sql.exec("DELETE FROM parties WHERE room = ?", room);
	}

	/** Les parties que leur hôte a rendues publiques, pour tous les joueurs. */
	listPublic(mine) {
		if (!mine) return { error: "session" };
		const rooms = [...this.sql.exec("SELECT * FROM parties WHERE open = 1 AND seen > ? ORDER BY seen DESC LIMIT 50", Date.now() - ROOM_LIFE)];
		return { ok: true, list: rooms.map((r) => ({ kind: "net", room: r.room, players: JSON.parse(r.players), phase: r.phase })) };
	}

	/** Tous les joueurs du jeu, ceux en ligne d'abord. Réservé aux admins. */
	listPlayers(mine) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		const since = Date.now() - HERE;
		const rows = [...this.sql.exec(
			`SELECT p.key, p.name, p.kind, COALESCE(s.seen, 0) > ? AS online FROM players p LEFT JOIN presence s ON s.key = p.key
			ORDER BY online DESC, p.kind, p.seen DESC LIMIT 400`,
			since,
		)];
		return {
			ok: true,
			total: this.one("SELECT COUNT(*) AS n FROM players").n,
			list: rows.map((p) => ({ name: p.name, kind: p.kind, admin: this.isAdmin(p), online: p.online === 1 })),
		};
	}

	/** Toutes les parties : salons par internet, puis parties en solo ou en Wi-Fi. */
	listGames(mine) {
		if (!mine) return { error: "session" };
		if (!this.isAdmin(mine)) return { error: "admin" };
		const now = Date.now();
		this.sql.exec("DELETE FROM parties WHERE seen < ?", now - ROOM_LIFE);
		const rooms = [...this.sql.exec("SELECT * FROM parties ORDER BY room LIMIT 100")];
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
			me: mine.name,
			admin: this.isAdmin(mine),
			tier: this.tierOf(mine.key),
			invites: this.invitesFor(mine),
			calls: this.callsFor(mine),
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
	befriend(mine, name, room) {
		if (!mine) return { error: "session" };
		const other = this.bond(mine, name) ?? this.find(name);
		if (!other) return { error: this.allow("friend:" + mine.key, 40) ? "unknown" : "busy" };
		const key = other.key;
		if (key === mine.key) return { error: "self" };
		const theirs = this.one("SELECT accepted FROM friends WHERE a = ? AND b = ?", key, mine.key);
		const ours = this.one("SELECT accepted FROM friends WHERE a = ? AND b = ?", mine.key, key);
		if (theirs?.accepted || ours?.accepted) return { error: "friend" };
		if (ours) return { error: "asked" };
		if (theirs) this.sql.exec("UPDATE friends SET accepted = 1 WHERE a = ? AND b = ?", key, mine.key);
		else {
			if (!this.allow("friend:" + mine.key, 40)) return { error: "busy" };

			if (this.countFriends(mine.key) >= MAX_FRIENDS || this.countFriends(key) >= MAX_FRIENDS * 2) return { error: "many" };
			this.sql.exec("INSERT INTO friends VALUES (?, ?, 0, ?)", mine.key, key, Date.now());
		}
		return this.friends(mine, room);
	}

	/** Retire un ami, refuse une demande ou annule la sienne. */
	unfriend(mine, name, room) {
		if (!mine) return { error: "session" };
		const key = this.bond(mine, name)?.key ?? "";
		this.sql.exec("DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)", mine.key, key, key, mine.key);
		return this.friends(mine, room);
	}

	forget(key) {
		for (const table of ["players", "sessions", "tickets", "presence", "doing", "invites", "frozen", "tiers", "calls"]) this.sql.exec(`DELETE FROM ${table} WHERE key = ?`, key);
		this.sql.exec("DELETE FROM friends WHERE a = ? OR b = ?", key, key);
	}

	/** Ce pseudo appartient au compte de quelqu'un d'autre ? Celui d'un invité n'est pas réservé. */
	taken(key, mine) {
		return key !== mine && !!this.one("SELECT key FROM players WHERE key = ?", key);
	}

	/** Enregistre le joueur. Un invité qui crée un compte garde ses amis et ses blocages. */
	async open(player, guest, fresh) {
		const token = random(32);
		const hash = await digest(token);
		// À partir d'ici, plus aucune attente : deux joueurs ne peuvent pas passer ensemble.
		if (fresh) {
			if (this.taken(keyOf(player.name), "")) return { error: "taken" };
			const now = Date.now();
			const mine = guest && this.one("SELECT * FROM players WHERE key = ?", guest.key);
			if (mine) {
				if (mine.key !== player.key) this.move(mine.key, player.key);
				this.sql.exec("UPDATE players SET name = ?, kind = ?, salt = ?, hash = ?, seen = ? WHERE key = ?", player.name, player.kind, player.salt, player.hash, now, player.key);
				this.sql.exec("DELETE FROM sessions WHERE key = ?", player.key);
			} else {
				this.sql.exec("INSERT INTO players (key, name, kind, salt, hash, created, seen, uid) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", player.key, player.name, player.kind, player.salt, player.hash, now, now, random(8));
			}
		}
		this.sql.exec("INSERT INTO sessions VALUES (?, ?, ?)", hash, player.key, Date.now());
		this.sql.exec(
			"DELETE FROM sessions WHERE key = ? AND token NOT IN (SELECT token FROM sessions WHERE key = ? ORDER BY created DESC, rowid DESC LIMIT ?)",
			player.key, player.key, MAX_SESSIONS,
		);
		return { ...this.describe(this.one("SELECT * FROM players WHERE key = ?", player.key)), token };
	}

	async guest(name, token, ip) {
		const key = keyOf(name);
		if (!NAME.test(name)) return { error: "name" };
		if (this.reserved(key, "")) return { error: "reserved" };
		const owner = this.owner(token);
		const mine = owner?.kind === "guest" ? owner : null;
		if (this.stuck(mine, name)) return { error: "frozen" };
		if (this.taken(key, "")) return { error: "taken" };
		if (!this.allow("new:" + ip, 30)) return { error: "busy" };
		for (const old of [...this.sql.exec("SELECT key FROM players WHERE kind = 'guest' AND seen < ? LIMIT 20", Date.now() - GUEST_LIFE)]) this.forget(old.key);
		return this.open({ key: mine?.key ?? guestKey(), name, kind: "guest", salt: "", hash: "" }, mine, true);
	}

	async register(name, password, token, ip) {
		const key = keyOf(name);
		if (!NAME.test(name)) return { error: "name" };
		if (password.length < 8 || password.length > 128) return { error: "password" };
		if (this.reserved(key, key)) return { error: "reserved" };
		// Scorpion et Craftor reviennent au premier qui crée le compte.
		const owner = this.owner(token);
		const mine = owner?.kind === "guest" ? owner : null;
		if (this.stuck(mine, name)) return { error: "frozen" };
		if (this.taken(key, "")) return { error: "taken" };
		if (!this.allow("new:" + ip, 30)) return { error: "busy" };
		const salt = random(16);
		return this.open({ key, name, kind: "account", salt, hash: await stretch(password, salt) }, mine, true);
	}

	async login(name, password, ip) {
		const key = keyOf(name);
		if (!(await this.patience(ip, key))) return { error: "wait" };
		const player = this.one("SELECT * FROM players WHERE key = ? AND kind = 'account'", key);
		// Même calcul si le compte n'existe pas : le délai ne le révèle pas.
		const hash = await stretch(password, player?.salt ?? "aucun");
		if (!player || !same(hash, player.hash)) return this.missed(ip, key);
		this.entered(ip, key);
		// Relu après l'attente : un admin a pu enlever ce mot de passe entre-temps.
		if (this.one("SELECT hash FROM players WHERE key = ?", key)?.hash !== player.hash) return { error: "login" };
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
		return found ? { ...this.describe(found), uid: found.uid } : null;
	}
}
