import "@fontsource-variable/nunito-sans/wght.css";
import "@fontsource-variable/rokkitt/wght.css";
import "./style.css";
import { ALL_NOTIONS, info, type Audience, type Notion } from "../rules/notions";
import type { Level } from "../rules/bot";
import {
  cleanName, CODE_LENGTH, CODE_PATTERN, LEVELS, NAME_LIMIT, SEATS, TARGETS, type ByeReason, type ClientMessage, type Options, type RoomMessage, type SeatState,
} from "../room/protocol";
import { NAME, TAGLINE } from "./brand";
import { createRoom, LocalConnection, OnlineConnection, type Connection, type Listener } from "./connection";
import { h, replace } from "./dom";
import { Game } from "./game";
import { iconPath } from "./icons";
import { AUDIENCE_COLORS, css, DYES } from "./look";
import { Renderer } from "./renderer";
import { loadSettings, saveSettings, type Key } from "./settings";
import { Sound, TRACKS } from "./sound";

type Mode = "home" | "solo" | "online";
type Overlay = "guide" | "music" | "leave" | null;

const $ = (id: string) => document.getElementById(id)!;
const app = $("app"), hud = $("hud"), live = $("live");
const settings = loadSettings();
const sound = new Sound();
const renderer = new Renderer($("cloth") as HTMLCanvasElement);
const touch = matchMedia("(pointer: coarse)").matches;

let mode: Mode = "home";
let connection: Connection;
let game: Game;
let code = "";
let invite = "";
let overlay: Overlay = null;
let notice = "";
let lost = false;
let busy = false;
let copied = false;
let capture: { player: number; side: 0 | 1 } | null = null;
const pressed = new Set<string>();

sound.track = settings.track;
sound.effectsOn = settings.sound;

// Rooms

function connect(next: Mode, make: (listener: Listener) => Connection): void {
  connection?.close();
  mode = next;
  lost = false;
  overlay = null;
  capture = null;
  const solo = next !== "online";
  // An old connection can still send a message, so each listener checks that it is the present one.
  const current = (game = new Game((m) => connection.send(m), {
    event(event, seat, removed) {
      renderer.event(event, seat, removed);
      if (mode !== "home") sound.event(event);
    },
    threads: (added) => renderer.add(added),
    redraw: () => { renderer.redraw(); renderer.resetButtons(); },
  }, solo));
  renderer.show(game);
  connection = make({
    message(m) {
      if (game !== current) return;
      const before = game.room;
      const wasPlaying = Boolean(before && before.phase !== "lobby");
      game.receive(m, performance.now());
      if (m.t !== "room") return;
      lost = false;
      changed(before, m);
      if (wasPlaying !== (m.phase !== "lobby")) layoutCloth();
      render();
    },
    lost() { if (game === current) { lost = true; render(); } },
    ended(reason) { if (game === current) { notice = REASONS[reason]; goHome(); } },
  });
}

const REASONS: Record<ByeReason | "network", string> = {
  full: "This room is full.",
  closed: "The room is closed, because nobody used it.",
  flood: "The server closed the connection, because the browser sent too much data.",
  missing: "This room does not exist now. Ask for a new link, or create a room.",
  moved: "You opened this room in a different tab.",
  network: "The connection to the room is lost. Check your network, and join again.",
};

/** Runs a match of bots behind the menu. */
function goHome(): void {
  history.replaceState(null, "", invite ? `/r/${invite}` : "/");
  connect("home", (listener) => {
    const local = new LocalConnection("", listener);
    return local;
  });
  const order = [0, 1, 2, 3, 4, 5].sort(() => Math.random() - 0.5).slice(0, 5);
  connection.send({ t: "leaveSeat", s: 0 });
  for (const s of order) connection.send({ t: "bot", s, on: true });
  connection.send({ t: "options", options: { fancy: true, target: 10, level: "hard" } });
  connection.send({ t: "start" });
  sound.intensity = 0.5;
  layoutCloth();
  render();
}

function playSolo(): void {
  notice = "";
  connect("solo", (listener) => new LocalConnection(settings.name, listener));
  connection.send({ t: "options", options: settings.options });
  connection.send({ t: "bot", s: 1, on: true });
  connection.send({ t: "bot", s: 2, on: true });
  layoutCloth();
}

