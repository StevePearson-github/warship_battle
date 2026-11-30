/**
 * Warship Battle relay: two-player rooms joined by a short code. The relay never
 * sees fleet layouts in the clear (clients commit to a hash and reveal at the end),
 * it only forwards opaque game messages between the two seats of a room.
 *
 * Wire protocol (JSON text frames), client -> server:
 *   {op:"create", name, v}            -> {op:"created", code, token}
 *   {op:"join", code, name, v}        -> {op:"joined", code, token, peer}; host gets {op:"peer_joined", peer}
 *   {op:"resume", code, token}        -> {op:"resumed"}; peer gets {op:"peer_resumed"}
 *   {op:"relay", msg}                 -> peer gets {op:"msg", msg}  (buffered while peer is away)
 *   {op:"leave"}                      -> peer gets {op:"peer_gone"}
 *   {op:"ping"}                       -> {op:"pong"}
 * server -> client extras: {op:"peer_left"} (dropped, may resume), {op:"peer_gone"}, {op:"error", reason}
 */
import { randomBytes } from "node:crypto";
import { createServer, type IncomingMessage, type Server } from "node:http";
import { WebSocketServer, WebSocket, type RawData } from "ws";

export const PROTOCOL_VERSION = 1;
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

export interface RelayOptions {
  port?: number;
  host?: string;
  /** Seconds a dropped player may take to resume before the room closes. */
  resumeWindowSec?: number;
  /** Seconds an untouched room lives. */
  roomTtlSec?: number;
  maxRooms?: number;
  /** Room creations allowed per IP per minute. */
  createsPerMinute?: number;
  /** Messages allowed per connection per 10 s window. */
  messagesPer10s?: number;
  maxMessageBytes?: number;
  maxBuffered?: number;
  log?: (...args: unknown[]) => void;
}

interface Seat {
  name: string;
  token: string;
  ws: WebSocket | null;
  buffer: string[];
  droppedAt: number;
}

interface Room {
  code: string;
  seats: [Seat, Seat | null];
  created: number;
  touched: number;
  graceTimer?: NodeJS.Timeout;
}

interface ConnState {
  ip: string;
  room?: Room;
  seat?: 0 | 1;
  windowStart: number;
  windowCount: number;
}

export interface Relay {
  server: Server;
  wss: WebSocketServer;
  rooms: Map<string, Room>;
  port: () => number;
  close: () => Promise<void>;
}

