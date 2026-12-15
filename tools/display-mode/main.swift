// display-mode: show, list or hold a mode of the main display.
//   current               print the current mode
//   list                  print the modes usable for the desktop
//   hold W H PWxPH        switch to that mode while this process runs; macOS restores the
//                         previous mode when the process exits for any reason (normal exit,
//                         signal, crash, SIGKILL), because it uses kCGConfigureForAppOnly
//   set W H PWxPH         set a mode permanently (fallback only, to put back a saved mode)
import CoreGraphics
import Foundation

let display = CGMainDisplayID()
let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
let modes = (CGDisplayCopyAllDisplayModes(display, opts) as? [CGDisplayMode]) ?? []
func desc(_ m: CGDisplayMode) -> String { "\(m.width)x\(m.height) pixels \(m.pixelWidth)x\(m.pixelHeight) \(Int(m.refreshRate))Hz" }

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "current":
    if let m = CGDisplayCopyDisplayMode(display) { print(desc(m)) }
case "list":
    for m in modes where m.isUsableForDesktopGUI() { print(desc(m)) }
case "hold" where args.count == 5:
    let (w, h, pw, ph) = (Int(args[2])!, Int(args[3])!, Int(args[4].split(separator: "x")[0])!, Int(args[4].split(separator: "x")[1])!)
    guard let m = modes.first(where: { $0.width == w && $0.height == h && $0.pixelWidth == pw && $0.pixelHeight == ph && $0.isUsableForDesktopGUI() }) else {
        FileHandle.standardError.write("no mode \(w)x\(h) pixels \(pw)x\(ph)\n".data(using: .utf8)!); exit(2)
    }
    var cfg: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&cfg)
    CGConfigureDisplayWithDisplayMode(cfg, display, m, nil)
    let err = CGCompleteDisplayConfiguration(cfg, .forAppOnly)
    guard err == .success else { FileHandle.standardError.write("configure failed: \(err.rawValue)\n".data(using: .utf8)!); exit(3) }
    print("holding \(desc(m))"); fflush(stdout)
    for s in [SIGTERM, SIGINT, SIGHUP] { signal(s) { _ in exit(0) } }
    while true { sleep(3600) }
case "set" where args.count == 5:
    // fallback only: set a mode explicitly (used to put back the saved original mode)
    let (w, h, pw, ph) = (Int(args[2])!, Int(args[3])!, Int(args[4].split(separator: "x")[0])!, Int(args[4].split(separator: "x")[1])!)
    guard let m = modes.first(where: { $0.width == w && $0.height == h && $0.pixelWidth == pw && $0.pixelHeight == ph && $0.isUsableForDesktopGUI() }) else { exit(2) }
    var cfg: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&cfg)
    CGConfigureDisplayWithDisplayMode(cfg, display, m, nil)
    exit(CGCompleteDisplayConfiguration(cfg, .permanently) == .success ? 0 : 3)
default:
    FileHandle.standardError.write("usage: display-mode current | list | hold W H PWxPH\n".data(using: .utf8)!); exit(1)
}