async function create(): Promise<void> {
  if (busy) return;
  busy = true;
  notice = "";
  render();
  try {
    const made = await createRoom();
    joinRoom(made);
    ownsRoom = true;
  } catch (error) {
    notice = error instanceof Error && error.message === "limit"
      ? "You made many rooms in a short time. Wait one minute, and try again."
      : "The room server does not answer. You can still play on this device.";
  }
  busy = false;
  render();
}

/** True until this browser sends its saved options to the new room. */
let ownsRoom = false;

function joinRoom(next: string): void {
  code = next;
  invite = "";
  notice = "";
  history.replaceState(null, "", `/r/${code}`);
  connect("online", (listener) => new OnlineConnection(code, () => settings.name, listener));
  layoutCloth();
  render();
}

/** Reacts to a new state of the room with sounds and a text for screen readers. */
function changed(before: RoomMessage | null, now: RoomMessage): void {
  if (ownsRoom && now.host && mode === "online") {
    ownsRoom = false;
    connection.send({ t: "options", options: settings.options });
  }
  if (mode === "home") {
    if (now.phase === "matchOver") queueMicrotask(() => connection.send({ t: "lobby" }));
    if (now.phase === "lobby" && before && before.phase !== "lobby") queueMicrotask(() => connection.send({ t: "start" }));
    return;
  }
  if (before?.phase === now.phase) return;
  if (now.phase !== "lobby") capture = null;
  sound.intensity = now.phase === "playing" ? 1 : 0.55;
  const winner = now.winner === null ? null : nameOf(now, now.winner);
  if (now.phase === "playing") sound.play("start");
  if (now.phase === "roundOver") { sound.play("point"); live.textContent = winner ? `${winner} wins the round.` : "Nobody wins the round."; }
  if (now.phase === "matchOver" && now.winner !== null) {
    sound.play("victory");
    renderer.celebrate(DYES[now.winner]!.rgb);
    live.textContent = `${winner} wins the match.`;
  }
}

const nameOf = (room: RoomMessage, seat: number) => room.seats[seat]?.name || DYES[seat]!.name;

// Input

function steer(): void {
  const room = game.room;
  if (!room || mode === "home") return;
  room.mine.forEach((seat, player) => {
    const keys = settings.keys[player]!;
    const left = pressed.has(keys[0].code) || (player === 0 && pressed.has("touch-left"));
    const right = pressed.has(keys[1].code) || (player === 0 && pressed.has("touch-right"));
    game.steer(seat, left === right ? 0 : left ? -1 : 1);
  });
}

const RESERVED = new Set(["Space", "Escape", "Enter", "NumpadEnter", "Tab", "KeyP"]);

function bindKey(event: KeyboardEvent): void {
  const slot = capture!;
  if (event.code === "Escape") { capture = null; return; }
  if (RESERVED.has(event.code)) { notice = "The game uses that key. Press a different key."; return; }
  const players = game.room?.mine.length ?? 1;
  const taken = settings.keys.slice(0, players).some((pair, i) => pair.some((k, side) => k.code === event.code && !(i === slot.player && side === slot.side)));
  if (taken) { notice = "A player on this keyboard already uses that key. Press a different key."; return; }
  const ARROWS: Record<string, string> = { ArrowLeft: "←", ArrowRight: "→", ArrowUp: "↑", ArrowDown: "↓" };
  const label = ARROWS[event.code] ?? (event.key.length === 1 ? event.key.toUpperCase() : event.code.replace(/(Left|Right)$/, ""));
  settings.keys = settings.keys.map((p) => [...p] as typeof p);
  settings.keys[slot.player]![slot.side] = { code: event.code, label };
  saveSettings(settings);
  notice = "";
  sound.play("tap");
  // After the left key, the game asks for the right key.
  capture = slot.side === 0 ? { player: slot.player, side: 1 } : null;
}

