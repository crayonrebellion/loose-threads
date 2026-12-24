import { info } from "../rules/notions";
import type { RoundEvent } from "../rules/round";
import { CLOTH } from "../rules/needle";

const EFFECTS = ["snap", "pickMe", "pickRivals", "pickEveryone", "rip", "fall", "hem", "start", "point", "victory", "tap", "lamp"] as const;
type Effect = (typeof EFFECTS)[number];

/** The original songs. `samples` is the length of the loop at 44100 samples each second. */
export const TRACKS = [
  { id: "treadle", title: "Treadle", mood: "Plucked strings over a sewing machine beat.", samples: 5839448 },
  { id: "nightShift", title: "Night Shift", mood: "Slow and dark, with deep bass and bells.", samples: 5773090 },
  { id: "bobbinRace", title: "Bobbin Race", mood: "Fast and tense, with electronic arpeggios.", samples: 5644800 },
  { id: "sundayQuilt", title: "Sunday Quilt", mood: "A calm waltz for a music box.", samples: 5495538 },
] as const;
export type Track = (typeof TRACKS)[number]["id"];

/** Each song file has this many extra seconds before and after the loop. See `exportAudio` in the Mac code. */
const EXTRA = 0.25;

export class Sound {
  private context: AudioContext | null = null;
  private effects!: GainNode;
  private music!: GainNode;
  private readonly bank = new Map<Effect, AudioBuffer>();
  private song: { track: Track; source: AudioBufferSourceNode | null } | null = null;
  private _effectsOn = true;
  private _track: Track | null = "treadle";
  private _intensity = 0.5;

  set effectsOn(on: boolean) { this._effectsOn = on; }
  set track(track: Track | null) { this._track = track; this.playSong(); }
  /** The music is quieter in the menu and between rounds. */
  set intensity(value: number) {
    this._intensity = value;
    if (this.context) this.music.gain.setTargetAtTime(value * 0.5, this.context.currentTime, 0.25);
  }

  /** A browser allows sound only after the first click or key press. */
  unlock(): void {
    if (this.context) { if (this.context.state === "suspended") void this.context.resume(); return; }
    const context = (this.context = new AudioContext());
    const limiter = new DynamicsCompressorNode(context, { threshold: -8, ratio: 8, attack: 0.002, release: 0.15 });
    limiter.connect(context.destination);
    this.effects = new GainNode(context, { gain: 0.8 });
    this.music = new GainNode(context, { gain: this._intensity * 0.5 });
    this.effects.connect(limiter);
    this.music.connect(limiter);
    for (const e of EFFECTS) void this.load(e).then((buffer) => this.bank.set(e, buffer)).catch(() => {});
    this.playSong();
  }

  /** Stops the music while the player looks at a different browser tab. */
  hidden(hidden: boolean): void {
    if (hidden) void this.context?.suspend(); else void this.context?.resume();
  }

  private async load(name: string): Promise<AudioBuffer> {
    const response = await fetch(`/audio/${name}.m4a`);
    if (!response.ok) throw new Error(name);
    return this.context!.decodeAudioData(await response.arrayBuffer());
  }

  private playSong(): void {
    if (!this.context || this.song?.track === this._track) return;
    this.song?.source?.stop();
    this.song = null;
    const track = this._track;
    if (!track) return;
    const song = (this.song = { track, source: null as AudioBufferSourceNode | null });
    this.load(`song-${track}`).then((buffer) => {
      // The player can select a different song before this one is ready.
      if (this.song !== song) return;
      const loopEnd = EXTRA + TRACKS.find((t) => t.id === track)!.samples / 44100;
      song.source = new AudioBufferSourceNode(this.context!, { buffer, loop: true, loopStart: EXTRA, loopEnd });
      song.source.connect(this.music);
      song.source.start(0, EXTRA);
    }).catch(() => { if (this.song === song) this.song = null; });
  }

  play(effect: Effect, volume = 1, x: number = CLOTH.width / 2): void {
    const buffer = this.bank.get(effect);
    if (!this._effectsOn || !this.context || !buffer) return;
    const source = new AudioBufferSourceNode(this.context, { buffer });
    source.connect(new GainNode(this.context, { gain: volume }))
      .connect(new StereoPannerNode(this.context, { pan: Math.max(-1, Math.min(1, (x / CLOTH.width - 0.5) * 1.3)) }))
      .connect(this.effects);
    source.start();
  }

  event(event: RoundEvent): void {
    switch (event.e) {
      case "snapped": this.play("snap", 1, event.x); break;
      case "fell": this.play("fall", 0.5, event.b.x); break;
      case "crossed": this.play("hem", 0.6, event.toX); break;
      case "ripped": this.play("rip"); break;
      case "picked": {
        if (event.notion === "seamRipper" || event.notion === "moths") break;
        if (event.notion === "lampOut") { this.play("lamp", 1, event.x); break; }
        const { audience } = info(event.notion);
        this.play(audience === "me" ? "pickMe" : audience === "rivals" ? "pickRivals" : "pickEveryone", 0.75, event.x);
      }
    }
  }
}
