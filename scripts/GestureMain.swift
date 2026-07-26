import AppKit
import Foundation

/// Horizontal flick listener.
///   LEFT  → summarize
///   RIGHT → decide
///
/// Modes:
///   (default) one-shot: write JSON and exit 0
///   --watch: keep listening; on each flick write JSON and run --on-snap
///
/// Build: swiftc -O -o bin/whipunish-gesture scripts/GestureMain.swift

struct Sample {
    var t: CFTimeInterval
    var x: CGFloat
    var y: CGFloat
}

final class FlickCaptor: NSObject {
    private var timer: Timer?
    private var ring: [Sample] = []
    private var stroke: [Sample] = []
    private var inStroke = false
    private var startedAt: CFTimeInterval = 0
    private var cooldownUntil: CFTimeInterval = 0

    private let outURL: URL
    private let timeout: CFTimeInterval // 0 = never in watch mode
    private let watch: Bool
    private let onSnap: String?
    private let cooldown: CFTimeInterval

    private let startSpeed: CGFloat = 4800
    private let endSpeed: CGFloat = 1400
    private let minLength: CGFloat = 180
    private let minStrokeTime: CFTimeInterval = 0.05
    private let maxStrokeTime: CFTimeInterval = 0.28
    private let axisRatio: CGFloat = 1.25

    init(outURL: URL, timeout: CFTimeInterval, watch: Bool, onSnap: String?, cooldown: CFTimeInterval) {
        self.outURL = outURL
        self.timeout = timeout
        self.watch = watch
        self.onSnap = onSnap
        self.cooldown = cooldown
        super.init()
    }

    func start() {
        startedAt = CACurrentMediaTime()
        if watch {
            fputs("whipunish: watching — LEFT=summarize  RIGHT=decide  (Ctrl+C to stop)\n", stderr)
        } else {
            fputs("whipunish: flick hard — LEFT=summarize  RIGHT=decide\n", stderr)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    private func mouse() -> CGPoint { NSEvent.mouseLocation }

    private func tick() {
        let now = CACurrentMediaTime()
        if !watch && timeout > 0 && now - startedAt > timeout {
            fputs("whipunish: gesture timeout — no flick\n", stderr)
            exit(1)
        }

        if now < cooldownUntil {
            ring.removeAll()
            stroke.removeAll()
            inStroke = false
            return
        }

        let p = mouse()
        let s = Sample(t: now, x: p.x, y: p.y)
        ring.append(s)
        let cutoff = now - 0.45
        ring.removeAll { $0.t < cutoff }

        let speed = instantaneousSpeed()
        let movingFast = speed >= startSpeed

        if !inStroke {
            if movingFast {
                inStroke = true
                stroke = Array(ring.suffix(8))
                stroke.append(s)
            }
            return
        }

        stroke.append(s)
        let len = pathLength(stroke)
        let dur = (stroke.last?.t ?? now) - (stroke.first?.t ?? now)
        let ended =
            (speed < endSpeed && dur >= minStrokeTime && len >= minLength)
            || dur >= maxStrokeTime

        if ended {
            if len >= minLength {
                commit(simplify(stroke))
            } else {
                inStroke = false
                stroke = []
            }
        }
    }

    private func instantaneousSpeed() -> CGFloat {
        guard ring.count >= 3 else { return 0 }
        let a = ring[ring.count - 3]
        let b = ring[ring.count - 1]
        let dt = max(0.001, b.t - a.t)
        return hypot(b.x - a.x, b.y - a.y) / CGFloat(dt)
    }

    private func pathLength(_ pts: [Sample]) -> CGFloat {
        guard pts.count >= 2 else { return 0 }
        var L: CGFloat = 0
        for i in 1..<pts.count {
            L += hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
        }
        return L
    }

    private func simplify(_ pts: [Sample]) -> [Sample] {
        guard pts.count >= 2 else { return pts }
        var out: [Sample] = [pts[0]]
        for s in pts.dropFirst() {
            let prev = out.last!
            if hypot(s.x - prev.x, s.y - prev.y) >= 3 {
                out.append(s)
            }
        }
        if out.last!.t != pts.last!.t { out.append(pts.last!) }
        if out.count > 12 {
            let speeds: [(Int, CGFloat)] = (1..<out.count).map { i in
                let dt = max(0.001, out[i].t - out[i - 1].t)
                return (i, hypot(out[i].x - out[i - 1].x, out[i].y - out[i - 1].y) / CGFloat(dt))
            }
            if let firstFast = speeds.first(where: { $0.1 >= startSpeed * 0.55 })?.0 {
                out = Array(out[max(0, firstFast - 1)...])
            }
        }
        return out
    }

    private func classify(_ pts: [Sample]) -> (mode: String, direction: String, dx: CGFloat, dy: CGFloat)? {
        let a = pts.first!, b = pts.last!
        let dx = b.x - a.x
        let dy = b.y - a.y
        if abs(dx) < abs(dy) * axisRatio {
            fputs("whipunish: flick not horizontal enough (need left/right)\n", stderr)
            return nil
        }
        if dx < 0 { return ("summarize", "left", dx, dy) }
        return ("decide", "right", dx, dy)
    }

    private func commit(_ pts: [Sample]) {
        guard pts.count >= 2 else {
            inStroke = false
            stroke = []
            return
        }
        guard let cls = classify(pts) else {
            inStroke = false
            stroke = []
            return
        }

        let dict: [String: Any] = [
            "origin": "cocoa",
            "mode": cls.mode,
            "direction": cls.direction,
            "dx": Double(cls.dx),
            "dy": Double(cls.dy),
            "points": pts.map { ["x": Double($0.x), "y": Double($0.y)] },
            "length": Double(pathLength(pts)),
            "duration": (pts.last!.t - pts.first!.t),
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted])
            try data.write(to: outURL, options: .atomic)
            fputs("whipunish: \(cls.mode.uppercased()) (\(cls.direction))\n", stderr)
        } catch {
            fputs("whipunish: failed to write path: \(error)\n", stderr)
            inStroke = false
            stroke = []
            return
        }

        if watch {
            runOnSnap()
            cooldownUntil = CACurrentMediaTime() + cooldown
            inStroke = false
            stroke = []
            ring.removeAll()
            return
        }

        exit(0)
    }