addEventListener("keydown", (event) => {
  sound.unlock();
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  if (capture) { event.preventDefault(); bindKey(event); render(); return; }
  const target = event.target as HTMLElement;
  if (target instanceof HTMLInputElement) return;
  const room = game.room, playing = mode !== "home" && room !== null && room.phase !== "lobby";
  if (event.code === "Escape") { escape(); return; }
  if (!playing) {
    if (event.code === "Space" && mode !== "home" && !overlay && !(target instanceof HTMLButtonElement) && !event.repeat) { event.preventDefault(); start(); }
    return;
  }
  const isSteering = settings.keys.slice(0, room.mine.length).some((p) => p.some((k) => k.code === event.code));
  if (isSteering || event.code === "Space") event.preventDefault();
  if (event.repeat) return;
  if (isSteering) { pressed.add(event.code); steer(); return; }
  if (event.code === "Space" && room.phase === "matchOver" && room.host) connection.send({ t: "lobby" });
  else if ((event.code === "Space" || event.code === "KeyP") && mode === "solo") pause(!room.paused);
});
addEventListener("keyup", (event) => { if (pressed.delete(event.code)) steer(); });
addEventListener("blur", () => { pressed.clear(); steer(); if (mode === "solo" && game.room?.phase === "playing") pause(true); });
addEventListener("pointerdown", () => sound.unlock(), { capture: true });
document.addEventListener("visibilitychange", () => sound.hidden(document.hidden));

const fingers = new Map<number, string>();
function touchSteer(event: PointerEvent): void {
  if (event.pointerType === "mouse") return;
  event.preventDefault();
  if (event.type === "pointerdown") fingers.set(event.pointerId, event.clientX < innerWidth / 2 ? "touch-left" : "touch-right");
  else fingers.delete(event.pointerId);
  for (const side of ["touch-left", "touch-right"]) if ([...fingers.values()].includes(side)) pressed.add(side); else pressed.delete(side);
  steer();
}
for (const type of ["pointerdown", "pointerup", "pointercancel"] as const) $("cloth").addEventListener(type, touchSteer);
$("cloth").addEventListener("contextmenu", (e) => e.preventDefault());

function escape(): void {
  const room = game.room;
  if (overlay) overlay = null;
  else if (mode === "online") overlay = "leave";
  else if (mode === "solo" && room?.phase === "lobby") goHome();
  else if (mode === "solo" && (room?.paused || room?.phase === "matchOver")) connection.send({ t: "lobby" });
  else if (mode === "solo") pause(true);
  render();
}

function pause(on: boolean): void {
  connection.send({ t: "pause", on });
  sound.intensity = on ? 0.3 : 1;
}

function start(): void {
  const room = game.room;
  if (!room?.host) return;
  if (room.seats.filter(Boolean).length < 2) {
    notice = mode === "online" ? "Wait for a friend, or add a bot." : "Add a second player or a bot.";
    render();
    return;
  }
  notice = "";
  send({ t: "start" });
}

function send(m: ClientMessage): void { connection.send(m); }

function leave(): void {
  invite = "";
  notice = "";
  goHome();
}

// Interface

let queued = false;
function render(): void {
  if (queued) return;
  queued = true;
  requestAnimationFrame(() => { queued = false; draw(); });
}

function draw(): void {
  const room = game.room;
  const playing = mode !== "home" && room !== null && room.phase !== "lobby";
  document.body.classList.toggle("playing", playing);
  const screen = mode === "home" ? home() : !room ? waiting() : playing ? matchScreen(room) : lobby(room);
  replace(app, screen, overlay && overlayView(room));
}

function layoutCloth(): void {
  renderer.backdrop = mode === "home" || !game.room || game.room.phase === "lobby";
  hudSignature = "";
  drawHud();
  renderer.strip = renderer.backdrop ? 0 : hud.offsetHeight;
  renderer.resize();
}
new ResizeObserver(() => { if (!renderer.backdrop) { renderer.strip = hud.offsetHeight; renderer.resize(); } }).observe(hud);

const button = (label: string, action: () => void, kind = "", props: Record<string, unknown> = {}) =>
  h("button", { type: "button", class: kind, key: `b-${label}`, onclick: () => { sound.play("tap"); action(); }, ...props }, label);

function spool(color: string, size = 40): HTMLElement {
  return h("svg", { viewBox: "0 0 40 44", width: size, height: size * 1.1, "aria-hidden": "true" },
    h("rect", { x: 8, y: 8, width: 24, height: 28, fill: color }),
    ...[0, 1, 2, 3, 4].map((i) => h("path", { d: `M8 ${14 + i * 5}l24 -4`, stroke: "rgb(0 0 0 / .28)", "stroke-width": 1.4 })),
    h("rect", { x: 3, y: 2, width: 34, height: 7, rx: 2.5, fill: "#d0a06c" }),
    h("rect", { x: 3, y: 35, width: 34, height: 7, rx: 2.5, fill: "#b98350" }));
}

