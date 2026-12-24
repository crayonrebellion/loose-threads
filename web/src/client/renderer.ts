import { CLOTH, has, radiusOf, type Segment } from "../rules/needle";
import { info } from "../rules/notions";
import { BUTTON_RADIUS, type RoundEvent } from "../rules/round";
import type { Game } from "./game";
import { iconPath } from "./icons";
import { AUDIENCE_COLORS, css, DYES, shade, type Color } from "./look";

interface Particle { x: number; y: number; vx: number; vy: number; angle: number; spin: number; length: number; width: number; life: number; age: number; color: Color }
interface Ring { x: number; y: number; reach: number; life: number; age: number; color: Color }

const TWIST = 5.5;
const icons = new Map<string, Path2D>();
const icon = (path: string) => icons.get(path) ?? icons.set(path, new Path2D(path)).get(path)!;

/** Draws the cloth, the threads, and the needles on a canvas. */
export class Renderer {
  private readonly context: CanvasRenderingContext2D;
  /** These layers keep the complete threads, so a frame draws only the new parts. */
  private readonly denim = layer();
  private readonly shadows = layer();
  private readonly threads = layer();
  private readonly dark = layer();
  private scale = 1;
  private left = 0;
  private top = 0;
  private ratio = 1;
  private particles: Particle[] = [];
  private rings: Ring[] = [];
  private shake = 0;
  private time = 0;
  private readonly calm = matchMedia("(prefers-reduced-motion: reduce)");
  private game: Game | null = null;
  /** In the menu, the cloth fills the window, and the match is only a background. */
  backdrop = true;
  /** The height of the score strip in CSS pixels. */
  strip = 0;

  constructor(private readonly canvas: HTMLCanvasElement) {
    this.context = canvas.getContext("2d")!;
    new ResizeObserver(() => this.resize()).observe(canvas);
    this.resize();
  }

  show(game: Game | null): void {
    this.game = game;
    this.particles = [];
    this.rings = [];
    this.resize();
  }

  resize(): void {
    const { canvas } = this;
    this.ratio = Math.min(devicePixelRatio || 1, 2);
    canvas.width = Math.max(1, Math.round(canvas.clientWidth * this.ratio));
    canvas.height = Math.max(1, Math.round(canvas.clientHeight * this.ratio));
    const margin = (this.backdrop ? 0 : canvas.clientWidth < 700 ? 6 : 18) * this.ratio;
    const top = this.backdrop ? 0 : this.strip * this.ratio;
    const width = canvas.width - margin * 2, height = canvas.height - top - margin;
    const fit = this.backdrop ? Math.max : Math.min;
    this.scale = Math.max(0.05, fit(width / CLOTH.width, height / CLOTH.height));
    this.left = (canvas.width - CLOTH.width * this.scale) / 2;
    this.top = top + (height - CLOTH.height * this.scale) / 2;
    for (const l of [this.denim, this.shadows, this.threads, this.dark]) {
      l.canvas.width = Math.ceil(CLOTH.width * this.scale);
      l.canvas.height = Math.ceil(CLOTH.height * this.scale);
      l.setTransform(this.scale, 0, 0, this.scale, 0, 0);
    }
    weave(this.denim, this.scale);
    this.redraw();
  }

  // Threads

  redraw(): void {
    for (const l of [this.shadows, this.threads]) l.clearRect(0, 0, CLOTH.width, CLOTH.height);
    if (this.game?.round) this.add([...this.game.round.segments.values()]);
  }

  add(segments: Segment[]): void {
    const round = this.game?.round;
    if (!round) return;
    for (const s of segments) shadow(this.shadows, s.ax, s.ay, s.bx, s.by, s.radius);
    for (const s of segments) thread(this.threads, s.ax, s.ay, s.bx, s.by, s.radius, DYES[round.players[s.owner]!]!.rgb, s.from, s.to);
  }

  // Effects

