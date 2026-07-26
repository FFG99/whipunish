import AppKit
import Foundation

/// whipunish theater — ink slash along the flick + whip PNG blooming at screen center.
///
///   whipunish-overlay [--path flick.json] [--image assets/whip.png]
///
/// Build: swiftc -O -o bin/whipunish-overlay scripts/OverlayMain.swift

struct FlickPath {
    var points: [CGPoint]
    var mode: String // summarize | decide
    var tip: CGPoint { points.last ?? .zero }

    static func load(url: URL, screen: NSScreen) -> FlickPath? {
        guard
            let data = try? Data(contentsOf: url),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let raw = obj["points"] as? [[String: Any]]
        else { return nil }

        let mode = (obj["mode"] as? String) ?? "summarize"
        let frame = screen.frame
        var pts: [CGPoint] = []
        for p in raw {
            guard let x = p["x"] as? Double, let y = p["y"] as? Double else { continue }
            pts.append(CGPoint(x: CGFloat(x) - frame.minX, y: frame.maxY - CGFloat(y)))
        }
        guard pts.count >= 2 else { return nil }
        return FlickPath(points: densify(pts), mode: mode)
    }

    private static func densify(_ pts: [CGPoint]) -> [CGPoint] {
        guard pts.count >= 2 else { return pts }
        var next: [CGPoint] = [pts[0]]
        for i in 0..<pts.count - 1 {
            let a = pts[i], b = pts[i + 1]
            next.append(CGPoint(x: 0.75 * a.x + 0.25 * b.x, y: 0.75 * a.y + 0.25 * b.y))
            next.append(CGPoint(x: 0.25 * a.x + 0.75 * b.x, y: 0.25 * a.y + 0.75 * b.y))
        }
        next.append(pts.last!)
        return next
    }

    static func canned(in b: CGRect, mode: String) -> FlickPath {
        var pts: [CGPoint] = []
        let left = mode == "summarize"
        for i in 0..<20 {
            let u = CGFloat(i) / 19
            let o = 1 - u
            let p0 = CGPoint(x: b.width * (left ? 0.62 : 0.38), y: b.height * 0.36)
            let p1 = CGPoint(x: b.width * (left ? 0.48 : 0.52), y: b.height * 0.28)
            let p2 = CGPoint(x: b.width * (left ? 0.36 : 0.64), y: b.height * 0.44)
            let p3 = CGPoint(x: b.width * (left ? 0.28 : 0.72), y: b.height * 0.52)
            pts.append(CGPoint(
                x: o*o*o*p0.x + 3*o*o*u*p1.x + 3*o*u*u*p2.x + u*u*u*p3.x,
                y: o*o*o*p0.y + 3*o*o*u*p1.y + 3*o*u*u*p2.y + u*u*u*p3.y
            ))
        }
        return FlickPath(points: pts, mode: mode)
    }
}

final class WhipView: NSView {
    private var t: CGFloat = 0
    private var start: CFTimeInterval = 0
    private var timer: Timer?
    var onFinished: (() -> Void)?
    var path: FlickPath = FlickPath(points: [], mode: "summarize")
    var whipImage: NSImage?
    var modeOverride: String?

    private let bloomAt: CGFloat = 0.10
    private let life: CGFloat = 0.95

    private var mode: String { modeOverride ?? path.mode }

    override var isFlipped: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        if path.points.count < 2 { path = .canned(in: bounds, mode: mode) }
        start = CACurrentMediaTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    private func tick() {
        t = CGFloat(CACurrentMediaTime() - start)
        needsDisplay = true
        if t >= life {
            timer?.invalidate()
            timer = nil
            onFinished?()
        }
    }

    private func easeOut(_ x: CGFloat) -> CGFloat {
        let u = min(1, max(0, x))
        return 1 - pow(1 - u, 3)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let b = bounds
        let scale = min(b.width, b.height) / 1100

        let pre = min(1, t / bloomAt)
        let bloom: CGFloat = t < bloomAt ? 0 : easeOut(min(1, (t - bloomAt) / 0.10))
        // Hold the whip image longer; fade only at the end
        let fade: CGFloat = t < life - 0.28 ? 1 : max(0, 1 - (t - (life - 0.28)) / 0.28)
        let flash: CGFloat = t < bloomAt ? 0 : max(0, 1 - (t - bloomAt) / 0.14)

        if flash > 0.01 || pre > 0.2 {
            let a = 0.10 * pre + 0.18 * flash
            ctx.setFillColor(NSColor(calibratedWhite: 0, alpha: a * fade).cgColor)
            ctx.fill(b)
        }

        // Ink slash — tint by mode
        if path.points.count >= 2 && (pre > 0.05 || bloom > 0) {
            let slashAlpha = (0.55 * pre * (1 - bloom * 0.25) + 0.2 * bloom) * fade
            let cg = CGMutablePath()
            cg.move(to: path.points[0])
            for p in path.points.dropFirst() { cg.addLine(to: p) }

            let glow: NSColor
            let core: NSColor
            if mode == "decide" {
                glow = NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.45, alpha: 0.22 * slashAlpha)
                core = NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.70, alpha: 0.9 * slashAlpha)
            } else {
                glow = NSColor(calibratedRed: 0.70, green: 0.85, blue: 1.0, alpha: 0.22 * slashAlpha)
                core = NSColor(calibratedRed: 0.90, green: 0.95, blue: 1.0, alpha: 0.9 * slashAlpha)
            }

