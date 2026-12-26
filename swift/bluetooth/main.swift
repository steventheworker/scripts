import Foundation
import CoreBluetooth
import IOBluetooth
import IOKit
import ApplicationServices
import SystemConfiguration
import Darwin

setbuf(stdout, nil)
let startTime = ProcessInfo.processInfo.systemUptime
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func log(_ text: String) { print(String(format: "[%.1fs] %@", now() - startTime, text)) }

struct Options {
    let profile: DeviceProfile
    var scanTimeout: Double = 60
    var pairTimeout: Double = 45
    var forcePair = false
    var manual = false
    var doctor = false

    init(_ args: [String]) throws {
        guard let kind = args.first else { throw PairingFailure(2, "Missing device kind.") }
        profile = try DeviceProfile.named(kind)
        manual = profile.kind == "keyboard"
        var index = 1
        while index < args.count {
            switch args[index] {
            case "--pair": forcePair = true
            case "--manual": manual = true
            case "--doctor": doctor = true
            case "--timeout", "--pair-timeout":
                let flag = args[index]
                index += 1
                guard index < args.count, let seconds = Double(args[index]), seconds.isFinite,
                      (1...300).contains(seconds) else { throw PairingFailure(2, "\(flag) needs seconds in 1...300.") }
                if flag == "--timeout" { scanTimeout = seconds } else { pairTimeout = seconds }
            default: throw PairingFailure(2, "Unknown option: \(args[index]) (try --help).")
            }
            index += 1
        }
    }
}

func requireConsoleSession() throws {
    var uid: uid_t = 0
    var gid: gid_t = 0
    guard let user = SCDynamicStoreCopyConsoleUser(nil, &uid, &gid) as String?,
          user != "loginwindow", uid == geteuid(), uid != 0 else {
        throw PairingFailure(3, "Log in graphically on THIS Mac, then run this as that user (not sudo). Keep a trackpad handy.")
    }
    if let session = CGSessionCopyCurrentDictionary() as? [String: Any],
       session["CGSSessionScreenIsLocked"] as? Bool == true {
        throw PairingFailure(3, "Unlock THIS Mac before pairing; the consent dialog needs an unlocked session.")
    }
}

