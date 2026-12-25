// Relais de Hors-Piste (Cloudflare Workers + Durable Objects).
// Il ne connaît rien au jeu : il fait passer les messages entre les joueurs
// d'un même salon. Protocole décrit dans docs/ARCHITECTURE.md.
// tests/relay.gd parle le même protocole, pour les tests locaux.
import { DurableObject } from "cloudflare:workers";
import { Accounts } from "./accounts.js";

export { Accounts };

const MAX_PLAYERS = 4;
const MAX_MESSAGE = 32 * 1024;
const MAX_PER_SECOND = 250;
const SILENCE_MS = 20_000;

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		const match = url.pathname.match(/^\/room\/(\d{6})$/);
		const account = url.pathname === "/account";
		if (!match && !account) return new Response("Relais Hors-Piste : en marche.\n");
		if (request.headers.get("Upgrade") !== "websocket") {
			return new Response("WebSocket attendu", { status: 426 });
		}
		if (account) return env.ACCOUNTS.get(env.ACCOUNTS.idFromName("all")).fetch(request);
		return env.ROOMS.get(env.ROOMS.idFromName(match[1])).fetch(request);
	},
};

export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		this.rates = new Map();
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	players() {
		return this.ctx.getWebSockets().filter((ws) => ws.readyState === WebSocket.OPEN && ws.deserializeAttachment()?.id);
	}

	async fetch(request) {
		const params = new URL(request.url).searchParams;
		const { 0: client, 1: server } = new WebSocketPair();
		const ticket = params.get("ticket");
		// Pseudo et droits garantis par le serveur, jamais par le joueur.
		const who = ticket ? await this.env.ACCOUNTS.get(this.env.ACCOUNTS.idFromName("all")).redeem(ticket) : null;
		const name = who?.name ?? "";
		const admin = who?.admin ?? false;
		const players = this.players();
		const host = players.find((ws) => ws.deserializeAttachment().id === 1);
		const hosting = params.get("host") === "1";
		const version = (params.get("v") ?? "").slice(0, 40);
		let refusal = "";
		if (ticket && !who) refusal = "identity";
		else if (hosting) {
			if (players.length > 0) refusal = "taken";
		} else if (!host) refusal = "none";
		else if (host.deserializeAttachment().version !== version) refusal = "version";
		else if (host.deserializeAttachment().locked) refusal = "playing";
		else if (players.length >= MAX_PLAYERS) refusal = "full";
		else if (name && players.some((ws) => ws.deserializeAttachment().name === name)) refusal = "twin";
		if (refusal) {
			server.accept();
			server.close(4000, refusal);
			return new Response(null, { status: 101, webSocket: client });
		}
		const id = hosting ? 1 : 2 + (crypto.getRandomValues(new Uint32Array(1))[0] % 2_000_000_000);
		this.ctx.acceptWebSocket(server);
		server.serializeAttachment({ id, name, admin, version, locked: false, since: Date.now() });
		const others = players.map((ws) => ws.deserializeAttachment());
		server.send(JSON.stringify({ t: "hi", id, name, admin, peers: others.map((o) => o.id), who: others.map((o) => ({ id: o.id, name: o.name, admin: o.admin })) }));
		for (const ws of players) ws.send(JSON.stringify({ t: "join", id, name, admin }));
		await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
		return new Response(null, { status: 101, webSocket: client });
	}

	webSocketMessage(ws, message) {
		const me = ws.deserializeAttachment();
		if (!me?.id || this.tooFast(me.id)) return this.drop(ws);
		if (typeof message === "string") {
			// Seul l'hôte peut expulser, fermer ou rouvrir son salon.
			if (me.id === 1 && message.startsWith("kick:")) {
				const out = this.players().find((other) => other !== ws && other.deserializeAttachment().id === Number(message.slice(5)));
				if (out) this.drop(out);
			}
			if (me.id === 1 && (message === "lock" || message === "unlock")) {
				ws.serializeAttachment({ ...me, locked: message === "lock" });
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
		this.drop(ws);
	}

	webSocketError(ws) {
		this.drop(ws);
	}

	// Un téléphone qui perd le réseau ne prévient pas : on vérifie les « ping ».
	async alarm() {
		for (const ws of this.players()) {
			const last = this.ctx.getWebSocketAutoResponseTimestamp(ws)?.getTime() ?? ws.deserializeAttachment().since;
			if (Date.now() - last > SILENCE_MS) this.drop(ws);
		}
		if (this.players().length > 0) await this.ctx.storage.setAlarm(Date.now() + SILENCE_MS);
	}

	drop(ws) {
		const me = ws.deserializeAttachment();
		if (!me?.id) return;
		ws.serializeAttachment({ id: 0 });
		this.rates.delete(me.id);
		try {
			ws.close(1000, "bye");
		} catch {}
		for (const other of this.players()) {
			if (me.id === 1) {
				// Sans hôte, le salon ferme.
				other.serializeAttachment({ id: 0 });
				other.close(4001, "host");
			} else {
				other.send(JSON.stringify({ t: "leave", id: me.id }));
			}
		}
	}
}
