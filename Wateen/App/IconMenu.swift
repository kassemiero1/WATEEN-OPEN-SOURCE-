import SwiftUI
import UIKit

// MARK: - The app icon's press-and-hold menu
//
// As WHOOP's: Start Activity and Sleep Planner. WHOOP's third,
// Start Sleep, is left out: Wateen finds your sleep by itself and has nothing to start.

enum IconMenu {
    static let activity = "com.wateen.app.startActivity", planner = "com.wateen.app.sleepPlanner"

    /// Set by the app, not Info.plist, so the words follow the language chosen inside it.
    @MainActor static func refresh() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: activity, localizedTitle: tr("Start activity"), localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "figure.arms.open")),
            UIApplicationShortcutItem(type: planner, localizedTitle: tr("Sleep planner"), localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: "moon.fill")),
        ]
    }

    @MainActor static func run(_ item: UIApplicationShortcutItem) {
        switch item.type {
        case activity: AppRouter.shared.startActivity = true
        case planner: AppRouter.shared.open(HealthRoute.alarm)
        default: break
        }
    }
}

/// SwiftUI has no hook of its own for the menu: a closed app gets the choice as it connects,
/// a running one through its scene.
final class IconMenuDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { IconMenu.run(item) }
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = IconMenuScene.self
        return c
    }
}

final class IconMenuScene: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        IconMenu.run(item)
        completionHandler(true)
    }
}
