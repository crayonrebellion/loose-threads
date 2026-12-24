import AppKit
import LooseThreadsCore
import SwiftUI

struct Key: Codable, Equatable {
    var code: UInt16
    var label: String
}

struct Seat: Codable, Equatable {
    enum Role: String, Codable, CaseIterable { case off = "Off", person = "Person", bot = "Bot" }
    var role: Role
    var left: Key
    var right: Key
    /// The name that the player typed. Without it, the game shows the name of the dye.
    var name: String?

    static let nameLimit = 12

    /// Removes line breaks and outer spaces, and limits the length. Returns nil for an empty name.
    static func clean(_ text: String) -> String? {
        let line = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let short = String(line.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? nil : short
    }
}

/// The raw value is the number of points that a player needs to win.
enum MatchLength: Int, CaseIterable {
    case short = 10, standard = 20, long = 30
    var title: String { self == .short ? "Short" : self == .standard ? "Standard" : "Long" }
}

extension Bot.Level {
    var title: String { self == .easy ? "Easy" : self == .medium ? "Medium" : "Hard" }
}

struct Standing: Equatable, Identifiable {
    struct Timer: Equatable { var notion: Notion; var fraction: Double }
    var id: Int
    var dye: Int
    var name: String
    var score: Int
    var alive: Bool
    var bot: Bool
    var timers: [Timer]
}

struct Capture: Equatable { var seat: Int; var left: Bool }

/// Owns the match, reads the keyboard, and connects the engine to the graphics and the sounds.
@MainActor final class Session: ObservableObject {
    enum Phase: Equatable { case menu, ready, playing, paused, roundOver, matchOver }

    @Published private(set) var phase = Phase.menu
    @Published private(set) var seats: [Seat] { didSet { save() } }
    @Published var fancy: Bool { didSet { store.set(fancy, forKey: "fancy") } }
    @Published var length: MatchLength { didSet { store.set(length.rawValue, forKey: "matchTarget") } }
    @Published var botLevel: Bot.Level { didSet { store.set(botLevel.rawValue, forKey: "botLevel") } }
    @Published var musicOn: Bool { didSet { store.set(!musicOn, forKey: "musicOff"); sound.musicOn = musicOn } }
    @Published var track: Track { didSet { store.set(track.rawValue, forKey: "track"); sound.track = track } }
    @Published var soundOn: Bool { didSet { store.set(!soundOn, forKey: "soundOff"); sound.effectsOn = soundOn } }
    @Published private(set) var capture: Capture?
    /// The seat whose name the player types now.
    @Published private(set) var naming: Int?
    @Published var draft = ""
    @Published private(set) var notice: String?
    @Published private(set) var standings: [Standing] = []
    @Published private(set) var survivor: Int?
    @Published var showsGuide = false
    @Published var showsMusic = false

    private(set) var round: Round
    private(set) var effects = Effects()
    private(set) var match = Match(players: 2, target: MatchLength.standard.rawValue)
    let sound = Sound()
    let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    /// The seat of each player in the round.
    private var active: [Int] = []
    private var bots: [Bot] = []
    private var pressed: Set<UInt16> = []
    private var clock: Float = 0
    private var demoRest: Float = 0
    private var canContinue: Float = 0

    static let defaultSeats: [Seat] = [
        Seat(role: .person, left: Key(code: 123, label: "←"), right: Key(code: 124, label: "→")),
        Seat(role: .bot, left: Key(code: 0, label: "A"), right: Key(code: 1, label: "S")),
        Seat(role: .bot, left: Key(code: 40, label: "K"), right: Key(code: 37, label: "L")),
        Seat(role: .off, left: Key(code: 9, label: "V"), right: Key(code: 11, label: "B")),
        Seat(role: .off, left: Key(code: 18, label: "1"), right: Key(code: 12, label: "Q")),
        Seat(role: .off, left: Key(code: 25, label: "9"), right: Key(code: 29, label: "0")),
    ]

    private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        let saved = store.data(forKey: "seats").flatMap { try? JSONDecoder().decode([Seat].self, from: $0) }
        seats = saved?.count == 6 ? saved! : Self.defaultSeats
        fancy = store.object(forKey: "fancy") as? Bool ?? true
        // The old key "length" held points per rival, so the game ignores it.
        length = MatchLength(rawValue: store.integer(forKey: "matchTarget")) ?? .standard
        botLevel = (store.object(forKey: "botLevel") as? Int).flatMap(Bot.Level.init) ?? .medium
        musicOn = !store.bool(forKey: "musicOff")
        track = store.string(forKey: "track").flatMap(Track.init) ?? .treadle
        soundOn = !store.bool(forKey: "soundOff")
        round = Round(players: 4)
        sound.track = track
        sound.musicOn = musicOn
        sound.effectsOn = soundOn
        startDemo()
    }