function title(): HTMLElement {
  const [first = "", ...rest] = NAME.split(" ");
  const line = (text: string, y: number, size: number, color: string) => {
    const shared = { x: 6, y, "font-size": size };
    return [
      // The fill comes last, because it hides the lines where the parts of a letter overlap.
      h("text", { ...shared, stroke: "#070a16", "stroke-width": 13 }, text),
      h("text", { ...shared, stroke: "#fff4dc", "stroke-width": 5, "stroke-dasharray": "7 5" }, text),
      h("text", { ...shared, fill: color }, text),
    ];
  };
  return h("h1", { "aria-label": NAME },
    h("svg", { viewBox: "0 0 440 232", "aria-hidden": "true" }, ...line(first, 112, 150, css(DYES[0]!.rgb)), ...line(rest.join(" "), 208, 116, css(DYES[1]!.rgb))));
}

function nameField(): HTMLElement {
  return h("label", { class: "field" }, "Your name",
    h("input", {
      key: "name", value: settings.name, maxlength: NAME_LIMIT, placeholder: "Write a name", autocomplete: "nickname", spellcheck: "false", enterkeyhint: "go",
      oninput: (e: Event) => { settings.name = cleanName((e.target as HTMLInputElement).value); saveSettings(settings); },
      onkeydown: (e: KeyboardEvent) => { if (e.key === "Enter") { if (invite) joinRoom(invite); else void create(); } },
    }));
}

function home(): HTMLElement {
  const join = () => {
    const typed = (app.querySelector<HTMLInputElement>('[data-key="code"]')?.value ?? "").trim().toUpperCase();
    if (CODE_PATTERN.test(typed)) joinRoom(typed);
    else { notice = `A room code has ${CODE_LENGTH} letters or digits.`; render(); }
  };
  const actions = invite
    ? [
      h("p", { class: "invited" }, "A friend invites you to room ", h("strong", {}, invite), "."),
      nameField(),
      button("Join the room", () => joinRoom(invite), "primary"),
      button("Go to the main menu", () => { invite = ""; notice = ""; history.replaceState(null, "", "/"); render(); }, "quiet"),
    ]
    : [
      nameField(),
      button(busy ? "One moment" : "Create a room", () => void create(), "primary", { disabled: busy }),
      h("div", { class: "join" },
        h("input", {
          key: "code", class: "code", placeholder: "Room code", "aria-label": "Room code", maxlength: CODE_LENGTH, autocomplete: "off", autocapitalize: "characters", spellcheck: "false",
          onkeydown: (e: KeyboardEvent) => { if (e.key === "Enter") join(); },
        }),
        button("Join", join)),
      button("Play on this device", playSolo, "quiet"),
    ];
  return h("main", { class: "home" },
    h("div", { class: "intro" }, title(), h("p", { class: "tagline" }, TAGLINE)),
    h("section", { class: "card start" }, ...actions, noticeView()),
    controls());
}

const noticeView = () => (notice ? h("p", { class: "notice", role: "alert" }, notice) : null);

function controls(): HTMLElement {
  const track = TRACKS.find((t) => t.id === settings.track)?.title ?? "Off";
  return h("nav", { class: "controls" },
    button("Button guide", () => { overlay = "guide"; render(); }, "quiet"),
    button(`Music: ${track}`, () => { overlay = "music"; render(); }, "quiet"),
    button(settings.sound ? "Sound on" : "Sound off", () => { settings.sound = sound.effectsOn = !settings.sound; saveSettings(settings); render(); }, "quiet"),
    document.fullscreenEnabled && button("Full screen", () => { void (document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen()); }, "quiet"));
}

function waiting(): HTMLElement {
  return h("main", { class: "center" }, h("section", { class: "card message" },
    h("h2", {}, `Room ${code}`), h("p", {}, "The game connects to the room."), button("Cancel", leave, "quiet")));
}

