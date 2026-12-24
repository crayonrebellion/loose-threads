// Plays a short match on a real server with several connections. Usage: npm run check:server -- [address]
import WebSocket from "ws";

const address = process.argv[2] ?? "http://localhost:8787";
const PEOPLE = 4, SECONDS = 15;
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
let failed = false;
const check = (ok, text) => { console.log(ok ? "ok " : "BAD", text); if (!ok) failed = true; };

const { code } = await (await fetch(`${address}/api/rooms`, { method: "POST" })).json();
check(/^[A-Z2-9]{5}$/.test(code), `new room ${code}`);

function connect(room, token) {
  const socket = new WebSocket(`${address.replace(/^http/, "ws")}/api/rooms/${room}/socket`);
  const c = { socket, room: null, snapshots: [], bytes: 0, delays: [], bye: null, last: null };
  c.say = (m) => socket.send(JSON.stringify(m));
  socket.on("open", () => c.say({ t: "join", name: token.slice(0, 5), token }));
  socket.on("message", (data) => {
    c.bytes += data.length;
    const m = JSON.parse(data);
    if (m.t === "room") c.room = m;
    if (m.t === "s") { c.snapshots.push(performance.now()); c.last = m; }
    if (m.t === "pong") c.delays.push(performance.now() - m.c);
    if (m.t === "bye") c.bye = m.reason;
  });
  return c;
}

const lost = connect(code === "ZZZZZ" ? "YYYYY" : "ZZZZZ", "nobody-0000");
const people = [];
for (let i = 0; i < PEOPLE; i++) { people.push(connect(code, `player${i}-0000`)); await wait(150); }
await wait(300);
check(lost.bye === "missing", "a wrong code gives a clear answer");
check(people.every((p) => p.room?.people === PEOPLE), `${PEOPLE} connections are in the room`);
check(people[0].room.host && !people[1].room.host, "the first person is the host");

people[0].say({ t: "bot", s: 4, on: true });
people[0].say({ t: "bot", s: 5, on: true });
people[0].say({ t: "options", options: { fancy: true, target: 10, level: "hard" } });
people[0].say({ t: "start" });
const began = performance.now();
let steps = 0;
while (performance.now() - began < SECONDS * 1000) {
  await wait(120);
  for (const [i, p] of people.entries()) {
    if (steps % 8 === 0) p.say({ t: "ping", c: performance.now() });
    if (p.last) p.say({ t: "i", s: p.room.mine[0], k: p.last.k + 4, v: [1, 0, -1, 0][(steps + i) % 4] });
  }
  steps++;
}
const gaps = people[0].snapshots.slice(1).map((t, i) => t - people[0].snapshots[i]).filter((g) => g < 1500).sort((a, b) => a - b);
const at = (list, share) => list[Math.floor(list.length * share)];
check(Math.abs(at(gaps, 0.5) - 33.3) < 6, `time between snapshots: ${at(gaps, 0.5).toFixed(1)} ms, 99%: ${at(gaps, 0.99).toFixed(1)} ms`);
check(people.every((p) => p.snapshots.length === people[0].snapshots.length), "each connection gets the same snapshots");
console.log(`    data for one player: ${(people[0].bytes / 1024 / SECONDS).toFixed(1)} KB/s, delay: ${Math.min(...people[0].delays).toFixed(1)} ms`);
people[1].socket.terminate();
await wait(300);
check(people[0].room.seats[1]?.away === true, "a bot steers for a person who lost the connection");
const again = connect(code, "player1-0000");
await wait(400);
check(again.room?.mine[0] === 1 && people[0].room.seats[1].away === false, "the person gets the same seat again");
people[0].say({ t: "lobby" });
await wait(200);
check(people[3].room.phase === "lobby", "the host can stop the match");
for (const p of [...people, again, lost]) p.socket.terminate();
process.exit(failed ? 1 : 0);