  event(event: RoundEvent, seat: (player: number) => number, removed: Segment[]): void {
    const color = (p: number) => DYES[seat(p)]!.rgb;
    if (event.e === "snapped") {
      this.burst(event.x, event.y, color(event.p), 34, 420);
      this.burst(event.x, event.y, [210, 218, 230], 10, 300);
      this.rings.push({ x: event.x, y: event.y, reach: 90, life: 0.5, age: 0, color: color(event.p) });
      if (!this.backdrop) this.shake = Math.min(1, this.shake + 0.55);
    } else if (event.e === "picked") {
      const c = AUDIENCE_COLORS[info(event.notion).audience];
      this.rings.push({ x: event.x, y: event.y, reach: 74, life: 0.45, age: 0, color: c });
      this.burst(event.x, event.y, c, 14, 280);
    } else if (event.e === "crossed") {
      this.rings.push({ x: event.x, y: event.y, reach: 46, life: 0.35, age: 0, color: color(event.p) });
      this.rings.push({ x: event.toX, y: event.toY, reach: 46, life: 0.35, age: 0, color: color(event.p) });
    } else if (event.e === "ripped") {
      const keep = Math.ceil(removed.length / 260);
      removed.forEach((s, i) => {
        if (i % keep) return;
        const angle = Math.random() * Math.PI * 2, speed = 40 + Math.random() * 160;
        this.particles.push({
          x: (s.ax + s.bx) / 2, y: (s.ay + s.by) / 2, vx: Math.cos(angle) * speed, vy: Math.sin(angle) * speed,
          angle: Math.atan2(s.by - s.ay, s.bx - s.ax), spin: (Math.random() - 0.5) * 9, length: Math.hypot(s.bx - s.ax, s.by - s.ay),
          width: s.radius * 1.6, life: 0.6 + Math.random() * 0.6, age: 0, color: color(s.owner),
        });
      });
    }
  }

  celebrate(color: Color): void {
    for (let i = 0; i < 9; i++) this.burst((CLOTH.width * (i + 0.5)) / 9, 150 + Math.random() * 700, color, 40, 520);
  }

  private burst(x: number, y: number, color: Color, count: number, force: number): void {
    for (let i = 0; i < count; i++) {
      const angle = Math.random() * Math.PI * 2, speed = force * (0.2 + Math.random() * 0.8);
      this.particles.push({
        x, y, vx: Math.cos(angle) * speed, vy: Math.sin(angle) * speed, angle, spin: (Math.random() - 0.5) * 14,
        length: 5 + Math.random() * 13, width: 2 + Math.random() * 2, life: 0.4 + Math.random() * 0.6, age: 0, color,
      });
    }
  }

  // Frame

  frame(dt: number): void {
    const g = this.context, { game, scale, ratio } = this;
    this.time += dt;
    this.shake = Math.max(0, this.shake - dt * 2.4);
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.fillStyle = "#070a16";
    g.fillRect(0, 0, this.canvas.width, this.canvas.height);

    const force = this.calm.matches ? 0 : this.shake * this.shake * 9 * ratio;
    g.translate(this.left + Math.sin(this.time * 91) * force, this.top + Math.cos(this.time * 77) * force);
    const round = game?.round;
    const needles = game?.needles() ?? [];
    const openHem = needles.some((n) => n.state.alive && has(n.state, "wrap"));

    g.drawImage(this.denim.canvas, 0, 0);
    if (!this.backdrop) this.hem(g, openHem);
    g.save();
    g.beginPath();
    g.rect(0, 0, CLOTH.width * scale, CLOTH.height * scale);
    g.clip();
    g.drawImage(this.shadows.canvas, 0, 0);
    g.scale(scale, scale);
    if (round) {
      for (const n of needles) this.path(n.path, (a, b) => shadow(g, a.x, a.y, b.x, b.y, b.radius));
      g.save();
      g.scale(1 / scale, 1 / scale);
      g.drawImage(this.threads.canvas, 0, 0);
      g.restore();
      for (const n of needles) this.path(n.path, (a, b) => thread(g, a.x, a.y, b.x, b.y, b.radius, DYES[n.seat]!.rgb, a.travelled, b.travelled));
      for (const b of round.buttons.values()) this.button(g, b.x, b.y, b.notion, b.id);
      for (const n of needles) {
        if (!n.state.alive) continue;
        this.needle(g, n.x, n.y, n.angle, radiusOf(n.state), DYES[n.seat]!.rgb, has(n.state, "thimble"));
      }
    }
    this.drawEffects(g, dt);
    if (round && round.lampOut > 0) this.lampOut(g, needles.filter((n) => n.state.alive), round.lampOut);
    if (round && !this.backdrop && game!.room?.phase === "countdown") {
      for (const n of needles) this.aim(g, n.x, n.y, n.angle, DYES[n.seat]!.rgb, n.mine);
    }
    g.restore();
  }

