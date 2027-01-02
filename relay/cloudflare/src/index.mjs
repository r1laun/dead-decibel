import { DurableObject } from "cloudflare:workers";

const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const CALL_FREEZE_GRACE_MS = 25000;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/privacy") {
      return new Response(
        "DEAD DECIBEL — Microphone voice packets are relayed in RAM only and never written to disk.",
        { headers: { "content-type": "text/plain; charset=utf-8" } }
      );
    }
    const id = env.RELAY.idFromName("global");
    const stub = env.RELAY.get(id);
    return stub.fetch(request);
  },
};

export class DeadDecibelRelay extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS rooms (
        code TEXT PRIMARY KEY,
        host_id TEXT NOT NULL,
        is_public INTEGER NOT NULL,
        biome INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS members (
        room_code TEXT NOT NULL,
        player_id TEXT NOT NULL,
        callsign TEXT NOT NULL,
        frozen INTEGER NOT NULL DEFAULT 0,
        grace_until INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (room_code, player_id)
      );
    `);
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (request.headers.get("Upgrade")?.toLowerCase() === "websocket") {
      const pair = new WebSocketPair();
      const [client, server] = Object.values(pair);
      this.ctx.acceptWebSocket(server);
      server.serializeAttachment({ playerId: "", roomCode: "" });
      return new Response(null, { status: 101, webSocket: client });
    }

    if (url.pathname === "/health") {
      this._pruneOrphanRooms();
      const row = this.sql.exec("SELECT COUNT(*) AS cnt FROM rooms").one();
      return Response.json({
        status: "ok",
        service: "dead-decibel-relay",
        localOnly: false,
        active_rooms: Number(row?.cnt || 0),
      });
    }

    return new Response("DEAD DECIBEL // Co-op & Proximity Voice Relay Online\n", {
      headers: { "content-type": "text/plain; charset=utf-8" },
    });
  }

  _getAtt(ws) {
    return ws.deserializeAttachment() || { playerId: "", roomCode: "" };
  }

  _setAtt(ws, att) {
    ws.serializeAttachment({
      playerId: String(att.playerId || ""),
      roomCode: String(att.roomCode || ""),
    });
  }

  _send(ws, obj) {
    try {
      ws.send(JSON.stringify(obj));
    } catch {
      // Broken socket; webSocketClose/Error handles grace freeze
    }
  }

  _broadcastRoom(roomCode, obj, excludePlayerId = "") {
    const raw = JSON.stringify(obj);
    for (const ws of this.ctx.getWebSockets()) {
      const att = this._getAtt(ws);
      if (att.roomCode === roomCode && att.playerId && att.playerId !== excludePlayerId) {
        try {
          ws.send(raw);
        } catch {
          // Ignore closed socket
        }
      }
    }
  }

  _hasLiveSocket(roomCode, playerId, ignoreWs = null) {
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === ignoreWs) continue;
      const att = this._getAtt(ws);
      if (att.roomCode === roomCode && att.playerId === playerId) return true;
    }
    return false;
  }

  _getRoom(code) {
    const rows = this.sql.exec("SELECT code, host_id, is_public, biome FROM rooms WHERE code = ?", code).toArray();
    return rows.length > 0 ? rows[0] : null;
  }

  _getMembers(roomCode) {
    return this.sql
      .exec(
        "SELECT player_id, callsign, frozen, grace_until FROM members WHERE room_code = ?",
        roomCode
      )
      .toArray();
  }

  _serializeMembers(roomCode) {
    return this._getMembers(roomCode).map((m) => ({
      player_id: String(m.player_id),
      callsign: String(m.callsign),
      frozen: Boolean(m.frozen),
    }));
  }

  _generateRoomCode() {
    const existing = new Set(
      this.sql.exec("SELECT code FROM rooms").toArray().map((r) => String(r.code))
    );
    const buf = new Uint8Array(4);
    for (let attempt = 0; attempt < 100; attempt++) {
      crypto.getRandomValues(buf);
      let code = "";
      for (let i = 0; i < 4; i++) {
        code += CODE_CHARS[buf[i] % CODE_CHARS.length];
      }
      if (!existing.has(code)) return code;
    }
    return "E7" + Math.floor(10 + Math.random() * 89);
  }

  async _scheduleNextAlarm() {
    const row = this.sql
      .exec("SELECT MIN(grace_until) AS next_ts FROM members WHERE grace_until > 0")
      .one();
    const nextTs = Number(row?.next_ts || 0);
    if (nextTs > 0) {
      await this.ctx.storage.setAlarm(nextTs);
    }
  }

  _pruneOrphanRooms() {
    const now = Date.now();
    const liveKeys = new Set();
    for (const ws of this.ctx.getWebSockets()) {
      const att = this._getAtt(ws);
      if (att.roomCode && att.playerId) {
        liveKeys.add(`${att.roomCode}:${att.playerId}`);
      }
    }
    const allMembers = this.sql
      .exec("SELECT room_code, player_id, grace_until FROM members")
      .toArray();
    for (const m of allMembers) {
      const key = `${m.room_code}:${m.player_id}`;
      const grace = Number(m.grace_until || 0);
      if (!liveKeys.has(key) && (grace === 0 || grace <= now)) {
        this._removeMemberPermanently(String(m.room_code), String(m.player_id));
      }
    }
    this.sql.exec(
      "DELETE FROM rooms WHERE code NOT IN (SELECT DISTINCT room_code FROM members)"
    );
  }

  _removeMemberPermanently(roomCode, playerId) {
    const room = this._getRoom(roomCode);
    if (!room) return;
    const existing = this.sql
      .exec("SELECT player_id FROM members WHERE room_code = ? AND player_id = ?", roomCode, playerId)
      .toArray();
    if (existing.length === 0) return;

    this.sql.exec("DELETE FROM members WHERE room_code = ? AND player_id = ?", roomCode, playerId);
    const remaining = this._getMembers(roomCode);
    if (remaining.length === 0) {
      this.sql.exec("DELETE FROM rooms WHERE code = ?", roomCode);
      return;
    }

    this._broadcastRoom(roomCode, {
      t: "peer_left",
      player_id: playerId,
    });

    if (String(room.host_id) === playerId) {
      let nextHost = remaining.find((m) => !m.frozen) || remaining[0];
      if (nextHost) {
        this.sql.exec("UPDATE rooms SET host_id = ? WHERE code = ?", String(nextHost.player_id), roomCode);
        this._broadcastRoom(roomCode, {
          t: "host_migrated",
          host_id: String(nextHost.player_id),
          host_callsign: String(nextHost.callsign),
        });
      }
    }
  }

  async alarm() {
    const now = Date.now();
    const expired = this.sql
      .exec("SELECT room_code, player_id FROM members WHERE grace_until > 0 AND grace_until <= ?", now)
      .toArray();
    for (const row of expired) {
      if (!this._hasLiveSocket(String(row.room_code), String(row.player_id))) {
        this._removeMemberPermanently(String(row.room_code), String(row.player_id));
      }
    }
    await this._scheduleNextAlarm();
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== "string") return;
    let msg;
    try {
      msg = JSON.parse(message);
    } catch {
      return;
    }
    if (!msg || typeof msg !== "object") return;

    const att = this._getAtt(ws);
    const type = String(msg.t || "");
    const playerId = String(msg.player_id || att.playerId || "").trim().slice(0, 32);
    if (playerId && playerId !== att.playerId) {
      att.playerId = playerId;
      this._setAtt(ws, att);
    }

    // Ultra-fast RAM-only paths (ZERO SQLite I/O during gameplay & voice!)
    if (type === "ping") {
      this._send(ws, { t: "pong", ts: Date.now() });
      return;
    }
    if (type === "player_state") {
      if (!att.roomCode) return;
      this._broadcastRoom(
        att.roomCode,
        { t: "player_state", player_id: playerId, state: msg.state || {} },
        playerId
      );
      return;
    }
    if (type === "voice") {
      // Strictly RAM-only transit (never persisted to SQLite or disk)
      if (!att.roomCode) return;
      this._broadcastRoom(
        att.roomCode,
        {
          t: "voice",
          player_id: playerId,
          lvl: Number(msg.lvl || 0.5),
          b64: String(msg.b64 || ""),
        },
        playerId
      );
      return;
    }
    if (type === "game_event") {
      if (!att.roomCode) return;
      const ev = String(msg.ev || "");
      const data = msg.data && typeof msg.data === "object" ? msg.data : {};
      if (ev === "call_freeze" && playerId) {
        this.sql.exec(
          "UPDATE members SET frozen = ? WHERE room_code = ? AND player_id = ?",
          data.frozen ? 1 : 0,
          att.roomCode,
          playerId
        );
      }
      this._broadcastRoom(
        att.roomCode,
        { t: "game_event", player_id: playerId, ev, data },
        playerId
      );
      return;
    }

    // Room lifecycle paths (SQLite-backed so rooms survive hibernation cleanly)
    switch (type) {
      case "list_rooms": {
        this._pruneOrphanRooms();
        const rows = this.sql
          .exec(`
            SELECT r.code, r.host_id, r.biome,
                   COALESCE(h.callsign, 'BRIGADE') AS host_name,
                   (SELECT COUNT(*) FROM members m WHERE m.room_code = r.code) AS cnt
            FROM rooms r
            LEFT JOIN members h ON h.room_code = r.code AND h.player_id = r.host_id
            WHERE r.is_public = 1
          `)
          .toArray();
        const openRooms = [];
        for (const r of rows) {
          const code = String(r.code);
          const cnt = Number(r.cnt || 0);
          if (cnt > 0 && cnt < 4 && this._hasLiveSocket(code, String(r.host_id))) {
            openRooms.push({
              code,
              host: String(r.host_name),
              count: cnt,
              max: 4,
              biome: Number(r.biome || 1),
            });
          }
        }
        this._send(ws, { t: "rooms_list", rooms: openRooms });
        break;
      }

      case "create_room": {
        if (!playerId) return;
        this._pruneOrphanRooms();
        if (att.roomCode) {
          this._removeMemberPermanently(att.roomCode, playerId);
        }
        const requested = String(msg.code || "").trim().toUpperCase();
        const code =
          /^[A-Z0-9]{4}$/.test(requested) && !this._getRoom(requested)
            ? requested
            : this._generateRoomCode();
        const callsign = String(msg.callsign || "LISTENER").slice(0, 16);
        const isPublic = msg.public !== false ? 1 : 0;
        const biome = Number(msg.biome || 1);
        this.sql.exec(
          "INSERT INTO rooms (code, host_id, is_public, biome) VALUES (?, ?, ?, ?)",
          code,
          playerId,
          isPublic,
          biome
        );
        this.sql.exec(
          "INSERT OR REPLACE INTO members (room_code, player_id, callsign, frozen, grace_until) VALUES (?, ?, ?, 0, 0)",
          code,
          playerId,
          callsign
        );
        att.roomCode = code;
        this._setAtt(ws, att);
        this._send(ws, {
          t: "room_joined",
          code,
          host_id: playerId,
          members: this._serializeMembers(code),
        });
        break;
      }

      case "join_room":
      case "rejoin_room": {
        if (!playerId) return;
        this._pruneOrphanRooms();
        const code = String(msg.code || "").trim().toUpperCase();
        const room = this._getRoom(code);
        if (!room) {
          this._send(ws, { t: "error", reason: "ROOM_NOT_FOUND" });
          return;
        }
        if (att.roomCode && att.roomCode !== code) {
          this._removeMemberPermanently(att.roomCode, playerId);
        }
        const members = this._getMembers(code);
        const existing = members.find((m) => String(m.player_id) === playerId);
        if (!existing && members.length >= 4) {
          this._send(ws, { t: "error", reason: "ROOM_FULL" });
          return;
        }
        const callsign = String(msg.callsign || (existing ? existing.callsign : "LISTENER")).slice(0, 16);
        if (existing) {
          this.sql.exec(
            "UPDATE members SET callsign = ?, frozen = 0, grace_until = 0 WHERE room_code = ? AND player_id = ?",
            callsign,
            code,
            playerId
          );
          this._broadcastRoom(code, { t: "peer_frozen", player_id: playerId, frozen: false }, playerId);
        } else {
          this.sql.exec(
            "INSERT INTO members (room_code, player_id, callsign, frozen, grace_until) VALUES (?, ?, ?, 0, 0)",
            code,
            playerId,
            callsign
          );
          this._broadcastRoom(code, { t: "peer_joined", player_id: playerId, callsign }, playerId);
        }
        att.roomCode = code;
        this._setAtt(ws, att);
        this._send(ws, {
          t: "room_joined",
          code,
          host_id: String(room.host_id),
          members: this._serializeMembers(code),
        });
        break;
      }

      case "leave_room": {
        if (att.roomCode && playerId) {
          this._removeMemberPermanently(att.roomCode, playerId);
        }
        att.roomCode = "";
        this._setAtt(ws, att);
        break;
      }
    }
  }

  async _handleDisconnect(ws) {
    const att = this._getAtt(ws);
    if (!att.roomCode || !att.playerId) return;
    if (this._hasLiveSocket(att.roomCode, att.playerId, ws)) return;

    const existing = this.sql
      .exec(
        "SELECT player_id FROM members WHERE room_code = ? AND player_id = ?",
        att.roomCode,
        att.playerId
      )
      .toArray();
    if (existing.length === 0) return;

    const graceUntil = Date.now() + CALL_FREEZE_GRACE_MS;
    this.sql.exec(
      "UPDATE members SET frozen = 1, grace_until = ? WHERE room_code = ? AND player_id = ?",
      graceUntil,
      att.roomCode,
      att.playerId
    );
    this._broadcastRoom(
      att.roomCode,
      { t: "peer_frozen", player_id: att.playerId, frozen: true },
      att.playerId
    );
    await this._scheduleNextAlarm();
  }

  async webSocketClose(ws) {
    await this._handleDisconnect(ws);
  }

  async webSocketError(ws) {
    await this._handleDisconnect(ws);
  }
}
