#!/usr/bin/env swift
//
// restore-clamshell
//
// Returns an Apple-silicon MacBook to genuine clamshell mode after an Apple
// Screen Sharing "High Performance" session leaves the built-in panel active
// in the WindowServer display arrangement (while the lid stays closed).
//
// Two private APIs, both resolved at runtime with dlsym:
//
//   1. WindowServer layout (SkyLight.framework)
//        CGError SLSConfigureDisplayEnabled(CGDisplayConfigRef cfg,
//                                           CGDirectDisplayID  display,
//                                           bool               enabled);
//      called inside CGBeginDisplayConfiguration / CGCompleteDisplayConfiguration
//      with kCGConfigureForSession. This removes the built-in display from the
//      active arrangement so the cursor/desktop can no longer land on it.
//
//   2. Physical panel power (IOMobileFramebuffer.framework)
//        kern_return_t IOMobileFramebufferRequestPowerChange(fb, 0 /* off */);
//        kern_return_t IOMobileFramebufferRequestPowerChange(fb, 1 /* on  */);
//      This asks the built-in panel itself to enter its low-power/off state, so
//      the result is a dark panel, not merely an active-but-black surface.
//
// Nothing is persisted as system configuration: the layout change is
// session-scoped and the panel power request is a runtime hardware request.
//
// Usage:
//     restore-clamshell            disable the built-in display (default)
//     restore-clamshell --status   show display topology + panel state
//     restore-clamshell --enable   re-enable the built-in display (escape hatch)
//     restore-clamshell --help
//
// Exit codes: 0 = success or nothing to do, 1 = error.
//

import Foundation
import CoreGraphics
import IOKit
import Darwin

// MARK: - Output helpers

func warn(_ s: String) {
    FileHandle.standardError.write(("warning: " + s + "\n").data(using: .utf8)!)
}

func fail(_ s: String) -> Never {
    FileHandle.standardError.write(("error: " + s + "\n").data(using: .utf8)!)
    exit(1)
}

// MARK: - Private API 1: SkyLight display layout

typealias ConfigureDisplayEnabledFn = @convention(c) (OpaquePointer?, UInt32, Bool) -> Int32

let configureDisplayEnabled: ConfigureDisplayEnabledFn = {
    let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    guard let handle = dlopen(path, RTLD_NOW) else {
        fail("cannot dlopen \(path)")
    }
    guard let sym = dlsym(handle, "SLSConfigureDisplayEnabled")
        ?? dlsym(handle, "CGSConfigureDisplayEnabled") else {
        fail("SLSConfigureDisplayEnabled not found in SkyLight/CoreGraphics; "
           + "this macOS build may have removed the private API")
    }
    return unsafeBitCast(sym, to: ConfigureDisplayEnabledFn.self)
}()

// MARK: - Public CoreGraphics enumeration

func onlineDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
    return Array(ids.prefix(Int(count)))
}

func isBuiltin(_ id: CGDirectDisplayID) -> Bool { CGDisplayIsBuiltin(id) != 0 }
func isActive(_ id: CGDirectDisplayID) -> Bool { CGDisplayIsActive(id) != 0 }
func isOnline(_ id: CGDirectDisplayID) -> Bool { CGDisplayIsOnline(id) != 0 }

// MARK: - Private API 2: IOMobileFramebuffer panel power

typealias FramebufferOpenFn  = @convention(c) (io_service_t, UInt32, UInt32,
                                               UnsafeMutablePointer<OpaquePointer?>?) -> Int32
typealias FramebufferPowerFn = @convention(c) (OpaquePointer?, UInt32) -> Int32

struct PanelAPI {
    let open: FramebufferOpenFn
    let power: FramebufferPowerFn
}

let panelAPI: PanelAPI? = {
    let path = "/System/Library/PrivateFrameworks/IOMobileFramebuffer.framework/IOMobileFramebuffer"
    guard let handle = dlopen(path, RTLD_NOW),
          let openSym = dlsym(handle, "IOMobileFramebufferOpen"),
          let powerSym = dlsym(handle, "IOMobileFramebufferRequestPowerChange") else {
        return nil
    }
    return PanelAPI(open: unsafeBitCast(openSym, to: FramebufferOpenFn.self),
                    power: unsafeBitCast(powerSym, to: FramebufferPowerFn.self))
}()

func stringProperty(_ service: io_service_t, _ key: String) -> String? {
    guard let value = IORegistryEntryCreateCFProperty(
        service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else { return nil }
    return value as? String
}

func intProperty(_ service: io_service_t, _ key: String) -> Int? {
    guard let value = IORegistryEntryCreateCFProperty(
        service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else { return nil }
    return (value as? NSNumber)?.intValue
}

/// The built-in panel is the IOMobileFramebuffer service whose IONameMatched
/// starts with "disp0". External outputs match "dispext0".
func builtinFramebufferService() -> io_service_t? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault,
                                       IOServiceMatching("IOMobileFramebuffer"),
                                       &iterator) == KERN_SUCCESS else { return nil }
    defer { IOObjectRelease(iterator) }

    var service = IOIteratorNext(iterator)
    while service != 0 {
        if (stringProperty(service, "IONameMatched") ?? "").hasPrefix("disp0") {
            return service // caller releases
        }
        IOObjectRelease(service)
        service = IOIteratorNext(iterator)
    }
    return nil
}