  private path(points: { x: number; y: number; radius: number; jump: boolean; travelled: number }[], draw: (a: typeof points[0], b: typeof points[0]) => void): void {
    for (let i = 1; i < points.length; i++) {
      const a = points[i - 1]!, b = points[i]!;
      if (!b.jump && b.radius > 0) draw(a, b);
    }
  }

  private hem(g: CanvasRenderingContext2D, open: boolean): void {
    const s = this.scale, w = CLOTH.width * s, h = CLOTH.height * s, edge = 9 * s;
    g.lineJoin = "round";
    g.strokeStyle = "#1c2b52";
    g.lineWidth = edge * 2;
    g.strokeRect(-edge / 2, -edge / 2, w + edge, h + edge);
    g.lineCap = "round";
    g.lineWidth = Math.max(1.5, 2.6 * s);
    g.setLineDash([11 * s, 9 * s]);
    g.lineDashOffset = open && !this.calm.matches ? -this.time * 40 * s : 0;
    g.strokeStyle = open ? "#7fe0cf" : "#e0a148";
    g.strokeRect(-edge * 0.6, -edge * 0.6, w + edge * 1.2, h + edge * 1.2);
    g.setLineDash([]);
  }

  private needle(g: CanvasRenderingContext2D, x: number, y: number, angle: number, r: number, color: Color, shielded: boolean): void {
    const size = 0.75 + r / 16;
    g.save();
    g.translate(x, y);
    const glow = g.createRadialGradient(0, 0, 0, 0, 0, 34 * size);
    glow.addColorStop(0, css(color, 0.55));
    glow.addColorStop(1, css(color, 0));
    g.fillStyle = glow;
    g.fillRect(-40 * size, -40 * size, 80 * size, 80 * size);
    if (shielded) {
      g.strokeStyle = "rgb(230 236 245 / .85)";
      g.lineWidth = 2;
      g.setLineDash([5, 4]);
      g.beginPath();
      g.arc(0, 0, 17 * size, this.time * 3, this.time * 3 + Math.PI * 2);
      g.stroke();
      g.setLineDash([]);
    }
    g.rotate(angle);
    g.scale(size, size);
    // The point of the needle is at the position that the rules use.
    g.beginPath();
    g.moveTo(5, 0);
    g.quadraticCurveTo(-8, -3.8, -22, -3.4);
    g.quadraticCurveTo(-27, 0, -22, 3.4);
    g.quadraticCurveTo(-8, 3.8, 5, 0);
    const steel = g.createLinearGradient(0, -4, 0, 4);
    steel.addColorStop(0, "#ffffff");
    steel.addColorStop(0.5, "#c9d3e2");
    steel.addColorStop(1, "#77849c");
    g.fillStyle = steel;
    g.fill();
    g.strokeStyle = css(color);
    g.lineWidth = 2.2;
    g.lineCap = "round";
    g.beginPath();
    g.moveTo(-21, 0);
    g.lineTo(-15, 0);
    g.stroke();
    g.restore();
  }

  private aim(g: CanvasRenderingContext2D, x: number, y: number, angle: number, color: Color, mine: boolean): void {
    g.strokeStyle = css(color, mine ? 1 : 0.55);
    g.lineWidth = mine ? 4 : 2.5;
    g.lineCap = "round";
    const dx = Math.cos(angle), dy = Math.sin(angle), end = 74 + Math.sin(this.time * 6) * 6;
    g.setLineDash([9, 9]);
    g.beginPath();
    g.moveTo(x + dx * 20, y + dy * 20);
    g.lineTo(x + dx * end, y + dy * end);
    g.stroke();
    g.setLineDash([]);
    g.beginPath();
    for (const side of [-1, 1]) {
      g.moveTo(x + dx * end, y + dy * end);
      g.lineTo(x + Math.cos(angle + side * 2.6) * 14 + dx * end, y + Math.sin(angle + side * 2.6) * 14 + dy * end);
    }
    g.stroke();
    if (!mine) return;
    g.beginPath();
    g.arc(x, y, 34 + Math.sin(this.time * 6) * 4, 0, Math.PI * 2);
    g.stroke();
  }