// Read-only profiler subprocess with an independent deadline; drain stdout while
// it runs, so a large paired-device list cannot deadlock on a full pipe.
func snapshot() throws -> BluetoothSnapshot {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
    process.arguments = ["SPBluetoothDataType", "-json", "-timeout", "8"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.standardError
    try process.run()
    let deadline = DispatchWorkItem {
        if process.isRunning { process.terminate() }
    }
    let killDeadline = DispatchWorkItem {
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 12, execute: deadline)
    DispatchQueue.global().asyncAfter(deadline: .now() + 13, execute: killDeadline)
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    deadline.cancel(); killDeadline.cancel()
    guard process.terminationStatus == 0 else {
        throw PairingFailure(7, "system_profiler failed or timed out (status \(process.terminationStatus)).")
    }
    return try BluetoothSnapshot(data: data)
}

func hidIdentities() throws -> [HIDIdentity] {
    var iterator: io_iterator_t = 0
    let code = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator)
    guard code == KERN_SUCCESS else { throw PairingFailure(7, "IOHIDDevice lookup failed: \(code).") }
    defer { IOObjectRelease(iterator) }
    var devices: [HIDIdentity] = []
    while case let device = IOIteratorNext(iterator), device != 0 {
        defer { IOObjectRelease(device) }
        var value: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(device, &value, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let fields = value?.takeRetainedValue() as? [String: Any],
              fields["Transport"] as? String == "Bluetooth Low Energy",
              let name = fields["Product"] as? String, let address = fields["DeviceAddress"] as? String else { continue }
        devices.append(HIDIdentity(name: name, address: normalizedAddress(address),
                                   peripheralID: (fields["PhysicalDeviceUniqueID"] as? String).flatMap(UUID.init(uuidString:)),
                                   openedBySystem: fields["DeviceOpenedByEventSystem"] as? Bool == true))
    }
    return devices
}

func pairedAddresses(name: String) -> Set<String> {
    Set((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).compactMap { device in
        guard device.name == name, device.isPaired(), device.isConnected(), let address = device.addressString else { return nil }
        return normalizedAddress(address)
    })
}

final class PairingSession: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    enum Stage { case preparing, scanning, connecting, releasing }
    let options: Options
    let consent = ConsentAutomation()
    var central: CBCentralManager!
    var peripheral: CBPeripheral?
    var stage = Stage.preparing
    var deadline = now() + 15
    var candidates: [UUID: CBPeripheral] = [:]
    var firstSeen: Double?
    var result: Int32?
    var linkConnected = false
    var verificationInFlight = false
    var nextVerification = 0.0
    var verificationSummary = ""
    var manualNoticePrinted = false
    var consentPressed = false
    var connectStarted = 0.0

    init(_ options: Options) { self.options = options }
    func fail(_ error: Error) {
        let failure = error as? PairingFailure ?? PairingFailure(7, error.localizedDescription)
        log("ERROR: \(failure.description)")
        result = failure.code
    }
    func begin() {
        log("[preflight] Checking console session, Bluetooth and current connection.")
        do {
            try requireConsoleSession()
            if CBManager.authorization == .denied || CBManager.authorization == .restricted {
                throw PairingFailure(3, "Bluetooth permission denied/restricted. Enable the calling terminal in System Settings → Privacy & Security → Bluetooth, then retry.")
            }
            let current = try snapshot()
            guard current.poweredOn else { throw PairingFailure(3, "Bluetooth is off. Turn it on before retrying; this command will not toggle it.") }
            let verified = try verifiedAddress(name: options.profile.name, peripheralID: nil, snapshot: current,
                                               hidDevices: hidIdentities(), pairedAddresses: pairedAddresses(name: options.profile.name))
            if options.doctor {
                log("[doctor] Bluetooth authorization=\(CBManager.authorization.rawValue) (3=allowed, 0=not yet requested).")
                log("[doctor] Accessibility=\(AXIsProcessTrusted() ? "allowed" : "not allowed; manual Connect fallback available").")
                log("[doctor] \(options.profile.name): \(verified == nil ? "not verified paired+connected" : "paired, connected and active as a system HID").")
                result = 0; return
            }
            if !options.forcePair, verified != nil {
                log("[done] \(options.profile.name) is already paired and connected here (system_profiler + bond + active HID verified). No changes.")
                result = 0; return
            }
            let old = current.disconnected.filter { $0.name == options.profile.name }.count
            if old > 0 { log("[preflight] Leaving \(old) disconnected saved record(s) intact; discovering by name, not old addresses.") }
            if options.forcePair { log("[preflight] --pair: bypassing the connected no-op; waiting for advertising.") }
            if CBManager.authorization == .notDetermined {
                log("[permission] Allow Bluetooth access for the calling terminal if macOS asks (15-second startup limit).")
            }
            deadline = now() + 15
            central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        } catch { fail(error) }
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard stage == .preparing else { return }
            stage = .scanning; deadline = now() + options.scanTimeout
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            log("[scan] Hold the \(options.profile.button) ~3 s NOW, until the LED blinks. Waiting up to \(Int(options.scanTimeout)) s for \(options.profile.name). Keep your trackpad handy.")
        case .unauthorized: fail(PairingFailure(3, "Bluetooth access denied. Enable the calling terminal under Privacy & Security → Bluetooth, then retry."))
        case .poweredOff: fail(PairingFailure(3, "Bluetooth turned off."))
        case .unsupported: fail(PairingFailure(3, "CoreBluetooth is unsupported on this Mac."))
        case .resetting: fail(PairingFailure(3, "Bluetooth is resetting. Retry when it is ready; no daemon restart attempted."))
        default: break
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard stage == .scanning,
              isTargetAdvertisement(localName: advertisementData[CBAdvertisementDataLocalNameKey] as? String,
                                    cachedName: peripheral.name, target: options.profile.name),
              (advertisementData[CBAdvertisementDataIsConnectable] as? Bool) != false else { return }
        candidates[peripheral.identifier] = peripheral
        if firstSeen == nil {
            firstSeen = now()
            log("[scan] Found \(options.profile.name); checking for another same-name advertiser for 1 s.")
        }
        if candidates.count > 1 { fail(PairingFailure(5, "Multiple nearby devices advertise \(options.profile.name). Stop the other device advertising, then retry.")) }
    }
    func connect() {
        guard let candidate = candidates.values.first else { return }
        central.stopScan()
        peripheral = candidate; candidate.delegate = self
        stage = .connecting; connectStarted = now(); deadline = now() + options.pairTimeout
        log("[pair/connect] Requesting \(options.profile.name); pairing/verification limit \(Int(options.pairTimeout)) s.")
        if options.manual { manualNotice("--manual selected.") }
        else { log("[consent] Will press Connect only in the exact \(options.profile.name) Bluetooth connection-request dialog.") }
        if options.profile.kind == "keyboard" {
            log("[keyboard] If macOS displays a pairing code, type it on the K250 and press Return before this timeout; no code will be guessed or auto-typed.")
        }
        central.connect(candidate, options: nil)
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard stage == .connecting else { return }
        linkConnected = true
        log("[connect] BLE link established; this is NOT yet pairing success. Discovering services and verifying HID/bond.")
        peripheral.discoverServices(nil)
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        fail(PairingFailure(6, "BLE connection failed: \(error.map { String(describing: $0) } ?? "unknown error"). Saved bonds left intact."))
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if stage == .releasing { return } // We released ONLY this app's GATT connection.
        fail(PairingFailure(6, "Disconnected before verification: \(error.map { String(describing: $0) } ?? "no error supplied"). Re-enter pairing mode and retry; no unpairing attempted."))
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error { log("[services] \(error); will still require independent bond/HID verification.") }
    }
    func manualNotice(_ reason: String) {
        guard !manualNoticePrinted else { return }
        manualNoticePrinted = true
        if options.profile.kind == "keyboard" {
            log("[manual fallback] \(reason) Complete the macOS keyboard pairing prompt yourself; type any displayed code on the K250 and press Return within \(max(0, Int(deadline - now()))) s. No code will be guessed or auto-typed.")
        } else {
            log("[manual fallback] \(reason) If the \(options.profile.name) dialog is visible, click Connect within \(max(0, Int(deadline - now()))) s. No Settings navigation required.")
        }
    }
    func verify() {
        verificationInFlight = true
        DispatchQueue.global(qos: .utility).async {
            let observation = Result { try snapshot() }
            DispatchQueue.main.async {
                self.verificationInFlight = false
                guard self.result == nil else { return }
                do {
                    let current = try observation.get()
                    let bonds = pairedAddresses(name: self.options.profile.name)
                    let hid = try hidIdentities()
                    let address = try verifiedAddress(name: self.options.profile.name, peripheralID: self.peripheral?.identifier,
                                                      snapshot: current, hidDevices: hid, pairedAddresses: bonds)
                    let summary = "profiler-connected=\(current.connected.filter { $0.name == self.options.profile.name }.count), connected-bonds=\(bonds.count), selected-HID=\(hid.contains { $0.name == self.options.profile.name && $0.peripheralID == self.peripheral?.identifier && $0.openedBySystem })"
                    if summary != self.verificationSummary { log("[verify] \(summary)"); self.verificationSummary = summary }
                    guard address != nil else { self.nextVerification = now() + 1; return }
                    if self.stage == .connecting {
                        log("[verify] Bond + system_profiler + selected system HID agree. Releasing this tool's BLE connection and checking persistence.")
                        self.stage = .releasing
                        self.central.cancelPeripheralConnection(self.peripheral!)
                        self.nextVerification = now() + 2
                    } else if self.stage == .releasing {
                        log("[done] \(self.options.profile.name) is paired and connected to THIS Mac; active HID persists after this tool releases its connection.")
                        self.result = 0
                    }
                } catch { self.fail(error) }
            }
        }
    }
    func tick() {
        guard result == nil else { return }
        if stage == .scanning, let seen = firstSeen, now() - seen >= 1 { connect() }
        if now() >= deadline {
            switch stage {
            case .preparing: fail(PairingFailure(3, "Bluetooth initialization/permission timed out (15 s)."))
            case .scanning: fail(PairingFailure(4, "Discovery timed out: no unambiguous \(options.profile.name) advertiser. Hold its pairing button ~3 s after starting the command; nothing was unpaired."))
            case .connecting, .releasing:
                fail(PairingFailure(6, "Pairing/verification timed out. \(verificationSummary). A BLE link or a saved name alone is not success. Retry in pairing mode; if a stale bond blocks it, recovery needs separate investigation—no automatic forgetting was attempted."))
            }
            return
        }
        if stage == .connecting && !options.manual {
            switch consent.poll(name: options.profile.name) {
            case .pressed: consentPressed = true; log("[consent] AXPress Connect succeeded for \(options.profile.name).")
            case .manual(let reason): manualNotice(reason)
            case .waiting: break
            }
            if !consentPressed && now() - connectStarted > 10 { manualNotice("No supported dialog has been approved automatically (unknown/localized layouts are not clicked).") }
        }
        if (stage == .connecting && linkConnected || stage == .releasing), !verificationInFlight, now() >= nextVerification { verify() }
    }
    func cleanup() {
        central?.stopScan()
        if result != 0, let peripheral = peripheral { central?.cancelPeripheralConnection(peripheral) }
    }
}

