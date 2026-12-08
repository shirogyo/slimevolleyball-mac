import Cocoa
import QuartzCore

// MARK: - Fixed constants

enum C {
    static let W: CGFloat = 1000          // court width
    static let H: CGFloat = 500           // court height (above ground)
    static let groundH: CGFloat = 60      // visual ground strip below y = 0
    static let netHalf: CGFloat = 4
    static let fixedStep: CGFloat = 1.0 / 240.0
}

// MARK: - Difficulty

enum Difficulty: Int, CaseIterable {
    case easy = 0, medium, hard

    var name: String { ["EASY", "MEDIUM", "HARD"][rawValue] }
    /// Multiplies slime acceleration and braking.
    var accelMul: CGFloat { self == .hard ? 1 : 2.5 }
    /// Multiplies the ball's speed after every hit.
    var hitSpeedMul: CGFloat { self == .hard ? 1 : 0.9 }
    /// Chance per hit that the CPU makes an unforced error.
    var blunderChance: CGFloat { self == .easy ? 0.25 : 0 }
    /// Multiplies the points scored in one-player mode.
    var pointsMul: Double { [0.2, 0.5, 1.0][rawValue] }
    /// Overall game speed.
    var speedMul: CGFloat { [0.6, 0.8, 1.0][rawValue] }
}

// MARK: - Level identity

enum LevelInfo {
    static let names = ["ESMERALDA", "RUFUS", "BLAKE", "BARNABEE", "SAKURA", "BERT"]
}

// MARK: - Lifetime stats

struct StatsData: Codable {
    var matchesWon = 0
    var matchesLost = 0
    var campaignsCleared = 0
    var pointsWon = 0
    var aces = 0
    var winningShots = 0
    var longestRally = 0
    var bestStreak = 0
    var fastest: [Double] = [0, 0, 0, 0, 0, 0]   // best clear time per level, seconds (0 = none yet)
}

