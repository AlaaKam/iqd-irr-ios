import SwiftUI

@main
struct IQDIRRApp: App {
    init() {
        Background.register()
        Background.schedule()
    }

    var body: some Scene {
        WindowGroup { MainView() }
    }
}