    func dye(of player: Int) -> Int { player < active.count ? active[player] : player }
    var showsAim: Bool { phase == .ready }
    var target: Int { match.target }
    var players: Int { seats.filter { $0.role != .off }.count }
    var plannedTarget: Int { length.rawValue }

    func name(ofSeat seat: Int) -> String { seats[seat].name ?? Dye.all[seat].name }
    func name(of player: Int) -> String { name(ofSeat: dye(of: player)) }

    // MARK: Menu actions

    func beginNaming(seat: Int) {
        finishNaming()
        capture = nil
        notice = nil
        draft = name(ofSeat: seat)
        naming = seat
        sound.play(.tap)
    }

    /// Stores the typed name. An empty name gives the default name again.
    func finishNaming() {
        guard let seat = naming else { return }
        naming = nil
        let name = Seat.clean(draft)
        seats[seat].name = name == Dye.all[seat].name ? nil : name
    }

    func cancelNaming() { naming = nil }

    func setRole(_ role: Seat.Role, seat: Int) {
        finishNaming()
        seats[seat].role = role
        capture = nil
        notice = nil
        sound.play(.tap)
    }

    func beginCapture(seat: Int, left: Bool) {
        finishNaming()
        capture = Capture(seat: seat, left: left)
        notice = nil
        sound.play(.tap)
    }

    func startMatch() {
        finishNaming()
        guard players >= 2 else {
            notice = "Add a second player to start. A player can be a person or a bot."
            return
        }
        capture = nil
        notice = nil
        showsGuide = false
        showsMusic = false
        active = seats.indices.filter { seats[$0].role != .off }
        match = Match(players: active.count, target: length.rawValue)
        prepareRound()
    }

    func quitToMenu() {
        phase = .menu
        sound.intensity = 0.5
        startDemo()
    }

    func pause() { if phase == .playing { phase = .paused; sound.intensity = 0.35 } }

    /// The app quits: the match stops and the audio stops.
    func shutDown() {
        pause()
        sound.shutDown()
    }

    func windowLostFocus() {
        pressed.removeAll()
        pause()
    }

    private func prepareRound() {
        round = Round(players: active.count, rules: Round.Rules(buttons: fancy))
        bots = active.indices.map { _ in Bot(level: botLevel, seed: .random(in: 0 ... .max)) }
        effects.reset()
        survivor = nil
        clock = 0
        phase = .ready
        sound.intensity = 0.6
        refreshStandings()
    }

    private func startDemo() {
        active = [0, 1, 2, 3, 4].shuffled()
        round = Round(players: 5)
        bots = active.indices.map { _ in Bot(seed: .random(in: 0 ... .max)) }
        effects.reset()
        demoRest = 2.2
        clock = 0
    }

    // MARK: Keyboard

    private static let space: UInt16 = 49, escape: UInt16 = 53, enter: UInt16 = 36, keypadEnter: UInt16 = 76, tab: UInt16 = 48
    private static let reserved: Set<UInt16> = [49, 53, 36, 48, 35]   // Space, Escape, Return, Tab, P

    /// Returns true when the game used the key.
    func keyDown(_ key: Key, repeats: Bool) -> Bool {
        if let seat = naming {
            // The text field gets all keys except these.
            switch key.code {
            case Self.escape: cancelNaming()
            case Self.enter, Self.keypadEnter: finishNaming()
            case Self.tab: beginNaming(seat: (seat + 1) % seats.count)
            default: return false
            }
            return true
        }
        if repeats { return true }
        pressed.insert(key.code)
        if let slot = capture { bind(key, to: slot); return true }

        switch (phase, key.code) {
        case (.menu, Self.escape): showsGuide = false; showsMusic = false
        case (.menu, Self.space), (.menu, Self.enter): startMatch()
        case (.ready, Self.space):
            phase = .playing
            sound.play(.start)
            sound.intensity = 1
        case (.playing, Self.space), (.playing, Self.escape), (.playing, 35): pause()
        case (.paused, Self.space), (.paused, 35): phase = .playing; sound.intensity = 1
        case (.roundOver, Self.space) where canContinue <= 0: prepareRound()
        case (.matchOver, Self.space) where canContinue <= 0, (.matchOver, Self.escape): quitToMenu()
        case (.paused, Self.escape), (.ready, Self.escape), (.roundOver, Self.escape): quitToMenu()
        default: break
        }
        return true
    }

    func keyUp(_ code: UInt16) { pressed.remove(code) }