  private button(g: CanvasRenderingContext2D, x: number, y: number, notion: Parameters<typeof info>[0], id: number): void {
    const { audience } = info(notion);
    const color = AUDIENCE_COLORS[audience], r = BUTTON_RADIUS;
    const age = this.ages.get(id) ?? this.time;
    this.ages.set(id, age);
    const grow = this.calm.matches ? 1 : Math.min(1, (this.time - age) / 0.22);
    g.save();
    g.translate(x, y);
    g.scale(grow, grow);
    g.shadowColor = "rgb(0 0 0 / .55)";
    g.shadowBlur = 9 * this.scale;
    g.shadowOffsetY = 4 * this.scale;
    // Each audience has its own shape, so a player does not need to see the color.
    g.beginPath();
    if (audience === "me") g.arc(0, 0, r, 0, Math.PI * 2);
    else if (audience === "rivals") {
      for (let i = 0; i <= 72; i++) {
        const a = (i / 72) * Math.PI * 2, reach = r - 1.5 + Math.cos(a * 12) * 2;
        g.lineTo(Math.cos(a) * reach, Math.sin(a) * reach);
      }
    } else g.roundRect(-r + 2, -r + 2, r * 2 - 4, r * 2 - 4, 7);
    g.fillStyle = css(color);
    g.fill();
    g.shadowColor = "transparent";
    g.lineWidth = 2;
    g.strokeStyle = css(shade(color, 0.72));
    g.stroke();
    g.scale(1.15, 1.15);
    g.translate(-12, -12);
    g.lineWidth = 2.3;
    g.lineCap = g.lineJoin = "round";
    g.strokeStyle = "#1b2036";
    g.stroke(icon(iconPath(notion)));
    g.restore();
  }

  /** The time when each button came, for the short animation. */
  private readonly ages = new Map<number, number>();

  resetButtons(): void { this.ages.clear(); }

  private drawEffects(g: CanvasRenderingContext2D, dt: number): void {
    g.lineCap = "round";
    this.particles = this.particles.filter((p) => (p.age += dt) < p.life);
    for (const p of this.particles) {
      const drag = Math.exp(-dt * 3.2);
      p.vx *= drag;
      p.vy *= drag;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.angle += p.spin * dt;
      const dx = (Math.cos(p.angle) * p.length) / 2, dy = (Math.sin(p.angle) * p.length) / 2;
      g.strokeStyle = css(p.color, 1 - p.age / p.life);
      g.lineWidth = p.width;
      g.beginPath();
      g.moveTo(p.x - dx, p.y - dy);
      g.lineTo(p.x + dx, p.y + dy);
      g.stroke();
    }
    this.rings = this.rings.filter((r) => (r.age += dt) < r.life);
    for (const r of this.rings) {
      const t = r.age / r.life;
      g.strokeStyle = css(r.color, (1 - t) * 0.8);
      g.lineWidth = 5 * (1 - t) + 1;
      g.beginPath();
      g.arc(r.x, r.y, r.reach * (1 - (1 - t) ** 3), 0, Math.PI * 2);
      g.stroke();
    }
  }

