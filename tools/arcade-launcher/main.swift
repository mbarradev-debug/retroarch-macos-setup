// RetroArch Arcade launcher: opens RetroArch with the built-in display in its 1:1 mode
// (1280 x 832 points = 2560 x 1664 pixels) and gives the display back when RetroArch ends.
//
// The mode is set with kCGConfigureForAppOnly, so it belongs to this process: macOS restores the
// user's mode as soon as this process ends, whatever the reason (RetroArch quit or crashed, this
// launcher crashed or was killed, logout). It is never saved, so a reboot also starts in the
// user's mode. This process ends when RetroArch ends.
//
// If RetroArch is already running, it is brought to the front and the display is not changed.
// Arguments are passed on to RetroArch (used by tests, e.g. --max-frames=600).
import AppKit
import CoreGraphics

let retroArchURL = URL(fileURLWithPath: "/Applications/RetroArch.app")
let retroArchID = "com.libretro.dist.RetroArch"
let target = (width: 1280, height: 832, pixelWidth: 2560, pixelHeight: 1664)
let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("RetroArch-Library/logs/arcade-launcher.log")

func log(_ text: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) [\(getpid())] \(text)\n"
    try? FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
    else { try? line.write(to: logURL, atomically: true, encoding: .utf8) }
}

func describe(_ m: CGDisplayMode) -> String { "\(m.width)x\(m.height) (\(m.pixelWidth)x\(m.pixelHeight))" }

if let running = NSRunningApplication.runningApplications(withBundleIdentifier: retroArchID).first {
    log("RetroArch already running (pid \(running.processIdentifier)); activating it, display unchanged")
    running.activate()
    exit(0)
}

let display = CGMainDisplayID()
let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
let modes = (CGDisplayCopyAllDisplayModes(display, opts) as? [CGDisplayMode]) ?? []
let before = CGDisplayCopyDisplayMode(display)
if let m = modes.first(where: { $0.width == target.width && $0.height == target.height &&
                                $0.pixelWidth == target.pixelWidth && $0.pixelHeight == target.pixelHeight &&
                                $0.isUsableForDesktopGUI() }) {
    if let b = before, b.pixelWidth == m.pixelWidth, b.pixelHeight == m.pixelHeight, b.width == m.width {
        log("display already in the 1:1 mode")
    } else {
        var cfg: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&cfg)
        CGConfigureDisplayWithDisplayMode(cfg, display, m, nil)
        let err = CGCompleteDisplayConfiguration(cfg, .forAppOnly)
        log(err == .success ? "display \(before.map(describe) ?? "?") -> \(describe(m)) while RetroArch runs"
                            : "display switch failed (\(err.rawValue)); opening RetroArch anyway")
    }
} else {
    log("no 1:1 mode on this display; opening RetroArch without switching")
}

let config = NSWorkspace.OpenConfiguration()
config.activates = true
config.arguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
var retroArch: NSRunningApplication?

func finish(_ why: String) -> Never {
    log("RetroArch ended (\(why)); exiting, macOS restores the display")
    exit(0)
}

NSWorkspace.shared.notificationCenter.addObserver(
    forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    if app?.bundleIdentifier == retroArchID { finish("terminate notification") }
}
// Fallback in case the notification is missed.
Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
    if let app = retroArch, app.isTerminated { finish("process check") }
}
NSWorkspace.shared.openApplication(at: retroArchURL, configuration: config) { app, error in
    DispatchQueue.main.async {
        guard let app = app else { log("could not open RetroArch: \(error?.localizedDescription ?? "?")"); exit(1) }
        retroArch = app
        log("RetroArch started (pid \(app.processIdentifier)) args \(config.arguments)")
    }
}
RunLoop.main.run()
