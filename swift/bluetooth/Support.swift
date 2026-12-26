import Foundation

struct PairingFailure: Error, CustomStringConvertible {
    let code: Int32
    let description: String
    init(_ code: Int32, _ description: String) {
        self.code = code
        self.description = description
    }
}

struct DeviceProfile {
    let name: String
    let button: String
    let kind: String

    static func named(_ kind: String) throws -> DeviceProfile {
        switch kind {
        case "mouse": return DeviceProfile(name: "Logi M196", button: "M196 underside pairing button", kind: kind)
        case "keyboard": return DeviceProfile(name: "Logi K250", button: "K250 top pairing button", kind: kind)
        default: throw PairingFailure(2, "Device must be mouse or keyboard.")
        }
    }
}

func normalizedAddress(_ text: String) -> String {
    text.lowercased().replacingOccurrences(of: ":", with: "-")
}

struct ReportedDevice {
    let name: String
    let address: String
}

struct BluetoothSnapshot {
    let poweredOn: Bool
    let connected: [ReportedDevice]
    let disconnected: [ReportedDevice]

    init(data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]],
              !controllers.isEmpty else {
            throw PairingFailure(7, "system_profiler returned no Bluetooth controller data.")
        }
        poweredOn = controllers.contains {
            ($0["controller_properties"] as? [String: Any])?["controller_state"] as? String == "attrib_on"
        }
        func devices(_ key: String) -> [ReportedDevice] {
            controllers.flatMap { controller in
                (controller[key] as? [[String: Any]] ?? []).flatMap { entry in
                    entry.compactMap { name, value in
                        guard let fields = value as? [String: Any], let address = fields["device_address"] as? String else { return nil }
                        return ReportedDevice(name: name, address: normalizedAddress(address))
                    }
                }
            }
        }
        connected = devices("device_connected")
        disconnected = devices("device_not_connected")
    }
}

struct HIDIdentity {
    let name: String
    let address: String
    let peripheralID: UUID?
    let openedBySystem: Bool
}

// Stale disconnected entries are deliberately irrelevant. Verification ties the
// profiler record, actual HID driver and local bond to the SAME live address.
func verifiedAddress(name: String, peripheralID: UUID?, snapshot: BluetoothSnapshot,
                     hidDevices: [HIDIdentity], pairedAddresses: Set<String>) throws -> String? {
    let live = snapshot.connected.filter { $0.name == name }
    guard live.count <= 1 else { throw PairingFailure(5, "More than one connected device is named \(name); refusing to guess.") }
    guard let device = live.first, pairedAddresses.contains(device.address),
          hidDevices.contains(where: {
              $0.name == name && $0.address == device.address && $0.openedBySystem &&
              (peripheralID == nil || $0.peripheralID == peripheralID)
          }) else { return nil }
    return device.address
}

func isTargetAdvertisement(localName: String?, cachedName: String?, target: String) -> Bool {
    // An explicit different advertised name must not be overridden by a cached name.
    (localName ?? cachedName) == target
}

func isSupportedConsent(name: String, windowTitle: String, staticTexts: [String], buttonTitles: [String]) -> Bool {
    windowTitle == "Connection Request from: \(name)" && staticTexts.contains(name) &&
        buttonTitles.filter { $0 == "Connect" }.count == 1 && buttonTitles.contains("Cancel")
}