let args = Array(CommandLine.arguments.dropFirst())
if args.contains("--help") || args.contains("-h") {
    print("""
    Usage: mouse-pairing.sh | keyboard-pairing.sh [options]
      --timeout SECONDS       Discovery limit (default 60; 1...300)
      --pair-timeout SECONDS  Pair/verify limit (default 45; 1...300)
      --pair                 Bypass connected no-op; scan for advertising
      --manual               Leave Connect to you instead of Accessibility automation
      --doctor               Check session, state and permissions without scanning
    Requires a logged-in, unlocked session. No installs, unpairing or Settings navigation.
    Exit: 0 verified/no-op (or doctor/help), 2 usage, 3 session/permission/power,
          4 discovery timeout, 5 ambiguous devices, 6 pairing failed/timed out,
          7 verification error, 8 another invocation, 69 compiler missing,
          124 watchdog, 130 interrupted.
    """)
    exit(0)
}
do {
    let options = try Options(args)
    // Covers even an unexpectedly wedged framework call; all normal stages have
    // their own shorter deadlines. No scanning or pairing can wait indefinitely.
    DispatchQueue.global().asyncAfter(deadline: .now() + options.scanTimeout + options.pairTimeout + 50) {
        log("ERROR: Overall watchdog expired; no verified success.")
        _exit(124)
    }
    let session = PairingSession(options)
    signal(SIGINT, SIG_IGN); signal(SIGTERM, SIG_IGN)
    let signals = [SIGINT, SIGTERM].map { sig -> DispatchSourceSignal in
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        source.setEventHandler { session.fail(PairingFailure(130, "Interrupted; cancelling this tool's connection, not forgetting any bond.")) }
        source.resume()
        return source
    }
    session.begin()
    let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in session.tick() }
    while session.result == nil { _ = RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1)) }
    timer.invalidate()
    session.cleanup()
    withExtendedLifetime(signals) { exit(session.result ?? 7) }
} catch {
    let failure = error as? PairingFailure ?? PairingFailure(7, error.localizedDescription)
    log("ERROR: \(failure.description)")
    exit(failure.code)
}