function choice<T extends string | number | boolean>(label: string, values: readonly (readonly [T, string])[], selected: T, enabled: boolean, set: (v: T) => void): HTMLElement {
  return h("div", { class: "choice", role: "group", "aria-label": label }, h("span", {}, label),
    h("div", { class: "segments" }, ...values.map(([value, text]) =>
      h("button", {
        type: "button", key: `${label}-${text}`, "aria-pressed": String(value === selected), disabled: !enabled,
        onclick: () => { sound.play("tap"); set(value); },
      }, text))));
}

function lobby(room: RoomMessage): HTMLElement {
  const set = (change: Partial<Options>) => {
    const options = { ...room.options, ...change };
    settings.options = options;
    saveSettings(settings);
    send({ t: "options", options });
  };
  const titles: Record<Level, string> = { easy: "Easy", medium: "Medium", hard: "Hard" };
  const lengths = ["Short", "Standard", "Long"];
  const o = room.options;
  return h("main", { class: "lobby" },
    h("section", { class: "setup" },
      mode === "online" ? h("div", { class: "invite" },
        h("span", {}, "Room"), h("strong", { class: "code" }, code),
        button(copied ? "Copied" : "Copy the link", () => void copyLink()),
        h("p", {}, "Send the link to your friends. They do not need an account."))
        : h("h2", {}, "Play on this device"),
      h("div", { class: "options" },
        choice("Mode", [[false, "Plain"], [true, "Fancy"]], o.fancy, room.host, (fancy) => set({ fancy })),
        choice("Match", TARGETS.map((t, i) => [t, lengths[i]!] as const), o.target, room.host, (target) => set({ target })),
        choice("Bots", LEVELS.map((l) => [l, titles[l]] as const), o.level, room.host, (level) => set({ level }))),
      h("p", { class: "rules" }, `${o.fancy ? "Collect buttons for special effects. " : ""}The first player with ${o.target} points and a lead of 2 wins.`),
      room.host
        ? h("button", { type: "button", class: "primary", key: "start", onclick: start }, "Start to sew", !touch && h("kbd", {}, "Space"))
        : h("p", { class: "wait" }, room.mine.length ? "The host starts the match." : "The room has no free seat. You can watch the match."),
      noticeView(),
      lost && h("p", { class: "notice" }, "The connection is lost. The game connects again.")),
    h("section", { class: "card seats" }, ...room.seats.map((s, i) => seatRow(room, s, i))),
    h("nav", { class: "controls" }, button(mode === "online" ? "Leave the room" : "Back", leave, "quiet"), ...controls().childNodes as unknown as Node[]));
}

function seatRow(room: RoomMessage, seat: SeatState | null, i: number): HTMLElement {
  const color = css(DYES[i]!.rgb), player = room.mine.indexOf(i), mine = player >= 0;
  const icon = spool(color, 34);
  if (!seat) {
    return h("div", { class: "seat empty" }, icon, h("span", { class: "name" }, DYES[i]!.name),
      h("div", { class: "tools" },
        room.host && button("Add a bot", () => send({ t: "bot", s: i, on: true }), "small", { key: `bot-${i}` }),
        !touch && button("Add a player", () => send({ t: "addPlayer", s: i }), "small", { key: `add-${i}`, title: "Adds one more person on this keyboard" })));
  }
  const free = () => {
    for (let step = 1; step < SEATS; step++) if (!room.seats[(i + step) % SEATS]) return (i + step) % SEATS;
    return null;
  };
  const name = mine
    ? h("input", {
      key: `seat-${i}`, class: "name", style: `color:${color}`, value: seat.name, placeholder: DYES[i]!.name, maxlength: NAME_LIMIT, "aria-label": "Player name", spellcheck: "false", autocomplete: "off",
      onchange: (e: Event) => {
        const text = cleanName((e.target as HTMLInputElement).value);
        if (player === 0) { settings.name = text; saveSettings(settings); }
        send({ t: "name", s: i, name: text });
      },
      onkeydown: (e: KeyboardEvent) => { if (e.key === "Enter") (e.target as HTMLInputElement).blur(); },
    })
    : h("span", { class: "name", style: `color:${color}` }, nameOf(room, i));
  const key = (side: 0 | 1) => {
    const active = capture?.player === player && capture.side === side;
    return h("button", {
      type: "button", class: "key", key: `key-${i}-${side}`, "aria-pressed": String(active), "aria-label": `${side ? "Right" : "Left"} key: ${settings.keys[player]![side].label}`,
      onclick: (e: Event) => { (e.currentTarget as HTMLElement).blur(); capture = active ? null : { player, side }; notice = ""; render(); },
    }, active ? "…" : settings.keys[player]![side].label);
  };
  return h("div", { class: `seat${seat.away ? " away" : ""}` },
    mine && free() !== null
      ? h("button", { type: "button", class: "spool", key: `color-${i}`, title: "Change the color", "aria-label": "Change the color", onclick: () => { const to = free(); if (to !== null) send({ t: "move", s: i, to }); } }, icon)
      : icon,
    name,
    h("div", { class: "tools" },
      mine && !touch && [key(0), key(1)],
      mine && touch && h("span", { class: "tag" }, "You"),
      !mine && h("span", { class: "tag" }, seat.bot ? "Bot" : seat.away ? "Away" : "Friend"),
      ((seat.bot && room.host) || (mine && room.mine.length > 1)) && h("button", {
        type: "button", class: "remove", key: `remove-${i}`, "aria-label": `Remove ${nameOf(room, i)}`,
        onclick: () => send(seat.bot ? { t: "bot", s: i, on: false } : { t: "leaveSeat", s: i }),
      }, "×")));
}

