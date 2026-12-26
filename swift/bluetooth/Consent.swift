import AppKit
import ApplicationServices

// No coordinate clicks, keystrokes, Settings navigation or global dialog search.
// Only the observed English BluetoothUIServer connection-request layout is
// accepted. Unknown/localized layouts remain available for a manual click.
final class ConsentAutomation {
    enum Outcome {
        case waiting, pressed, manual(String)
    }
    private var finished = false

    private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    func poll(name: String) -> Outcome {
        guard !finished else { return .waiting }
        guard AXIsProcessTrusted() else {
            finished = true
            return .manual("Accessibility is not allowed. Enable the calling terminal in System Settings → Privacy & Security → Accessibility for automatic approval.")
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.BluetoothUIServer") {
            guard app.bundleURL?.path == "/System/Library/CoreServices/BluetoothUIServer.app" else { continue }
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.2)
            for window in attribute(root, "AXWindows") as? [AXUIElement] ?? [] {
                let title = attribute(window, "AXTitle") as? String ?? ""
                let children = attribute(window, "AXChildren") as? [AXUIElement] ?? []
                let texts = children.filter { attribute($0, "AXRole") as? String == "AXStaticText" }
                    .compactMap { attribute($0, "AXValue") as? String }
                let buttons = children.filter { attribute($0, "AXRole") as? String == "AXButton" }
                let titles = buttons.compactMap { attribute($0, "AXTitle") as? String }
                guard isSupportedConsent(name: name, windowTitle: title, staticTexts: texts, buttonTitles: titles),
                      let button = buttons.first(where: { attribute($0, "AXTitle") as? String == "Connect" }),
                      (attribute(button, "AXEnabled") as? Bool) == true else { continue }
                // Recheck the target immediately before the action.
                guard attribute(window, "AXTitle") as? String == "Connection Request from: \(name)" else { continue }
                let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
                finished = true
                return result == .success ? .pressed : .manual("AXPress Connect failed with AXError \(result.rawValue).")
            }
        }
        return .waiting
    }
}