final class Stats {
    static let shared = Stats()
    var d = StatsData()
    private let key = "slime2.stats"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode(StatsData.self, from: data) {
            d = v
            if d.fastest.count < 6 { d.fastest += Array(repeating: 0, count: 6 - d.fastest.count) }
        }
    }

    func noteRally(_ hits: Int) { if hits > d.longestRally { d.longestRally = hits } }

    func save() {
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - High scores

struct HighScoreEntry: Codable {
    var initials: String
    var score: Int
    var diff: Int
    var level: Int
}

final class HighScores {
    static let shared = HighScores()
    private(set) var entries: [HighScoreEntry] = []
    private let key = "slime2.highscores"

    init() { load() }

    func qualifies(_ score: Int) -> Bool {
        score > 0 && (entries.count < 10 || score > entries[entries.count - 1].score)
    }

    func rank(of score: Int) -> Int {
        (entries.firstIndex { score > $0.score } ?? entries.count) + 1
    }

    func add(_ e: HighScoreEntry) {
        entries.append(e)
        entries.sort { $0.score > $1.score }
        entries = Array(entries.prefix(10))
        save()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let arr = try? JSONDecoder().decode([HighScoreEntry].self, from: data) {
            entries = Array(arr.prefix(10))
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Settings (hidden menu: Cmd+Option+Ctrl+S on the title screen)

final class Settings {
    struct Def {
        let key: String
        let name: String
        let path: ReferenceWritableKeyPath<Settings, CGFloat>
        let def: CGFloat
        let lo: CGFloat
        let hi: CGFloat
        let step: CGFloat
        let decimals: Int
    }

    var cpuLevel: CGFloat = 1          // current campaign level (1...6), driven by the game
    var difficulty: Difficulty = .hard
    var startLevel: CGFloat = 0        // level a new one-player campaign begins at (secret settings)
    var forcePower: CGFloat = 0        // testing aid: 0 = random, 1...7 = always that power-up (never saved)

    var gameSpeed: CGFloat = 0
    var slimeSpeed: CGFloat = 0
    var slimeAccel: CGFloat = 0
    var slimeFriction: CGFloat = 0
    var jumpV: CGFloat = 0
    var gravitySlime: CGFloat = 0
    var gravityBall: CGFloat = 0
    var hitBoost: CGFloat = 0
    var maxBallSpeed: CGFloat = 0
    var slimeR: CGFloat = 0
    var ballR: CGFloat = 0
    var netH: CGFloat = 0
    var winScore: CGFloat = 0
    var powerUps: CGFloat = 0
    var powerInterval: CGFloat = 0
    var powerDuration: CGFloat = 0

    static let defs: [Def] = [
        Def(key: "startLevel",    name: "Start level (1-6)",           path: \.startLevel,    def: 1,    lo: 1,   hi: 6,     step: 1,   decimals: 0),
        Def(key: "gameSpeed",     name: "Game speed",               path: \.gameSpeed,     def: 1,    lo: 0.5, hi: 2,     step: 0.1, decimals: 1),
        Def(key: "slimeSpeed",    name: "Slime max speed",          path: \.slimeSpeed,    def: 500,  lo: 100, hi: 1600,  step: 20,  decimals: 0),
        Def(key: "slimeAccel",    name: "Slime acceleration",       path: \.slimeAccel,    def: 3500, lo: 300, hi: 20000, step: 100, decimals: 0),
        Def(key: "slimeFriction", name: "Slime braking",            path: \.slimeFriction, def: 4500, lo: 300, hi: 20000, step: 100, decimals: 0),
        Def(key: "jumpV",         name: "Jump power",               path: \.jumpV,         def: 800,  lo: 300, hi: 2000,  step: 25,  decimals: 0),
        Def(key: "gravitySlime",  name: "Slime gravity",            path: \.gravitySlime,  def: 3000, lo: 500, hi: 8000,  step: 100, decimals: 0),
        Def(key: "gravityBall",   name: "Ball gravity",             path: \.gravityBall,   def: 2000, lo: 300, hi: 6000,  step: 100, decimals: 0),
        Def(key: "hitBoost",      name: "Hit boost (slime speed)",  path: \.hitBoost,      def: 2.0,  lo: 0,   hi: 5,     step: 0.1, decimals: 1),
        Def(key: "maxBallSpeed",  name: "Max ball speed",           path: \.maxBallSpeed,  def: 1200, lo: 400, hi: 3000,  step: 50,  decimals: 0),
        Def(key: "slimeR",        name: "Slime size",               path: \.slimeR,        def: 55,   lo: 25,  hi: 100,   step: 5,   decimals: 0),
        Def(key: "ballR",         name: "Ball size",                path: \.ballR,         def: 13,   lo: 6,   hi: 40,    step: 1,   decimals: 0),
        Def(key: "netH",          name: "Net height",               path: \.netH,          def: 70,   lo: 0,   hi: 250,   step: 10,  decimals: 0),
        Def(key: "winScore",      name: "Points to win",            path: \.winScore,      def: 5,    lo: 1,   hi: 25,    step: 1,   decimals: 0),
        Def(key: "powerUps",      name: "Power-ups",                path: \.powerUps,      def: 1,    lo: 0,   hi: 1,     step: 1,   decimals: 0),
        Def(key: "powerInterval", name: "Power-up min interval (s)", path: \.powerInterval, def: 10,  lo: 5,   hi: 60,    step: 5,   decimals: 0),
        Def(key: "powerDuration", name: "Power-up duration (s)",    path: \.powerDuration, def: 10,   lo: 3,   hi: 30,    step: 1,   decimals: 0),
        Def(key: "forcePower",    name: "Force power-up (testing)",  path: \.forcePower,    def: 0,    lo: 0,   hi: 8,     step: 1,   decimals: 0),
    ]

    init() {
        reset()
        load()
    }

    func reset() {
        for d in Settings.defs { self[keyPath: d.path] = d.def }
    }

    func load() {
        let ud = UserDefaults.standard
        for d in Settings.defs {
            if d.key == "forcePower" { continue }
            if let v = ud.object(forKey: "slime2." + d.key) as? Double {
                self[keyPath: d.path] = min(max(CGFloat(v), d.lo), d.hi)
            }
        }
        if let n = ud.object(forKey: "slime2.difficulty") as? Int, let dd = Difficulty(rawValue: n) {
            difficulty = dd
        }
    }

    /// Only values that differ from the defaults are stored, so future default changes still apply.
    func save() {
        let ud = UserDefaults.standard
        for d in Settings.defs {
            if d.key == "forcePower" { continue }
            let v = self[keyPath: d.path]
            if abs(v - d.def) > 0.0001 { ud.set(Double(v), forKey: "slime2." + d.key) }
            else { ud.removeObject(forKey: "slime2." + d.key) }
        }
        ud.set(difficulty.rawValue, forKey: "slime2.difficulty")
    }

    func adjust(_ index: Int, dir: CGFloat, big: Bool) {
        let d = Settings.defs[index]
        var v = self[keyPath: d.path] + dir * d.step * (big ? 5 : 1)
        v = (v / d.step).rounded() * d.step
        self[keyPath: d.path] = min(max(v, d.lo), d.hi)
    }

    func formatted(_ index: Int) -> String {
        let d = Settings.defs[index]
        if d.key == "powerUps" { return self[keyPath: d.path] > 0.5 ? "on" : "off" }
        if d.key == "forcePower" {
            let names = ["random", "bigger", "opponent smaller", "faster", "opponent slower", "hit power", "opponent no jump", "opponent ice", "double jump"]
            return names[min(max(Int(self[keyPath: d.path]), 0), 8)]
        }
        return String(format: "%.\(d.decimals)f", Double(self[keyPath: d.path]))
    }

    var level: Int { min(max(Int(cpuLevel.rounded()), 1), 6) }
}

let cfg = Settings()

// MARK: - CPU levels

struct CPULevel {
    let speed: CGFloat      // multiplies max speed
    let accel: CGFloat      // multiplies acceleration and braking
    let size: CGFloat       // multiplies slime radius
    let error: CGFloat      // random aiming error (units), re-rolled after every hit
    let solver: Bool        // plans each hit so the ball clears the net and lands on the opponent's side
    let better: Bool        // full ball simulation (net, walls, ceiling) for interception prediction
    let serveSin: CGFloat   // contact angle on serve (smaller = gentler serve)
    let jump: Bool          // jumps at the ball
    var aimAway = false     // picks the safe shot that lands farthest from the opponent
    var flawless = false    // never makes deliberate mistakes, even on easy

    static let all: [CPULevel] = [
        // 1: slower, sloppy aim, gentle (but always safe) serve
        CPULevel(speed: 0.6,  accel: 0.6,  size: 1, error: 75, solver: false, better: false, serveSin: 0.15, jump: true),
        // 2: roughly the old CPU, but plans every hit so it makes no unforced errors
        CPULevel(speed: 1.0,  accel: 1.0,  size: 1, error: 0,  solver: true,  better: false, serveSin: 0.37, jump: false),
        // 3: better ball prediction, a little faster
        CPULevel(speed: 1.15, accel: 1.15, size: 1, error: 0,  solver: true,  better: true,  serveSin: 0.37, jump: false),
        // 4: much faster
        CPULevel(speed: 1.6,  accel: 1.6,  size: 1, error: 0,  solver: true,  better: true,  serveSin: 0.37, jump: false),
        // 5: level 4 plus a slime twice the size
        CPULevel(speed: 1.6,  accel: 1.6,  size: 2, error: 0,  solver: true,  better: true,  serveSin: 0.37, jump: false),
        // 6: fast, normal size, flawless, aims away from the player - and invisible
        CPULevel(speed: 1.7,  accel: 1.7,  size: 1, error: 0,  solver: true,  better: true,  serveSin: 0.37, jump: false,
                 aimAway: true, flawless: true),
    ]
}

// MARK: - Model

struct Slime { var x: CGFloat; var y: CGFloat = 0; var vx: CGFloat = 0; var vy: CGFloat = 0 }
struct Ball { var x: CGFloat; var y: CGFloat; var vx: CGFloat = 0; var vy: CGFloat = 0 }
struct PlayerInput { var left = false; var right = false; var jump = false }

enum Phase { case title, settings, enterInitials, serving, playing, gameOver }

/// Gravity, walls, ceiling and net for the ball. Returns true if it hit the net hard.
@discardableResult
func advanceBall(_ b: inout Ball, _ dt: CGFloat) -> Bool {
    let br = cfg.ballR
    var hitNet = false
    b.vy -= cfg.gravityBall * dt
    b.x += b.vx * dt
    b.y += b.vy * dt

    if b.x < br { b.x = br; b.vx = abs(b.vx) }
    if b.x > C.W - br { b.x = C.W - br; b.vx = -abs(b.vx) }
    if b.y > C.H - br { b.y = C.H - br; b.vy = -abs(b.vy) * 0.5 }

    let cx = C.W / 2
    let qx = min(max(b.x, cx - C.netHalf), cx + C.netHalf)      // nearest point on the square-topped net
    let qy = min(max(b.y, 0), cfg.netH)
    var dx = b.x - qx
    var dy = b.y - qy
    var d = hypot(dx, dy)
    let nm = br
    if d < nm {
        if d < 0.0001 { dx = b.x >= cx ? 1 : -1; dy = 0; d = 1 }
        let nx = dx / d, ny = dy / d
        b.x = qx + nx * nm
        b.y = qy + ny * nm
        let vn = b.vx * nx + b.vy * ny
        if vn < 0 {
            b.vx -= 2 * vn * nx
            b.vy -= 2 * vn * ny
            b.vx *= 0.9
            if vn < -60 { hitNet = true }
        }
    }
    return hitNet
}

enum PowerUp: CaseIterable { case grow, shrinkOpp, fast, slowOpp, power, noJumpOpp, iceOpp, doubleJump }

struct Flask { var x: CGFloat; var y: CGFloat; var life: CGFloat }

struct Effects {
    var grow: CGFloat = 0
    var shrink: CGFloat = 0
    var fast: CGFloat = 0
    var slow: CGFloat = 0
    var power: CGFloat = 0
    var noJump: CGFloat = 0
    var ice: CGFloat = 0
    var doubleJump: CGFloat = 0
}

struct Drop {
    var x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat
    var life: CGFloat, maxLife: CGFloat, r: CGFloat
    var owner: Int
    var front = false                      // drawn in front of the slimes (dripping effect)
}

struct Spark {
    var x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat
    var life: CGFloat, maxLife: CGFloat
}

struct Puff {
    var x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat
    var life: CGFloat, maxLife: CGFloat, r0: CGFloat, r1: CGFloat
    var owner: Int
}

final class Game {
    static let serveDropY: CGFloat = 330

    var slimes = [Slime(x: 250), Slime(x: 750)]
    var ball = Ball(x: 250, y: 330)
    var score = [0, 0]
    var phase: Phase = .title
    var serveTimer: CGFloat = 0
    var onePlayer = true
    var winner = 0

    // Per-slime modifiers (index 0 = player 1, index 1 = player 2 / CPU)
    var sizeMul: [CGFloat] = [1, 1]
    var speedMul: [CGFloat] = [1, 1]
    var accelMul: [CGFloat] = [1, 1]
    var cpu = CPULevel.all[1]

    // Serve / AI state
    var serveSide = 0
    var touched = false
    var stallTime: CGFloat = 0            // how long the ball has been (almost) motionless in the air
    var aiBias: CGFloat = 0
    var aiBlunder: CGFloat = 0            // easy mode: deliberate positioning mistakes
    var aiClock: [CGFloat] = [0, 0]
    var aiTarget: [CGFloat] = [0, 0]
    var aiChasing = [false, false]

    // Power-ups
    var fx = [Effects(), Effects()]
    var flask: [Flask?] = [nil, nil]
    var spawnTimer: [CGFloat] = [0, 0]
    var banner = ""
    var bannerTimer: CGFloat = 0
    var powerHit = false
    var prevJump = [false, false]         // jump key state last step (for the double-jump key press)
    var usedAirJump = [false, false]      // double jump already spent in this airtime
    var powerBag: [PowerUp] = []          // shuffled bag: every power-up appears once per cycle

    // Visual-only animation state
    var sq: [CGFloat] = [0, 0]            // squash/stretch spring: + tall & thin, - short & fat
    var sqv: [CGFloat] = [0, 0]
    var wob: [CGFloat] = [0, 0]           // sideways jelly wobble: + bulges the right side, - the left
    var wobv: [CGFloat] = [0, 0]
    var sizeAnim: [CGFloat] = [1, 1]      // smoothed grow/shrink multiplier
    var drops: [Drop] = []
    var puffs: [Puff] = []                // speed-boost smoke

    // One-player scoring
    var points = 0
    var lostScore = 0
    var runScore = 0                      // final score of a finished run (for the high-score table)
    var pendingHigh = false
    var lastToucher: Int? = nil
    var touches = [0, 0]
    var popup = ""
    var popupTimer: CGFloat = 0
    var popup2 = ""                       // second popup line (rally / streak details)
    var streak = 0                        // consecutive points won by the player this match
    var matchTime: CGFloat = 0            // real seconds of play this match (for fastest-clear stats)

    // Game feel
    var serveTotal: CGFloat = 0.8
    var goTimer: CGFloat = 0
    var sparks: [Spark] = []
    var trail: [CGPoint] = []
    var trailClock: CGFloat = 0
    var ballAngle: CGFloat = 0
    var pendingShake: CGFloat = 0         // consumed by the view: screen shake amplitude

    var onPowerUp: (() -> Void)?
    var onLand: ((CGFloat) -> Void)?

    // Slow motion (seconds of energy left per human player)
    var slowEnergy: [CGFloat] = [5, 5]
    var slowMo = false

    var onHit: (() -> Void)?
    var onNet: (() -> Void)?
    var onPoint: (() -> Void)?

    init() { toTitle() }

    func radius(_ i: Int) -> CGFloat {
        cfg.slimeR * sizeMul[i] * sizeAnim[i]
    }

    private func fxSpeed(_ i: Int) -> CGFloat {
        var m: CGFloat = 1
        if fx[i].fast > 0 { m *= 1.5 }
        if fx[i].slow > 0 { m *= 0.55 }
        return m
    }
    func speedFactor(_ i: Int) -> CGFloat { speedMul[i] * fxSpeed(i) }
    /// Braking: normally scales with difficulty/power-ups, but an icy floor drops it to 300.
    func brakeFriction(_ i: Int) -> CGFloat { fx[i].ice > 0 ? 300 : cfg.slimeFriction * accelFactor(i) }
    func accelFactor(_ i: Int) -> CGFloat { accelMul[i] * fxSpeed(i) * cfg.difficulty.accelMul }

    /// Applies the selected CPU level's size/speed to the CPU slime (1P only).
    func applyLevel() {
        cpu = CPULevel.all[cfg.level - 1]
        if onePlayer {
            sizeMul = [1, cpu.size]
            speedMul = [1, cpu.speed]
            accelMul = [1, cpu.accel]
        } else {
            sizeMul = [1, 1]; speedMul = [1, 1]; accelMul = [1, 1]
        }
    }

    func toTitle() {
        score = [0, 0]
        onePlayer = true
        cfg.cpuLevel = 1
        points = 0
        lostScore = 0
        slowEnergy = [5, 5]
        slowMo = false
        applyLevel()
        resetPowerUps()
        pendingHigh = false
        startServe(side: 0)
        phase = .title
    }

    func newMatch(onePlayer: Bool) {
        self.onePlayer = onePlayer
        applyLevel()
        resetPowerUps()
        pendingHigh = false
        slowEnergy = [5, 5]
        slowMo = false
        matchTime = 0
        streak = 0
        score = [0, 0]
        startServe(side: 0, first: true)
    }

    /// Start the one-player campaign at level 1.
    func startCampaign() {
        cfg.cpuLevel = min(max(cfg.startLevel, 1), 6)
        points = 0
        lostScore = 0
        newMatch(onePlayer: true)
    }

    /// R: restart the current level (or the current two-player match).
    func restartGame() {
        points = 0                       // resetting a level zeroes the score
        lostScore = 0
        newMatch(onePlayer: onePlayer)
    }

    /// Space on the end-of-match screen.
    func continueAfterMatch() {
        if onePlayer {
            if winner == 0 {
                if cfg.level >= 6 { toTitle() }                 // campaign finished
                else { cfg.cpuLevel += 1; newMatch(onePlayer: true) }
            } else {
                newMatch(onePlayer: true)                        // retry the same level
            }
        } else {
            newMatch(onePlayer: false)
        }
    }

    /// Drains slow-motion energy while a human player holds Shift. Uses real (unscaled) time.
    func updateSlowMo(_ dt: CGFloat, held: [Bool]) {
        var active = false
        if phase == .playing {
            for i in 0..<(onePlayer ? 1 : 2) where held[i] && slowEnergy[i] > 0 {
                slowEnergy[i] = max(0, slowEnergy[i] - dt)
                active = true
            }
        }
        slowMo = active
    }

    func startServe(side: Int, first: Bool = false) {
        slimes = [Slime(x: 250), Slime(x: 750)]
        ball = Ball(x: side == 0 ? 250 : 750, y: Game.serveDropY)
        serveTimer = first ? 3.2 : 0.8           // first serve of a match: level intro + 3-2-1
        serveTotal = serveTimer
        goTimer = 0
        sparks = []
        trail = []
        serveSide = side
        touched = false
        stallTime = 0
        lastToucher = nil
        touches = [0, 0]
        powerHit = false
        aiBias = CGFloat.random(in: -cpu.error...cpu.error)
        rollBlunder()
        aiClock = [0, 0]
        phase = .serving
    }

    // MARK: Step

    func step(_ dt: CGFloat, _ in1: PlayerInput, _ in2: PlayerInput) {
        guard phase == .serving || phase == .playing else {
            if phase == .gameOver { updateVisuals(dt) }     // let splashes finish falling
            return
        }
        tickPowerUps(dt)
        updateVisuals(dt)
        moveSlime(0, in1, dt)
        moveSlime(1, in2, dt)
        if phase == .serving {
            serveTimer -= dt
            if serveTimer <= 0 {
                phase = .playing
                goTimer = serveTotal > 2 ? 0.5 : 0
            }
            return
        }
        moveBall(dt)
    }

    private func bounds(_ i: Int) -> (CGFloat, CGFloat) {
        let R = radius(i)
        return i == 0 ? (R, C.W / 2 - C.netHalf - R) : (C.W / 2 + C.netHalf + R, C.W - R)
    }

    private func moveSlime(_ i: Int, _ inp: PlayerInput, _ dt: CGFloat) {
        var s = slimes[i]
        let prevVx = s.vx
        let dir: CGFloat = (inp.right ? 1 : 0) - (inp.left ? 1 : 0)
        let maxV = cfg.slimeSpeed * speedFactor(i)
        let acc = cfg.slimeAccel * accelFactor(i)
        let fr = brakeFriction(i)

        // Horizontal acceleration / braking
        if dir != 0 {
            var a = acc
            if s.vx * dir < 0 { a += fr }   // turning around: brake + accelerate
            s.vx += dir * a * dt
            s.vx = min(max(s.vx, -maxV), maxV)
        } else {
            let f = fr * dt
            if abs(s.vx) <= f { s.vx = 0 } else { s.vx -= (s.vx > 0 ? f : -f) }
        }
        s.x += s.vx * dt

        let (lo, hi) = bounds(i)
        let clamped = min(max(s.x, lo), hi)
        if clamped != s.x { s.vx = 0 }
        s.x = clamped

        // Jelly wobble: the body lags behind its acceleration (bulges on the trailing side) and rebounds when it stops
        let ax = max(-8000, min(8000, (s.vx - prevVx) / dt))
        wobv[i] += (-900 * wob[i] - 21 * wobv[i] - 0.0386 * ax) * dt
        wob[i] = max(-0.45, min(0.45, wob[i] + wobv[i] * dt))

        // Vertical
        let wasAirborne = s.y > 0
        var tookOff = false
        if s.y <= 0 && inp.jump && fx[i].noJump <= 0 {
            s.vy = cfg.jumpV
            tookOff = true
            usedAirJump[i] = false
        } else if s.y > 0 && inp.jump && !prevJump[i] && !usedAirJump[i]
                    && fx[i].doubleJump > 0 && fx[i].noJump <= 0 {      // double jump: a fresh key press in mid-air
            s.vy = cfg.jumpV
            tookOff = true
            usedAirJump[i] = true
        }
        prevJump[i] = inp.jump
        // Variable jump height: while rising, letting go of the jump key makes gravity pull harder, so a tap
        // gives a small hop and holding gives the full jump. (The CPU always takes full jumps.)
        var g = cfg.gravitySlime
        if s.vy > 0 && !inp.jump && !(onePlayer && i == 1) { g *= 3.5 }
        s.vy -= g * dt
        s.y += s.vy * dt
        var impact: CGFloat = 0
        if s.y <= 0 {
            if wasAirborne { impact = -s.vy }
            s.y = 0; s.vy = 0
            usedAirJump[i] = false
        }
        slimes[i] = s
        if tookOff {                                  // stretch tall & thin for a split second
            sq[i] = 0.14; sqv[i] = 0
        } else if impact > 250 {                      // squash flat & fat, splash some slime
            sq[i] = -min(0.34, 0.08 + impact / 3500); sqv[i] = 0
            spawnDrops(i)
            onLand?(impact)
            let sizeF = radius(i) / cfg.slimeR
            if sizeF > 1.15 {                                  // a big slime landing makes the ground thump
                pendingShake = max(pendingShake, (sizeF - 1) * min(1, impact / 700))
            }
        }
    }

    private func moveBall(_ dt: CGFloat) {
        var b = ball
        let br = cfg.ballR

        if advanceBall(&b, dt) {
            onNet?()
            spawnSparks(x: b.x, y: b.y, nx: b.x < C.W / 2 ? -1 : 1, ny: 0.3, count: 3, speed: 250)
        }

        // Slimes
        for i in 0..<2 {
            let s = slimes[i]
            let sdx = b.x - s.x
            let sdy = b.y - s.y
            let sd = hypot(sdx, sdy)
            let minD = radius(i) + br
            if sdy > -4 && sd < minD && sd > 0.0001 {
                let nx = sdx / sd, ny = sdy / sd
                b.x = s.x + nx * minD
                b.y = s.y + ny * minD
                var rx = b.vx - s.vx
                var ry = b.vy - s.vy
                let vn = rx * nx + ry * ny
                if vn < 0 {
                    rx -= 2 * vn * nx
                    ry -= 2 * vn * ny
                    b.vx = rx + s.vx
                    b.vy = ry + s.vy

                    // Extra power: the faster the slime is moving into the ball, the harder the hit
                    let powered = fx[i].power > 0
                    let slimeIntoBall = s.vx * nx + s.vy * ny
                    if slimeIntoBall > 0 {
                        let k = cfg.hitBoost * (powered ? 2.5 : 1)
                        b.vx += nx * slimeIntoBall * k
                        b.vy += ny * slimeIntoBall * k
                    }
                    if powered {                       // power-up: extra shove along the hit direction
                        b.vx += nx * 500
                        b.vy += ny * 500
                    }
                    b.vx *= cfg.difficulty.hitSpeedMul      // medium/easy: slightly slower ball
                    b.vy *= cfg.difficulty.hitSpeedMul
                    powerHit = powered

                    // Impact feel: sparks, brief freeze and screen shake on hard hits
                    let outSpeed = hypot(b.vx, b.vy)
                    if vn < -150 {
                        spawnSparks(x: s.x + nx * radius(i), y: s.y + ny * radius(i), nx: nx, ny: ny,
                                    count: Int(min(6, 2 + outSpeed / 350)), speed: outSpeed)
                    }
                    let sizeF = radius(i) / cfg.slimeR               // bigger slimes hit with more thump
                    if outSpeed > 650 {
                        pendingShake = max(pendingShake, min(1.8, 0.5 + (outSpeed - 650) / 700) * max(0.6, sizeF))
                    } else if sizeF > 1.3 && vn < -150 {
                        pendingShake = max(pendingShake, 0.45 * sizeF)
                    }

                    touched = true
                    lastToucher = i
                    touches[i] += 1
                    if vn < -60 { onHit?() }
                    aiBias = CGFloat.random(in: -cpu.error...cpu.error)
                    rollBlunder()
                }
            }
        }

        // Anti-stall: a ball wedged between the net and a dome (or balanced on something) gets a nudge
        if hypot(b.vx, b.vy) < 70 && b.y > br + 3 { stallTime += dt } else { stallTime = 0 }
        if stallTime > 1.0 {
            stallTime = 0
            b.vy = 650
            b.vx = (b.x < C.W / 2 ? -1 : 1) * 160       // away from the net, onto its own side
        }

        // Speed clamp
        let sp = hypot(b.vx, b.vy)
        let cap = cfg.maxBallSpeed * cfg.difficulty.hitSpeedMul * (powerHit ? 1.4 : 1)
        if sp > cap {
            let k = cap / sp
            b.vx *= k; b.vy *= k
        }

        ball = b

        // Ground = point
        if b.y <= br {
            let scorer = b.x < C.W / 2 ? 1 : 0
            score[scorer] += 1
            Stats.shared.noteRally(touches[0] + touches[1])
            if onePlayer { awardPoints(scorer) }
            Stats.shared.save()
            onPoint?()
            if score[scorer] >= Int(cfg.winScore) {
                phase = .gameOver
                winner = scorer
                if onePlayer {
                    if scorer == 1 {                  // losing a match zeroes the score
                        lostScore = points
                        runScore = points
                        points = 0
                    } else {
                        runScore = points
                    }
                    pendingHigh = (scorer == 1 || cfg.level >= 6) && HighScores.shared.qualifies(runScore)
                    if scorer == 0 {
                        Stats.shared.d.matchesWon += 1
                        let t = Double(matchTime)
                        let old = Stats.shared.d.fastest[cfg.level - 1]
                        if old == 0 || t < old { Stats.shared.d.fastest[cfg.level - 1] = t }
                        if cfg.level >= 6 { Stats.shared.d.campaignsCleared += 1 }
                    } else {
                        Stats.shared.d.matchesLost += 1
                    }
                    Stats.shared.save()
                }
            } else {
                startServe(side: scorer)
            }
        }
    }

    // MARK: Scoring (one-player)

    /// 50 for a regular point, 100 for a winning shot (CPU never touched it after the player's last hit),
    /// 200 for an ace (player's serve, untouched by the CPU). Long rallies add a bonus, consecutive points
    /// build a streak multiplier (up to x2), and everything scales with CPU level and difficulty.
    private func awardPoints(_ scorer: Int) {
        guard scorer == 0 else { streak = 0; return }
        streak += 1
        let rally = touches[0] + touches[1]
        var base = 50
        var label = ""
        if lastToucher == 0 {
            if serveSide == 0 && touches[1] == 0 && touches[0] == 1 {
                base = 200; label = "ACE!"
                Stats.shared.d.aces += 1
            } else {
                base = 100; label = "WINNING SHOT!"
                Stats.shared.d.winningShots += 1
            }
        }
        Stats.shared.d.pointsWon += 1
        if streak > Stats.shared.d.bestStreak { Stats.shared.d.bestStreak = streak }

        let rallyBonus = rally > 6 ? min(200, (rally - 6) * 10) : 0
        let streakMul = 1 + 0.25 * Double(min(4, streak - 1))
        let mult = 1 << (cfg.level - 1)
        let raw = Double(base + rallyBonus) * streakMul * Double(mult) * cfg.difficulty.pointsMul
        let pts = Int(raw.rounded())
        points += pts

        popup = (label.isEmpty ? "+\(pts)" : "\(label)  +\(pts)") + (mult > 1 ? "   (x\(mult))" : "")
        var extras: [String] = []
        if rallyBonus > 0 { extras.append("RALLY OF \(rally)") }
        if streak >= 2 { extras.append("STREAK \(streak)  x\(String(format: "%.2f", streakMul))") }
        popup2 = extras.joined(separator: "   ·   ")
        popupTimer = 1.8
    }

    private func rollBlunder() {
        if cpu.flawless { aiBlunder = 0; return }
        if CGFloat.random(in: 0...1) < cfg.difficulty.blunderChance {
            aiBlunder = (Bool.random() ? 1 : -1) * CGFloat.random(in: 40...85)
        } else {
            aiBlunder = 0
        }
    }

    // MARK: Visual animation

    private func spawnDrops(_ i: Int) {
        let s = slimes[i]
        let R = radius(i)
        for _ in 0..<Int.random(in: 4...6) {
            let side: CGFloat = Bool.random() ? 1 : -1
            let life = CGFloat.random(in: 0.35...0.6)
            drops.append(Drop(x: s.x + side * CGFloat.random(in: 0.55...1.0) * R, y: 3,
                              vx: side * CGFloat.random(in: 90...300),
                              vy: CGFloat.random(in: 160...420),
                              life: life, maxLife: life,
                              r: CGFloat.random(in: 2.5...5.5), owner: i))
        }
    }

    private func updateVisuals(_ dt: CGFloat) {
        let k = 1 - exp(-5 * dt)                       // grow/shrink easing
        for i in 0..<2 {
            var target: CGFloat = 1
            if fx[i].grow > 0 { target *= 1.5 }
            if fx[i].shrink > 0 { target *= 0.6 }
            sizeAnim[i] += (target - sizeAnim[i]) * k

            let a = -800 * sq[i] - 26 * sqv[i]         // squash/stretch spring
            sqv[i] += a * dt
            sq[i] += sqv[i] * dt

            if fx[i].doubleJump > 0 && CGFloat.random(in: 0...1) < dt * 10 {     // constantly dripping slime
                let s = slimes[i]
                let R = radius(i)
                let rim = CGFloat.random(in: 0...1) < 0.7
                let side: CGFloat = Bool.random() ? 1 : -1
                let dx = rim ? side * R * CGFloat.random(in: 0.75...1.0) : CGFloat.random(in: -0.8...0.8) * R
                let ySurf = sqrt(max(0, R * R - dx * dx))
                let life = CGFloat.random(in: 0.7...1.3)
                drops.append(Drop(x: s.x + dx, y: s.y + ySurf * 0.92, vx: dx / R * 12,
                                  vy: -CGFloat.random(in: 5...50), life: life, maxLife: life,
                                  r: CGFloat.random(in: 2.5...4.2), owner: i, front: true))
            }

            if fx[i].fast > 0 && CGFloat.random(in: 0...1) < dt * 45 {       // light smoke off a sped-up slime
                let s = slimes[i]
                let R = radius(i)
                let life = CGFloat.random(in: 0.7...1.1)
                puffs.append(Puff(x: s.x + CGFloat.random(in: -0.7...0.7) * R,
                                  y: s.y + CGFloat.random(in: 0.05...0.6) * R,
                                  vx: -s.vx * 0.12 + CGFloat.random(in: -25...25),
                                  vy: CGFloat.random(in: 25...70),
                                  life: life, maxLife: life,
                                  r0: CGFloat.random(in: 4...7), r1: CGFloat.random(in: 16...24), owner: i))
            }
        }
        var smoke: [Puff] = []
        for var p in puffs {
            p.x += p.vx * dt
            p.y += p.vy * dt
            p.vx *= (1 - 0.8 * dt)
            p.life -= dt
            if p.life > 0 { smoke.append(p) }
        }
        puffs = smoke
        var alive: [Drop] = []
        for var d in drops {
            d.vy -= 1800 * dt
            d.x += d.vx * dt
            d.y += d.vy * dt
            d.life -= dt
            if d.life > 0 && d.y > -2 { alive.append(d) }
        }
        drops = alive

        if goTimer > 0 { goTimer -= dt }

        var live: [Spark] = []
        for var sp in sparks {
            sp.vy -= 900 * dt
            sp.vx *= (1 - 2.5 * dt)
            sp.x += sp.vx * dt
            sp.y += sp.vy * dt
            sp.life -= dt
            if sp.life > 0 && sp.y > -2 { live.append(sp) }
        }
        sparks = live

        ballAngle += ball.vx / max(cfg.ballR, 1) * 0.6 * dt               // ball spin follows its horizontal motion
        trailClock += dt
        if trailClock >= 1.0 / 90.0 {
            trailClock = 0
            if hypot(ball.vx, ball.vy) > 450 {
                trail.insert(CGPoint(x: ball.x, y: ball.y), at: 0)
                if trail.count > 14 { trail.removeLast() }
            } else if !trail.isEmpty {
                trail.removeLast()
            }
        }
    }

    private func spawnSparks(x: CGFloat, y: CGFloat, nx: CGFloat, ny: CGFloat, count: Int, speed: CGFloat) {
        let base = atan2(ny, nx)
        for _ in 0..<count {
            let ang = base + CGFloat.random(in: -1.3...1.3)
            let v = CGFloat.random(in: 50...170) * (0.6 + speed / 2500)
            let life = CGFloat.random(in: 0.12...0.26)
            sparks.append(Spark(x: x, y: y, vx: cos(ang) * v, vy: sin(ang) * v, life: life, maxLife: life))
        }
    }

    /// Where the ball will come down if nothing touches it (walls, ceiling and net included).
    func landingX() -> CGFloat? {
        guard phase == .playing else { return nil }
        var b = ball
        for _ in 0..<600 {
            advanceBall(&b, 1.0 / 120.0)
            if b.y <= cfg.ballR { return b.x }
        }
        return nil
    }

    // MARK: Power-ups

    func name(_ i: Int) -> String { i == 0 ? "P1" : (onePlayer ? "CPU" : "P2") }

    private func nextSpawn() -> CGFloat {
        CGFloat.random(in: cfg.powerInterval...(cfg.powerInterval * 2))
    }

    func resetPowerUps() {
        fx = [Effects(), Effects()]
        flask = [nil, nil]
        spawnTimer = [nextSpawn(), nextSpawn()]
        banner = ""
        bannerTimer = 0
        popup = ""
        popupTimer = 0
        powerHit = false
        powerBag = []
        sq = [0, 0]; sqv = [0, 0]
        wob = [0, 0]; wobv = [0, 0]
        sizeAnim = [1, 1]
        drops = []
        puffs = []
    }

    private func spawnFlask(_ i: Int) {
        let apex = cfg.jumpV * cfg.jumpV / (2 * cfg.gravitySlime)
        let maxY = min(170, apex + cfg.slimeR * 0.6)
        let y = CGFloat.random(in: 40...max(41, maxY))
        let x = i == 0 ? CGFloat.random(in: 70...430) : CGFloat.random(in: 570...930)
        flask[i] = Flask(x: x, y: y, life: 12)
    }

    private func tickPowerUps(_ dt: CGFloat) {
        for i in 0..<2 {
            fx[i].grow = max(0, fx[i].grow - dt)
            fx[i].shrink = max(0, fx[i].shrink - dt)
            fx[i].fast = max(0, fx[i].fast - dt)
            fx[i].slow = max(0, fx[i].slow - dt)
            fx[i].power = max(0, fx[i].power - dt)
            fx[i].noJump = max(0, fx[i].noJump - dt)
            fx[i].ice = max(0, fx[i].ice - dt)
            fx[i].doubleJump = max(0, fx[i].doubleJump - dt)
        }
        if bannerTimer > 0 { bannerTimer -= dt }
        if popupTimer > 0 { popupTimer -= dt }

        guard cfg.powerUps > 0.5 else { flask = [nil, nil]; return }

        for i in 0..<2 {
            spawnTimer[i] -= dt
            if spawnTimer[i] <= 0 {
                spawnFlask(i)
                spawnTimer[i] = nextSpawn()
            }
            if var f = flask[i] {
                f.life -= dt
                if f.life <= 0 {
                    flask[i] = nil
                } else {
                    flask[i] = f
                    let s = slimes[i]
                    if f.y - s.y > -6 && hypot(f.x - s.x, f.y - s.y) < radius(i) + 14 {
                        collect(i)
                    }
                }
            }
        }
    }

    private func collect(_ i: Int) {
        flask[i] = nil
        let p: PowerUp
        let forced = Int(cfg.forcePower)
        if forced >= 1 && forced <= PowerUp.allCases.count {            // testing aid (secret settings)
            p = PowerUp.allCases[forced - 1]
        } else {
            if powerBag.isEmpty { powerBag = PowerUp.allCases.shuffled() }
            p = powerBag.removeLast()
        }
        let o = 1 - i
        let d = cfg.powerDuration
        switch p {
        case .grow:       fx[i].grow = d;     banner = "\(name(i)) is BIGGER!"
        case .shrinkOpp:  fx[o].shrink = d;   banner = "\(name(o)) is SMALLER!"
        case .fast:       fx[i].fast = d;     banner = "\(name(i)) is FASTER!"
        case .slowOpp:    fx[o].slow = d;     banner = "\(name(o)) is SLOWER!"
        case .power:      fx[i].power = d;    banner = "\(name(i)) hits HARDER!"
        case .noJumpOpp:  fx[o].noJump = d;   banner = "\(name(o)) can't JUMP!"
        case .iceOpp:     fx[o].ice = d;      banner = "\(name(o)) is on ICE!"
        case .doubleJump: fx[i].doubleJump = d; banner = "\(name(i)) can DOUBLE JUMP!"
        }
        bannerTimer = 2.2
        onPowerUp?()
    }

    // MARK: CPU – prediction

    /// Ballistic prediction (closed form, folds off the side walls). Returns x, vx, vy where the
    /// ball comes down to height h.
    private func predictClosed(_ h: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        let b = ball
        let g = cfg.gravityBall
        let disc = b.vy * b.vy + 2 * g * (b.y - h)
        let t: CGFloat = disc > 0 ? max((b.vy + sqrt(disc)) / g, 0) : 0
        let lo = cfg.ballR, hi = C.W - cfg.ballR
        let span = hi - lo
        let raw = b.x + b.vx * t - lo
        let k = (raw / span).rounded(.down)
        let u = raw - k * span
        let flipped = Int(k) % 2 != 0
        let x = lo + (flipped ? span - u : u)
        let vx = flipped ? -b.vx : b.vx
        let vy = disc > 0 ? -sqrt(disc) : b.vy
        return (x, vx, vy)
    }

    /// Full simulation (walls, ceiling and net) – used by the higher levels.
    private func predictSim(_ h: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        var b = ball
        for _ in 0..<600 {
            advanceBall(&b, 1.0 / 120.0)
            if b.vy < 0 && b.y <= h { break }
        }
        return (b.x, b.vx, b.vy)
    }

    // MARK: CPU – shot planning

    /// Would a hit at contact offset f (sine of the contact angle, positive = slime behind the ball)
    /// send the ball over the net and onto the opponent's side?
    /// Where would the ball come down after a hit at contact offset f (sine of the contact angle, positive = slime
    /// behind the ball)? Returns nil unless it clears the net and lands on the opponent's side.
    private func shotLanding(_ i: Int, _ bx: CGFloat, _ vx: CGFloat, _ vy: CGFloat, _ f: CGFloat, _ R: CGFloat) -> CGFloat? {
        let br = cfg.ballR
        let D = R + br
        let ny = sqrt(max(0, 1 - f * f))
        let sign: CGFloat = i == 0 ? 1 : -1
        let nx = sign * f
        let vn = vx * nx + vy * ny
        if vn >= 0 { return nil }
        let hm = cfg.difficulty.hitSpeedMul
        var rvx = (vx - 2 * vn * nx) * hm
        var rvy = (vy - 2 * vn * ny) * hm
        let sp = hypot(rvx, rvy)
        let cap = cfg.maxBallSpeed * hm
        if sp > cap {
            let k = cap / sp
            rvx *= k; rvy *= k
        }
        var b = Ball(x: bx, y: ny * D, vx: rvx, vy: rvy)
        var prev = b.x - C.W / 2
        for _ in 0..<900 {
            if advanceBall(&b, 1.0 / 120.0) { return nil }
            let cur = b.x - C.W / 2
            if prev * cur < 0 && b.y < cfg.netH + br + 8 { return nil }
            prev = cur
            if b.y <= br {
                let onTheirSide = i == 0 ? b.x > C.W / 2 : b.x < C.W / 2
                return onTheirSide ? b.x : nil
            }
        }
        return b.x
    }

    private func shotOK(_ i: Int, _ bx: CGFloat, _ vx: CGFloat, _ vy: CGFloat, _ f: CGFloat, _ R: CGFloat) -> Bool {
        shotLanding(i, bx, vx, vy, f, R) != nil
    }

    /// Picks where to stand so the planned hit is safe, even if the slime stops a few units off.
    /// Aim-away levels choose, among the safe shots, the one landing farthest from the opponent.
    private func chooseTarget(_ i: Int, _ px: CGFloat, _ vx: CGFloat, _ vy: CGFloat, _ R: CGFloat) -> CGFloat {
        let D = R + cfg.ballR
        let sign: CGFloat = i == 0 ? 1 : -1
        let (lo, hi) = bounds(i)

        if cpu.aimAway {
            let foe = slimes[1 - i]
            let foeX = foe.x + foe.vx * 0.4
            var best: (score: CGFloat, sx: CGFloat)? = nil
            for k in -4...18 {
                let f = CGFloat(k) * 0.04
                let sx = min(max(px - sign * f * D, lo), hi)
                let fe = sign * (px - sx) / D
                if abs(fe) > 0.9 { continue }
                var ok = true
                var land: CGFloat = 0
                for m in [-0.07, 0.0, 0.07] as [CGFloat] {
                    guard abs(fe + m) < 0.99, let l = shotLanding(i, px, vx, vy, fe + m, R) else { ok = false; break }
                    if m == 0 { land = l }
                }
                if ok {
                    let score = abs(land - foeX)
                    if best == nil || score > best!.score { best = (score, sx) }
                }
            }
            if let b = best { return b.sx }
        }

        let candidates: [CGFloat] = [0.37, 0.30, 0.44, 0.23, 0.51, 0.16, 0.58, 0.09, 0.66, 0.0, -0.12, 0.72]
        let margins: [CGFloat] = [-0.15, 0.0, 0.15]
        for f in candidates {
            let sx = min(max(px - sign * f * D, lo), hi)
            let fe = sign * (px - sx) / D
            if abs(fe) > 0.9 { continue }
            var ok = true
            for m in margins {
                if abs(fe + m) >= 0.99 || !shotOK(i, px, vx, vy, fe + m, R) { ok = false; break }
            }
            if ok { return sx }
        }
        return min(max(px - sign * 0.37 * D, lo), hi)
    }

    private func computeTarget(_ i: Int) -> CGFloat {
        let R = radius(i)
        let br = cfg.ballR
        let b = ball

        aiChasing[i] = false

        // Serving: stand just behind the ball so the serve always clears the net
        if !touched && serveSide == i {
            let D = R + br
            let sign: CGFloat = i == 0 ? 1 : -1
            let candidates: [CGFloat] = [cpu.serveSin, 0.37, 0.30, 0.44, 0.23, 0.51, 0.16, 0.58, 0.09]
            let foeX = slimes[1 - i].x
            var bestF: CGFloat? = nil
            var bestScore: CGFloat = -1
            for f in candidates {
                let ny = sqrt(max(0, 1 - f * f))
                let vy = -sqrt(max(0, 2 * cfg.gravityBall * (Game.serveDropY - ny * D)))
                var ok = true
                for m in [-0.05, 0.0, 0.05] as [CGFloat] {
                    if !shotOK(i, b.x, 0, vy, f + m, R) { ok = false; break }
                }
                if !ok { continue }
                if !cpu.aimAway { return b.x - sign * f * D }
                let land = shotLanding(i, b.x, 0, vy, f, R) ?? foeX
                if abs(land - foeX) > bestScore { bestScore = abs(land - foeX); bestF = f }
            }
            if let f = bestF { return b.x - sign * f * D }
            return b.x - sign * cpu.serveSin * D
        }

        let onMine = i == 0 ? b.x < C.W / 2 : b.x > C.W / 2
        let home: CGFloat = i == 0 ? 240 : 760
        let h = R + 5
        let (px, vx, vy) = cpu.better ? predictSim(h) : predictClosed(h)
        let lands = i == 0 ? px < C.W / 2 : px > C.W / 2
        if !(lands || onMine) {
            // Nothing to hit: go and grab a power-up flask if there is one
            if cfg.powerUps > 0.5, let f = flask[i] {
                aiChasing[i] = true
                return f.x
            }
            return home
        }

        if cpu.solver { return chooseTarget(i, px, vx, vy, R) + aiBlunder * (R / 55) }

        let off = 0.37 * (R + br)
        return px + (i == 0 ? -off : off) + aiBias + aiBlunder * (R / 55)
    }

    // MARK: CPU – control

    func aiInput(side i: Int) -> PlayerInput {
        var inp = PlayerInput()
        guard phase == .playing || phase == .serving else { return inp }
        let s = slimes[i]
        let R = radius(i)
        let b = ball

        aiClock[i] -= C.fixedStep
        if aiClock[i] <= 0 {
            aiTarget[i] = computeTarget(i)
            aiClock[i] = cpu.aimAway ? 1.0 / 45.0 : 1.0 / 120.0      // aim-away planning is heavier, update less often
        }

        let serving = !touched && serveSide == i
        let dead: CGFloat = serving ? 2 : (cpu.solver ? 4 : 10)
        let dx = aiTarget[i] - s.x
        // Account for braking distance so the CPU doesn't overshoot
        let fr = brakeFriction(i)
        let stopDist = s.vx * s.vx / (2 * max(fr, 1))
        let movingToward = s.vx * dx > 0
        if abs(dx) > dead && !(movingToward && stopDist >= abs(dx)) {
            if dx > 0 { inp.right = true } else { inp.left = true }
        }

        if aiChasing[i], let f = flask[i], !serving, s.y <= 0, abs(f.x - s.x) < 40, f.y > R + 5 {
            inp.jump = true
        }

        // Ball resting against me (e.g. wedged between the net and my dome): pop it with a jump
        if !serving && hypot(b.vx, b.vy) < 60 {
            let resting = i == 0 ? b.x < C.W / 2 : b.x > C.W / 2
            if resting && hypot(b.x - s.x, b.y - s.y) < R + cfg.ballR + 10 { inp.jump = true }
        }

        if !serving && cpu.jump {
            let onMine = i == 0 ? b.x < C.W / 2 : b.x > C.W / 2
            let bdx = b.x - s.x
            if onMine && abs(bdx) < 75 * (R / 55) && b.y > s.y + 30 && b.y < s.y + R + 110 && b.vy <= 250 {
                inp.jump = true
            }
        }
        return inp
    }
}

// MARK: - Sound

/// Pre-loads short sounds and warms them up so the first hit doesn't stall.
final class SoundBank {
    private var pools: [String: [NSSound]] = [:]
    private var next: [String: Int] = [:]

    init(names: [String], data: [String: Data] = [:], copies: Int = 4) {
        for n in names {
            guard let base = NSSound(named: NSSound.Name(n)) else { continue }
            var arr = [base]
            for _ in 1..<copies { if let c = base.copy() as? NSSound { arr.append(c) } }
            pools[n] = arr
        }
        for (n, d) in data {
            var arr: [NSSound] = []
            for _ in 0..<3 { if let snd = NSSound(data: d) { arr.append(snd) } }
            if !arr.isEmpty { pools[n] = arr }
        }
        // Silent warm-up so the audio system is already spun up and the files are decoded.
        for arr in pools.values { for snd in arr { snd.volume = 0; snd.play() } }
        let all = pools.values.flatMap { $0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            for snd in all where snd.volume == 0 { snd.stop(); snd.volume = 1 }
        }
    }

    func play(_ name: String, volume: Float = 1) {
        guard let arr = pools[name], !arr.isEmpty else { return }
        let i = (next[name] ?? 0) % arr.count
        next[name] = i + 1
        let snd = arr[i]
        if snd.isPlaying { snd.stop() }
        snd.volume = volume
        snd.play()
    }
}

/// The three landing splats, embedded so the game is a single self-contained source file.
enum EmbeddedSounds {
    static func all() -> [String: Data] {
        var out: [String: Data] = [:]
        for (name, b64) in [("splat1", splat1), ("splat2", splat2), ("splat3", splat3)] {
            if let d = Data(base64Encoded: b64) { out[name] = d }
        }
        return out
    }
    private static let splat1 = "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Xv9f/3H/cP9X/zD/V/+C/3P/i/+M/4X/kf+I/77/of+Z/5b/bv92/2//RP9s/5b/vf+x/7H/1v+8/+b/0v+1/9P/vf/U/9b/t//J/6T/oP/O/7//1f/I/7T/zP+z/6j/yf+3/6n/qf+u/83/4v/Q/9b/0P/f//j/6/+5/9D/3P/W/9H//v82AEAAAABQACwABwDV/+b/IQAAABAAGQANAB4A+f8KAAAABQD6/8///f/6/wIA5f+s/63/3//q/8D/qf+f/3//l/99/4T/mf+c/9v/qP/G/8r/f/+Y/5//jf+T/5P/uP/I/6D/gv+B/3f/Vf9S/3b/df91/7L/pP+r/5T/lP+i/5j/2P+m/67/9v+b/6z/nv+w/6n/of/k/67/ov/l/9//DwARADAAMAAsAFAAKQAjADgAOQBhAFQAUwBUADsAZgBrAGAAhwBlAJsAjwCnALYAegCoAJQAowCkAH0AtQCfALEAzwB/AMAAygCZAKcApgCwAKYAtACaAHMAiQChAJoAuQCeAKEAuwClAMIAxQDLAN0A5gDjALsArgCwAMIA5ADcAP4AHwEOAd0ADQEzAUwBOQE1AUYBJwEsAQ0BJAEtAVsBUgFDAT0BCwEVAdsABgEKASkBJAETAScBNAE1AVMBWAEoAVoBZgFYAWABXwFqAU0BQQFOAVcBXgFuAYoBbQGaAckBmwFsAX8BfQFxAZABlgF/AYEBkQGLAU4BLQE4AUkBPgEaARgBEwE2AUMBUAFkAXYBbAEeAQ8BHAHyACgBJwEjASkBYAFnAS0BGQELASEBFwEVARgB3ADIANgAyQCgAJ4AjQCFALcAsQCOAKUA2QCnAI0AoACYAHUAZgBpAE8AXAA7ACQAUwBUAFsAagBIAHAAZgBQAGAAcwCLAH8AaAB8AJUAjwBsAG4AaQB1AI0AZQCJAIIAhACkAIsAiACcAKEAfQBrAIwAdwBiAGQAgQBvAGEAbABuAFUAggB2AIIAeABMAF8AXwBfAE0AVgBbAFwAKgBMAHcAegB0AGIAfwBFACUANgAwACwAWgB9AHoAaABdAFYARgBKAFUAgwB9AIcAqgCvAJkAbQBeAG8AcQBPAEsA3v8TAE8A0P/l/7f/5/8jAAUABQAHAPH//f8nABUA3P/q//j/HwAVAAUAAQDH/8v/3v8CAOr/4P/p/93//f8uAEwANwAoADwALgBBAJkAtACcAJEArwCqAKEA0ADSAAABAQHvAP8A+QAXARABLQFgAUIBXgFDATYBWwFRATwBTgFiAXUBawFbAV0BVAEdAR4BAgH+ABQB5wD1ANUA/ADiANEA6wDRALMArgCvAKEAjAB/AHwAcgBdAF0AWwBiAHQAXgBMAFsAXgBKAGcAcgBAADQAJgAFAPT/0v/u/wQACQAKAPv/5P/3/yMAJwAOABcADwD9/wwA+v8UAB0AHADZ/9//FQANABQAOABHABUA+f89APX/3P/m/+7/5v+1/8f/p/+Y/+v/+f/e/9z/DgApAD0AIgAhAOr/JQC4/1QAE/+c/+IAqf12BFD9u/1BAur/F/8v/psAfwFO/4X/NANU/SsCEwCy/xMB1v55Ae4A3/+fABwAZAF4/zwAvwCMASL/EQCfAaT/jwC/AKQATACS/64AywB9/+wASACTAE4Am/+rAB4Atf9vAEoAawCzAC0AlwCdAEsApABiAGIASwBQAEMACABtAHMANwDQAPIAigDWAOwA0gAPAesAxwAbAQkB8gAYAdEA3QDZAKQAyAC3AMUAvACqANQAwACmAJ4AqgChAJcApgCkAKgAuQCaAHsAYQBiAE0AQwA1AD8AYABgAFMACgA/AAwAKQBSAGkAVQBYAEQAJQAtAAcAFgA2AB4ALQAGABcAOAApAE8AQwAxAG8AWABAAEYAMwBaAB8ALAB/AOX/iQCWANP/fwBYAOz/ZAAgAPz/GAAFAA4ACADo/+z/DQDf/8z/5f/p/5P/vP/M/1j/pf+i/1j/yP+n/2f/z/+o/4f/3P/v/63/5v/2/6f/yf/9/8z//f8WAPj/NwA5AAYATwBHAEYANgBMAG4AVgBbAFwAbQBpAGsAewCEAK0AowCxAKgAowDUAL8AxwCjAJ0ApgB6AHcAdwCFAH4AdACKAJUAqwC1ALgAgwB4AIcAkgCYAIoAbABhAGcAcAB7AI8AiAChAKYAuQDOALAAqwCPAJkAkACAAHUAYgBDAF0ATAA9AFQAVgA/ACkATQA/AEAAYQBcAE4AUQBIAEEAKQBNACsABQAwABgABwAMABcA8P/W/8X/4v8CABIAHQBLAEYAFgD1/9L/2P/h/9P/5f/u//3/+f/t/+j/yf+0/8P/vv+i/5T/qf+8/6f/lP+d/3L/dv+T/47/iP+N/5P/if97/2f/Uv82/yf/9P7n/sL+G/5i/UH8VvvU+m/6sfo0+yT8zfym/cz+Of+u/+r/AwCw/2r/sf9V/zj/L/8V/6n+lv79/hr/W/+1//j///8xAJsA2wALAUABDgGoAFcABgDR/5L/g/9+/3j/yf/z//z/AgD+/yUACAAOAGwAXQBZAHAAbABlAC0AHgASAAQALgA5ACoAOQBGAEsAVQCXAL4AsACoALsAngCTAJYAgQB1ADMACQDs/97//v/U/93/+//+/x0A8f/j/+T/7v/+/+j/r/9t/zf/G/8W/+r+9/7m/tf+9P7w/iv/RP9q/7T/of++/8j/of+6/4T/bP9w/13/VP9Z/3H/Vf9I/1z/bf9w/4//rP+Y/3v/h/+L/1z/Lv8p/z7/R/8n/xT/Gf8o/0z/ff95/33/eP+t/7v/pv+b/83/1//w/9z/1//I/9j/0/+p/57/qP+d/5L/sf+2/73/1v/p/w0AHAAPACUANAAmAP3/6v/p/9b/0P/w/+n/3v/n/9L/3P/b//3/+P/r/xoAIQDL/xIADQDw/xgAKwBBAPT/HgAMAP//YAB3AFoAeQCdAJMAZAAsABsAIAAYAAUACgDf/zwAXQAqAEcAYwBHAB0ACQAaAA0AJABEAEsAJAA6ACsAEQACABAADQAJABsANgBTAF0AhgCMAHIAgwB2AGsAkwC4ALkA8QAFAfgA9ADMAL4AwgC3ALsArACJALgAzgC5AL4AwgDIAMEAxwC7AL4AwQDdAOMAoQC8ANcAzgDNAMEAngCFAEAAOgD//xUATwBWAEIAVwCCAHgAnAC3ALEAfgCHAFoATQBbACcAAwD3/zMACwCs/xAApP+F/3n/j/+T/6T/m/+M/3X/S/+E/0j/TP9s/2b/f/9Q/0H/Q/8v/z//Df8f/0D/OP/h/uL+FP/q/vX+6/70/gL/Df8+/xr/FP8J/+f+vP79/hH/2v71/h7/Af8V/yX/Gv8P//b+Df8Y/yn/If8N//v+Lv9I/yv/Qf8v/zf/Uf9W/3j/jf9z/53/lf+H/3r/l/+T/4n/nv+r/7L/sP/o/8L/uv/N/8r/5f/d//X/uP+p/6b/yv/B/6P/t/+Y/4X/iv9d/1b/Q/9b/23/d/9X/3D/fv9F/2b/UP9n/3b/a/9K/yH/Bv8J//P+7v48/zH/F/9I/zD/C/89/zD/F//p/hP/EP8A/xr/Df8Y/wD/7/4a/x3/K/8d/xn/t/6C/sj+1P7b/tf+/P79/tj+/P6x/pX+jP6I/or+tv7B/rX+yP7b/rv+iv63/rz+j/6S/rf+rv6e/pr+o/6o/tn+6P7c/pr+vP7T/q/+3v7M/v3+9/75/jv/wf4E/1P/HP8+/37/lP9v/4j/hv91/4j/gf+N/1X/gf+e/2H/Yf+V/5n/nv/F/8f/wf8BAPj/iP97/4X/hv9z/4r/tP92/4H/y//G/7L/uP+S/7L/6v/o/9j/3f/4/9//7//V/wgANAAiAP7/BAATABIAUwBgAGUAWgCjAJ0AiwCNAIEAkgBhAGAAfgBsAGAAgwCIAHsAggCkAJ8AhQC9AOQA6wDwAOEAzADHAOwAvgC7AOMA6ADjAAgBQgEKAe8A/gDmANoAzwDTANIA3AAAAeIAsgCvAMMAoACKAHwAYAB1AHsAhwBoAFEAiQB5AHMAdwBAAGUAhgCFAHgAgACeAJEAiABMAEgAWwBFAA4ABwA4ABQAPAAjAAQADADs/9n/9P8JAAwA9P/O/7b/x//d/83/y//w/wUABwAYAAcADwAnADkAJAAZABoANgAkADcATgAkACYAXwCPAF8AaABsAEoAVgCBAFAAewCBAG8AWABMAH8AYQBcAFgAhQC1ALwA8gD1ANYA+gDlAOcA6ADpAN0A0QDKANQAtACFAFsAogCzAKcAswCFAHsAdwBiADoAKgAQADYAJwAkAPz/sP+t/4T/f/+M/8v/sv+o/83/xv+r/37/j/91/3j/hv+c/7f/i/+h/6j/pf+f/8P/lv99/8X/o/+R/4n/gv93/3b/qP99/3v/dv9t/zT/RP9k/1f/UP9s/0z/Ff9M/0b/Wv9y/23/Yv8w/27/cf9S/5T/lv9r/0L/Wv96/zn/cf+D/1f/d/+V/5n/f/+u/8L/ov+W/8D/1f/N//7/+P/O/+7/8//i//H/FwAjAA0AJgAAAO//FQAGAPf/6/+5/8L/ov+R/6r/rv+i/7D/i/+b/43/af9l/1H/QP9A/yb/8P7L/tL+v/7u/vP+x/7A/sn+5v7j/v7+B/8a/zn/Nf8r/wv/Jv8R//v+BP/z/uf+8f7r/u3+Af8c/yr/HP/e/sT+1/76/vL+/v4C/+7+IP8p//7+Bf8p/zb/Hv8d/x3/+/7j/vH+BP8F/+D++v7r/vP+DP8r/0r/Of81/13/aP+X/7T/sf+m/4X/kf+H/3//l/99/6L/o/+G/5z/s/+x/6P/0//g/8z/wP+z/67/wv+9/9f/3//R/wMA4f+z/5n/of+b/6P/m/+S/5D/ff+J/5X/if+J/1//af+T/3n/IP8+/1H/Vv9u/2r/Vf83/0n/Cf/9/i3/Gv9D/3j/ef9l/1P/ZP+F/2L/kf9c/wT/Pv9i/2D/ZP9w/2H/cf9q/z//Rv9i/3D/e/9x/47/c/99/5j/nv+I/3f/fP9y/3X/df9k/1r/cf95/2X/bf+E/37/h/+h/6H/UP9//5T/W/9u/37/mf+b/27/Zv9T/1n/k/90/2n/oP/N/7X/k/+j/33/kf+c/5D/Z/9e/6H/mP+2/+T/HQAkAAIA+f/v/8//8/8MAOj/4//r/+//6P8AAAoA5f/m//z/+P/h//7/CQDp/wsAGQADADsARAANACYAZwAuAPb/IAAfAPb/3P8DAAkA2v/Z/wYAEwAGAP//2v/G//j/+f/6/9j/zf/k/7j/r/+d/4T/if+9/67/uf/K/7v/cv+j/5b/VP9y/2f/cv9C/27/TP8q/zf/Gf8e//z+8/4N/yn/IP8W/yr/8f7Z/uj+xP7P/u/++P4j/yP/JP8i/wH/Kf/7/uj+Jv8R/yT/M/8y/wn/8v7y/gT/Of9C/2v/pf99/1L/Y/91/3j/Jf84/4P/Uf90/3//e/+u/5n/uf/Q/8f/3P/j//T/6//j//z/9P/W/9H/x/+s/8f/+v8vADMAEQANAO7/7//0//f/4f/g/9D/3//G/6n/j/+x/8P/y/++/8r/BwA1AFgAXABmAEoATwAXAAoADgD+//z/EAAjAEAACQDx/yQABAASAAsAFAALAAcAEwD+//L/BgDf/9L/4//S/8//0P/g/+H/1/+q/6X/u//L/9f/7P/W/67/ev9J/x7/L/9o/0H/YP9u/0n/Vv9r/7P/mv9j/2f/P/8c/yD/aP9a/1j/jf+M/3L/Z/+O/7X/1f/N/7v/nv9k/37/eP+d/97/7//0/9T/zf/I/77/9f/y/8T/5v///+3/3f/1/8v/vP/b////uP+r/9//BwD4/+z/9//4/8n/4v/j/8H/4v/k/w0AEQAQAAkAFAAqACIA/f/b/9f/3v/e/yoAXwBPAHIAiQBvADEAIQAzAEgAagCZAEgA/P8rAB4ABQBkAI8AVwBCAIMAbAB/AEQA9P8GAPj//P/5/wEA/v/8//r/9//8/wIAAgD///3/AwAEAAQAAgAEAP//+v/9//3//////wAA/f8BAAQA+v/8/wcAAgD9/wUABAADAP3//f/+//r//v/+//r///8AAP//AAACAAAA//8BAAAAAAABAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAEAAAAAAAAAAAAAAP//AAAAAAAAAAD//wAAAAAAAAAA/////wAAAAAAAAEAAQAAAAAAAAAAAAAAAAD//wAAAAAAAAAAAAAAAAAAAAAAAP//AAABAAAAAAAAAAAAAAAAAP//AAAAAAAAAAAAAP////8BAAAAAAAAAAAAAAD//wAA//8AAAAA//8AAAAAAAAAAP//AAAAAAAAAAD/////AAAAAP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/////wAA//8AAAAAAAAAAAAAAAAAAP////8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//AAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAA//8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
    private static let splat2 = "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AwD9/wIA5f8EABAA2f8ZACAA///c/+v/AQDw/y0ADwD//xQA8v8MAAEA//8CAA4AHgDo/+r/+//u/wUAGgDw/wIA+f/0/0MA3f8MAPb/CwANAPH/CQDV/wEAEQAEAPf/9P/n/xwAAwD0/7z/HwBnAM//CgAEAAwAFgARAAcAEQDd/8T/7v8pABwACgD5/+v/9P8AAPv/BwD0//D/BwD+//H/9v/z//D/+P8AABYAEAAGAAMADADq//P/DADq/wIAFAALAAgA8P/7/wIA+f8FAA4ADwAAAPP/AgAQAAQADwAIAOj/9f/x//T/CgD9//z/+//3/wgAAAAKABQACAD3//r/AgD6/wYAAwARAPv//////+3//v8BAAsA+f///wcA/v8RAPr/BgADAPP/AQAEABAA/f/9/wAA+f8DAPz/+f8FAAAAAwD///j/9f8BAAcAAgAEAPf/9P8FAPz/CQAHAPv/+v/9/wcACAAOAAEA+f/5//j/BAD//wAAAQABAP//AQAEAAMA+v/9/////v/9/wIAAQD+//7/+v///wMA/v///wEAAAABAP//AgAAAAAAAwD9//////8AAAEAAAD9/wIA"
    private static let splat3 = "UklGRuZHAABXQVZFZm10IBAAAAABAAEAwF0AAIC7AAACABAATElTVBoAAABJTkZPSVNGVA4AAABMYXZmNjAuMTYuMTAwAGRhdGGgRwAALgAyADsAQwBIAE8AVQBbAF8AYQBgAF0AWwBYAFQAUQBMAEkASABHAEoATwBVAF0AZABrAHAAdAB2AHcAdABuAGUAWgBNAEAAMwApAB8AGgAaABsAIAAnAC8ANwA/AEUARwBHAEMAOwAvACMAFAAHAPv/8f/r/+j/6v/w//f/AgAOABkAIwArAC8AMAAtACgAIQAXAA4ABQD9//n/+f/6////BQAOABcAHwAmACwAMAAxAC8ALAAnACEAHQAaABoAGgAdACMAKAAxADoAQgBJAE4AUQBTAFMAUQBOAEwASQBGAEcASABNAFIAWQBhAGgAbwB1AHkAewB7AHgAcwBvAGcAYQBaAFIAUQBLAEkASQBLAE4AVABaAF0AZABqAHAAbwBtAGoAZwBgAFcATgBHADkAMgApACYAJgAjACoALwA4AEYAUQBbAGQAaQBmAGcAWgBOAEMAKgAVAAIA7//r/97/2f/m/+7/9P8CABUAJQA2ADcAOwA9ADIALwAWAPn/6P/b/9T/xv+7/7n/vP/K/+b//f/+/w8AKQAtADIAMQArAB4AEwAHAPz/5P/u/+z/9v8DAAMAGwAtAEIAVgBYAF4AZwBjAGEAUABCAEEANAAuABUAFgAnACkANABDAFEAVQBkAGwAYABgAE8ANABAAC8AHQAaAAwAEgAXAAAAGQAaACYAMwA4AEMAOgA/AEcAPABDACoABwAVAP7/8v/l//P/CADx//b/9P8JABoA/v8eABIAIQAYAAkABwAAAPL/0v/L/8j/sv+R/6T/kv+y/67/p//d/8f/4v/q/9X/5P/T/7j/vP+7/7X/k/+X/3L/d/+R/33/eP+T/5n/wf/L//D//f8LACoAIAANABAA5f/b/97/1//e/77/wP/y//H/BAD0/wEAMgBFAFoAYwBUAFsASgBPAEIA9v/s/wUABwDh/83/0f/y////GABKAHgAWwCGAF4ARAA9ACYANAAlAAoA2P+v/8v/DAAOAAMAIwAbACwAVgBGACsAVwA6AFAASwBGAFwAFAASAEQATAA/AEsAWwCNAKwAtgDyAPgA2QDpAMoAugDCALQAigCAAKMAoQCqAL8AuwABAQoBDgGKAbQB7gFEAjkCTAIPAu0BEQL8ARMCLwJbAkYCbwKwArgCngL1AggDKANkA0UDMQOBA8wDVANkA1UDQAOYA4YDigO4A8IDzgOYA9YDNAPRAygE+gN3BCsEgASkBD8FnQUJBTUEwgO/AyIEfwTmAxkEPwT0BEwEmAT7BPMDAgRTBMIEogRwBKcEKAVaBEEFLwW1BKcEdgY3Bq4FLgiuB4oH5AdvCWALrAoSC6IL4Qo3CvQK9QvHC8YL+QqkC1gMdwvLC2MMZwtICSQH9gbzBgUIzAbpB3AHTwdZBx4Ijwc4CMcGSQNlA8IGBw3sDhILmwa6CeAN8w2eDEsOOg2cDO8JJAw/EVwOWArcC5UO6w04D3oQnRRVFRUPgAoYC5oMMgv6CJoMgBGNEOENpA5ADgUNeAyYDHQMkgxQDZ8P/BHcEQsSehFLEnERow40DZ4NLRMUHMceShq5Eq0T2B6SIJAcpxdGF4IbayBWG34VnBQpEjYXsxfVF5sYcRDSDVIM6wxjF3gZhwzhCo8IEgmvDJAGlggeCXX+HQRbELMNuwv3BssBwQ46DFQJERFdDBINYReZDogQFRL5ExkUrAsMDo4Otg2BD3QLBgv8B14GwwqiDIgKNAvqCIwGtA+QGvwQ0gElBFINwRJ0Brr+yvUA+S8GDAklAef44efT8BDj9NEP+PUHxfSy64nQHNZg5ErKFN8sB4MPYwcXAxj0GgAdD+f3BAyhB0nqofMJ8TAN4Rnf/XkCuuiOvV7Sx/F7KyAN4tKQ94wXgy6PHGkaKxjkKOYe/g6UAfPqWOf/8AjhR8+dxJzOGsCa3jvvxeBO8TrLYtxw3mzOX95DuJrBjdGW3SICqQUtCREMqgxK/7rmYtzL1ULWQsc31MUAlSVKLCAqzADZ5EXmZMmFugTEycBiy6oXOBIkJbsj7QeJLHwJuv6U1GvJbekpIgwmahu6An72+huW3XT5DMmev6fLb7x+ylu0n68S4HUUZwpnImkkwBFcHAAh6w76E5s5YxspGsYZzimeKPfqCMqSwcW/iswFx+6hiMB+3ibLGN5Y4n3Undjy1a/OO9lp6qTrbvdQCckWsjXvPNgyZRYgIcwwoDmEDWAh+geTzV251cWSxnzdVB47It8Ljw0mItEYQf3wCVUzW/J14JgjjifXHCAciS4bUrgjs++dJ5EHYdVhwVbPUcM/v3eyl8oPyCHIHdTAw4nJ2r/pwmnH8a3XuNuuN/av5sjJhd2dJqxCyCBw8X3RHs8kuHjPYMi6+pA18jDnPuJYCTzxJGwO4xaXNCb8ZRdSPrVBNzBjRPdKuDl6QCNGeSpCLIVDdDOvO7Y+GS9vImIq4CCK8lfedcN05lz61djFF8Qsk9xMB2w5DilPQnE+GxKVJPRHljLfOuso0CfPDYkEBDR2NucftBzVLWIbuyA2RA8+qjVgKvJJpTReKvcykDjFQ6ItPDVvOpoZAAi4J38j5QvQ2NHqSv+D91rmwvdREcz7HBMBGfrgVeoJFoTlR/FsAFIYbwHz3oTqmPpq5cu/rMPc663Qw+qHEYrfH7gQ3jz6QP4m/XMD/OxC2kHI5sbdzYHvh+3O+knWIN7E953OCdlV03e/2b2PvUXJmtHfyd7SAtBr3Wjjv8xP8rjsM/Wv9BPGU74Q7InmZsi8xp/JM8QmvCC7qMl1x/7QrM6KvefBPNjIxOrHXeAx16LLrdab2O6/V7oPyufaQrm5wZ7XVMh9wI/Yn9JZ2hzXF83S0HHZVsxTyePWZcYywrfTrdevxjjIDcgrwxPOHsrsyq3Ly9D8zJPJmry8xz/IH8duw0fXtgPd+cDpJcXSwyrGyb8Y2DHZ98u00B/UNMAMwk3MdMsOyy7EWL1R1J/Q/8qTzYPR6NlA4GPcY+xb+j8BBDIYMIz+NOuN61jbCtNBy23LOtDI0gnI086o0/bJWsTVzsHakdyZz+7jTfFNzjradt1p32b/HOXYzCHdt+y//ofzb/0BBt0Lhw3KFPQQXxrfMnYupDOAK4gswELQM2smLxoRDDAQpBFtDtsEfQAr/xz+Lf+G9ZD7r/du+PL02urDBzYH3PbX70Dxk/LzDfYQuR0zKRcSMBXZLckndSsKLtQlIx/zJTA6ji5WJQEsTTSELRo2Qy9qOPU7KCjqHwEjZBWCA40PxAX6AR8Y5Qoz8B/2I/7WDkQe2h3+FwwqnSAGJEUxohlRI9gbRSpiLgcwIzj/I9MYjCAOGvQbLzCjNr4hUixcLeAjfSYEEuMqv0IBPVMyASxiI5AnHTKhQA9JaD0CMgQ6SzRUJqAj5DIgLkcofjRzQbA7bCBGJmUwrS4JPYQ32j0IMyAugTD+LJswsSr4N5M1qCaZJ6s5dT4KQa49iC8+Mo43fjhINvUkOTLdNhArdinULe0nmRt/HGEpcjCjIsE2nDgLNdk03EEpNnYuni9SI3MYcSZgKDIkeRnzD3UsjSb8Gicf8ChhLkAsJiP/MMcztDD/O7kr7xKCHXcb/CPGPyswFyU+CwgGuAbPGXADPPorCs0PrBN2DrggFRDdEcsZSQHjE7wkjzA0JC31r/6CFdkOQhROHv8E5hNhLJ0rxCkkDhoE3BHyAGf4cvAp6lfwXfYnCbkFGfpr91HQReI4/0jg5dZc73z9e+rA2AfVdckUthzdRPdC+Ab8Rv5Y/Y8LEQrI8ZnhodpLyJXFL8++1NvNuclWzQ3DhdGB3cfRF8k51R7Wbex94nzdo+m41WzfQM+6wk3RhNe53DLiVdGKyrrPTNVQ7Az+punp7lD2Q+Ixyy3RKuR+0V3SDOzv+vnVAtoZ5B7e8NSMyu7aqffX2rba2eFE2vnhxdnS0kfCRsYQ3fLYmt5u4m3gUOFb0srXvNvy20/lg+0g2vLeY92qy7jHnNIH0DPO+9Nl19vbw9QBw97V79P90bDNltrS0ofWztvn2LznnfEx9cLofepO5pvz0fBE5qfnLN/Z5YPvN+Lw4OLlBuwj4MXeCdhv3gPfE9tD9L3iFN6g41HYxeK45bLbcuEc3sTldO292pndQNJi22vi9/F/8B7qxfCw+Trz6+sS9OT2vuvy47Pi7O+x8qTnSvBa9BzrJOwh++L3Z/n3+o7/gfgXBLAAIfeUAHP8fAiCG9kU8Ro2FEcFpwhNESAbMCk2F2MMhAZoDLMdcAxFF+chviU7Hn4inCIOIuworSDKJwYk/Cg4KGwiujMFMRQhzhbLF40cdh3SIPwXOw8AF2gUqw/mC9kJahNNEkMYzh0FGUkZ6x6+F1wdYiMzJ9McgBSsFccoczO2I1MgEyTtIEAiHh9tFSwn5TK7M28mIijYHcAayhriHi8oByMrI2cgDiKMGiomwSXoKsIlOSswOSYtUTJoK20taTaMIr4fEhqHExgiECrIJWQpDiyyHIUYewt7EZYkzQhh+ykCRQutFq4TxAugAx4NrAypB9cLi/7SCVkPSwJcDn4cLBDE/hPyGfphGYQXiQ6bBcz48PZI+GLqIgWRAIrnSOah7Pz41uWU6evwa+7o8f7zcRboEJD7e/i6D1AXW/8ZB3P7l+gJ+VsOGg18DrkUMhHnC9cKaAriCnvmwuzs9aLhQOqL6oXngPBX+QT4avOSDycj2yIwMIhBZivHHPcV1Q3SCcARYyGuLFEdESJQE3AGCxabDO4As+S1ywDbmubx3E3ky+895/jhf/hi/VYJZwGs6N4EehvaGz4QbAmdAVvrb/Ku/8IOY/dw9pL9tv3ABZgU2hgC8J71ovKu9acSkBIoAUz4COsk60cH1wAa9jYBRgAvEREjshECB5wC2PLmBrMUs/+E/Xz/XPci++D7//pZ9oTytfaDCJ0JkQNJAkH6EwJgCsgStAayBiEPqSCJB1jsqv1rAw4A/wgQBoUBnhbQDoUAww5SDs8Kvf1E+2QLyAbd9xX1NPkn/D7+XAUbCkEHYgTUCIIRex1PEDgEFfuU9wkAPPPF6yUIBAZm/oX8kfoX/czpQfwd+c37kwCE+U76wgLZEGr7A9/v5uH6S/obAHX4DfK0/qLmOuqRBGUKcQGR7vvyigIxBA0AXvf+54Pm1QCXEnoO9Qj7GIISGwpE9R/yMvtw9kTyv/MD/bIDWBF+AWTiqPiJ/739iAt1Bgz4CgB1B6cM3xFoFfoPjg5r/eT8qQQP+sMFQgl0+kH32xLdEHLpc9/j+ib9YvS3/HvsWepfBeAF4AJ6BDIH/wd3AWsOhgt1/w0EFQr3HLILEQG4B00HaAL8Az4ZfQhu/VUI0gBl7bT5Ff919djwHv05C+cAb/8zEq4e8RBBClUSHBBuD1MfsiAtCqAQMiGRI8AkNBk/FEsJsAE/CbkOChRDCC0L/wmECOf/GwDDDcEV1A73B3v9sQUmAqn5kgvfHqcnRA9uH5gs0iQvFp8UoAViAjgRwgSnDUgSGAqRBy8G6PrS8OcAAfoh447xz/c17EbqaP0DBY/0RPoUEZAHH/6H/frtWfl3/m37SPvw+9n3SvFc7Cf3oPpo8a3o9dXKyBbH9+LZBQb1D+tW8lXw9utK35jmFAcgC2L62ACb9g7mqu1F8yrl3dnH2SneQd9n7WD51P3K94bh1dv54jTtZOo36Bzr3uHS4xDxwtsHzqPkyvEv6AnorfFo7gbsSehT6MLa8NeR3V3vee9z0xndm9uW2rLcVtNX3wfcHszi1FPmCtm/1THjHubb5qPuyOEn3VjiXeOv5t7pWeSi3g3nTvw08rfjxuCT3cPoF+Pr2oroVOOC3m34fwbNBIr3E/X+50zTlt7L68TqYeA417DakuSj5srwoPFv/ZP5xeh68sHr7OWq2hDiOOdr0/LKvd9t7bHjetT00ubbFuBo53HniecK9qbvv+6a+KTtZ+DP5nXj0Oq+AG33mevn8QTpVN1G4u3pnuuO6Qn0meRX5iHmOOZ98Mv6DPRr6svvM/eV5uven+v46STsuekn7S7zsPjX+KD5CPjI8rLzYgAD9JDhM+Xt63nw1P4PB5z+SOwJ8GT9l/n49i4BnQ+UCnj4OfJY9l8ByvvI7zXse/cv+gj8D/8/+IT3xfzI/qX5m/04CGgDY/0q+Vf0gvMV9Vb0TfQo+sD+bPhQ8lr5P/rR8xL4if0P+/cAXAPt/yIKXBAhDjsIiAWyD7cKOg52EEsLVQhA/a/9xv58+u76n/wDAoMFuAAKAfMGdAnrDhIS1gUNCOUJ3wiVCv8GRAfUB3sK1xDHB/oCrAd4CygOvQnjCmUYLxlvGyEWUAqrBfcNhA/EFWsVhBjuHngpejB2KOEorxoNGBklaSrJLsw/fDRZHVEenh84JIsmNigTK+M3pDs8K/Up0jB9MA8sDS9JOL06KjO7KmYmSRiHDpUUDiN1KWErUSroMgk7xzH+J48uyyyvIiUr9S9GLJAsATLWLLEqUjCKMw457DpALiAsHDbFOZAyvCkwJy4poi05MaUyDzVpL/wl5R/pIDAr3SZTKF4zKzDbJNAfGi6nNXQmxiboMZA2HzryNtQx6TdnKXolfyvEIRUliigiI3Eg8BkPKF451D7XPiU4Dy7/JoknPS2NN9IwxCrMKqgghBqfHcUjMiOGHM8ZLiBjLi0uWimFLo4xuC04KWkotSm5LFknnyhrMdA5wi3iI8IvwC0jKjAvpCcVIMgihSWqKograiCzHwQouCK5LXkzJzCBJTgbix/4JkolvR18H38grB0ZGgshPyXEJFAoACg8Gx4dRiK8G2sS5hk5GEIU4hKOEQYcMB5EEgYINQkzFV8XYBgOFzcQkQdeCiEOm/3lANwIRQl9DeAQShx8JJggvRWAGXAVhPsS/TMJ8gdXEFgRWQD/BP4BSvJZ+38D8AqqAeD5xvsN+k/yi+Tq8d78eQOw/PT0OfO66nXvuPMn/7kFOfrJ7CDvWP0r/jT28vAw7Jrnb/F5+IrzyvLJ71zdtMnmy3jTs9PY3WTqnvE75CrZD9gt1Z7H4cvh3RzjcOZ6407c6dFw2DrbQdoc3KjeK9hU0lLdD85k0GfqdNv/0+7c9ND1yCLYJNh+0l3eht/izP3L99i+3u/d0M7Gzp/XLdoK24PVKtkI2V/bA+Rj5Izcj9Cl0/rWU9nE1C/RqN+L5Dfb+OIp6pbUzNP/5DbrlOKYzYPCCN4/5+PeP+T83YHvLOeA3YX3BfRn2i3jPN6wyZLVyOt04THCgsLkzbrI1NFq6GPZbtwl+ugBiv50+DXj4NrV12jOdtX+13rPyc6L3NrnVekQ7Q3qTuko53noje8q8YPjYdaJ2Ejpfdyj0lTaQtGW38f1SeSc667xItRl8PD7C9PCzoTcF+Sw4FrtFfVo3rHNOtyI6SD4jwWMBDj1leku2uTOX9nr5oHmbfJO9QrwO+yr6cDuU+7787YF0wKW+VzxIebP42npEvCi+n7+df3k/HPz2+/67Bj1CvtX+AX+EfPJAGcM7/ru7aLjrfP0AVQAXA3rEwQDFfAh9kz8sO547Hn62v1sAv/+KP7yA1P+Yf97ARkFCQaEFPMS2fpJBj0IjAtsGQcZaRemCIgALQoWBm/8p/rsDlgcAA+zDasHYwtUGckZ4BGnAnr85QICDaYTuA5FGu0T5QpmGQgh+h3uDmkNFQEQ+Wr4aQLGHvEcDxnTFxAGNRYNJe8WlRTlEaoR4xAzA08Dtg6mHs0jqiJoJToaQhIQCsgYeR+UCHsBWPyNB64WrxQMFKgVaRF5DAEXxRhCD7QRRhE4BrIHUAuyG9AgmBMPGeQhfCDbGOsSyBZwGwYXORibG1kQyAqrDlcLUxALGQolvSmqGmYRDxaZF1kZUSHaG/YGEgnmFscd6x9tGI8ZqBqyDRQRaRsHGvEOPhEtGNAjqyg4G4kOxw7kF3wRih4kCfUU8RXYCFgWzyEsF1MQcRf4FRkh8x6jDakRfRPQFJ0czhE9Ea4WTBKkF9EgHyZOG3gMKw7zDvoPxReJGG0XowBpEXMWAho9HoEMDPrw9Ln/7BGCBvMKxw1JBC0KEQzTEMcWMyFCE0735wK6C6H+0frr8ewGBwc7CQUXAxvvBkcEwwZg/+n+7feu/OcDGgLd/jYBLQQDDzQatA8sBYANKv8s+lvupPZr+oH6wv1p/qP7SP6TCaQFevUTBHP6FOut7sTvQvA3/vQCX/2X+XsEpgPOBAoI2v6aAnoAF/Mm+0HyjOyE9Fnsy+8F+WTxyAecDeABdAWm9vHpjd5N4yPmVOIl+nX79gBQBYnzN+Kz1KvVqeKq+6Xwo+0C9DPvle+B9G7wjfGm6P/qOOi25drnR+XN5MXlU+XK9fDqDeWy7v7sHvYk6K3oP94K4/3ic9hd3JndsOvu6Xrbstg71//cAuYD5DfmyuUv7Dvt/eeT3OvW9dqh2jPg0OG45WnmJeTH5Wjiyt6L7Nvlx9334X/lzd5X1P3jZ+yE557kpOPt5k3hLN2w5LreJ9I41YLbC+av6lXmUNya1nHbJOC24Ozho+u565ztR/nP+q70delv3RLkN+LP3+7m6t7q5WPisd+26RXs8u847XT8lwQa+Z7+/fvT9ojvjfTT8ETwD/bt6rLXb+MY7CLk+ekg7z7z7/oSBLEArw+UE/sRjBqnCNb0kwYOCq0BH/VN6mPSAc542YHg7PVHDGQa+iYhJZ8LVR+DGa4Ei/XY+1P4JPfGAar64/KL9x0FARRtGWwXjBwXGBYTFAlmCeMHrxV4IfwLsfXe/H8ErPovAqMUkhpmHIgfwxQrH9wdSxcTH/0TbAp2DPkV/RMeCn8OtQ2nDjINRRisFnMS4x9XHi0jJhPXF9cTIg1ND9UWDCNtH/cSNgg0ChcN6wtsF/ohcx8PIQsbyB2QHfgSkQ/ECS4O7hf/H3ogShZeF38SHRtJH/0ZrBsaGjoUuguQBvIKRAyNEEkVTxT0C0IL6xWOFmUVlR13GtYaORnJC7MJzRHHGL0VlhUpEU4SBByVH9MgeRwhGOobrRWBF+sZ4BSvEDwI5QtaDPoKlwPwBvYQnBIpFQEXwQ27AmUICQwwDV4G4wPdA08APwHXA4gFWwV1B9MIOg+kGRQadxEuD0cV4BulFZARgxF7BroCaQLIA6EHVQZSB0QFFQU0BKcCagqPBQ79A/+uA4MFXwf5DGINlBJNDH8E0wnYAlgD1gHc/fQJrgWy/kQEYwW/C8sPWAK1/AAAvAkjEAkORv37/TEIGwpDAS36r/gw/xgDewVZ/wX8jQNRAxUFlQIcBYUImwD9+sn5cPgJ/WMA6wJW+mX6V/az9kEC4v8+AxkJzQ7/E9MO5QWHBZkGcwHGAscCtvnm9RL4nvtMAx7/LQFBAFz71/qY+dv3Dv00/9j7O/eB92j48PmG/SYCRAV1CXIJ8wQQBsAEgQm0DkAHCAJS/bH3qPC+9eP5xPfD8z73m/9w89r1tfWq+Ln4ZACl/s4C2geXA+T5Cvt//kT72PQd98T92f5DBiYNLQb0BE4Dy/aJ9BEBvfSx88cBYAlfBsD5NvT74xDm+PuHBpv5V/929svt2gVpDPT95ux39RX0S/ap/YQGPgtKBJX4FPZl6OTv+vy/BE4GnPco/v3/dgbeB0IFUwOO9179vvxGAlAJ+AZkBVP/1P4B+r/6g/6r+QH4Pe7Q7BD8qQZFAw8CewJE/0v7p/2bAPX07gCp+z36iQbaClYPoQrNCnv40OzL+i8HeQi5ANX9APeo9378nwEGBVkBMf/J/XD1G/qCACcH7QTz9bv1q/mv9gX1+/Y676DwU/OV8zrvzvMO+74FgAbEBJ4DT/jq/P37yflE+Lr9SgPlBZj2aOh85+f0YgDi/kX9kfat9IL86gvyDa3/Uu1L7m32Zvmr9rH+D/A45QHur/cb+9z1DfuI9eH2zPZZ9CfxbfS+82Tl3evD9Kb7Tf1e+TH4IPlf543qNvrL+bP1We/29yn01eq68iL53+1E8o79yfr1+yz5+vag+H/uwvb6Bcj6BfMX/B/7Nfh38ojxU/KL8e7onvMTAND4HfJD6LHk8+xB8OL0rgWJB7gBSPVr9zf13vKb+wT7TPnK82T0dPv49wX4hvZb9ETwge0z60XjUu1C9bz6i/4t8PPug/Dm8dL6YAPh9o/0I+2t5m3sOPD6+AkBLvI68Z/5VP1XBS0D2/0d/Nv5qvY694H3kfYmA/H+fvaP+7fzmO8c9FPxPPpC+jz5OAFbAVD7vPmH+KX3P/f2/1j9dPkh//D62vrV+gAFRw0WBDL+wv49+ib46PLA8bbwPveJ/wn8N/u3Ae4FzgScA5QM3ADjAWsC0AO/A6r3mfN8+s4IYBBMD9YAiPdfBaEIQgniAIf8eAUqCm0FfQHxAz38pPai/B7/bAKODQT+tPSrA08I+gfHB1wNcQ6uBxoEzga8Aw7/XAbsB4IGngEb/lAEvAX5CNYBT/d7+23/egXMAtD9U/+PBocIbv/X/Q0DkwW4BLYF7gnACPoGNALp9iD77/1NACkBdAHoAeb4EPbB+i/7Z/uK9sn3uv+v9Zj0hf49AY35CfXi/D3+BADX/N/9cgWj90H3yf82+jf+fv7CACL6wfCz8834XwNl/tP17vNH/yj8Vvuq90f3se/86nP7tf+Z+HTyRPY/9J/0X/AT73P1FPdX9U323O0u7nryVfIf7gXo8+s17l/xT/Jk7q3ytPZN/wr7H/Bd53biHenm7dzxku/H7hTteerQ8MrwxPEw7Znrd+vp687vZ/Q49232C/Ai6dHi4OID7R/vguzV697sze8n9i/3kfaD+OjyyvSK/tv39PcG78Hp8u/p8hr1VPDt72TsEe+b7cTq7u6r9T/45+197zH4TP1N/Sn3zPFi7Zbswusl82/3XAJw/+L6o/kB8qL1+/rj+6bupPGI8Nny3PxFAVYCmgF7+xzsgPVD+Kjxavyy9sv1EfrB93UAEADiAAMB6fxI+tX+BP+a+vP3mPw9/4sEOwic/Oj35/kn9qD98fK9934Bbv4qCs0Ea/rB/W38s/Sn9iT61QRWCy4MbgoHAacBof2tA6YDRPqvAvcIngVjCskF4ATbBwsETwHy+4IAoAgCEEsLtQhSBq8IOREiEGQG8QH4+Tf5qP3X/YcDygUbDYkOWw6CCygDawbZBO8IgAgsBToHrgQpB/YBDAI6DO4OzxPQE2QRRBUSG8gOfQo2COkHsgkgDWkOTwt5EQsSKhHWErQHGwavEYAIIQirDpMJEQ/oDNEGLg3JDjAKnREpD0YZZRwrCcP5pgBoB3QMtxT8Dm0HbP9uBxwW8SHjHrYWGxQdBkwBLgE2/hwNpQ7rEVUSjQ4HCMj7VwfjEs8TXhddBGr8uQgyFdQZnBi4GIsW9wge+Qn3bvQzBQoUvhUGE3kNZQ9BDDILSwbyFZ0WLg+eCDsIhRULB7H5+QsZFLUCpQOFC18RZQ06BuoN+gIVAuMIQwW7/YgLpBloEc0GSgTNBfwDaAeaCsQL4gxeFPYPfAv7+hb0Tf9rAlYC3gOABkQKHRCeCwwFMwCiBNALJw+UEf8IsQLXBg8EY/7c/t/7Tf2ACTgLGQvCBaoK7wzzB7sCOQcECDD9iwfv/58Aqv+1CPMQcwejB7QIsQfl/BH/2PoGA5AL2AWgAo0A1QJUAeoA6gblB/gBSP9mAi3+c/8qBg7+j/t9CUUDXvf491gD5wfUCwYHeQR9BI0EEgEE+gL72P1j/l8Bof+KBk0LhgaTCF3+vAC7CekAKPyY/pkGIQbnAHkGwQq9AqsAYALNACUHHAsFBq/6+PoAAmkECv78+Ob5vAkfE7gNqAmWAuP/LwPrAxj+bf7OA5YI4wZOBAwDH//T//kDm/8HAJsEngeHCqYIMAmdA+0BrQbBCEwN+Aq5Cp8CG/gv+wX7kfkkBWIJLAiWBRoECAQMCBwKSwrYDPsL/wV2A/v/ef2L/tsBvgGGAaMOoAG1/JIER/4LC4UOxQXnARwJJwYRAtsHDwZXAfb/i/9UBcoHNwutCDcBqwLAAgT9RAX6DvcMJf7hBMYCTf4q/1L8/v5lAmULWQBT/MoCoAV+CVcG7AxXB3L9+f8L/MX6UQQr/4jx3PsNDC8JkQzWGW0RHwSxDpENYvxY/KEBw/O6/dH6dPNG/e39YgOJBM8EQgb5Bw0PygovAtMG0QDq/HABAv01BcUD9P6H/o78/gRgAgL/yv97BswClvxX/nIIJwrgAN0D7wFLAoUFjvqt+9IDsfomBE4JTwaiAAr8dP/d/2IINwYACFEIOv/69y//hAKH/ob6Y/U/+VH+LPs8/UUKPwjF/REDBQjiAG76TPbS/4f/dvlI+qL5y/fo+mUDkQHX//r2EfpHAzgDLQM2AWsGmAU7/DP2SfWz+ysDKAm3B/b7Vv00/lD47PYO86X1pv5DAjQEXf0g+oL7LvmCAW0EWfsK8/HwCvRzA2QOKArQ/iv+9vYk+gsJLwtjBMfxFu/v8+T2sQQGCcz6H/JX993/AQWIBjf8EvZS+f39mQZGCCAGYfn+6SvrFvSwAIMEiQDI//j00++M/fACOfr//Fn9CQK8ArD2APgKBsoCW/ZM+l3/Uf1R/W8B9Pr/BBH2yvw/+6PuyfjK8JT9hv0YAHr9z/Yt+1z0cfk7AVoCEfpw+bb8yvzM9wH5J/rhBO0GbvlC9IvzAfSJ8lTvLPI79VX3Kv8EAo//lvaG+cX/igqKByn0jvUZ9+/zY+45/sz3jvQM9j305v1I+mX4fgzR/+AB2grv/Nf7E/vM+YztCPbEAoP8Zfkl9RT7vgSwAMUCTfpQ+Q/+4/Y89+D7Ivul+A/7e//K8y76Yfm98qDyIQNjBKb/u//p+aX8sf1Q9kD7pwFI/lv6TvA79QsBoAAS7T7xQQXAA1n5T/s4BxUM2wLv9LXzHfq9+CPvivS/Ae3+XfpP/gUKTwRZALQEpv+y+VT9YAOO/Hv/FAaJAeUHpgIp8hjyKvmj/jwCnv49B5cM9ANFBZkBx/r6+pkBYvlz9C751v/f/9kCGQstCU4IhgFx/xH7pfTz9RH7kf07BKkEIAziEbMJvAoeCRn+Dwj6/+P7E/kCBM76CPsNBzEFAwLI/wMCeQLn/b73Vf9ZBu4CnwKCBVkB0gl3Cdn53P7MAcT/QARz/60D0QoZC1Pzz/YAAy73bgJIC8AIAAonDOkCrf7u/rUALAQWBOUDe/7KAGr7K/mmAesBKv9p9rEF3g9QBcoAdvQE/hEJ8gNUCvIIKQNQB60HZAGpAfr/X/d1/6r/5f5/BKsC0guSBKn66vfK+xwIpgsgC/YEjAOFBeAFE/t8+70EAgPU9fL7pfcrAlcDLPxgF44DQfpzCG0AOP2VCZP7pfvo/4/91QYIAYoNAgGf++n7sP/AB+kBhwB98+TwJf2RCPwDcPd19Zr52gocFXkCZ/tD/x/6SP+KAr8Dvf9vASYFlPtk+3v86/t2+BT5Mf/iAjsBef08/GH/WgU5Bev6TvKA9UT63f4SAUn/AgFLAt8D/AKj/9UC8QFPALkCKf/SBM/85fIy9w35PPwr9FL6YAGC/x0ADAOIC24FNweSAlT43wCqCHn/c/l2/34AkQBBBvwFGgDJ/3r/ifvv9QH63fyk+fv/7wWY/1ADhAjNBIsAue9J9mP1Yfm380/zyv/z9S326fHv8Wjyv/dz+4Xz/vcL+R78B/ft8B7wWfeH+TDzV/x5+8f8/P7A/1b/m/uA+ET6H/tY/Ob9lAI9B8UE0wRD/8QAowDN/AH+4/4m/kX7ogMtBwgF1f88AUEFswEE/U33pfFP92v5kfXb9Br2OfgS9s7zIfGo9Ab9zgKiAyT+7fcL9zr4/vSL8ELyjvTJ9cL3D/oc9yD8p/sz9Un7Ffjk8vL4Ov5j/PT40PVo/p4AeAJ6+vTveQCU/eXzA/2PAYb4Lfyc/gv/cQZc+dgFAgbV9sMDevpc/CP4fv0hAcv7hf3k+xX7LPmf+C8AMQOL9Yn4AQLL/JD23PEE8jP5jff49Uz4AfxT+pD0h/r7+V74xPbQ9H/7Hv9i++v39PiA+Dj1xfYy+bD93v47/n4C//0O+wn/yf43AEkERQIZ+MX2E/5oAOwEcvy4+/AB3P3c/bX6qvaO+uoBrP9M+gb/tAKtA5sDzgHe+738WwDY+9/6kf4H/7/+QvzN+yP8Bvq5+Yr6Jf4dA2kCOwPJAAIDhv5t/7sDfP9hAi0CEgLhAUX/WgPsAW78Vvm09Yv6sftr/FwCsfzD+8QAcgCm/ov9qf6x+3z3sfge+Mv5P/9P+Fj8X/5T/KcB7QL1AQECMv+5/Zr5N/wkAq0CdQFjAAMC2QKj/XMBiQMZ/icAWfyI/Rn9KwFCAT32YAC+BskJCgb+/HwFqQLI/Ef7Y/94At7/uv+jAtn6P/v+AnYA1gXGBnsJ0gOI+Ab7Wvt4AEgEiQILBWMEyv/p/W4A2ghwAvgEkQlEASsBhvwgAr3+gvsJABIA4wFaAswHixBvCvn/XPyW/8L55wE8DYUOgRZXBtoBnAM/BCL/Wf3e/Y37uQOI/kIBOQj2CD4ExAQxC/kF7wgrCHkEFAQpBfoA9vob/nL8VQELBaICPAQrB5oHk/7PB94COfitASoOgA8RBiYAKAUWCNkBwv3yAhn9kAAo/skCgwq6B+oIKQN1BjMGlQl3CgYNPgVrB18Ap/uECCgDuwHwBpUBJvbB9ecHABLJDpUJKwoeC5MI2QzmCwr/kv69AXoBdgdvCUER0gPYAwoIEgLRAoEDAgyABZ0BEgTNAqgBLwPGB/b+dAB2/fr8m/9YBq4I2wpABrEEOAUB+V4AagQyA1ED6AO+/3sFzwXFBj4CFgW7DzMOmgRcAVsGQAcsAzn/Y/1UBqYSHwo6Bv4HYf8PAY8HMgf+CGkJEgXiA+sGzwMiBQMDlv/sB0wESAOUAY3/WgICAQT/3gDsB5QHqwTuBbYGdwgFBjULxg0qCfj/Gfmf/EAF7wT+AdsEYAGRAOAEdf5H/Hj+fgJFAZ0B2Qi4AGEMsQauAaAKjgQ8/fv+3wWOABACVwpcCwwQwQwMBDMB3/v49HH5hwoUCcP+iQSnECcPGAgmBuj/JwOXAtwA7gMOBF0KvxBNC9wBfPyd/Ov9BAZPBF//vAhHDGgF1vsh/pb/cw30DaoLTweZALMEywGD/Zb/8gFlA7gCrwZ/CPIFugciBYsASf++/nwFnAAH/RkHQAZnCNcGTQWp/wn3LfkM/Wz/fAOUBQMGowXrB0IGoAitASEDygJL/soDmAJgAFb/GQJR//H82wIFA+v+Ifqn/yELFQvrBYL+5fwNBF8FtP5W+Y7/ZP0uAEYFSgTwACwCfQBdArcELgtMBfUCwwgE+7z73Pez+Qv/tf/+A+4EiwUPANAHCgdUAsoBUf75/s8CWwb+/QP2oPqb+2/7CgMgB7wH3QOkAQr+A/49/3b93PkX+SD+svr8+xwDmwSPAhwDOwLYBTUDrvya/Bv5ifet98H/QP9Z/FIApv0BAucFWf+O/h4Bqfr1/dsBmgNn/yn+0/kD9pQG3QUQ/Ej03v0r/ND5qgXaBEX9/Plw+wsAJgQSBgcExvjr/Wn+A/nG/yv+wP0cAusA/v91ACv/lf41/nr7TfdR/TX6Nvow+0j8cgM1ASwCZAHj/oX9lv47AgUDcv1e+o/6sP1g/i39bP8z+7f7O/t2/FwA4PsdA4EAB/q3/B72nPvy/Fn0HgBCAYH+V/6qAYAGzAVeAZgBSQHC/573Q/+v+1742vhD+0n6q/yW/0b+oQFE/Tj8mQIAAesCiAGY/iQAJvsl/B4AOv9z/q8BdQAm/WX9Hvz8+gH9XvscATX4TPy3AJECWQJ79vwCO//lAO79k//0+/D8Egjg/iMDfP5I/k4CBvuEAyD+3vnv/5r8OvvHANz+3gBdAuL7x/1mAnAB5ADa/zACjP/l+w4B+f9AAjYFxQOVAID9FPyoAx0E2QJVAYj9RwAY/9IAFf4BAQD97f1p/jT8Yf+ZALsAkwIkAYMFRAMQARwAawCKAyEEq/+C/yUEev97Av4COALiA7QF8wOq/0X/RQKGA/H+yf51/lb9aQNrAqsDHwLR/n0IWQOCAdL/7gSfBJf/YAByAKX/Jwdv/fwBfgcp/+D/ggZrBOv+PAUUArj/TAWYAyMCIARjAKH/bAJsBM8CDgObBgAE7AY9AxIGNAQ8AucGTf/gA98B+wKY+678ewQOB6MENQDzBZwH4ARAA68DgACbAjcBvv9+A00DawG1BPb9dgj5DZQE9QBo/iwGIwUyAer9BgBHB24AQwacCWkIzAZ2AgcD8ACHBSgClgLXA1gAZv/A/l0FPQlJBIUDOgHFAzkFEAFkBKAB//5jAtIEkwUWBg8FywJuB6IDIgG9AEMCBwUe/58AhwRYBLgDlQRuA3YDOARbA80BD/4f/uH9SP8zASgFtAROA08FSQJ7BIUDeQOIA9oAw//X/VkBlAWbBcQB5AB3AS8AZQBf/5wAUgOkAScD8QQpAWME1ARIAC8BSANxAnIBzQHgBJQGqANFAEIAtwaICnwF6v0L/ub/ZAQDA4cB0gUSBYcIKAUjA9kDkwH8At4AeP8rARAB5QOPAv0ETAE7AS8DPQAaAuQA4QAjAF8CFgQsBLX/mAR+A9QDLgSf/VsC3gGqAjAEDgAD/7EDVgS5AhIB+/6Q/V4AVARNBkwHfALYAAgC0P3EATMCXfpq/tEAvP79BPYL4Qw+DccHhvwQAsv81ft5A2f59PcQ/D3+iQOaCpoLjQlODoYIpQc2BAb7wvi6+h76bfb++U0AzAWmCDQJhAkICtAFRgVKBAgBvQJ2/tv7LvrF+378uwOgAagCgwkJBsoG5QdLAPMHaAUu/DX8x/y7/On+ygESB5wKkAYZCw4MngV3/p7/iAMt/vsBbAAF87vyhAAF/PoIiwf1ANUNDw6PDn8HNv+//jj9ZPtx+MT/dP4MApwIlwekA7v70QI/ApIGnQdmB1gJ7fz29gj8MwIQA/oGjgotA5MAEwMb/u3/0wcfBrj7H/99BMT+zv3A++/8wQZtBeQHHAejANADrAJp/qz/KfzAATwHBgM2A/j+l/ll+g4AtwIaAbQAkgDuBFAGJAKoAVgEtgPxBK4EpACw/Tz8N/67AT4Fevy3/fcAnf3JAzEIaASkAAMHaf9A/boA0/5xBOIBr/81+hQBmwJPBY0IiQP7AzwHT/wE/z/+RvwSAvT/twIc+339wgas/Gj9LAWzAmIEiwAI/J/49vZr/KwH9f5z9Pr8ogMmA30B6QUkAqX6mQHtA3H+VvyU/fYFOgUQ/aL54v7aBNsDgv8JB/wC7fgG+cv5mAI4BZ8GAwhG/8j4Pf2f+mP+OwJoBs4HQv2x+jT5W/YX+uP9sP/VAj4K3gYdBvoEOgGuBKIAhfyF/W33KfxV9sr5wPxo+Sn88f+6AhgAPAp/BOD8GQCRBXICXwOnAhT99fqq/hUDFvxjBMoGw/2+Adb/Y/+a+jv6GQPtBhcEzPgPAVMGzf80BAH6zPuyBKP/vvlHAmoF2v8gAk8Dtv649OTxuPdHBckHqgWQCNgBp/nT/Gr9zv1p/e/9+wCgAHwBHQLuAHz7DPrl/AT9+f70/cQCvAJxAsj9u/mN/L34Tv6LAgj/YwBs/pIAuwOnA4X/zQD//6j72v25/C/+XASkBD/+B/uX+3/7gwHDAygBzwEh/FP6B/+FA7AA0v0w+175SvuW/4kC+AEKAGr+fQJhBJcClv/3+o37zPjE+tT+Qf/3/Xr9Mv64/9b/3PzwAckBl/+SBZkCNvv9+fj7H//n/37+mwKqAGf5TAAY+lwAbwI79lQC3PwO/Rf/Xf8/AML3tgBKAb0AJAHj/9T+6wDUAQIAF/vh/B/+Xv3c/JT/ugFAAqT9pABtAmT/MPsx/Hf+Yv19Ab0A/f8CAWYCAf+t/rH9n/wS/Nz/3v66BAIDPPzy/YX/XgAu/xYBTv3e/b4Guf1n++ABkP+3Abr+sgA9APn+nv1T/FL+SPxxACwAUAQPAxUBmwL6/qD+F/9p/50BqgHi/pP+BP2o/sMBYP9Y/w7/UwPh/8v9awBk/+7/LQPVAvP+2f3e/EX7LvwPAIL/Rf+qAP/9lQLRA/ABvwLc/kz5wPpyArgFFQdI/Tr0mfirAkgK4QPu/VkCVQp9BD38Q/qa+HL9QP+cBNz/HQHn/kv/t/06AToFvgAnAvoEqQGr+r38EgELAL//gP5R/JYAoARVA1wFTQHN/VD8pfw1/vf7zwDe/3MAbQXsBEECMf9M/xH/zfz1/5wCPAHaANj/tv3FAX4DhAAkAwMCjwMaAF38mvuz/DD/kgBJAh0CEAEZAtEB3/8IAYX/kAG3ATgA8Plb+lP/0f9WAxgHDASo/g/+4v/o/bP/5wEb/jgH0QDSAGwCcvp7/eUAxgIEAywC9P4v/vsEggCM/10Csf5sATUEBAMWAx4B4wBQ/fH7kv0G/v35QPw7AXcCxATQA38DxAVMAR8AL/3F/WoBc/n0+igBjwKRAn3+QARGBYz+8QJK/jf8UACC/Sn4PQAAAYIBKwT//jACfPzMAnP9+P2H/poA1gMu/xYFef4e+5j9uf7rAFgCQAGlA03+Uf6R/kH/OwDoACj/K/7yAjgB6wIXAg0Aov6m/hUBlAGcAkn9k/tA/OMAIgI3AukCKwAfANwAPAAF/jj7lflE/AQB+gMwAW4BDwOyAKAAHP+Q/Mj7K/xr/FH8JP/uAPcDRgRHAbEBF//I///76fxj/w/9XwA1/sf+6AJP/4X/4P46+wL9l/7xAHcB5gAZAGUAPwQxAjL/cP5D/Fn7fvsp/cwBwwAAAr0AWQAKAfT8Nv2c+1L8Af2f/br+vv2I/psAtAFJAeEAVwFY/1f9I/wk/eP/SP7+/gYBKgE5/1j+pv4e/a3+bP3v/00EWAG0/fL/SgA9/Z74Xfm1/2MA5wBXBBoAKP75/47/8/73+RQDJ/wz+VkCX/9D+5r+ewHB/lABSAOY+5UBy/53+K/9jv6b/Y7+v/1XAAQFA/6F+3H+IwAXAWD8Ef4tBM4Am/pq+1f+u/2Z/8/+hP3U/fj9zf7i/vcA+v5G/+H9eP1ZAAT+JP5//Cn+ggD3/U37kv/YAH//Gf/a/7H8+fws/6n+GP/q/y3/Yv7L/KH9Hf0f/lL+5/2f/jwC7gGR/33/s/9L/U382f0F/5v8xPlR/xb84vwwAdYBtP+X/23+Zv7h/47/qP5fABD9Jv2r+nT+Df9I+kEBxv7i/ggCyv86AQIBx//p++3+U/y1+yv+NP2//Cz9sv4O/j/94v1u/3cBrP6UAHD/iP2n/X7+wvyJ/Q0ANfwO/Yz/gP+Q/pj/AP9B/AP/XwI1/mP+7wBK/Vb8NgDr/6r8jAAF/7z8sP8h/iz+Rf+U/8/9TP+g/tz/CAAe/V8BSv3I/LD8CP13/V7+lP/eAIT+TABUAQT//vw4/Zn+2/22/e/7PP4t/r36cALPAgL9PwRN/c3+RP/Z/A0Axf1MAfwAlPpI/YgA/Pui/1UBa/83/1n+jQAB/TABV/5b/G8B/v/9/Vr/DP/s/Jr/wvzT/BX9tfyA/un+IwG0AGT/lP84/7H6FwHg/XP9FAFq/4n/vv4SAff7W/3f/qL96f+X/lABjv6r/Zv9zv9uAFz+rf1H/tYCJQAH/xEBVP6z/7H5M/zZA3cAFAHj/pP6mf0m/Vn/lv2pAE0BKgMOA3cDnf69/Bb8nfpE/hf/a/5k/FH/1ABk/wkBnQK9/+kBiv7//ogCi/9j/L//kv77/t/+8fxx//YAbQBL/xT/BwHD/3cAtgLA/3L93f4s/Cn+JgBzAPMBhwDn/t//lP5Z/HX/df/m/ywAyQFNAwj/sP2nAA/9e/75/Q/94AL+Ad77NQLQAuL9DgB5Ad0A3/8L/Ev+zf4Q/VoAVv+O/hb/mv9OAhj+3wJQAngCYv5G/LIEiPwP/wwAT/2W+3z5LgJeBqIEhwM4/Kb3mfy9AOMCoQP6A/EBN/7m/TcADwAT/Bn9yACo/3r++wGcAyoDUf4S/Sn/sADy/zUCcQGN/M/7Qf0sANYClAOnBH//2fxB/0r/NgDy/8cBZQD1/p4AswHWAJ7/vv5J/UX8B/7x/joCswOrAVQD3gHwAMj///5Y/Wb+Uf9a/mYBvf+I/hEARACU/6z/6QFzAuH/3P+7AIAA+f8N/4IADABO/8H/gf98ACT+sv6s/3v/lQDnAFf/4wCwATX/Qf/v/gcA8wD5/jj/4wB8AM7/qP9G/1MAzgD/AKMA2ADfAOAAHgF2ADoA5P+S/u/9q/2C/nj/jf8mAbgBogB7ASsAS/+3/uz/wf6i/SL+sv2g/jUAwACqAcgEjwREABP8dgDh/Gv5df8B/+wBHQQNASMERgF7/Q38yfym/kMF0ARE/Iv8s/61/hMEOAFNAHYB3/vR/iMC+wCLAiMCif5XAIoA+/1p/XD/aASJA/j9PvuF/cYA4gNd/34CTAGTA3X9h/2+Ahb7DPvQ/6ABJQGAASIFLgV0/7/7DPrt/bz8Gv/HAxQCjgOH/h7/iP59+4QANAQmAPf+1AKw/z7+4f1+AYQEPgD8/9j89P0M/VP9uQHWAJH+cQG+AxX4wAEoAaL7KwGrADIB6gArBPgBjfwn/ab+m/7y/2UAeQFxA3r/1v2i//z9Lf8CA7EBp/zuAvcDygGgAgICs/yV+eb7nP6/AAID3QDE/AL89fs9/1UBigHIAEH/9/9nAAsCvAPFADv+lgDDAJEAlAFQ/4X94f14/owBTAH9AJ4A1P5rAfkCRgFs/83/AwDZ/h/+mP++/pL+MQAtAID/dP22/v/+fQAIAnEBiv9d/4H/9v/cAFf/Df/j/9f+Pf6HAPf+O/8RAPX/YQKNATP+n/9j/1b+IAGPANMAOv71/SP/cwC5/33/kgDQ/hAAkAC8AaYAh/+MADwBUv8/AH8Ay//DAFAAGQAe/0sCXf4GAdsB0vzF/0UDKAEg/8v/3gBlAXn/xf+j/30AtgKtARb/bv5Y/Mr9dAEYAucAPAD/Aa4Ck/+7/dX94/2W/oQArQGsAkoBjwJwASH9Ffy9//MAmwFXA60AuP8HAOj8HADsAUv/OwEuAb7/of+Z/m3+mADe/eD/WwOvAGABHAE8/xf+TQBp/00AiAIgAV0BqAGq/+n/wv79/gb/4//+/70AxAF7//f/gQG7AF4AZAFS/7j/iwGy/1UAa/+I/24AfABMAfj/TAAKAIwA/P5j/0EAagHEAIEAHAH3AEsA6QCvANgAc/8uAB0Ao/9oAPwAAQBn/wcAzgC3AGAAqAAzAG//hv8p/2YBpQCY/40CaAAl/+7/hgChAIj/HgAk/+3/OAD4/xwBsgBfAAoAAwIlAdUAKQFrACX//v4aAJP/0f/U/6//2/4QADEAWwBHAqMBPgDd/2X/Iv8BAPv/v//lAC8BtQAEARUAov+JANsA+ACmAVYA9P9MASABtf8IACAA5/+QANIA6/+2AD0AwP8Z/8n/nACP/y0A7/40/xAA3v/AAEsB3AHQAKP/aADL/4n/6f8CAOgATAGoAe0BvQAE/3YAwgJ0AZ4BagC1AFgAmP92AIkAVAETAFj/SQFOAWT/Vf9PAPf/OABsAOkAFP+t/kcAs/+B/2IBXQJhALIBuQGDASEBbQE6AUEA1/9dACIAO/9NAC8AAwE9Ao8BTQHXAMoBAwBz/y//3f7+/r/+AQADAvcBRACWANj/4/8tAJb/8P/O//MBPQJjAIb/LP+x/Q7/xAC3AHIA1QDQ/3H/oQLVABX/egAtAK4BnAE2/l/9GgFSAw8ErQHp/lj+Q/+m/0cA/f+n//X/owB/AcICjf9t/1MDCv8L/Gv+SAF1A/QDaAGZ//39dv5MAGkCIQGiAIwAzP0E/+D/HgB4AMcApAB3ACUA3//S/6sAIwHUAJ4BzwJ3ApQAKQIt//X8zACw/6r9fwNxAuX+c/75AYoBrfyUAPAEswJk/xT98fsOAqgD/v/wAEEBS//M/VMCRQT6ACQASv+B/8T+m/9+AOcAMwKCAisCQP/Q/iMAKQBsAYQB3ACf/8r/vQE7AdgAWwGY/8z/bf+F/8gBlQE/AbL/JgDBAMj+cgBP/9j/kgDDAZMAPv4mAIkA/gB1/04CkwEC/skARwPLAnr//v8gAXj+rP9fAfgAtP0P/psAYAHCAu7/ov/nAOH+MwAGAhQAlf6WABP8JQKhAl79BQBt//3/ywOjBAH9If1RAEUAPAKG/8H+TgESAYEABgD+/3X/LAAbAcT+Zv9+Ai8B5QEMABH+BQBVAzcDZgCn/0v/6P57/6cBygClAUQA5f7ZAQsCCQHgARoA0f+r/1D+xgGYATQBSwDv/c7/oQLqAdgA+wBSAM//+/8PAEEBoP84AF8BjQBrAeL+wP4VAVEC7QGuAA4BNf9j/oP/+ACLApgAAgI5AmwCUP9T/ND9tP/EADcBlAHnAMAA2AE2/7P9t/92AWIB2/9YAeYBYAEKANX9fP74/lUADAIuAgIB4f+0/hYAfwBUAAgB0gDRAA8ALf+O/9r/c/8oANn/UACbAVgBsgDI/3T/7P7K/t7/qv83AAkBKwEyAf7+Jv+//+8AOwGfAJYB4QCDADoAEgAmAAkAS//1/9X/Yv8TAIEAtADg/4f/aQDeAHYAugC1ACgA4v+Q/13/if51/xUA0v82AGwA5gH3AkABzwCjAQ7+1P4AAEL//f+f/9//JABBAXIBNQKNASsBx//d/hL/tP7O/nf/IwAnAOcADgHBACgBmP+vAPsBEAHF/9X+Ev8bABL/jwBwAeL+YQE2AnoCuwGeAJn/i/75/rf+tf/H/8kA4wCb/4oAowEgArMBXwCK/sb/OwHKALoAFQAn/1MA9QBUAVgBDwC3/57/ov+LALcAZAHNANH/4P3Q/u8BZgHaAEj/W/8dACsAAAH7AacAUP+7/p3+8/4vAP0Acf+KAAwBJwDQ/+4AYgF/AEYA0v+uAV0Bv/+J//wAxQHVAGb/8v63/s/+EwHEAegBpf/6/5UAJQHPAF3/n/5Y/eP9W/7F/+8AzwFeAkQBzwB0AR8Aev5f/j7+BgAPARYBtf/Q/jsAvgGNApoBAwBC/4f/TQCvABQBnQC5/iL+m/85ALb+WgBdAYgAjP+i/5b/SwFiAlcCqwEQACYAtP5k//L/Pf/M/rr+z/62/wUBPwH9AcQBFQGOAE8AwP+J/lP+zP5X/wn/rP9+ADYBPQHGABIB7AAuAIr/z/+O/2oAfAD+////uP88AAIAiQDYAIYAGwCy/9//d/8sAIkAEAEgAe0A0f/T//P/vv9l/w0AzQDf/xYAMQCCAHIAzf/b/3IADAC+/6gAPwABAJYAOwBjAAUAEQCAAEMA2f+7/8//kf/H/8j/+P8PAOr/pv/b/yYAVwDKALUAMADQ/iX/FADJ/xUAGgAAAE8ALgAGACAA2AC8AJ4AKACp/7L/7/4kAcn/KgDVAb7/fgAiAKf/mwDK/84ASgA9//P/AABWAI0Aef9h/xYASf+FALoA3/8lABYAaQCXAHoAUQBNAKf/mv+8/5H/KQCu/0j/2f9KAPX/NACnAFwAgQAYAJMAVgB6/+f/8v8+ALr/sf9OAGIAIAAjAE8AagBjAD0AAQDV/+7/0v+8/34AjQBtACYA4v8sABEA8P+X/64AxQCw/yAAWgD0ABIAVf8yAEgA8v8eAPz/yf8CAMP/qP9kAGUA9//i/zsAXADJ/9T/BAAxAAoA0v/SACUAAQAiALD/GABOAHgA4f/n/2oATwD+/1sAJgAuAH8AjP+A//b/4v/V/9n/IADB/3b/FgCgAGQAvf/S/2n/3//3/8X/OgCo/3oAxQBJADAA4f+Y/ygA//8BACgA1v9pAG4AVgBLANT/n/+Y/0oAw/+i/2T/ev8SALf/bQCvADAANwD8/xL/wf8BAIoAs//t/vwAs//7/5kAPwD8/4H/w/8bAD8A2//s/6z/Xf8WAK0AOAHQ/wD/A//N/7sApwAEAFP/SP/i/7AAwwA3AIL/Qf+k/zgAmwCEANn/Zv+K/xIAhABCANr/bf+Y/xoASAAkAMT/5P8cAMP/QQBBAMX/FACz/+X/BgAZAK//if/A/xUAhgAZAAcA1/8OABMAIAAnABYA1v+n/67/s/85ADsA+/8UABAAHwAvADwA7f+9/7D/3/8ZAAAA+//z/9H/FQAeAPL/PgDm/8P////l/2kAGACu/+j/CAAaAAYAMwA8ALb/p/+y/1gAMABCACIAe/8ZAMv/z/9RACIA3P8qAP3/6v8VAOn/5P8fAAEA5f8XAO7/CQD2/93/LgAVAP//2//q/wAA/v/u/+3/EAAIAPn/7f/5/wcAAQDu//r/CwAdACIAAADC/7z/8f8gABwALAAMAOb/z//b/wMAHwAcAPP/zP8iAP3/LgAPAPH////9/wgAAwD6//3/9f/F/yEAQwDg/8z//f8rABIA2f/y/xUAJQAFAN//AwABAPP/"
}

// MARK: - View

final class GameView: NSView {
    let game = Game()
    private var keys = Set<UInt16>()
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    private var acc: CGFloat = 0
    private var paused = false
    private var muted = false
    private var selected = 0
    private var shakeAmp: CGFloat = 0
    private var showHelp = false
    private var spotAnim: [CGFloat] = [0, 0]    // 0...1: white spots growing in / shrinking out (no-jump)
    private var iceAnim: [CGFloat] = [0, 0]     // 0...1: floor crystallising from the surface down / melting back up
    private var glowAnim: [CGFloat] = [0, 0]    // 0...1: hit-power glow fading in / out
    private var greyAnim: [CGFloat] = [0, 0]    // 0...1: fading to grey and back (slowed)
    private var titlePanel = 0              // 0 = high scores, 1 = stats (Tab toggles)
    private var initials = ""
    private var afterInitials: (() -> Void)?

    private let p1Color = NSColor(red: 0.62, green: 0.30, blue: 0.86, alpha: 1)   // purple
    private let p2Color = NSColor(red: 0.22, green: 0.72, blue: 0.40, alpha: 1)

    /// One backdrop per CPU level: day, golden hour, dusk, night, storm.
    private struct Theme {
        let horizon: NSColor, zenith: NSColor
        let cloud: NSColor, cloudAlpha: CGFloat, extraClouds: Bool
        let stars: Int, starAlpha: CGFloat, moon: Bool, storm: Bool
        let groundTop: NSColor, groundEdge: NSColor
        var flames = false
    }

    private let themes: [Theme] = [
        Theme(horizon: NSColor(red: 0.62, green: 0.82, blue: 0.97, alpha: 1), zenith: NSColor(red: 0.15, green: 0.35, blue: 0.75, alpha: 1),
              cloud: .white, cloudAlpha: 0.28, extraClouds: false, stars: 0, starAlpha: 0, moon: false, storm: false,
              groundTop: NSColor(red: 0.80, green: 0.74, blue: 0.55, alpha: 1), groundEdge: NSColor(red: 0.55, green: 0.48, blue: 0.30, alpha: 1)),
        Theme(horizon: NSColor(red: 1.00, green: 0.74, blue: 0.45, alpha: 1), zenith: NSColor(red: 0.42, green: 0.33, blue: 0.68, alpha: 1),
              cloud: NSColor(red: 1.0, green: 0.88, blue: 0.78, alpha: 1), cloudAlpha: 0.38, extraClouds: false, stars: 0, starAlpha: 0, moon: false, storm: false,
              groundTop: NSColor(red: 0.82, green: 0.66, blue: 0.46, alpha: 1), groundEdge: NSColor(red: 0.56, green: 0.40, blue: 0.27, alpha: 1)),
        Theme(horizon: NSColor(red: 0.88, green: 0.46, blue: 0.56, alpha: 1), zenith: NSColor(red: 0.12, green: 0.11, blue: 0.36, alpha: 1),
              cloud: NSColor(red: 0.95, green: 0.72, blue: 0.88, alpha: 1), cloudAlpha: 0.24, extraClouds: false, stars: 18, starAlpha: 0.5, moon: false, storm: false,
              groundTop: NSColor(red: 0.58, green: 0.48, blue: 0.52, alpha: 1), groundEdge: NSColor(red: 0.36, green: 0.28, blue: 0.38, alpha: 1)),
        Theme(horizon: NSColor(red: 0.10, green: 0.15, blue: 0.34, alpha: 1), zenith: NSColor(red: 0.02, green: 0.03, blue: 0.12, alpha: 1),
              cloud: NSColor(red: 0.55, green: 0.60, blue: 0.80, alpha: 1), cloudAlpha: 0.14, extraClouds: false, stars: 55, starAlpha: 1, moon: true, storm: false,
              groundTop: NSColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 1), groundEdge: NSColor(red: 0.17, green: 0.19, blue: 0.27, alpha: 1)),
        Theme(horizon: NSColor(red: 0.46, green: 0.52, blue: 0.54, alpha: 1), zenith: NSColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1),
              cloud: NSColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 1), cloudAlpha: 0.60, extraClouds: true, stars: 0, starAlpha: 0, moon: false, storm: true,
              groundTop: NSColor(red: 0.43, green: 0.43, blue: 0.41, alpha: 1), groundEdge: NSColor(red: 0.26, green: 0.26, blue: 0.25, alpha: 1)),
        Theme(horizon: NSColor(red: 0.45, green: 0.08, blue: 0.04, alpha: 1), zenith: NSColor(red: 0.03, green: 0.0, blue: 0.07, alpha: 1),
              cloud: NSColor(red: 0.50, green: 0.14, blue: 0.10, alpha: 1), cloudAlpha: 0.18, extraClouds: false, stars: 28, starAlpha: 0.6, moon: false, storm: false,
              groundTop: NSColor(red: 0.22, green: 0.13, blue: 0.13, alpha: 1), groundEdge: NSColor(red: 0.10, green: 0.05, blue: 0.06, alpha: 1),
              flames: true),
    ]

    /// Colour of slime i. In 1P the CPU's colour depends on its level.
    private func slimeColor(_ i: Int) -> NSColor {
        if i == 0 { return p1Color }
        guard game.onePlayer else { return p2Color }
        switch cfg.level {
        case 1: return NSColor(red: 0.22, green: 0.72, blue: 0.40, alpha: 1)   // green
        case 2: return NSColor(red: 0.93, green: 0.28, blue: 0.24, alpha: 1)   // red
        case 3: return NSColor(white: 0.10, alpha: 1)                          // black
        case 4: return NSColor(red: 1.00, green: 0.85, blue: 0.10, alpha: 1)   // yellow (+ black stripes)
        case 5: return NSColor(red: 1.00, green: 0.50, blue: 0.75, alpha: 1)   // pink
        default: return NSColor(red: 0.75, green: 0.72, blue: 0.95, alpha: 1)  // level 6: ghostly lavender (only used for text)
        }
    }

    /// Level 6's CPU slime (and every effect that belongs to it) is invisible.
    private func isHidden(_ i: Int) -> Bool { game.onePlayer && cfg.level == 6 && i == 1 }

    /// Slime colour including power-up looks: grey when slowed, flashing when sped up.
    private func displayColor(_ i: Int, _ now: CGFloat, flash: Bool = true) -> NSColor {
        var c = slimeColor(i)
        if greyAnim[i] > 0.001 { c = c.blended(withFraction: 0.85 * greyAnim[i], of: NSColor(white: 0.55, alpha: 1)) ?? c }
        return c
    }

    // (x offset, y offset, radius) as fractions of the slime radius
    private let spotLayout: [(CGFloat, CGFloat, CGFloat)] = [
        (-0.62, 0.22, 0.09), (-0.30, 0.55, 0.08), (0.05, 0.30, 0.10), (0.38, 0.62, 0.08),
        (0.62, 0.22, 0.09), (-0.05, 0.78, 0.07), (-0.50, 0.08, 0.06), (0.30, 0.10, 0.06)
    ]

    // (x, y, scale, drift speed) – gentle drifting clouds
    private let clouds: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (80, 420, 1.2, 6), (380, 355, 0.9, 4), (700, 440, 1.4, 5), (900, 330, 0.8, 3), (250, 285, 0.7, 7)
    ]

    private func drawClouds(_ ctx: CGContext, _ now: CGFloat, _ t: Theme) {
        let parts: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [   // dx, dy, rx, ry
            (0, 0, 60, 22), (-40, -6, 40, 18), (42, -4, 44, 20), (-14, 12, 38, 20), (18, 14, 40, 18)
        ]
        ctx.setFillColor(t.cloud.withAlphaComponent(t.cloudAlpha).cgColor)
        var list = clouds
        if t.extraClouds { list += clouds.map { ($0.0 + 170, $0.1 - 45, $0.2 * 1.25, $0.3 * 0.8) } }
        for (x0, y, sc, speed) in list {
            let x = (x0 + now * speed).truncatingRemainder(dividingBy: C.W + 400) - 200
            let path = CGMutablePath()                       // one path = even transparency where blobs overlap
            for (dx, dy, rx, ry) in parts {
                path.addEllipse(in: CGRect(x: x + (dx - rx) * sc, y: y + (dy - ry) * sc,
                                           width: rx * 2 * sc, height: ry * 2 * sc))
            }
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    /// Flames burning along the horizon (level 6 backdrop), with rising embers.
    private func drawFlames(_ ctx: CGContext, _ now: CGFloat) {
        NSGradient(colors: [NSColor(red: 1, green: 0.45, blue: 0.1, alpha: 0.45),
                            NSColor(red: 1, green: 0.30, blue: 0.05, alpha: 0)])?
            .draw(in: NSRect(x: -30, y: 0, width: C.W + 60, height: 260), angle: 90)
        let layers: [(CGFloat, CGFloat, CGFloat, NSColor)] = [      // spacing, height, width, colour
            (46, 150, 62, NSColor(red: 0.75, green: 0.12, blue: 0.04, alpha: 0.55)),
            (38, 115, 52, NSColor(red: 1.00, green: 0.42, blue: 0.08, alpha: 0.62)),
            (30, 80, 42, NSColor(red: 1.00, green: 0.82, blue: 0.25, alpha: 0.70)),
        ]
        for (li, layer) in layers.enumerated() {
            ctx.setFillColor(layer.3.cgColor)
            var x: CGFloat = -20 + CGFloat(li) * 13
            var k = 0
            while x < C.W + 40 {
                let seed = CGFloat(k * 7 + li * 31)
                let flick = 0.72 + 0.28 * sin(now * (3.2 + CGFloat(k % 5) * 0.55) + seed)
                let h = layer.1 * flick * (0.85 + 0.3 * abs(sin(seed * 1.7)))
                let sway = sin(now * 2.1 + seed * 0.9) * 10
                let w = layer.2
                let path = CGMutablePath()
                path.move(to: CGPoint(x: x - w / 2, y: -2))
                path.addQuadCurve(to: CGPoint(x: x + sway, y: h),
                                  control: CGPoint(x: x - w * 0.35 + sway * 0.3, y: h * 0.45))
                path.addQuadCurve(to: CGPoint(x: x + w / 2, y: -2),
                                  control: CGPoint(x: x + w * 0.35 + sway * 0.3, y: h * 0.45))
                path.closeSubpath()
                ctx.addPath(path)
                ctx.fillPath()
                x += layer.0
                k += 1
            }
        }
        for k in 0..<28 {                                            // embers
            let speed = 30 + CGFloat((k * 13) % 40)
            let rise = (now * speed + CGFloat(k) * 53).truncatingRemainder(dividingBy: 420)
            let x = (CGFloat(k) * 97).truncatingRemainder(dividingBy: C.W) + sin(now * 1.3 + CGFloat(k)) * 14
            let a = max(0, 1 - rise / 420)
            ctx.setFillColor(NSColor(red: 1, green: 0.65, blue: 0.2, alpha: 0.75 * a).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - 1.5, y: 20 + rise, width: 3, height: 3))
        }
    }

    /// Soft radial shading (lit from the upper left) for a 3D feel; drawn inside the current clip.
    private func fillShaded(_ ctx: CGContext, _ base: NSColor, R: CGFloat) {
        let b = base.usingColorSpace(.sRGB) ?? base
        let light = (b.blended(withFraction: 0.38, of: .white) ?? b).usingColorSpace(.sRGB) ?? b
        let dark = (b.blended(withFraction: 0.32, of: .black) ?? b).usingColorSpace(.sRGB) ?? b
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let cols = [light.cgColor, b.cgColor, dark.cgColor] as CFArray
        if let g = CGGradient(colorsSpace: space, colors: cols, locations: [0, 0.5, 1]) {
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: -0.32 * R, y: 0.62 * R), startRadius: 0.04 * R,
                                   endCenter: CGPoint(x: -0.05 * R, y: 0.28 * R), endRadius: 1.3 * R,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            ctx.setFillColor(b.cgColor)
            ctx.fill(CGRect(x: -R * 2, y: -R, width: R * 4, height: R * 3))
        }
    }

    /// Stars, moon and lightning for the night/storm backdrops.
    private func drawSkyExtras(_ ctx: CGContext, _ t: Theme, _ now: CGFloat) {
        for i in 0..<t.stars {
            let x = (CGFloat(i) * 137.5).truncatingRemainder(dividingBy: C.W)
            let y = 190 + CGFloat((i * 53) % 300)
            let tw = 0.5 + 0.5 * sin(now * 1.5 + CGFloat(i))
            ctx.setFillColor(NSColor.white.withAlphaComponent((0.30 + 0.55 * tw) * t.starAlpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6))
        }
        if t.moon {
            let mx: CGFloat = 130, my: CGFloat = 395
            for k in 1...3 {
                let r = 34 + CGFloat(k) * 12
                ctx.setFillColor(NSColor(red: 0.9, green: 0.92, blue: 1, alpha: 0.05).cgColor)
                ctx.fillEllipse(in: CGRect(x: mx - r, y: my - r, width: r * 2, height: r * 2))
            }
            ctx.setFillColor(NSColor(red: 0.96, green: 0.95, blue: 0.84, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: mx - 34, y: my - 34, width: 68, height: 68))
            ctx.setFillColor(NSColor(red: 0.85, green: 0.84, blue: 0.72, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: mx - 19, y: my + 1, width: 14, height: 14))
            ctx.fillEllipse(in: CGRect(x: mx + 2, y: my - 20, width: 20, height: 20))
            ctx.fillEllipse(in: CGRect(x: mx + 9, y: my + 9, width: 10, height: 10))
        }
        if t.storm {
            let cyc = now.truncatingRemainder(dividingBy: 9)
            if cyc < 0.45 {
                var a: CGFloat
                if cyc < 0.1 { a = 0.55 } else if cyc < 0.2 { a = 0.05 } else if cyc < 0.3 { a = 0.40 }
                else { a = 0.40 * (1 - (cyc - 0.3) / 0.15) }
                ctx.setFillColor(NSColor.white.withAlphaComponent(max(0, a)).cgColor)
                ctx.fill(CGRect(x: -30, y: 0, width: C.W + 60, height: C.H))
                if cyc < 0.3 {
                    let seed = Int(now / 9)
                    let x0 = 150 + CGFloat((seed * 313) % 700)
                    ctx.setStrokeColor(NSColor.white.cgColor)
                    ctx.setLineWidth(3)
                    ctx.move(to: CGPoint(x: x0, y: C.H))
                    for k in 1...6 {
                        ctx.addLine(to: CGPoint(x: x0 + sin(CGFloat(k) * 1.9 + CGFloat(seed)) * 38, y: C.H - CGFloat(k) * 42))
                    }
                    ctx.strokePath()
                }
            }
        }
    }

    private static let numberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()
    private func formatScore(_ n: Int) -> String {
        GameView.numberFormatter.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        game.onHit = { [weak self] in self?.play("Tink") }
        game.onNet = { [weak self] in self?.play("Pop") }
        game.onPoint = { [weak self] in
            self?.play("Glass")
            self?.shakeAmp = max(self?.shakeAmp ?? 0, 1.5)
        }
        game.onPowerUp = { [weak self] in self?.play("Hero") }
        game.onLand = { [weak self] impact in self?.playSplat(impact) }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        guard timer == nil else { return }
        last = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private let sounds = SoundBank(names: ["Tink", "Pop", "Glass", "Hero"], data: EmbeddedSounds.all())
    private var lastSplat = 0

    private func play(_ name: String) {
        if muted { return }
        sounds.play(name)
    }

    /// Quiet landing splat: one of three samples, chosen at random (never the same one twice in a row).
    private func playSplat(_ impact: CGFloat) {
        if muted { return }
        var k = Int.random(in: 1...3)
        if k == lastSplat { k = k % 3 + 1 }
        lastSplat = k
        sounds.play("splat\(k)", volume: Float(min(0.28, 0.10 + impact / 8000)))
    }

    // MARK: Input

    private func keyboardInputs() -> (PlayerInput, PlayerInput) {
        var a = PlayerInput(), b = PlayerInput()
        if game.onePlayer {
            a.left = keys.contains(0) || keys.contains(123)
            a.right = keys.contains(2) || keys.contains(124)
            a.jump = keys.contains(13) || keys.contains(126)
        } else {
            a.left = keys.contains(0); a.right = keys.contains(2); a.jump = keys.contains(13)
            b.left = keys.contains(123); b.right = keys.contains(124); b.jump = keys.contains(126)
        }
        return (a, b)
    }

    private func leaveSettings() {
        cfg.save()
        game.toTitle()
    }

    private func settingsKey(_ event: NSEvent) {
        let count = Settings.defs.count
        let big = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 126: selected = (selected - 1 + count) % count          // up
        case 125: selected = (selected + 1) % count                  // down
        case 123: cfg.adjust(selected, dir: -1, big: big)            // left
        case 124: cfg.adjust(selected, dir: 1, big: big)             // right
        case 15:  if !event.isARepeat { cfg.reset() }                // R = reset all
        case 53, 36: if !event.isARepeat { leaveSettings() }         // Esc / Return = back
        default: break
        }
    }

    private func changeDifficulty(_ dir: Int) {
        let n = min(max(cfg.difficulty.rawValue + dir, 0), Difficulty.allCases.count - 1)
        cfg.difficulty = Difficulty(rawValue: n) ?? .hard
        cfg.save()
    }

    private func isSecretChord(_ event: NSEvent) -> Bool {
        let want: NSEvent.ModifierFlags = [.command, .option, .control]
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return event.keyCode == 1 && flags.isSuperset(of: want)
    }

    private func toggleSettings() {
        if game.phase == .title {
            selected = 0
            showHelp = false
            game.phase = .settings
        } else if game.phase == .settings {
            leaveSettings()
        }
    }

    /// Hidden shortcut: Cmd + Option + Ctrl + S on the title screen opens the settings (and closes them again).
    /// Key-repeat is ignored, so holding the keys a moment too long no longer opens and instantly closes it.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, isSecretChord(event) {
            if !event.isARepeat { toggleSettings() }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// If the finished run earned a high-score spot, collect initials first, then carry on.
    private func afterMatch(_ action: @escaping () -> Void) {
        if game.phase == .gameOver && game.pendingHigh {
            initials = ""
            afterInitials = action
            game.phase = .enterInitials
        } else {
            action()
        }
    }

    private func initialsKey(_ event: NSEvent) {
        switch event.keyCode {
        case 51:                                                    // Backspace
            if !initials.isEmpty { initials.removeLast() }
        case 36, 76:                                                // Return
            guard initials.count == 3, !event.isARepeat else { return }
            HighScores.shared.add(HighScoreEntry(initials: initials, score: game.runScore,
                                                 diff: cfg.difficulty.rawValue, level: cfg.level))
            game.pendingHigh = false
            game.phase = .gameOver
            let then = afterInitials
            afterInitials = nil
            then?()
        default:
            guard !event.isARepeat, initials.count < 3,
                  let ch = event.charactersIgnoringModifiers?.uppercased(), ch.count == 1,
                  let u = ch.unicodeScalars.first,
                  (u.value >= 65 && u.value <= 90) || (u.value >= 48 && u.value <= 57) else { return }
            initials += ch
        }
    }

    override func keyDown(with event: NSEvent) {
        if isSecretChord(event) {                       // fallback in case the key-equivalent path didn't catch it
            if !event.isARepeat { toggleSettings() }
            return
        }
        if game.phase == .enterInitials { initialsKey(event); return }
        if game.phase == .settings { settingsKey(event); return }
        if showHelp && game.phase == .title { showHelp = false; return }          // any key closes the help card
        if event.isARepeat { return }
        keys.insert(event.keyCode)
        switch event.keyCode {
        case 48: if game.phase == .title { titlePanel = 1 - titlePanel }                // Tab
        case 4: if game.phase == .title { showHelp = true }                              // H
        case 123: if game.phase == .title { changeDifficulty(-1) }                       // ←
        case 124: if game.phase == .title { changeDifficulty(1) }                        // →
        case 18: if game.phase == .title { paused = false; game.startCampaign() }          // 1
        case 19: if game.phase == .title { paused = false; game.newMatch(onePlayer: false) } // 2
        case 49:                                                                           // Space
            switch game.phase {
            case .title: paused = false; game.startCampaign()
            case .gameOver: afterMatch { [weak self] in self?.paused = false; self?.game.continueAfterMatch() }
            default: paused.toggle()
            }
        case 35: if game.phase == .serving || game.phase == .playing { paused.toggle() }  // P
        case 15: if game.phase != .title { afterMatch { [weak self] in self?.paused = false; self?.game.restartGame() } }           // R
        case 53: afterMatch { [weak self] in self?.paused = false; self?.game.toTitle() }                                           // Esc
        case 46: muted.toggle()                                                           // M
        default: break
        }
    }

    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }

    /// Shift keys arrive as modifier-flag changes: 56 = left Shift, 60 = right Shift.
    override func flagsChanged(with event: NSEvent) {
        let raw = event.modifierFlags.rawValue
        if raw & 0x2 != 0 { keys.insert(56) } else { keys.remove(56) }
        if raw & 0x4 != 0 { keys.insert(60) } else { keys.remove(60) }
    }

    override func resignFirstResponder() -> Bool { keys.removeAll(); return super.resignFirstResponder() }

    // MARK: Loop

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - last, 0.05))
        last = now
        for i in 0..<2 {                                   // spots: 200 ms in/out, grey tint: 100 ms in/out
            let spotTarget: CGFloat = game.fx[i].noJump > 0 ? 1 : 0
            spotAnim[i] += max(-dt / 0.2, min(dt / 0.2, spotTarget - spotAnim[i]))
            let greyTarget: CGFloat = game.fx[i].slow > 0 ? 1 : 0
            greyAnim[i] += max(-dt / 0.1, min(dt / 0.1, greyTarget - greyAnim[i]))
            let iceTarget: CGFloat = game.fx[i].ice > 0 ? 1 : 0
            iceAnim[i] += max(-dt / 0.7, min(dt / 0.7, iceTarget - iceAnim[i]))
            let glowTarget: CGFloat = game.fx[i].power > 0 ? 1 : 0
            glowAnim[i] += max(-dt / 0.4, min(dt / 0.4, glowTarget - glowAnim[i]))
        }
        let heldL = keys.contains(56), heldR = keys.contains(60)
        if paused {
            game.slowMo = false
        } else {
            game.updateSlowMo(dt, held: game.onePlayer ? [heldL || heldR, false] : [heldL, heldR])
        }
        if !paused {
            if game.phase == .playing { game.matchTime += dt }
            acc += dt * cfg.gameSpeed * cfg.difficulty.speedMul * (game.slowMo ? 0.3 : 1)
            let (i1, i2) = keyboardInputs()
            while acc >= C.fixedStep {
                let p2 = game.onePlayer ? game.aiInput(side: 1) : i2
                game.step(C.fixedStep, i1, p2)
                acc -= C.fixedStep
            }
        }
        if game.pendingShake > 0 { shakeAmp = max(shakeAmp, game.pendingShake); game.pendingShake = 0 }
        shakeAmp *= exp(-14 * dt)
        if shakeAmp < 0.2 { shakeAmp = 0 }
        needsDisplay = true
    }

    // MARK: Drawing

    // MARK: Title-screen styling

    /// Rounded system font - used for plain ASCII text only. Strings containing symbols (arrows, middle dots, ...)
    /// get the ordinary system font instead, because the rounded font crashed CoreText when it needed a fallback glyph.
    private func roundedFont(_ size: CGFloat, _ weight: NSFont.Weight, ascii: Bool) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard ascii, let d = base.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: d, size: size) else { return base }
        return f
    }

    /// Rounded-font text with optional letter spacing and soft shadow.
    private func styled(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight = .bold,
                        color: NSColor = .white, kern: CGFloat = 0, anchor: CGFloat = 0.5,
                        shadow: NSColor? = NSColor.black.withAlphaComponent(0.45)) {
        let ascii = s.unicodeScalars.allSatisfy { $0.isASCII }
        let fontSize = size.isFinite ? max(size, 1) : 12
        let k = kern.isFinite ? kern : 0
        drawLabel(s, font: roundedFont(fontSize, weight, ascii: ascii), color: color, kern: k, shadow: shadow,
                  x: x, y: y, anchor: anchor)
    }

    private func roundedPanel(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat = 16, alpha: CGFloat = 0.38,
                              border: NSColor = NSColor.white.withAlphaComponent(0.14)) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.setFillColor(NSColor.black.withAlphaComponent(alpha).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(border.cgColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(path)
        ctx.strokePath()
    }

    private func keycap(_ ctx: CGContext, _ label: String, x: CGFloat, y: CGFloat) {
        let rect = CGRect(x: x - 20, y: y - 20, width: 40, height: 40)
        roundedPanel(ctx, rect, radius: 10, alpha: 0.25, border: NSColor.white.withAlphaComponent(0.65))
        styled(label, x: x, y: y, size: 22, weight: .bold)
    }

    private func drawHelp(_ ctx: CGContext) {
        let gold = NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1)
        roundedPanel(ctx, CGRect(x: 110, y: 64, width: 780, height: 392), radius: 24, alpha: 0.62)
        styled("HOW TO PLAY", x: C.W / 2, y: 424, size: 32, weight: .heavy, kern: 4)
        let rows: [(String, String)] = [
            ("Move / jump", "P1:  A  D  W   (arrow keys work too in one-player)"),
            ("", "P2:  ←  →  ↑"),
            ("Slow motion", "hold Shift - 5 seconds per match  (left = P1, right = P2)"),
            ("Power-ups", "touch a flashing flask for a random boost or curse:"),
            ("", "bigger · smaller · faster · slower · harder hits"),
            ("", "no jump · ice floor · double jump (dripping slime)"),
            ("Match", "first to 5 points  ·  one-player: beat all six CPUs"),
            ("Keys", "P pause  ·  M mute  ·  R restart level  ·  Esc title"),
        ]
        var y: CGFloat = 372
        for (k, v) in rows {
            if !k.isEmpty { styled(k, x: 148, y: y, size: 16, weight: .heavy, color: gold, anchor: 0) }
            styled(v, x: 300, y: y, size: 16, weight: .medium, anchor: 0)
            y -= 36
        }
        styled("press any key to close", x: C.W / 2, y: 92, size: 13, weight: .medium, color: NSColor(white: 0.75, alpha: 1), kern: 1)
    }

    /// Makes sure a colour has finite components (a bad colour value in a text attribute can crash CoreText).
    private func cleanColor(_ c: NSColor) -> NSColor {
        guard let rgb = c.usingColorSpace(.sRGB) else { return .white }
        let r = rgb.redComponent, g = rgb.greenComponent, b = rgb.blueComponent, a = rgb.alphaComponent
        guard r.isFinite, g.isFinite, b.isFinite, a.isFinite else { return .white }
        return NSColor(srgbRed: r, green: g, blue: b, alpha: max(0, min(1, a)))
    }

    /// Draws a string with a simple drop shadow made by drawing it twice (no NSShadow attribute involved).
    private func drawLabel(_ s: String, font: NSFont, color: NSColor, kern: CGFloat, shadow: NSColor?,
                           x: CGFloat, y: CGFloat, anchor: CGFloat) {
        guard x.isFinite, y.isFinite, !s.isEmpty else { return }
        let col = cleanColor(color)
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: col]
        if kern != 0 { attrs[.kern] = kern }
        let main = NSAttributedString(string: s, attributes: attrs)
        let sz = main.size()
        let px = x - (sz.width - kern) * anchor
        let py = y - sz.height / 2
        if let sh = shadow {
            let c = cleanColor(sh)
            attrs[.foregroundColor] = c.withAlphaComponent(c.alphaComponent * col.alphaComponent)
            NSAttributedString(string: s, attributes: attrs).draw(at: NSPoint(x: px + 2, y: py - 2))
        }
        main.draw(at: NSPoint(x: px, y: py))
    }

    /// anchor: 0 = x is left edge, 0.5 = centered, 1 = x is right edge
    private func text(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat,
                      color: NSColor = .white, bold: Bool = true, anchor: CGFloat = 0.5) {
        let font = NSFont.monospacedSystemFont(ofSize: size.isFinite ? max(size, 1) : 12, weight: bold ? .bold : .regular)
        drawLabel(s, font: font, color: color, kern: 0, shadow: NSColor.black.withAlphaComponent(0.55),
                  x: x, y: y, anchor: anchor)
    }

    /// Icy floor on one side of the court (the side of whoever the ice flask was used against).
    /// Dome outline with jelly-like deformation: wob > 0 bulges the right side (and leans the top left).
    private func domePath(_ R: CGFloat, _ wob: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let n = 48
        for k in 0...n {
            let t = CGFloat.pi * CGFloat(k) / CGFloat(n)
            let c = cos(t), sn = sin(t)
            let x = R * c * (1 + 0.5 * wob * c) - 0.35 * wob * R * sn
            let y = R * sn * (1 - 0.15 * abs(wob))
            if k == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        p.closeSubpath()
        return p
    }

    private func warp(_ x: CGFloat, _ y: CGFloat, _ R: CGFloat, _ wob: CGFloat) -> CGPoint {
        CGPoint(x: x * (1 + 0.5 * wob * x / R) - 0.35 * wob * y, y: y * (1 - 0.15 * abs(wob)))
    }

    private func drawIce(_ ctx: CGContext, side i: Int, _ now: CGFloat) {
        let x0: CGFloat = i == 0 ? 0 : C.W / 2
        let w = C.W / 2
        let g = iceAnim[i]
        let ease = g * g * (3 - 2 * g)
        let depth = C.groundH * ease                          // how far down the ice has crystallised
        let amp = 32 * g * (1 - g)                            // jagged crystal edge, smooths out once fully frozen

        // Frozen region: from the surface down to a jagged crystal frontier
        var edge: [CGPoint] = []
        var xx = x0 + w
        var k = 0
        while xx > x0 - 11 {
            edge.append(CGPoint(x: max(x0, xx), y: -depth - (k % 2 == 0 ? amp : 0)))
            xx -= 11
            k += 1
        }
        let region = CGMutablePath()
        region.move(to: CGPoint(x: x0, y: 0.5))
        region.addLine(to: CGPoint(x: x0 + w, y: 0.5))
        for pt in edge { region.addLine(to: pt) }
        region.closeSubpath()

        ctx.saveGState()
        ctx.addPath(region)
        ctx.clip()
        NSGradient(starting: NSColor(red: 0.45, green: 0.78, blue: 0.95, alpha: 1),
                   ending: NSColor(red: 0.88, green: 0.98, blue: 1, alpha: 1))?
            .draw(in: NSRect(x: x0, y: -C.groundH - 12, width: w, height: C.groundH + 12), angle: 90)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
        ctx.fill(CGRect(x: x0, y: -4, width: w, height: 4))              // glossy top edge
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(2)
        for j in 0..<7 {                                                  // scratches
            let sx = x0 + 30 + CGFloat(j) * (w - 60) / 6
            ctx.move(to: CGPoint(x: sx, y: -8))
            ctx.addLine(to: CGPoint(x: sx + 26, y: -C.groundH + 12))
        }
        ctx.strokePath()
        for j in 0..<5 {                                                  // twinkles
            let phase = sin(now * 3 + CGFloat(j) * 1.7)
            if phase > 0.5 {
                let sx = x0 + 50 + CGFloat(j) * (w - 100) / 4
                let sy = -14 - CGFloat((j * 37) % 30)
                let r = 5 * phase
                ctx.setStrokeColor(NSColor.white.cgColor)
                ctx.setLineWidth(1.5)
                ctx.move(to: CGPoint(x: sx - r, y: sy)); ctx.addLine(to: CGPoint(x: sx + r, y: sy))
                ctx.move(to: CGPoint(x: sx, y: sy - r)); ctx.addLine(to: CGPoint(x: sx, y: sy + r))
                ctx.strokePath()
            }
        }
        ctx.restoreGState()

        // Bright crystal front while the ice is spreading down (or melting back up)
        if g > 0.02 && g < 0.98 {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
            ctx.setLineWidth(2)
            ctx.setLineJoin(.miter)
            if let first = edge.first {
                ctx.move(to: first)
                for pt in edge.dropFirst() { ctx.addLine(to: pt) }
                ctx.strokePath()
            }
        }
    }

    private func drawHighScores(_ ctx: CGContext, x: CGFloat, top: CGFloat) {
        let entries = HighScores.shared.entries
        let gold = NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1)
        let diffColors = [NSColor(red: 0.5, green: 0.9, blue: 0.5, alpha: 1),
                          NSColor(red: 1, green: 0.85, blue: 0.3, alpha: 1),
                          NSColor(red: 1, green: 0.45, blue: 0.4, alpha: 1)]
        roundedPanel(ctx, CGRect(x: x - 16, y: top - 330, width: 290, height: 372))
        styled("HIGH SCORES", x: x + 129, y: top + 18, size: 19, weight: .heavy, color: gold, kern: 3)
        for r in 0..<10 {
            let y = top - 20 - CGFloat(r) * 30
            let e: HighScoreEntry? = r < entries.count ? entries[r] : nil
            let col: NSColor = r == 0 ? gold : (e == nil ? NSColor(white: 0.5, alpha: 1) : .white)
            text("\(r + 1).", x: x + 30, y: y, size: 16, color: col, bold: false, anchor: 1)
            text(e?.initials ?? "---", x: x + 42, y: y, size: 17, color: col, anchor: 0)
            text(e.map { formatScore($0.score) } ?? "-", x: x + 200, y: y, size: 17, color: col, anchor: 1)
            if let e = e {
                let d = min(max(e.diff, 0), 2)
                text("\(["E", "M", "H"][d]) L\(e.level)", x: x + 270, y: y, size: 11, color: diffColors[d], bold: false, anchor: 1)
            }
        }
    }

    private func drawStats(_ ctx: CGContext, x: CGFloat, top: CGFloat) {
        let d = Stats.shared.d
        let gold = NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1)
        roundedPanel(ctx, CGRect(x: x - 16, y: top - 330, width: 290, height: 372))
        styled("STATS", x: x + 129, y: top + 18, size: 19, weight: .heavy, color: gold, kern: 3)
        let rows: [(String, String)] = [
            ("Matches won", "\(d.matchesWon)"),
            ("Matches lost", "\(d.matchesLost)"),
            ("Campaigns cleared", "\(d.campaignsCleared)"),
            ("Points won", "\(d.pointsWon)"),
            ("Aces", "\(d.aces)"),
            ("Winning shots", "\(d.winningShots)"),
            ("Longest rally", d.longestRally > 0 ? "\(d.longestRally) hits" : "-"),
            ("Best streak", d.bestStreak > 0 ? "\(d.bestStreak) pts" : "-"),
        ]
        var y = top - 18
        for (k, v) in rows {
            text(k, x: x, y: y, size: 14, bold: false, anchor: 0)
            text(v, x: x + 258, y: y, size: 14, anchor: 1)
            y -= 21
        }
        y -= 6
        text("Fastest clears", x: x, y: y, size: 14, color: gold, anchor: 0)
        y -= 21
        for k in 0..<6 {
            let t = k < d.fastest.count ? d.fastest[k] : 0
            let label = t > 0 ? String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) : "-"
            text("L\(k + 1)  \(LevelInfo.names[k])", x: x, y: y, size: 13, bold: false, anchor: 0)
            text(label, x: x + 258, y: y, size: 13, anchor: 1)
            y -= 18
        }
    }

    /// Active power-ups as vertically stacked bars (time remaining), below the slow-motion bar.
    private func drawEffectBars(_ ctx: CGContext, player i: Int, x: CGFloat) {
        let e = game.fx[i]
        let all: [(String, CGFloat, NSColor)] = [
            ("BIG", e.grow, NSColor(red: 0.45, green: 0.90, blue: 0.45, alpha: 1)),
            ("SMALL", e.shrink, NSColor(red: 1.00, green: 0.55, blue: 0.35, alpha: 1)),
            ("FAST", e.fast, NSColor(red: 0.45, green: 0.85, blue: 1.00, alpha: 1)),
            ("SLOW", e.slow, NSColor(red: 0.62, green: 0.66, blue: 0.75, alpha: 1)),
            ("POWER", e.power, NSColor(red: 1.00, green: 0.88, blue: 0.25, alpha: 1)),
            ("NO JUMP", e.noJump, NSColor(white: 0.95, alpha: 1)),
            ("ICE", e.ice, NSColor(red: 0.70, green: 0.92, blue: 1.00, alpha: 1)),
            ("DOUBLE JUMP", e.doubleJump, NSColor(red: 0.62, green: 0.95, blue: 0.40, alpha: 1)),
        ]
        var row = 0
        for (label, remaining, color) in all where remaining > 0 {
            let w: CGFloat = 200, h: CGFloat = 12
            let y = C.H - 128 - CGFloat(row) * 30
            let frac = max(0, min(1, remaining / cfg.powerDuration))
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.45).cgColor)
            ctx.fill(CGRect(x: x - 2, y: y - 2, width: w + 4, height: h + 4))
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: x, y: y, width: w * frac, height: h))
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.8).cgColor)
            ctx.setLineWidth(1.5)
            ctx.stroke(CGRect(x: x - 2, y: y - 2, width: w + 4, height: h + 4))
            text(label, x: x, y: y + h + 10, size: 11, bold: false, anchor: 0)
            row += 1
        }
    }

    /// A small flashing medicine flask.
    private func drawFlask(_ ctx: CGContext, _ f: Flask) {
        let t = CGFloat(CACurrentMediaTime())
        if f.life < 3 && Int(t * 8) % 2 == 0 { return }       // blink faster when about to vanish
        let x = f.x
        let y = f.y + sin(t * 4) * 4                           // gentle bob
        let hue = (t * 0.8).truncatingRemainder(dividingBy: 1)
        let liquid = NSColor(hue: hue, saturation: 0.85, brightness: 1, alpha: 1)
        let pulse = 0.5 + 0.5 * sin(t * 10)

        // glow
        ctx.setFillColor(liquid.withAlphaComponent(0.15 + 0.25 * pulse).cgColor)
        ctx.fillEllipse(in: CGRect(x: x - 24, y: y - 22, width: 48, height: 48))

        // glass body (neck + flared base)
        let glass = CGMutablePath()
        glass.move(to: CGPoint(x: x - 4, y: y + 14))
        glass.addLine(to: CGPoint(x: x + 4, y: y + 14))
        glass.addLine(to: CGPoint(x: x + 4, y: y + 5))
        glass.addLine(to: CGPoint(x: x + 13, y: y - 10))
        glass.addLine(to: CGPoint(x: x - 13, y: y - 10))
        glass.addLine(to: CGPoint(x: x - 4, y: y + 5))
        glass.closeSubpath()

        ctx.setFillColor(NSColor(white: 1, alpha: 0.35).cgColor)
        ctx.addPath(glass)
        ctx.fillPath()

        // liquid
        ctx.saveGState()
        ctx.addPath(glass)
        ctx.clip()
        ctx.setFillColor(liquid.cgColor)
        ctx.fill(CGRect(x: x - 14, y: y - 11, width: 28, height: 11))
        ctx.restoreGState()

        // outline, cap and glint
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(2.5)
        ctx.setLineJoin(.round)
        ctx.addPath(glass)
        ctx.strokePath()
        ctx.setFillColor(NSColor(red: 0.55, green: 0.35, blue: 0.2, alpha: 1).cgColor)
        ctx.fill(CGRect(x: x - 5.5, y: y + 14, width: 11, height: 5))
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
        ctx.fillEllipse(in: CGRect(x: x - 9, y: y - 8, width: 3, height: 6))
    }

    /// Match points as circles in the top corners: empty until won, then filled in.
    private func drawPoints(_ ctx: CGContext) {
        let n = max(1, Int(cfg.winScore))
        let spacing = min(30, 330 / CGFloat(n))
        let r = min(10, spacing * 0.36)
        let names = ["P1", game.onePlayer ? "CPU L\(cfg.level)" : "P2"]
        for side in 0..<2 {
            let fill = (side == 0 ? p1Color : slimeColor(1)).blended(withFraction: 0.3, of: .white) ?? .white
            for k in 0..<n {
                let cx = side == 0 ? 24 + r + CGFloat(k) * spacing : C.W - 24 - r - CGFloat(k) * spacing
                let rect = CGRect(x: cx - r, y: C.H - 24 - r, width: r * 2, height: r * 2)
                if k < game.score[side] {
                    ctx.setFillColor(fill.cgColor)
                    ctx.fillEllipse(in: rect)
                    ctx.setStrokeColor(NSColor.white.cgColor)
                } else {
                    ctx.setFillColor(NSColor.white.withAlphaComponent(0.08).cgColor)
                    ctx.fillEllipse(in: rect)
                    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.75).cgColor)
                }
                ctx.setLineWidth(2)
                ctx.strokeEllipse(in: rect)
            }
            text(names[side], x: side == 0 ? 24 : C.W - 24, y: C.H - 50, size: 12, bold: false, anchor: side == 0 ? 0 : 1)
        }
    }

    private func drawEnergy(_ ctx: CGContext, player i: Int, x: CGFloat, active: Bool) {
        let w: CGFloat = 200, h: CGFloat = 12, y = C.H - 92
        let frac = max(0, min(1, game.slowEnergy[i] / 5))
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.45).cgColor)
        ctx.fill(CGRect(x: x - 2, y: y - 2, width: w + 4, height: h + 4))
        let col = frac > 0 ? NSColor(red: 0.3, green: 0.85, blue: 1, alpha: active ? 1 : 0.8) : NSColor(white: 0.4, alpha: 1)
        ctx.setFillColor(col.cgColor)
        ctx.fill(CGRect(x: x, y: y, width: w * frac, height: h))
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.8).cgColor)
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: x - 2, y: y - 2, width: w + 4, height: h + 4))
        let label = (i == 0 ? "P1" : "P2") + " SLOW-MO " + (frac > 0 ? String(format: "%.1fs", Double(game.slowEnergy[i])) : "EMPTY")
        text(label, x: x, y: y + h + 12, size: 11, bold: false, anchor: 0)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor.black.setFill()
        bounds.fill()

        let viewH = C.H + C.groundH
        let scale = min(bounds.width / C.W, bounds.height / viewH)
        ctx.saveGState()
        ctx.translateBy(x: (bounds.width - C.W * scale) / 2, y: (bounds.height - viewH * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: C.groundH)
        ctx.clip(to: CGRect(x: 0, y: -C.groundH, width: C.W, height: viewH))
        if shakeAmp > 0 {
            ctx.translateBy(x: CGFloat.random(in: -1...1) * shakeAmp, y: CGFloat.random(in: -1...1) * shakeAmp)
        }

        let ballR = cfg.ballR
        let netH = cfg.netH

        // Sky (backdrop depends on the CPU level)
        let theme = themes[game.onePlayer ? cfg.level - 1 : 0]
        let now = CGFloat(CACurrentMediaTime())
        NSGradient(starting: theme.horizon, ending: theme.zenith)?
            .draw(in: NSRect(x: -30, y: 0, width: C.W + 60, height: C.H), angle: 90)
        drawSkyExtras(ctx, theme, now)
        drawClouds(ctx, now, theme)
        if theme.flames { drawFlames(ctx, now) }

        // Ground
        theme.groundTop.setFill()
        NSRect(x: -30, y: -C.groundH - 30, width: C.W + 60, height: C.groundH + 30).fill()
        theme.groundEdge.setFill()
        NSRect(x: -30, y: -4, width: C.W + 60, height: 4).fill()
        for i in 0..<2 where iceAnim[i] > 0.001 { drawIce(ctx, side: i, now) }

        // Net
        NSColor.white.setFill()
        NSRect(x: C.W / 2 - C.netHalf, y: 0, width: C.netHalf * 2, height: netH).fill()

        // Ball shadow: shrinks as the ball rises. On the floor it is hidden behind slimes; when the ball is
        // above a slime the shadow is drawn on the slime's back instead (see below).
        let ball = game.ball
        let rise = min(ball.y / 420, 1)
        let shadowW = max(6, ballR * 2.8 * (1 - 0.85 * rise))
        let shadowH = max(2.5, shadowW * 0.28)
        let shadowA = 0.30 * (0.45 + 0.55 * (1 - rise))
        ctx.saveGState()
        let floorClip = CGMutablePath()
        floorClip.addRect(CGRect(x: -100, y: -100, width: C.W + 200, height: 200))
        for i in 0..<2 where !isHidden(i) {
            let fr = game.radius(i) * (1 - game.sq[i] * 0.8)
            floorClip.addRect(CGRect(x: game.slimes[i].x - fr, y: -100, width: fr * 2, height: 200))
        }
        ctx.addPath(floorClip)
        ctx.clip(using: .evenOdd)                                         // keep the floor shadow out from under slimes
        ctx.setFillColor(NSColor.black.withAlphaComponent(shadowA).cgColor)
        ctx.fillEllipse(in: CGRect(x: ball.x - shadowW / 2, y: -shadowH / 2, width: shadowW, height: shadowH))
        ctx.restoreGState()

        // Easy mode only: faint marker where the ball will come down
        if cfg.difficulty == .easy, let lx = game.landingX() {
            let pulse = 0.5 + 0.5 * sin(now * 6)
            ctx.setFillColor(NSColor(white: 1, alpha: 0.16 + 0.14 * pulse).cgColor)
            ctx.fillEllipse(in: CGRect(x: lx - 24, y: -5, width: 48, height: 10))
            ctx.setStrokeColor(NSColor(white: 1, alpha: 0.35 + 0.25 * pulse).cgColor)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: CGRect(x: lx - 24, y: -5, width: 48, height: 10))
        }

        // Slow motion: extreme motion blur (streaks along each object's real-time velocity)
        if game.slowMo {
            let n = 16
            let span: CGFloat = 0.16
            for k in stride(from: n, through: 1, by: -1) {
                let f = CGFloat(k) / CGFloat(n)
                let t = span * f
                let a = 0.34 * (1 - f) + 0.04
                for i in 0..<2 {
                    if isHidden(i) { continue }
                    let gs = game.slimes[i]
                    let gx = min(max(gs.x - gs.vx * t, 0), C.W)
                    let gy = max(0, gs.y - gs.vy * t)
                    ctx.setFillColor(slimeColor(i).withAlphaComponent(a).cgColor)
                    ctx.beginPath()
                    ctx.addArc(center: CGPoint(x: gx, y: gy), radius: game.radius(i),
                               startAngle: 0, endAngle: .pi, clockwise: false)
                    ctx.closePath()
                    ctx.fillPath()
                }
                let bx = ball.x - ball.vx * t
                let by = ball.y - ball.vy * t
                ctx.setFillColor(NSColor(red: 1, green: 0.88, blue: 0.2, alpha: a * 1.8).cgColor)
                ctx.fillEllipse(in: CGRect(x: bx - ballR, y: by - ballR, width: ballR * 2, height: ballR * 2))
            }
        }

        // Speed-boost smoke (behind the slimes)
        for p in game.puffs where !isHidden(p.owner) {
            let f = max(0, p.life / p.maxLife)
            let r = p.r0 + (p.r1 - p.r0) * (1 - f)
            ctx.setFillColor(NSColor(white: 0.92, alpha: 0.30 * f).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }

        // Slime splashes from landings
        for d in game.drops where !isHidden(d.owner) && !d.front {
            let alpha = max(0, min(1, d.life / d.maxLife))
            ctx.setFillColor(displayColor(d.owner, now, flash: false).withAlphaComponent(alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: d.x - d.r, y: d.y - d.r, width: d.r * 2, height: d.r * 2))
        }

        // Slimes (squash & stretch is applied about the base)
        for i in 0..<2 {
            if isHidden(i) { continue }
            let s = game.slimes[i]
            let slimeR = game.radius(i)
            let sq = game.sq[i]
            let sy = 1 + sq
            let sx = 1 - sq * 0.8

            ctx.saveGState()
            ctx.translateBy(x: s.x, y: s.y)
            ctx.scaleBy(x: sx, y: sy)

            // Extra hit power: gentle pulsating yellow glow
            if glowAnim[i] > 0.001 {
                let fade = glowAnim[i] * glowAnim[i] * (3 - 2 * glowAnim[i])
                let pulse = 0.5 + 0.5 * sin(now * 3.5)
                for k in stride(from: 5, through: 1, by: -1) {
                    let rr = slimeR + CGFloat(k) * 6 * (0.85 + 0.3 * pulse)
                    ctx.setFillColor(NSColor(red: 1, green: 0.88, blue: 0.2, alpha: (0.05 + 0.045 * pulse) * fade).cgColor)
                    ctx.beginPath()
                    ctx.addArc(center: .zero, radius: rr, startAngle: 0, endAngle: .pi, clockwise: false)
                    ctx.closePath()
                    ctx.fillPath()
                }
            }

            let domeP = domePath(slimeR, game.wob[i])
            ctx.saveGState()
            ctx.beginPath()
            ctx.addPath(domeP)
            ctx.closePath()
            ctx.clip()
            fillShaded(ctx, displayColor(i, now), R: slimeR)
            ctx.restoreGState()

            // Level 4 CPU: black stripes across the yellow dome
            if i == 1 && game.onePlayer && cfg.level == 4 {
                ctx.saveGState()
                ctx.beginPath()
                ctx.addPath(domeP)
                ctx.closePath()
                ctx.clip()
                ctx.setFillColor(NSColor.black.cgColor)
                let bw = slimeR * 0.16
                var y = bw
                while y < slimeR {
                    ctx.fill(CGRect(x: -slimeR, y: y, width: slimeR * 2, height: bw))
                    y += bw * 2
                }
                ctx.restoreGState()
            }

            // Can't jump: covered in white spots
            if spotAnim[i] > 0.001 {
                let g = spotAnim[i]
                let ease = g * g * (3 - 2 * g)              // smooth grow / shrink
                ctx.saveGState()
                ctx.beginPath()
                ctx.addPath(domeP)
                ctx.closePath()
                ctx.clip()
                ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
                for (dx, dy, r0) in spotLayout {
                    let r = r0 * ease
                    ctx.fillEllipse(in: CGRect(x: (dx - r) * slimeR, y: (dy - r) * slimeR,
                                               width: 2 * r * slimeR, height: 2 * r * slimeR))
                }
                ctx.restoreGState()
            }

            // Eyes
            let eyeScale = slimeR / 55
            let face: CGFloat = i == 0 ? 1 : -1
            let eye0 = warp(face * slimeR * 0.35, slimeR * 0.55, slimeR, game.wob[i])
            let ex = eye0.x
            let ey = eye0.y
            let er = 12 * eyeScale
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2))
            var vx = ball.x - (s.x + ex * sx), vy = ball.y - (s.y + ey * sy)
            let len = max(hypot(vx, vy), 0.001)
            vx = vx / len * 5 * eyeScale; vy = vy / len * 5 * eyeScale
            let pr = 6 * eyeScale
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillEllipse(in: CGRect(x: ex + vx - pr, y: ey + vy - pr, width: pr * 2, height: pr * 2))

            ctx.restoreGState()
        }

        // Dripping slime (double-jump power-up), in front of the slimes
        for d in game.drops where d.front && !isHidden(d.owner) {
            let a = max(0, min(1, d.life / d.maxLife))
            let c = displayColor(d.owner, now, flash: false).blended(withFraction: 0.25, of: .white)
                ?? displayColor(d.owner, now, flash: false)
            let stretch = min(5, abs(d.vy) * 0.012)
            ctx.setFillColor(c.withAlphaComponent(0.9 * min(1, a * 2)).cgColor)
            ctx.fillEllipse(in: CGRect(x: d.x - d.r, y: d.y - d.r - stretch, width: d.r * 2, height: d.r * 2 + stretch * 2))
        }

        // Ball shadow on top of a slime when the ball is above it
        for i in 0..<2 where !isHidden(i) {
            let s = game.slimes[i]
            let R = game.radius(i)
            let sqz = game.sq[i]
            let scx = 1 - sqz * 0.8, scy = 1 + sqz
            let dx = (ball.x - s.x) / scx
            if abs(dx) >= R { continue }
            var t = CGAffineTransform(translationX: s.x, y: s.y).scaledBy(x: scx, y: scy)
            guard let clip = domePath(R, game.wob[i]).copy(using: &t) else { continue }
            ctx.saveGState()
            ctx.addPath(clip)
            ctx.clip()
            let surfaceY = s.y + sqrt(max(0, R * R - dx * dx)) * scy
            ctx.setFillColor(NSColor.black.withAlphaComponent(shadowA * 0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: ball.x - shadowW / 2, y: surfaceY - shadowH * 0.7,
                                       width: shadowW, height: shadowH * 1.4))
            ctx.restoreGState()
        }

        // Power-up flasks
        for f in game.flask { if let f = f { drawFlask(ctx, f) } }

        // Ball trail on fast shots
        let ballSpeed = hypot(ball.vx, ball.vy)
        if !game.trail.isEmpty {
            let strength = max(0, min(1, (ballSpeed - 400) / 500))
            for (k, p) in game.trail.enumerated() {
                let f = 1 - CGFloat(k) / CGFloat(game.trail.count)
                let r = ballR * (0.45 + 0.55 * f)
                ctx.setFillColor(NSColor(red: 1, green: 0.9, blue: 0.35, alpha: 0.32 * f * strength).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
        }

        // Ball (spinning stripes show its rotation)
        ctx.saveGState()
        ctx.translateBy(x: ball.x, y: ball.y)
        ctx.rotate(by: game.ballAngle)
        let ballRect = CGRect(x: -ballR, y: -ballR, width: ballR * 2, height: ballR * 2)
        ctx.setFillColor(NSColor(red: 1, green: 0.88, blue: 0.2, alpha: 1).cgColor)
        ctx.fillEllipse(in: ballRect)
        ctx.saveGState()
        ctx.addEllipse(in: ballRect)
        ctx.clip()
        ctx.setFillColor(NSColor(red: 0.88, green: 0.62, blue: 0.05, alpha: 1).cgColor)
        ctx.fill(CGRect(x: -ballR, y: -ballR * 0.62, width: ballR * 2, height: ballR * 0.22))
        ctx.fill(CGRect(x: -ballR, y: ballR * 0.40, width: ballR * 2, height: ballR * 0.22))
        ctx.fill(CGRect(x: -ballR * 0.11, y: -ballR, width: ballR * 0.22, height: ballR * 2))
        ctx.restoreGState()
        ctx.setStrokeColor(NSColor(red: 0.6, green: 0.45, blue: 0, alpha: 1).cgColor)
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: ballRect)
        ctx.restoreGState()

        // Impact sparks
        for sp in game.sparks {
            let f = max(0, sp.life / sp.maxLife)
            ctx.setStrokeColor(NSColor(red: 1, green: 0.55 + 0.4 * f, blue: 0.2 * f, alpha: 0.75 * f).cgColor)
            ctx.setLineWidth(1.3)
            ctx.move(to: CGPoint(x: sp.x, y: sp.y))
            ctx.addLine(to: CGPoint(x: sp.x - sp.vx * 0.03, y: sp.y - sp.vy * 0.03))
            ctx.strokePath()
        }

        // HUD
        if game.phase == .serving || game.phase == .playing || game.phase == .gameOver {
            drawPoints(ctx)
            drawEffectBars(ctx, player: 0, x: 20)
            drawEffectBars(ctx, player: 1, x: C.W - 220)
            if game.bannerTimer > 0 {
                text(game.banner, x: C.W / 2, y: C.H - 96, size: 26, color: NSColor(red: 1, green: 0.92, blue: 0.3, alpha: 1))
            }
        }
        if game.phase == .serving || game.phase == .playing || game.phase == .gameOver {
            let l = keys.contains(56), r = keys.contains(60)
            if game.onePlayer {
                text("SCORE \(formatScore(game.points))", x: C.W - 20, y: C.H - 70, size: 20, anchor: 1)
                text(cfg.difficulty.name, x: C.W - 20, y: C.H - 90, size: 13, bold: false, anchor: 1)
                if game.popupTimer > 0 {
                    let a = min(1, game.popupTimer / 0.5)
                    let rise = (1.8 - game.popupTimer) * 22
                    text(game.popup, x: C.W / 2, y: C.H / 2 + 80 + rise, size: 30,
                         color: NSColor(red: 1, green: 0.92, blue: 0.3, alpha: a))
                    if !game.popup2.isEmpty {
                        text(game.popup2, x: C.W / 2, y: C.H / 2 + 46 + rise, size: 17,
                             color: NSColor(red: 1, green: 1, blue: 1, alpha: a))
                    }
                }
            }
            drawEnergy(ctx, player: 0, x: 20, active: game.slowMo && (game.onePlayer ? (l || r) : l))
            if !game.onePlayer { drawEnergy(ctx, player: 1, x: C.W - 220, active: game.slowMo && r) }
        }

        // Serve ring, level intro card and 3-2-1 countdown
        if game.phase == .serving {
            let remaining = game.serveTimer
            if game.serveTotal < 2 {
                let frac = max(0, min(1, remaining / game.serveTotal))
                let rr = ballR + 8 + 46 * frac
                ctx.setStrokeColor(NSColor(white: 1, alpha: 0.35 + 0.35 * (1 - frac)).cgColor)
                ctx.setLineWidth(3)
                ctx.strokeEllipse(in: CGRect(x: ball.x - rr, y: ball.y - rr, width: rr * 2, height: rr * 2))
            } else if game.onePlayer && remaining > 1.5 {
                let a = max(0, min(1, (game.serveTotal - remaining) / 0.25, (remaining - 1.5) / 0.25))
                ctx.setFillColor(NSColor.black.withAlphaComponent(0.45 * a).cgColor)
                ctx.fill(CGRect(x: 0, y: C.H / 2 - 52, width: C.W, height: 118))
                let lv = cfg.level
                text("LEVEL \(lv)", x: C.W / 2, y: C.H / 2 + 28, size: 54, color: NSColor.white.withAlphaComponent(a))
                text(LevelInfo.names[lv - 1], x: C.W / 2, y: C.H / 2 - 20, size: 42,
                     color: (slimeColor(1).blended(withFraction: 0.45, of: .white) ?? .white).withAlphaComponent(a))
            } else if remaining <= 1.5 {
                let digit = max(1, Int(ceil(remaining / 0.5)))
                let phase = (remaining.truncatingRemainder(dividingBy: 0.5)) / 0.5
                text("\(digit)", x: C.W / 2, y: C.H / 2 + 20, size: 110 * (1 + 0.3 * (1 - phase)),
                     color: NSColor.white.withAlphaComponent(0.5 + 0.5 * phase))
            }
        }
        if game.goTimer > 0 {
            text("GO!", x: C.W / 2, y: C.H / 2 + 20, size: 90,
                 color: NSColor(red: 0.5, green: 1, blue: 0.5, alpha: min(1, game.goTimer / 0.25)))
        }

        // Overlays
        switch game.phase {
        case .title:
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.42).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: C.W, height: C.H))
            if showHelp {
                drawHelp(ctx)
            } else {
                let tx: CGFloat = 360
                let logoY = C.H - 112
                let dim = NSColor(white: 0.8, alpha: 1)
                // logo: extruded letters + spaced subtitle
                for k in stride(from: 7, through: 1, by: -1) {
                    styled("SLIME", x: tx + CGFloat(k) * 1.4, y: logoY - CGFloat(k) * 1.4, size: 86, weight: .black,
                           color: NSColor(red: 0.30, green: 0.12, blue: 0.50, alpha: 1), kern: 4, shadow: nil)
                }
                styled("SLIME", x: tx, y: logoY, size: 86, weight: .black,
                       color: NSColor(red: 0.88, green: 0.76, blue: 1, alpha: 1), kern: 4)
                styled("VOLLEYBALL", x: tx, y: logoY - 60, size: 30, weight: .heavy, kern: 11)

                // menu
                keycap(ctx, "1", x: tx - 150, y: C.H - 222)
                styled("One player", x: tx - 112, y: C.H - 212, size: 28, weight: .semibold, anchor: 0)
                styled("beat all six CPUs", x: tx - 112, y: C.H - 238, size: 14, weight: .regular, color: dim, anchor: 0)
                keycap(ctx, "2", x: tx - 150, y: C.H - 290)
                styled("Two players", x: tx - 112, y: C.H - 290, size: 28, weight: .semibold, anchor: 0)

                // difficulty selector
                let diffColors = [NSColor(red: 0.5, green: 0.9, blue: 0.5, alpha: 1),
                                  NSColor(red: 1, green: 0.85, blue: 0.3, alpha: 1),
                                  NSColor(red: 1, green: 0.45, blue: 0.4, alpha: 1)]
                let dc = diffColors[cfg.difficulty.rawValue]
                styled("DIFFICULTY", x: tx, y: C.H - 338, size: 12, weight: .semibold, color: dim, kern: 4)
                roundedPanel(ctx, CGRect(x: tx - 130, y: C.H - 386, width: 260, height: 40), radius: 20, alpha: 0.35,
                             border: dc.withAlphaComponent(0.8))
                styled("◀", x: tx - 100, y: C.H - 366, size: 18, weight: .bold, color: dc)
                styled(cfg.difficulty.name, x: tx, y: C.H - 366, size: 22, weight: .heavy, color: dc, kern: 3)
                styled("▶", x: tx + 100, y: C.H - 366, size: 18, weight: .bold, color: dc)

                styled("← →  difficulty        Tab  scores / stats        H  how to play",
                       x: tx, y: C.H - 446, size: 13, weight: .medium, color: dim)
            }
            if titlePanel == 0 { drawHighScores(ctx, x: 722, top: C.H - 96) }
            else { drawStats(ctx, x: 722, top: C.H - 96) }
        case .settings:
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.82).cgColor)
            ctx.fill(CGRect(x: 0, y: -C.groundH, width: C.W, height: C.H + C.groundH))
            text("SETTINGS", x: C.W / 2, y: C.H - 36, size: 34)
            let rowH: CGFloat = 21
            let top = C.H - 72
            for i in 0..<Settings.defs.count {
                let y = top - CGFloat(i) * rowH
                let d = Settings.defs[i]
                let isSel = i == selected
                if isSel {
                    ctx.setFillColor(NSColor.white.withAlphaComponent(0.16).cgColor)
                    ctx.fill(CGRect(x: 190, y: y - rowH / 2 + 1, width: C.W - 380, height: rowH - 2))
                }
                let c: NSColor = isSel ? .white : NSColor(white: 0.75, alpha: 1)
                text(d.name, x: 215, y: y, size: 15, color: c, bold: isSel, anchor: 0)
                let changed = abs(cfg[keyPath: d.path] - d.def) > 0.0001
                let valColor: NSColor = changed ? NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1) : c
                let v = cfg.formatted(i)
                text(isSel ? "◀  \(v)  ▶" : v, x: C.W - 215, y: y, size: 15, color: valColor, bold: isSel, anchor: 1)
            }
            text("↑ ↓ select    ← → adjust (hold Shift for big steps)    R reset all    Esc / Return back",
                 x: C.W / 2, y: 26, size: 14, bold: false)
        case .enterInitials:
            ctx.setFillColor(NSColor(red: 0.02, green: 0.02, blue: 0.06, alpha: 0.96).cgColor)
            ctx.fill(CGRect(x: 0, y: -C.groundH, width: C.W, height: C.H + C.groundH))
            let gold = NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1)
            text("NEW HIGH SCORE!", x: C.W / 2, y: C.H - 110, size: 52, color: gold)
            text("\(formatScore(game.runScore))   ·   rank #\(HighScores.shared.rank(of: game.runScore))",
                 x: C.W / 2, y: C.H - 170, size: 26)
            text("Enter your initials", x: C.W / 2, y: C.H - 230, size: 20, bold: false)
            let chars = Array(initials)
            for k in 0..<3 {
                let bx = C.W / 2 + CGFloat(k - 1) * 84
                ctx.setStrokeColor(NSColor.white.cgColor)
                ctx.setLineWidth(3)
                ctx.stroke(CGRect(x: bx - 32, y: C.H / 2 - 100, width: 64, height: 84))
                if k < chars.count {
                    text(String(chars[k]), x: bx, y: C.H / 2 - 58, size: 52)
                } else if k == chars.count && Int(now * 2) % 2 == 0 {
                    text("_", x: bx, y: C.H / 2 - 58, size: 52, color: gold)
                }
            }
            text("Type letters or numbers  ·  Backspace deletes  ·  Return confirms",
                 x: C.W / 2, y: C.H / 2 - 140, size: 16, bold: false)
        case .gameOver:
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: C.W, height: C.H))
            let title: String, sub: String
            if game.onePlayer {
                if game.winner == 0 {
                    if cfg.level >= 6 {
                        title = "YOU WIN!"
                        sub = "You beat all 6 levels!   Space: title  ·  R: replay level 6"
                    } else {
                        title = "LEVEL \(cfg.level) CLEARED!"
                        sub = "Space: next level (\(cfg.level + 1))  ·  R: replay this level"
                    }
                } else {
                    title = "CPU wins"
                    sub = "Space or R: retry level \(cfg.level)  ·  Esc: title"
                }
            } else {
                title = game.winner == 0 ? "Purple wins!" : "Green wins!"
                sub = "Space: rematch  ·  Esc: title"
            }
            text(title, x: C.W / 2, y: C.H / 2 + 40, size: 56)
            text(sub, x: C.W / 2, y: C.H / 2 - 20, size: 20, bold: false)
            if game.pendingHigh {
                text("NEW HIGH SCORE!   Press Space to enter your initials", x: C.W / 2, y: C.H / 2 - 104, size: 20,
                     color: NSColor(red: 1, green: 0.88, blue: 0.3, alpha: 1))
            }
            if game.onePlayer {
                let line = game.winner == 0
                    ? "\(cfg.level >= 6 ? "Final score" : "Score"): \(formatScore(game.points))"
                    : "Score reset  (was \(formatScore(game.lostScore)))"
                text(line, x: C.W / 2, y: C.H / 2 - 62, size: 24, color: NSColor(red: 1, green: 0.92, blue: 0.3, alpha: 1))
            }
        default:
            if paused {
                ctx.setFillColor(NSColor.black.withAlphaComponent(0.35).cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: C.W, height: C.H))
                text("PAUSED", x: C.W / 2, y: C.H / 2, size: 56)
            }
        }

        if game.slowMo {
            ctx.setFillColor(NSColor(red: 0.2, green: 0.4, blue: 1, alpha: 0.14).cgColor)
            ctx.fill(CGRect(x: 0, y: -C.groundH, width: C.W, height: C.H + C.groundH))
            text("SLOW MOTION", x: C.W / 2, y: 30, size: 18, color: NSColor(red: 0.6, green: 0.9, blue: 1, alpha: 1))
        }

        ctx.restoreGState()
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let size = NSSize(width: C.W, height: C.H + C.groundH)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Slime Volleyball"
        window.contentAspectRatio = size
        window.contentMinSize = NSSize(width: 500, height: 280)
        let view = GameView(frame: NSRect(origin: .zero, size: size))
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Slime Volleyball",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        let fs = NSMenuItem(title: "Toggle Full Screen",
                            action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(fs)
        viewItem.submenu = viewMenu

        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