async function copyLink(): Promise<void> {
  const url = `${location.origin}/r/${code}`;
  if (touch && navigator.share) { try { await navigator.share({ title: NAME, url }); } catch { /* The player closed the share sheet. */ } return; }
  try {
    await navigator.clipboard.writeText(url);
    copied = true;
    setTimeout(() => { copied = false; render(); }, 1800);
  } catch { notice = `Copy this link: ${url}`; }
  render();
}

function matchScreen(room: RoomMessage): HTMLElement {
  const winner = room.winner;
  const banner = (color: number | null, heading: string, ...rest: (HTMLElement | string | false)[]) =>
    h("section", { class: "card banner", style: color === null ? "" : `--accent:${css(DYES[color]!.rgb)}` }, h("h2", {}, heading), ...rest.filter(Boolean) as HTMLElement[]);
  let content: HTMLElement | null = null;
  if (room.paused) {
    content = banner(null, "Pause", h("div", { class: "row" }, button("Continue", () => pause(false), "primary"), button("Stop the match", () => send({ t: "lobby" }))));
  } else if (room.phase === "countdown" && room.mine.length) {
    content = h("section", { class: "hint" }, ...(touch
      ? [`Hold the left or right half of the screen to steer.${innerHeight > innerWidth ? " Turn the phone for a larger cloth." : ""}`]
      : room.mine.map((s, player) => h("span", { style: `color:${css(DYES[s]!.rgb)}` }, h("b", {}, nameOf(room, s)), h("kbd", {}, settings.keys[player]![0].label), h("kbd", {}, settings.keys[player]![1].label)))));
  } else if (room.phase === "roundOver") {
    content = banner(winner, winner === null ? "Nobody wins the round" : `${nameOf(room, winner)} wins the round`);
  } else if (room.phase === "matchOver" && winner !== null) {
    content = banner(winner, `${nameOf(room, winner)} wins the match`, h("p", {}, `Final score: ${room.seats[winner]!.score} points`),
      room.host ? button("Play again", () => send({ t: "lobby" }), "primary") : h("p", {}, "The host opens the next match."));
  }
  const watching = room.mine.length === 0 && h("p", { class: "watch" }, "You watch this match. You get a free seat in the next match.");
  return h("main", { class: "match" }, content, watching, lost && h("p", { class: "watch" }, "The connection is lost. The game connects again."));
}

