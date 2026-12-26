import Foundation

@main
struct Tests {
    static func main() throws {
        var count = 0
        func check(_ value: Bool, _ label: String) {
            precondition(value, label)
            count += 1
        }
        // Synthetic identities: no actual hardware address/UUID is configured.
        let name = "Logi M196"
        let selected = UUID()
        let other = UUID()
        let data = Data("""
        {"SPBluetoothDataType":[{
          "controller_properties":{"controller_state":"attrib_on"},
          "device_connected":[{"Logi M196":{"device_address":"NEW"}}],
          "device_not_connected":[{"Logi M196":{"device_address":"OLD"}}]
        }]}
        """.utf8)
        let state = try BluetoothSnapshot(data: data)
        let active = HIDIdentity(name: name, address: "new", peripheralID: selected, openedBySystem: true)
        func verify(_ id: UUID?, _ hid: [HIDIdentity], _ bonds: Set<String>) throws -> String? {
            try verifiedAddress(name: name, peripheralID: id, snapshot: state, hidDevices: hid, pairedAddresses: bonds)
        }
        check(state.poweredOn, "parse controller power")
        check(state.disconnected.count == 1, "parse stale record")
        check(normalizedAddress("AB:CD") == "ab-cd", "normalize dynamic addresses")
        check(try verify(selected, [active], ["new"]) == "new", "live record works despite old same-name record")
        check(try verify(nil, [active], ["new"]) == "new", "no-op needs no remembered peripheral UUID")
        check(try verify(selected, [active], []) == nil, "a generic BLE link is not a bond")
        check(try verify(selected, [active], ["old"]) == nil, "old bond cannot verify new address")
        check(try verify(other, [active], ["new"]) == nil, "a different live UUID cannot verify our selection")
        check(try verify(selected, [], ["new"]) == nil, "missing system HID fails")
        let unopened = HIDIdentity(name: name, address: "new", peripheralID: selected, openedBySystem: false)
        check(try verify(selected, [unopened], ["new"]) == nil, "HID must be opened by the system")
        let wrongAddress = HIDIdentity(name: name, address: "old", peripheralID: selected, openedBySystem: true)
        check(try verify(selected, [wrongAddress], ["new"]) == nil, "HID address must agree with profiler")
        let duplicateData = Data("""
        {"SPBluetoothDataType":[{"controller_properties":{"controller_state":"attrib_on"},
        "device_connected":[{"Logi M196":{"device_address":"ONE"}},{"Logi M196":{"device_address":"TWO"}}]}]}
        """.utf8)
        do {
            _ = try verifiedAddress(name: name, peripheralID: nil, snapshot: BluetoothSnapshot(data: duplicateData), hidDevices: [], pairedAddresses: [])
            preconditionFailure("multiple live devices must fail")
        } catch let error as PairingFailure { check(error.code == 5, "ambiguous device error") }
        do {
            _ = try BluetoothSnapshot(data: Data("{}".utf8))
            preconditionFailure("missing controller must fail")
        } catch let error as PairingFailure { check(error.code == 7, "invalid profiler shape") }
        check(isTargetAdvertisement(localName: name, cachedName: nil, target: name), "exact advertised name")
        check(isTargetAdvertisement(localName: nil, cachedName: name, target: name), "cached name fallback")
        check(!isTargetAdvertisement(localName: "Another Mouse", cachedName: name, target: name), "advertised name beats stale cache")
        check(!isTargetAdvertisement(localName: name + " extra", cachedName: nil, target: name), "no name-prefix matching")
        func dialog(_ title: String, _ texts: [String], _ buttons: [String]) -> Bool {
            isSupportedConsent(name: name, windowTitle: title, staticTexts: texts, buttonTitles: buttons)
        }
        let title = "Connection Request from: \(name)"
        check(dialog(title, [name], ["Connect", "Cancel"]), "recognized exact consent")
        check(!dialog("Connection Request from: Logi K250", [name], ["Connect", "Cancel"]), "wrong dialog never clicked")
        check(!dialog(title, ["Logi K250"], ["Connect", "Cancel"]), "require independent device label")
        check(!dialog(title, [name], ["Connect", "Connect", "Cancel"]), "ambiguous Connect never clicked")
        check(!dialog(title, [name], ["Connect"]), "unknown dialog layout never clicked")
        check(!dialog("Other \(title)", [name], ["Connect", "Cancel"]), "title must be exact")
        check(try DeviceProfile.named("keyboard").name == "Logi K250", "keyboard profile")
        print("PASS: \(count) Bluetooth state/matching/consent checks (synthetic; not hardware tests).")
    }
}