    private func runOnSnap() {
        guard let onSnap, !onSnap.isEmpty else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = ["-lc", "\(onSnap) --path \(outURL.path)"]
        proc.standardOutput = FileHandle.standardError
        proc.standardError = FileHandle.standardError
        do {
            try proc.run()
            // Don't block the mouse sampler on overlay duration — wait in background.
            DispatchQueue.global(qos: .userInitiated).async {
                proc.waitUntilExit()
            }
        } catch {
            fputs("whipunish: on-snap failed: \(error)\n", stderr)
        }
    }
}

// MARK: - CLI

var out = URL(fileURLWithPath: "/tmp/whipunish-path.json")
var timeout: CFTimeInterval = 6
var watch = false
var onSnap: String?
var cooldown: CFTimeInterval = 1.4
var args = Array(CommandLine.arguments.dropFirst())
var i = 0
while i < args.count {
    switch args[i] {
    case "--out":
        i += 1
        precondition(i < args.count, "--out needs a path")
        out = URL(fileURLWithPath: args[i])
    case "--timeout":
        i += 1
        precondition(i < args.count, "--timeout needs seconds")
        timeout = CFTimeInterval(Double(args[i]) ?? 6)
    case "--watch":
        watch = true
        timeout = 0
    case "--on-snap":
        i += 1
        precondition(i < args.count, "--on-snap needs a command")
        onSnap = args[i]
    case "--cooldown":
        i += 1
        precondition(i < args.count, "--cooldown needs seconds")
        cooldown = CFTimeInterval(Double(args[i]) ?? 1.4)
    case "-h", "--help":
        fputs(
            """
            Usage: whipunish-gesture [--watch] [--out file.json] [--on-snap 'fire.sh'] [--cooldown 1.4] [--timeout 6]
              LEFT  → summarize
              RIGHT → decide
              --watch keeps listening for repeated flicks

            """,
            stderr
        )
        exit(0)
    default:
        fputs("Unknown arg: \(args[i])\n", stderr)
        exit(2)
    }
    i += 1
}

signal(SIGINT) { _ in
    fputs("\nwhipunish: watcher stopped\n", stderr)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let captor = FlickCaptor(
    outURL: out,
    timeout: timeout,
    watch: watch,
    onSnap: onSnap,
    cooldown: cooldown
)
captor.start()
app.run()
