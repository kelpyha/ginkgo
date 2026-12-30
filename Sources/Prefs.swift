import Foundation

enum Prefs {
    static let hideMinutesKey = "hideMinutes"
    static let expireHoursKey = "expireHours"
    static let useTrashKey = "useTrash"

    static func register() {
        UserDefaults.standard.register(defaults: [hideMinutesKey: 5, expireHoursKey: 24, useTrashKey: true])
    }
    static var hideAfter: TimeInterval { Double(max(1, UserDefaults.standard.integer(forKey: hideMinutesKey))) * 60 }
    /// nil means "never"
    static var expireAfter: TimeInterval? {
        let h = UserDefaults.standard.integer(forKey: expireHoursKey)
        return h > 0 ? Double(h) * 3600 : nil
    }
    static var useTrash: Bool { UserDefaults.standard.bool(forKey: useTrashKey) }
}