/// Ask the physical built-in panel to power off/on (0 = off, 1 = on).
@discardableResult
func setPanelPower(on: Bool) -> Bool {
    guard let api = panelAPI else {
        warn("IOMobileFramebuffer unavailable; panel power left unchanged")
        return false
    }
    guard let service = builtinFramebufferService() else {
        warn("built-in panel framebuffer service (disp0) not found")
        return false
    }
    defer { IOObjectRelease(service) }

    var framebuffer: OpaquePointer? = nil
    let opened = api.open(service, mach_task_self_, 0, &framebuffer)
    guard opened == KERN_SUCCESS, let fb = framebuffer else {
        warn("IOMobileFramebufferOpen failed (0x\(String(opened, radix: 16)))")
        return false
    }
    let rc = api.power(fb, on ? 1 : 0)
    if rc != KERN_SUCCESS {
        warn("IOMobileFramebufferRequestPowerChange(\(on ? 1 : 0)) returned 0x\(String(rc, radix: 16))")
        return false
    }
    return true
}

func panelSummary() -> String {
    guard let service = builtinFramebufferService() else {
        return "built-in panel: not attached"
    }
    defer { IOObjectRelease(service) }
    var parts = ["built-in panel: present"]
    if let idle = intProperty(service, "IdleState") { parts.append("idleState=\(idle)") }
    if let brightness = intProperty(service, "IOMFBBrightnessLevel") {
        parts.append("brightnessLevel=\(brightness) (raw)")
    }
    if intProperty(service, "BLMPowergateEnable") != nil { parts.append("powergate=yes") }
    return parts.joined(separator: "  ")
}

// MARK: - Session-scoped layout enable/disable

/// Enable or disable a display inside a display-configuration transaction.
/// `.forSession` means the change is not persisted across logout/reboot.
@discardableResult
func setDisplay(_ id: CGDirectDisplayID, enabled: Bool) -> Bool {
    var config: CGDisplayConfigRef? = nil
    let begin = CGBeginDisplayConfiguration(&config)
    guard begin == .success, let cfg = config else {
        warn("CGBeginDisplayConfiguration failed (\(begin.rawValue))")
        return false
    }
    let rc = configureDisplayEnabled(cfg, id, enabled)
    let done = CGCompleteDisplayConfiguration(cfg, .forSession)
    usleep(400_000) // let WindowServer settle before reading state back

    if rc != 0 {
        warn("SLSConfigureDisplayEnabled(id: \(id), enabled: \(enabled)) returned \(rc)")
    }
    // 1001 (kCGErrorIllegalArgument) is returned when the requested state
    // already matches reality; that is not a failure for our purposes.
    if done != .success && done.rawValue != 1001 {
        warn("CGCompleteDisplayConfiguration returned \(done.rawValue)")
    }
    return rc == 0
}

// MARK: - Cached built-in id

// Once disabled, the built-in display vanishes from CGGetOnlineDisplayList, so
// remember its id to report "already disabled" and to re-enable later. This is
// a user-scope cache, not system configuration.
let stateDirectory = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/restore-clamshell", isDirectory: true)
let stateFile = stateDirectory.appendingPathComponent("builtin-display-id")

func saveBuiltinID(_ id: CGDirectDisplayID) {
    try? FileManager.default.createDirectory(at: stateDirectory, withIntermediateDirectories: true)
    try? "\(id)\n".write(to: stateFile, atomically: true, encoding: .utf8)
}

func loadBuiltinID() -> CGDirectDisplayID? {
    guard let raw = try? String(contentsOf: stateFile, encoding: .utf8) else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let value = UInt32(trimmed) else { return nil }
    return CGDirectDisplayID(value)
}

// MARK: - Diagnostics

func describe(_ id: CGDirectDisplayID) -> String {
    let role = isBuiltin(id) ? "BUILT-IN" : "external"
    let active = isActive(id) ? "active  " : "inactive"
    let online = isOnline(id) ? "online " : "offline"
    let main = CGDisplayIsMain(id) != 0 ? "MAIN" : "    "
    let mirror = CGDisplayIsInMirrorSet(id) != 0 ? "mirrored" : ""
    let mode: String
    if let m = CGDisplayCopyDisplayMode(id) {
        mode = "\(m.width)x\(m.height)@\(Int(m.refreshRate))Hz px=\(m.pixelWidth)x\(m.pixelHeight)"
    } else {
        mode = "no-mode"
    }
    return String(format: "  id=%-3u %-9@ %@ %@ %@  %@  vendor=%u model=%u serial=%u %@",
                  id, role as NSString, active, online, main, mode as NSString,
                  CGDisplayVendorNumber(id), CGDisplayModelNumber(id),
                  CGDisplaySerialNumber(id), mirror as NSString)
}