            ctx.saveGState()
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(glow.cgColor)
            ctx.setLineWidth(7 * scale)
            ctx.addPath(cg)
            ctx.strokePath()
            ctx.setStrokeColor(core.cgColor)
            ctx.setLineWidth(1.6 * scale)
            ctx.addPath(cg)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Whip PNG — center of screen, only during the hit
        if bloom > 0.01, let image = whipImage {
            let maxW = b.width * 0.42
            let maxH = b.height * 0.36
            let aspect = image.size.width / max(1, image.size.height)
            var w = maxW
            var h = w / aspect
            if h > maxH {
                h = maxH
                w = h * aspect
            }

            let pop = 0.86 + 0.14 * bloom
            let drawW = w * pop
            let drawH = h * pop
            let rect = CGRect(
                x: (b.width - drawW) / 2,
                y: (b.height - drawH) / 2,
                width: drawW,
                height: drawH
            )

            ctx.saveGState()
            ctx.setAlpha(0.95 * bloom * fade)

            // Soft shadow under the asset
            ctx.setShadow(
                offset: CGSize(width: 0, height: 8 * scale),
                blur: 28 * scale,
                color: NSColor(calibratedWhite: 0, alpha: 0.45 * bloom * fade).cgColor
            )

            // NSImage respects flipped views when drawing this way
            image.draw(
                in: rect,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
            ctx.restoreGState()
        }

        // Mode label under the whip
        if bloom > 0.01 {
            let label = (mode == "decide" ? "DECIDE" : "SUMMARIZE") as NSString
            let color: NSColor = mode == "decide"
                ? NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.48, alpha: 0.92 * bloom * fade)
                : NSColor(calibratedRed: 0.75, green: 0.88, blue: 1.0, alpha: 0.92 * bloom * fade)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 28 * scale, weight: .semibold),
                .foregroundColor: color,
                .kern: 3.0 * scale,
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(
                at: CGPoint(x: (b.width - size.width) / 2, y: b.height * 0.72),
                withAttributes: attrs
            )
        }

        alphaValue = fade
    }
}

// MARK: - CLI / App

func argValue(_ name: String) -> String? {
    let args = Array(CommandLine.arguments.dropFirst())
    if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
    return nil
}

func resolveWhipImage() -> NSImage? {
    if let p = argValue("--image"), let img = NSImage(contentsOfFile: p) { return img }

    // bin/whipunish-overlay → ../assets/whip.png
    let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let candidate = exe.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("assets/whip.png")
    if let img = NSImage(contentsOf: candidate) { return img }

    return nil
}

func parsePathArg() -> URL? {
    guard let p = argValue("--path") else { return nil }
    return URL(fileURLWithPath: p)
}

func screenForPath(_ url: URL?) -> NSScreen {
    guard
        let url,
        let data = try? Data(contentsOf: url),
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let raw = obj["points"] as? [[String: Any]],
        let last = raw.last,
        let x = last["x"] as? Double,
        let y = last["y"] as? Double
    else { return NSScreen.main! }
    let tip = NSPoint(x: x, y: y)
    return NSScreen.screens.first { NSMouseInRect(tip, $0.frame, false) } ?? NSScreen.main!
}

let pathURL = parsePathArg()
let screen = screenForPath(pathURL)
let whipImage = resolveWhipImage()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    let pathURL: URL?
    let screen: NSScreen
    let whipImage: NSImage?

    init(pathURL: URL?, screen: NSScreen, whipImage: NSImage?) {
        self.pathURL = pathURL
        self.screen = screen
        self.whipImage = whipImage
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if whipImage == nil {
            fputs("whipunish: warning — whip.png not found\n", stderr)
        }

        let rect = screen.frame
        let window = NSWindow(
            contentRect: rect,
            styleMask: .borderless,
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.setFrame(rect, display: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.ignoresMouseEvents = true

        let view = WhipView(frame: NSRect(origin: .zero, size: rect.size))
        view.whipImage = whipImage
        if let forced = argValue("--mode") {
            view.modeOverride = forced
        }
        if let pathURL, let flick = FlickPath.load(url: pathURL, screen: screen) {
            view.path = flick
        } else {
            view.path = .canned(in: view.bounds, mode: view.modeOverride ?? "summarize")
        }
        view.onFinished = { NSApp.terminate(nil) }
        window.contentView = view
        window.orderFrontRegardless()
        self.window = window

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
            NSApp.terminate(nil)
        }
    }
}

let delegate = AppDelegate(pathURL: pathURL, screen: screen, whipImage: whipImage)
app.delegate = delegate
app.run()