  private lampOut(g: CanvasRenderingContext2D, living: { x: number; y: number }[], remaining: number): void {
    const { dark } = this;
    const total = info("lampOut").duration;
    dark.globalCompositeOperation = "source-over";
    dark.clearRect(0, 0, CLOTH.width, CLOTH.height);
    dark.fillStyle = "#03050d";
    dark.fillRect(0, 0, CLOTH.width, CLOTH.height);
    dark.globalCompositeOperation = "destination-out";
    for (const n of living) {
      const light = dark.createRadialGradient(n.x, n.y, 20, n.x, n.y, 185);
      light.addColorStop(0, "rgb(0 0 0 / 1)");
      light.addColorStop(0.5, "rgb(0 0 0 / .8)");
      light.addColorStop(1, "rgb(0 0 0 / 0)");
      dark.fillStyle = light;
      dark.fillRect(n.x - 185, n.y - 185, 370, 370);
    }
    g.save();
    g.globalAlpha = Math.min(1, (total - remaining) / 0.4, remaining / 0.5) * 0.975;
    g.scale(1 / this.scale, 1 / this.scale);
    g.drawImage(dark.canvas, 0, 0);
    g.restore();
  }
}

function layer(): CanvasRenderingContext2D { return document.createElement("canvas").getContext("2d")!; }

function shadow(g: CanvasRenderingContext2D, ax: number, ay: number, bx: number, by: number, r: number): void {
  g.lineCap = "round";
  g.strokeStyle = "#060a18";
  g.lineWidth = r * 2 + 1.5;
  g.beginPath();
  g.moveTo(ax + 1.5, ay + 3);
  g.lineTo(bx + 1.5, by + 3);
  g.stroke();
}

/** Draws a part of a thread with a twist. The marks continue over the parts, because they use the travelled distance. */
function thread(g: CanvasRenderingContext2D, ax: number, ay: number, bx: number, by: number, r: number, color: Color, from: number, to: number): void {
  g.lineCap = "round";
  g.strokeStyle = css(color);
  g.lineWidth = r * 2;
  g.beginPath();
  g.moveTo(ax, ay);
  g.lineTo(bx, by);
  g.stroke();
  const length = Math.hypot(bx - ax, by - ay);
  if (length < 0.01) return;
  const dx = (bx - ax) / length, dy = (by - ay) / length;
  g.strokeStyle = css(shade(color, 0.62), 0.75);
  g.lineWidth = Math.max(0.8, r * 0.3);
  g.beginPath();
  // The round end of this part covers the last marks of the part before it, so the loop starts a little earlier.
  for (let m = Math.ceil((from - r) / TWIST) * TWIST; m < to; m += TWIST) {
    const x = ax + dx * (m - from), y = ay + dy * (m - from);
    const along = r * 0.55, across = r * 0.72;
    g.moveTo(x - dx * along + dy * across, y - dy * along - dx * across);
    g.lineTo(x + dx * along - dy * across, y + dy * along + dx * across);
  }
  g.stroke();
}

/** Draws the denim: diagonal lines, small irregular fibers, and a darker border. */
function weave(g: CanvasRenderingContext2D, scale: number): void {
  const { width, height } = CLOTH;
  const base = g.createRadialGradient(width / 2, height * 0.42, 100, width / 2, height / 2, width * 0.66);
  base.addColorStop(0, "#1b2d57");
  base.addColorStop(1, "#0d1731");
  g.fillStyle = base;
  g.fillRect(0, 0, width, height);

  const tile = layer(), size = 96;
  tile.canvas.width = tile.canvas.height = Math.max(32, Math.round(size * scale));
  tile.scale(tile.canvas.width / size, tile.canvas.width / size);
  tile.lineWidth = 1.5;
  for (let i = -size; i < size * 2; i += 6) {
    tile.strokeStyle = "rgb(150 180 240 / .10)";
    tile.beginPath(); tile.moveTo(i, size); tile.lineTo(i + size, 0); tile.stroke();
    tile.strokeStyle = "rgb(0 0 10 / .22)";
    tile.beginPath(); tile.moveTo(i + 3, size); tile.lineTo(i + 3 + size, 0); tile.stroke();
  }
  for (let i = 0; i < 240; i++) {
    tile.fillStyle = `rgb(200 215 255 / ${(Math.random() * 0.07).toFixed(3)})`;
    tile.fillRect(Math.random() * size, Math.random() * size, 1 + Math.random() * 3, 1);
  }
  const pattern = g.createPattern(tile.canvas, "repeat")!;
  g.save();
  g.scale(1 / scale, 1 / scale);
  g.fillStyle = pattern;
  g.fillRect(0, 0, width * scale, height * scale);
  g.restore();
}
