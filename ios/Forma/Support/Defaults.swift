import Foundation

enum DefaultsKey {
    static let showNutrition = "dash.showNutrition"
    static let showHealth = "dash.showHealth"
    static let showUpcoming = "dash.showUpcoming"
    static let showProgress = "dash.showProgress"

    static let healthRequested = "health.hasRequestedAuthorization"
    static let healthAnchor = "health.workoutAnchor"
    static let healthLastSync = "health.lastSyncDate"

    static let dashboardKeys = [showNutrition, showHealth, showUpcoming, showProgress]
    static let healthKeys = [healthRequested, healthAnchor, healthLastSync]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            showNutrition: true,
            showHealth: true,
            showUpcoming: true,
            showProgress: true
        ])
    }

    static func resetDashboardPreferences() {
        let defaults = UserDefaults.standard
        for key in dashboardKeys {
            defaults.removeObject(forKey: key)
        }
    }

    static func resetHealthSyncState() {
        let defaults = UserDefaults.standard
        for key in healthKeys {
            defaults.removeObject(forKey: key)
        }
    }
}
