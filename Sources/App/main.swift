import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // delegate 是弱引用，run() 返回前要一直持有它。
    withExtendedLifetime(delegate) { app.run() }
}
