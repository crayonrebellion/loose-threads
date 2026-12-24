import { Room, type Peer } from "../room/room";
import type { ByeReason, ClientMessage, ServerMessage } from "../room/protocol";

export interface Connection {
  send(message: ClientMessage): void;
  /** The game calls this function on each frame. */
  update(): void;
  close(): void;
}

export interface Listener {
  message(m: ServerMessage): void;
  /** The connection is lost, and the browser tries to connect again. */
  lost(): void;
  ended(reason: ByeReason | "network"): void;
}

/** Runs the room in the browser. The game then needs no network. */
export class LocalConnection implements Connection {
  private readonly room = new Room(() => performance.now(), true);
  private readonly peer: Peer;

  constructor(name: string, listener: Listener) {
    this.peer = { send: (text) => listener.message(JSON.parse(text)), close: () => {} };
    this.send({ t: "join", name, token: "this-device" });
  }

  send(message: ClientMessage): void { this.room.receive(this.peer, JSON.stringify(message)); }
  update(): void { this.room.update(); }
  close(): void { this.room.disconnect(this.peer); }
}

const RETRY_LIMIT = 8;

/** Connects to a room on the server, and connects again after a network error. */
export class OnlineConnection implements Connection {
  private socket: WebSocket | null = null;
  private retries = 0;
  private closed = false;
  private pings: ReturnType<typeof setInterval>;

  constructor(private readonly code: string, private readonly name: () => string, private readonly listener: Listener) {
    this.pings = setInterval(() => this.send({ t: "ping", c: performance.now() }), 1000);
    this.open();
  }

  private open(): void {
    const socket = new WebSocket(`${location.origin.replace(/^http/, "ws")}/api/rooms/${this.code}/socket`);
    this.socket = socket;
    socket.onopen = () => {
      this.send({ t: "join", name: this.name(), token: token() });
      this.send({ t: "ping", c: performance.now() });
    };
    socket.onmessage = (event) => {
      const message = JSON.parse(event.data) as ServerMessage;
      if (message.t === "bye") { this.close(); this.listener.ended(message.reason); return; }
      if (message.t === "room") this.retries = 0;
      this.listener.message(message);
    };
    socket.onclose = () => {
      if (this.closed || this.socket !== socket) return;
      if (++this.retries > RETRY_LIMIT) { this.close(); this.listener.ended("network"); return; }
      this.listener.lost();
      setTimeout(() => { if (!this.closed) this.open(); }, Math.min(300 * 2 ** this.retries, 5000));
    };
  }

  send(message: ClientMessage): void {
    if (this.socket?.readyState === WebSocket.OPEN) this.socket.send(JSON.stringify(message));
  }

  update(): void {}

  close(): void {
    this.closed = true;
    clearInterval(this.pings);
    this.socket?.close();
  }
}

/** Identifies this browser window, so that a player gets the same seat again after a network error. */
function token(): string {
  const saved = sessionStorage.getItem("token");
  if (saved) return saved;
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  const made = [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  sessionStorage.setItem("token", made);
  return made;
}

export async function createRoom(): Promise<string> {
  const response = await fetch("/api/rooms", { method: "POST" });
  if (!response.ok) throw new Error(response.status === 429 ? "limit" : "server");
  return ((await response.json()) as { code: string }).code;
}
