import { afterEach, beforeEach, describe, expect, it } from "vitest";
import WebSocket from "ws";
import { createRelay, type Relay } from "../src/relay.js";

let relay: Relay;
const url = () => `ws://127.0.0.1:${relay.port()}`;

class Client {
  ws: WebSocket;
  inbox: any[] = [];
  waiters: Array<{ pred: (m: any) => boolean; resolve: (m: any) => void }> = [];
  constructor(u: string) {
    this.ws = new WebSocket(u);
    this.ws.on("message", (d) => {
      const m = JSON.parse(d.toString());
      const w = this.waiters.findIndex((x) => x.pred(m));
      if (w >= 0) this.waiters.splice(w, 1)[0].resolve(m);
      else this.inbox.push(m);
    });
  }
  open() {
    return new Promise<void>((r) => (this.ws.readyState === WebSocket.OPEN ? r() : this.ws.once("open", () => r())));
  }
  send(o: unknown) {
    this.ws.send(JSON.stringify(o));
  }
  next(op: string, timeout = 2000): Promise<any> {
    const i = this.inbox.findIndex((m) => m.op === op);
    if (i >= 0) return Promise.resolve(this.inbox.splice(i, 1)[0]);
    return new Promise((resolve, reject) => {
      const t = setTimeout(() => reject(new Error(`timeout waiting for ${op}`)), timeout);
      this.waiters.push({ pred: (m) => m.op === op, resolve: (m) => (clearTimeout(t), resolve(m)) });
    });
  }
  close() {
    this.ws.terminate();
  }
}

async function pair() {
  const a = new Client(url());
  await a.open();
  a.send({ op: "create", name: "Alice", v: 1 });
  const created = await a.next("created");
  const b = new Client(url());
  await b.open();
  b.send({ op: "join", code: created.code, name: "Bob", v: 1 });
  const joined = await b.next("joined");
  await a.next("peer_joined");
  return { a, b, code: created.code as string, tokenA: created.token as string, tokenB: joined.token as string };
}

beforeEach(async () => {
  relay = await createRelay({ port: 0, host: "127.0.0.1", resumeWindowSec: 1, createsPerMinute: 5, messagesPer10s: 50 });
});
afterEach(async () => {
  await relay.close();
});

describe("relay", () => {
  it("creates rooms with 4-char unambiguous codes", async () => {
    const a = new Client(url());
    await a.open();
    a.send({ op: "create", name: "A", v: 1 });
    const m = await a.next("created");
    expect(m.code).toMatch(/^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}$/);
    a.close();
  });

  it("pairs two players and relays messages both ways", async () => {
    const { a, b } = await pair();
    a.send({ op: "relay", msg: { t: "fire", x: 3, y: 4 } });
    expect((await b.next("msg")).msg).toEqual({ t: "fire", x: 3, y: 4 });
    b.send({ op: "relay", msg: { t: "result", hit: true } });
    expect((await a.next("msg")).msg).toEqual({ t: "result", hit: true });
    a.close();
    b.close();
  });

  it("rejects bad codes, full rooms and wrong versions", async () => {
    const { a, b, code } = await pair();
    const c = new Client(url());
    await c.open();
    c.send({ op: "join", code: "ZZZZ", name: "C", v: 1 });
    expect((await c.next("error")).reason).toMatch(/no game/);
    c.send({ op: "join", code, name: "C", v: 1 });
    expect((await c.next("error")).reason).toMatch(/full/);
    c.send({ op: "create", name: "C", v: 99 });
    expect((await c.next("error")).reason).toMatch(/version/);
    [a, b, c].forEach((x) => x.close());
  });

  it("buffers messages while a player is away and delivers on resume", async () => {
    const { a, b, code, tokenB } = await pair();
    b.close();
    await a.next("peer_left");
    a.send({ op: "relay", msg: { t: "fire", x: 1, y: 1 } });
    a.send({ op: "relay", msg: { t: "fire", x: 2, y: 2 } });
    const b2 = new Client(url());
    await b2.open();
    b2.send({ op: "resume", code, token: tokenB });
    await b2.next("resumed");
    expect((await b2.next("msg")).msg).toEqual({ t: "fire", x: 1, y: 1 });
    expect((await b2.next("msg")).msg).toEqual({ t: "fire", x: 2, y: 2 });
    await a.next("peer_resumed");
    a.close();
    b2.close();
  });

  it("closes the room if a dropped player does not return", async () => {
    const { a, b, code } = await pair();
    b.close();
    await a.next("peer_left");
    const gone = await a.next("peer_gone", 3000);
    expect(gone.reason).toMatch(/did not return/);
    expect(relay.rooms.has(code)).toBe(false);
    a.close();
  });

  it("rejects resume with a bad token", async () => {
    const { a, b, code } = await pair();
    const c = new Client(url());
    await c.open();
    c.send({ op: "resume", code, token: "nope" });
    expect((await c.next("error")).reason).toMatch(/invalid/);
    [a, b, c].forEach((x) => x.close());
  });

  it("rate limits room creation per IP", async () => {
    const errors: string[] = [];
    for (let i = 0; i < 7; i++) {
      const c = new Client(url());
      await c.open();
      c.send({ op: "create", name: "x", v: 1 });
      const m = await Promise.race([c.next("created"), c.next("error")]);
      if (m.op === "error") errors.push(m.reason);
      c.close();
    }
    expect(errors.length).toBe(2);
    expect(errors[0]).toMatch(/too many/);
  });

  it("rate limits message floods", async () => {
    const { a, b } = await pair();
    for (let i = 0; i < 60; i++) a.send({ op: "relay", msg: { t: "chat", i } });
    expect((await a.next("error")).reason).toMatch(/rate/);
    a.close();
    b.close();
  });

  it("leave notifies the peer and closes the room", async () => {
    const { a, b, code } = await pair();
    a.send({ op: "leave" });
    expect((await b.next("peer_gone")).reason).toBe("left");
    expect(relay.rooms.has(code)).toBe(false);
    b.close();
  });

  it("serves a health endpoint", async () => {
    const res = await fetch(`http://127.0.0.1:${relay.port()}/health`);
    expect((await res.json()).ok).toBe(true);
  });
});