    private func bind(_ key: Key, to slot: Capture) {
        if key.code == Self.escape { capture = nil; return }
        if Self.reserved.contains(key.code) {
            notice = "The game uses that key. Press a different key."
            return
        }
        for (i, seat) in seats.enumerated() where seat.role == .person || i == slot.seat {
            let taken = (seat.left.code == key.code && !(i == slot.seat && slot.left))
                || (seat.right.code == key.code && !(i == slot.seat && !slot.left))
            if taken {
                notice = "\(name(ofSeat: i)) already uses \(key.label). Press a different key."
                return
            }
        }
        if slot.left { seats[slot.seat].left = key } else { seats[slot.seat].right = key }
        notice = nil
        sound.play(.tap)
        // After the left key, the game asks for the right key.
        capture = slot.left ? Capture(seat: slot.seat, left: false) : nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(seats) { store.set(data, forKey: "seats") }
    }

    // MARK: Time

    func advance(_ dt: Float) {
        if phase == .paused { return }
        effects.update(dt)
        canContinue -= dt
        let runs = phase == .playing || phase == .menu
        if runs && !round.finished {
            clock += dt
            while clock >= Round.tick && !round.finished {
                clock -= Round.tick
                steer()
                round.step()
                round.takeEvents().forEach(handle)
            }
        } else if phase == .menu {
            demoRest -= dt
            if demoRest <= 0 { startDemo() }
        }
        if phase != .menu { refreshStandings() }
    }

    private func steer() {
        for i in round.needles.indices where round.needles[i].alive {
            let seat = seats[active[i]]
            if phase == .menu || seat.role == .bot {
                round.setInput(bots[i].decide(for: i, in: round), for: i)
            } else {
                round.setInput((pressed.contains(seat.right.code) ? 1 : 0) - (pressed.contains(seat.left.code) ? 1 : 0), for: i)
            }
        }
    }

    private func handle(_ event: RoundEvent) {
        let live = phase != .menu
        func play(_ e: Sound.Effect, _ volume: Float = 1, at p: Vec? = nil) {
            guard live else { return }
            sound.play(e, volume: volume, pan: p.map { ($0.x / round.rules.size.x - 0.5) * 1.3 } ?? 0)
        }
        switch event {
        case .snapped(let player, let at):
            effects.snap(at: at, color: Dye.all[dye(of: player)].rgb)
            if !live { effects.trauma = 0 }
            play(.snap, at: at)
        case .scored(let player):
            if live { match.addPoint(to: player) }
        case .picked(_, let notion, let at):
            effects.rings.append(.init(position: at, color: notion.audience.rgb, reach: 74, life: 0.45))
            effects.burst(at: at, color: notion.audience.rgb, count: 16, force: 300)
            switch notion {
            case .seamRipper, .moths: break
            case .lampOut: play(.lamp, at: at)
            default: play(notion.audience == .me ? .pickMe : notion.audience == .rivals ? .pickRivals : .pickEveryone, 0.75, at: at)
            }
        case .buttonFell(let at): play(.fall, 0.5, at: at)
        case .crossedHem(let player, let from, let to):
            let color = Dye.all[dye(of: player)].rgb
            effects.rings.append(.init(position: from, color: color, reach: 46, life: 0.35))
            effects.rings.append(.init(position: to, color: color, reach: 46, life: 0.35))
            play(.hem, 0.6, at: to)
        case .ripped(let segments):
            effects.rip(segments) { Dye.all[self.dye(of: $0)].rgb }
            if !live { effects.trauma = 0 }
            play(.rip)
        case .finished(let player):
            guard live else { return }
            survivor = player
            canContinue = 0.7
            if let winner = match.winner {
                phase = .matchOver
                sound.play(.victory)
                celebrate(Dye.all[dye(of: winner)].rgb)
            } else {
                phase = .roundOver
                sound.play(.point)
            }
            sound.intensity = 0.5
        }
    }

    private func celebrate(_ color: SIMD3<Float>) {
        for i in 0 ..< 9 {
            let p = Vec(round.rules.size.x * (Float(i) + 0.5) / 9, .random(in: 150 ... 850))
            effects.burst(at: p, color: color, count: 45, force: 520)
        }
    }

    /// Publishes the scores only when they change, so the interface does not redraw on each frame.
    private func refreshStandings() {
        var list: [Standing] = []
        for i in active.indices {
            var timers: [Standing.Timer] = []
            for e in round.needles[i].effects.suffix(3) {
                let fraction = (Double(e.remaining / e.notion.duration) * 24).rounded(.up) / 24
                timers.append(.init(notion: e.notion, fraction: fraction))
            }
            list.append(Standing(id: i, dye: active[i], name: name(of: i), score: match.scores[i], alive: round.needles[i].alive,
                                 bot: seats[active[i]].role == .bot, timers: timers))
        }
        if list != standings { standings = list }
    }
}
