import { DurableObject } from "cloudflare:workers";
import { CODE_LENGTH, CODE_LETTERS, CODE_PATTERN, type ByeReason } from "../room/protocol";
import { Room, type Peer } from "../room/room";
import { TICK_RATE } from "../rules/needle";

interface Env {
  ROOMS: DurableObjectNamespace<GameRoom>;
  NEW_ROOMS: RateLimit;
}

/** Holds one room in memory. Cloudflare starts one object for each room code. */
export class GameRoom extends DurableObject<Env> {
  private room: Room | null = null;
  /** The planned time of the next loop. */
  private next = 0;
  private timer: ReturnType<typeof setTimeout> | null = null;

  /** Returns false if a room with this code exists already. */
  create(): boolean {
    if (this.room) return false;
    this.room = new Room(() => Date.now());
    this.loop();
    return true;
  }

  override fetch(): Response {
    const { 0: browser, 1: server } = new WebSocketPair();
    server.accept();
    const room = this.room;
    if (!room) {
      server.send(JSON.stringify({ t: "bye", reason: "missing" satisfies ByeReason }));
      server.close(1000);
      return new Response(null, { status: 101, webSocket: browser });
    }
    const peer: Peer = { send: (text) => server.send(text), close: () => server.close(1000) };
    server.addEventListener("message", (event) => {
      const wasBusy = room.busy;
      room.receive(peer, event.data);
      // The lobby loop is slow, so a new match must not wait for it.
      if (room.busy && !wasBusy) this.loop();
    });
    server.addEventListener("close", () => { room.disconnect(peer); server.close(1000); });
    server.addEventListener("error", () => room.disconnect(peer));
    return new Response(null, { status: 101, webSocket: browser });
  }

  private loop(): void {
    clearTimeout(this.timer);
    const room = this.room;
    if (!room) return;
    room.update();
    if (room.expired) {
      room.closeAll();
      this.room = null;
      return;
    }
    // A timer always comes a little late. The next time depends on the plan, so the delays do not add up.
    const now = Date.now(), pause = room.busy ? 1000 / TICK_RATE : 250;
    this.next = Math.max(this.next + pause, now + 1);
    if (this.next > now + pause) this.next = now + pause;
    this.timer = setTimeout(() => this.loop(), this.next - now);
  }
}

function newCode(): string {
  const bytes = crypto.getRandomValues(new Uint32Array(CODE_LENGTH));
  return [...bytes].map((b) => CODE_LETTERS[b % CODE_LETTERS.length]).join("");
}

export default {
  async fetch(request, env): Promise<Response> {
    const path = new URL(request.url).pathname;
    if (path === "/api/rooms" && request.method === "POST") {
      const { success } = await env.NEW_ROOMS.limit({ key: request.headers.get("cf-connecting-ip") ?? "local" });
      if (!success) return Response.json({ error: "limit" }, { status: 429 });
      for (let attempt = 0; attempt < 5; attempt++) {
        const code = newCode();
        if (await env.ROOMS.getByName(code).create()) return Response.json({ code });
      }
      return Response.json({ error: "busy" }, { status: 503 });
    }
    const code = /^\/api\/rooms\/([^/]+)\/socket$/.exec(path)?.[1];
    if (code && CODE_PATTERN.test(code)) {
      if (request.headers.get("upgrade") !== "websocket") return new Response("This address needs a WebSocket.", { status: 426 });
      return env.ROOMS.getByName(code).fetch(request);
    }
    return new Response("Not found", { status: 404 });
  },
} satisfies ExportedHandler<Env>;