func printState() {
    let online = onlineDisplays()
    print("CGMainDisplayID = \(CGMainDisplayID())   online displays = \(online.count)")
    for id in online { print(describe(id)) }
    if let cached = loadBuiltinID(), !online.contains(cached) {
        print("  id=\(cached)  (built-in, cached; currently disabled)")
    }
    let active = online.filter(isActive)
    print("active: \(active.map { String($0) }.joined(separator: ", "))")
    let builtins = online.filter(isBuiltin)
    print(builtins.isEmpty
          ? "built-in display: not present in the active arrangement"
          : "built-in display: id \(builtins.map { String($0) }.joined(separator: ", "))")
    print(panelSummary())
}

// MARK: - Actions

func restoreClamshell() -> Int32 {
    let online = onlineDisplays()
    let builtins = online.filter(isBuiltin)

    // Already in the target state?
    if builtins.isEmpty {
        if let cached = loadBuiltinID(), !isOnline(cached) {
            print("Built-in display (id \(cached)) is already disabled — nothing to do.")
        } else {
            print("No built-in display in the active arrangement — already in clamshell mode.")
        }
        if setPanelPower(on: false) { print("[ok] built-in panel power-off requested") }
        return 0
    }
    let activeBuiltins = builtins.filter(isActive)
    if activeBuiltins.isEmpty {
        print("Built-in display is present but inactive — nothing to do.")
        if setPanelPower(on: false) { print("[ok] built-in panel power-off requested") }
        return 0
    }

    // Safety: never remove the last remaining display.
    let activeExternal = online.filter { !isBuiltin($0) && isActive($0) }
    if activeExternal.isEmpty {
        fail("refusing to disable the built-in display: it is the only active display")
    }

    for id in activeBuiltins {
        saveBuiltinID(id)
        print("Disabling built-in display id \(id) in the WindowServer arrangement …")
        setDisplay(id, enabled: false)
    }

    // Verify against the live arrangement.
    let stillOnline = activeBuiltins.filter(isOnline)
    if stillOnline.isEmpty {
        print("[ok] built-in display removed from the display arrangement")
    } else {
        warn("built-in display \(stillOnline) is still online")
        return 1
    }

    // Now take the physical panel down.
    if setPanelPower(on: false) {
        print("[ok] built-in panel power-off requested")
    } else {
        warn("arrangement is fixed, but the panel power-off request failed; "
           + "the panel may stay active-but-black")
    }

    let externals = onlineDisplays().filter { !isBuiltin($0) }
    guard let external = externals.first(where: { CGDisplayIsMain($0) != 0 }) ?? externals.first else {
        warn("no external display is active")
        return 1
    }
    if CGDisplayIsMain(external) != 0 {
        print("[ok] external display id \(external) still active and primary")
    } else {
        print("[!] external display id \(external) is active but not primary")
    }
    return 0
}

func enableBuiltin() -> Int32 {
    let online = onlineDisplays()
    let resolved = online.first(where: isBuiltin) ?? loadBuiltinID()
    guard let id = resolved else {
        fail("cannot determine the built-in display id "
           + "(no cache; run once while the built-in display is active)")
    }
    if isOnline(id) && isActive(id) {
        print("Built-in display id \(id) is already active — nothing to do.")
        return 0
    }
    print("Powering built-in panel on …")
    setPanelPower(on: true)
    print("Re-enabling built-in display id \(id) in the arrangement …")
    setDisplay(id, enabled: true)
    if onlineDisplays().contains(id) {
        print("[ok] built-in display id \(id) is active again")
        return 0
    }
    warn("built-in display id \(id) did not come back")
    return 1
}

// MARK: - Entry point

let args = Array(CommandLine.arguments.dropFirst())
func has(_ flag: String) -> Bool { args.contains(flag) }

if has("--help") || has("-h") {
    print("""
    restore-clamshell — return an Apple-silicon MacBook to clamshell mode
                       after Screen Sharing leaves the built-in panel active

    usage:
      restore-clamshell            disable the built-in display (default)
      restore-clamshell --status   show display topology and panel state
      restore-clamshell --enable   re-enable the built-in display
      restore-clamshell --help
    """)
    exit(0)
}

if has("--status") {
    printState()
    exit(0)
}

if has("--enable") {
    exit(enableBuiltin())
}

// Unknown flags are rejected so typos never silently disable a display.
for a in args where !a.hasPrefix("--") {
    fail("unrecognised argument: \(a)")
}

exit(restoreClamshell())
