import Cocoa
import InputMethodKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var server: IMKServer?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
            ?? "ThreeThree_1_Connection"
        let bundleId = Bundle.main.bundleIdentifier ?? "com.hocti.inputmethod.ThreeThree"
        server = IMKServer(name: connectionName, bundleIdentifier: bundleId)
    }
}
