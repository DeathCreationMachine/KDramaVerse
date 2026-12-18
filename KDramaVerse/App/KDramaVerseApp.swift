import SwiftUI
import UIKit
import UserNotifications

@main
struct KDramaVerseApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("kdramaverse.appearance") private var appearance = "System"
    @State private var model = AppModel()

    init() { Theme.configureAppearance() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(preferredColorScheme)
                .tint(Theme.persimmon)
                .task {
                    AppDelegate.model = model
                    await model.boot()
                }
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearance {
        case "Light": .light
        case "Dark": .dark
        default: nil
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor static weak var model: AppModel?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        AppDelegate.model?.registerDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {}

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let showId = response.notification.request.content.userInfo["show_id"] as? Int
        await MainActor.run {
            guard let showId, let model = AppDelegate.model else { return }
            model.tab = .home
            model.homePath.append(Route.drama(showId))
        }
    }
}