function overlayView(room: RoomMessage | null): HTMLElement {
  const close = () => { overlay = null; render(); };
  const frame = (heading: string, name: string, ...content: HTMLElement[]) =>
    h("div", { class: "overlay", onclick: (e: Event) => { if (e.target === e.currentTarget) close(); } },
      h("section", { class: `card dialog ${name}`, role: "dialog", "aria-modal": "true", "aria-label": heading },
        h("header", {}, h("h2", {}, heading), button("Close", close, "quiet")), ...content));
  if (overlay === "leave") {
    const playing = room && room.phase !== "lobby";
    return frame(playing ? "Leave the match?" : "Leave the room?", "leave", h("div", { class: "row" },
      button("Stay", close, "primary"), playing && room.host && button("Stop the match", () => { overlay = null; send({ t: "lobby" }); }), button("Leave", leave)));
  }
  if (overlay === "music") {
    const row = (id: typeof settings.track, name: string, mood: string, color: string) => h("button", {
      type: "button", class: "track", key: `track-${name}`, "aria-pressed": String(settings.track === id),
      onclick: () => { settings.track = sound.track = id; saveSettings(settings); render(); },
    }, spool(color, 34), h("span", {}, h("b", { style: `color:${color}` }, name), h("small", {}, mood)));
    return frame("Music", "music", ...TRACKS.map((t, i) => row(t.id, t.title, t.mood, css(DYES[i]!.rgb))), row(null, "Off", "The game plays without music.", css(DYES[5]!.rgb)));
  }
  const groups: [Audience, string][] = [["me", "For you"], ["rivals", "Against rivals"], ["everyone", "For everyone"]];
  return frame("Button guide", "guide", h("div", { class: "columns" }, ...groups.map(([audience, heading]) =>
    h("div", {}, h("h3", { style: `color:${css(AUDIENCE_COLORS[audience])}` }, heading),
      ...ALL_NOTIONS.filter((n) => info(n).audience === audience).map((n) =>
        h("div", { class: "notion" }, notionIcon(n, 30), h("span", {}, h("b", {}, info(n).title), h("small", {}, info(n).summary))))))));
}

function notionIcon(notion: Notion, size: number): HTMLElement {
  const { audience } = info(notion);
  return h("span", { class: `badge ${audience}`, style: `background:${css(AUDIENCE_COLORS[audience])};width:${size}px;height:${size}px` },
    h("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" }, h("path", { d: iconPath(notion) })));
}

// The score strip

let hudSignature = "";
function drawHud(): void {
  const room = game.room, round = game.round;
  const visible = mode !== "home" && room !== null && room.phase !== "lobby";
  if (!visible) { if (hudSignature !== "hidden") { hudSignature = "hidden"; hud.replaceChildren(); } return; }
  const cards = room.seats.flatMap((s, i) => {
    if (!s) return [];
    const needle = round?.needles[round.players.indexOf(i)];
    const timers = (needle?.alive ? needle.effects.slice(-3) : []).map((e) => ({ notion: e.notion, part: Math.ceil((e.remaining / info(e.notion).duration) * 24) / 24 }));
    return [{ i, s, alive: needle?.alive ?? true, mine: room.mine.includes(i), timers }];
  });
  const signature = JSON.stringify([cards, room.options.target]);
  if (signature === hudSignature) return;
  hudSignature = signature;
  hud.replaceChildren(
    ...cards.map(({ i, s, alive, mine, timers }) => h("div", { class: `score${alive ? "" : " out"}${mine ? " mine" : ""}`, style: `--color:${css(DYES[i]!.rgb)}` },
      spool(css(DYES[i]!.rgb), 30),
      h("div", {}, h("span", { class: "who" }, nameOf(room, i), s.bot && h("small", {}, "bot"), s.away && h("small", {}, "away")),
        h("span", { class: "points" }, String(s.score), ...timers.map((t) => h("i", { style: `--part:${t.part}` }, notionIcon(t.notion, 20))))))),
    h("div", { class: "goal" }, h("b", {}, `First to ${room.options.target}`), h("small", {}, "with a lead of 2"),
      h("button", { type: "button", class: "quiet small", onclick: escape }, mode === "solo" ? "Pause" : "Menu")));
}

// Frames

let lastFrame = performance.now();
function frame(now: number): void {
  const dt = Math.min((now - lastFrame) / 1000, 0.1);
  lastFrame = now;
  connection.update();
  // The room uses this clock too. The time of the frame can be a little older.
  game.update(performance.now());
  drawHud();
  if (!game.room?.paused) renderer.frame(dt);
  requestAnimationFrame(frame);
}

const linked = /^\/r\/([^/]+)\/?$/.exec(location.pathname)?.[1]?.toUpperCase();
if (linked && CODE_PATTERN.test(linked)) invite = linked;
goHome();
requestAnimationFrame(frame);

// A test in the browser console can read the state of the game.
Object.assign(globalThis, { looseThreads: { get game() { return game; }, get mode() { return mode; } } });
export type { Key };