export function createRelay(opts: RelayOptions = {}): Promise<Relay> {
  const o = {
    port: 8787,
    host: "0.0.0.0",
    resumeWindowSec: 60,
    roomTtlSec: 3 * 3600,
    maxRooms: 5000,
    createsPerMinute: 20,
    messagesPer10s: 200,
    maxMessageBytes: 16 * 1024,
    maxBuffered: 200,
    log: () => {},
    ...opts,
  };
  const rooms = new Map<string, Room>();
  const createsByIp = new Map<string, number[]>();

  const server = createServer((req, res) => {
    if (req.url === "/health") {
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify({ ok: true, rooms: rooms.size, v: PROTOCOL_VERSION }));
      return;
    }
    res.writeHead(404);
    res.end();
  });
  const wss = new WebSocketServer({ server, maxPayload: o.maxMessageBytes });

  const send = (ws: WebSocket | null, obj: unknown) => {
    if (ws && ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(obj));
  };

  const newCode = (): string => {
    for (let attempt = 0; attempt < 50; attempt++) {
      const bytes = randomBytes(4);
      let code = "";
      for (const b of bytes) code += CODE_ALPHABET[b % CODE_ALPHABET.length];
      if (!rooms.has(code)) return code;
    }
    throw new Error("code space exhausted");
  };

  const token = () => randomBytes(18).toString("base64url");

  const closeRoom = (room: Room, reason: string) => {
    if (!rooms.has(room.code)) return;
    rooms.delete(room.code);
    if (room.graceTimer) clearTimeout(room.graceTimer);
    for (const s of room.seats) {
      if (s?.ws) {
        send(s.ws, { op: "peer_gone", reason });
      }
    }
    o.log("room closed", room.code, reason);
  };

  const other = (room: Room, seat: 0 | 1): Seat | null => room.seats[seat === 0 ? 1 : 0];

  const allowCreate = (ip: string): boolean => {
    const now = Date.now();
    const list = (createsByIp.get(ip) ?? []).filter((t) => now - t < 60_000);
    if (list.length >= o.createsPerMinute) {
      createsByIp.set(ip, list);
      return false;
    }
    list.push(now);
    createsByIp.set(ip, list);
    return true;
  };

  const sweep = setInterval(() => {
    const now = Date.now();
    for (const room of rooms.values()) {
      if (now - room.touched > o.roomTtlSec * 1000) closeRoom(room, "expired");
    }
    for (const [ip, list] of createsByIp) {
      if (list.every((t) => now - t > 60_000)) createsByIp.delete(ip);
    }
  }, 30_000);
  sweep.unref();

  wss.on("connection", (ws: WebSocket, req: IncomingMessage) => {
    const fwd = req.headers["x-forwarded-for"];
    const ip = (typeof fwd === "string" ? fwd.split(",")[0].trim() : "") || req.socket.remoteAddress || "?";
    const st: ConnState = { ip, windowStart: Date.now(), windowCount: 0 };
    let alive = true;
    ws.on("pong", () => (alive = true));
    const hb = setInterval(() => {
      if (!alive) {
        ws.terminate();
        return;
      }
      alive = false;
      ws.ping();
    }, 20_000);

    ws.on("message", (raw: RawData) => {
      const now = Date.now();
      if (now - st.windowStart > 10_000) {
        st.windowStart = now;
        st.windowCount = 0;
      }
      if (++st.windowCount > o.messagesPer10s) {
        send(ws, { op: "error", reason: "rate limited" });
        ws.close(1008, "rate limited");
        return;
      }
      let m: any;
      try {
        m = JSON.parse(raw.toString());
      } catch {
        send(ws, { op: "error", reason: "bad json" });
        return;
      }
      if (typeof m !== "object" || m === null) return;
      const name = typeof m.name === "string" ? m.name.slice(0, 24) : "Player";
      switch (m.op) {
        case "ping":
          send(ws, { op: "pong" });
          return;
        case "create": {
          if (st.room) return send(ws, { op: "error", reason: "already in a room" });
          if (m.v !== PROTOCOL_VERSION) return send(ws, { op: "error", reason: "incompatible game version" });
          if (rooms.size >= o.maxRooms) return send(ws, { op: "error", reason: "server full" });
          if (!allowCreate(ip)) return send(ws, { op: "error", reason: "too many rooms created, slow down" });
          const room: Room = {
            code: newCode(),
            seats: [{ name, token: token(), ws, buffer: [], droppedAt: 0 }, null],
            created: now,
            touched: now,
          };
          rooms.set(room.code, room);
          st.room = room;
          st.seat = 0;
          o.log("room created", room.code);
          return send(ws, { op: "created", code: room.code, token: room.seats[0].token });
        }
        case "join": {
          if (st.room) return send(ws, { op: "error", reason: "already in a room" });
          if (m.v !== PROTOCOL_VERSION) return send(ws, { op: "error", reason: "incompatible game version" });
          const code = typeof m.code === "string" ? m.code.trim().toUpperCase() : "";
          const room = rooms.get(code);
          if (!room) return send(ws, { op: "error", reason: "no game with that code" });
          if (room.seats[1]) return send(ws, { op: "error", reason: "that game is full" });
          room.seats[1] = { name, token: token(), ws, buffer: [], droppedAt: 0 };
          room.touched = now;
          st.room = room;
          st.seat = 1;
          send(ws, { op: "joined", code, token: room.seats[1].token, peer: room.seats[0].name });
          send(room.seats[0].ws, { op: "peer_joined", peer: name });
          return;
        }
        case "resume": {
          const room = rooms.get(String(m.code ?? "").toUpperCase());
          if (!room) return send(ws, { op: "error", reason: "game no longer exists" });
          const idx = room.seats.findIndex((s) => s?.token === m.token);
          if (idx < 0) return send(ws, { op: "error", reason: "invalid session" });
          const seat = room.seats[idx]!;
          if (seat.ws && seat.ws !== ws) seat.ws.terminate();
          seat.ws = ws;
          seat.droppedAt = 0;
          st.room = room;
          st.seat = idx as 0 | 1;
          room.touched = now;
          if (room.graceTimer) {
            clearTimeout(room.graceTimer);
            room.graceTimer = undefined;
          }
          send(ws, { op: "resumed" });
          for (const b of seat.buffer) ws.send(b);
          seat.buffer = [];
          send(other(room, st.seat)?.ws ?? null, { op: "peer_resumed" });
          return;
        }
        case "relay": {
          const room = st.room;
          if (!room || st.seat === undefined) return send(ws, { op: "error", reason: "not in a room" });
          room.touched = now;
          const peer = other(room, st.seat);
          if (!peer) return; // nobody to receive yet; client keeps its own outbox before peer joins
          const frame = JSON.stringify({ op: "msg", msg: m.msg });
          if (peer.ws && peer.ws.readyState === WebSocket.OPEN) peer.ws.send(frame);
          else if (peer.buffer.length < o.maxBuffered) peer.buffer.push(frame);
          return;
        }
        case "leave": {
          const room = st.room;
          if (room) {
            st.room = undefined;
            closeRoom(room, "left");
          }
          ws.close(1000, "bye");
          return;
        }
        default:
          send(ws, { op: "error", reason: "unknown op" });
      }
    });

    ws.on("close", () => {
      clearInterval(hb);
      const room = st.room;
      if (!room || st.seat === undefined || !rooms.has(room.code)) return;
      const seat = room.seats[st.seat];
      if (!seat || seat.ws !== ws) return; // already replaced by a resume
      seat.ws = null;
      seat.droppedAt = Date.now();
      const peer = other(room, st.seat);
      if (!peer) {
        // Host left an unjoined room: allow a resume, then drop.
        room.graceTimer = setTimeout(() => closeRoom(room, "host left"), o.resumeWindowSec * 1000);
        return;
      }
      send(peer.ws, { op: "peer_left" });
      if (room.graceTimer) clearTimeout(room.graceTimer);
      room.graceTimer = setTimeout(() => closeRoom(room, "opponent did not return"), o.resumeWindowSec * 1000);
    });
  });

  return new Promise((resolve) => {
    server.listen(o.port, o.host, () => {
      resolve({
        server,
        wss,
        rooms,
        port: () => (server.address() as { port: number }).port,
        close: () =>
          new Promise<void>((r) => {
            clearInterval(sweep);
            for (const room of rooms.values()) if (room.graceTimer) clearTimeout(room.graceTimer);
            for (const c of wss.clients) c.terminate();
            wss.close(() => server.close(() => r()));
          }),
      });
    });
  });
}
