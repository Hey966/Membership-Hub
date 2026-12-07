import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    private var smartChannel: FlutterMethodChannel?

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HubSmart") else { return }
        let channel = FlutterMethodChannel(name: "membership_hub/smart", binaryMessenger: registrar.messenger())
        smartChannel = channel
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "setLanguage":
                UserDefaults.standard.set(call.arguments as? Bool ?? false, forKey: "hubNotificationEnglish")
                result(true)
            case "notificationStatus":
                Self.allowed { value in DispatchQueue.main.async { result(value) } }
            case "requestNotifications":
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    DispatchQueue.main.async { result(granted) }
                }
            case "syncReminders":
                guard let times = call.arguments as? [NSNumber], times.count <= 50 else { result(false); return }
                Self.sync(times: times, result: result)
            case "consumeShortcut":
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private static func allowed(_ completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            completion(settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
        }
    }
    private static func sync(times: [NSNumber], result: @escaping FlutterResult) {
        let center = UNUserNotificationCenter.current()
        let prefix = "membership.expiry."
        center.getPendingNotificationRequests { requests in
            center.removePendingNotificationRequests(withIdentifiers: requests.filter { $0.identifier.hasPrefix(prefix) }.map { $0.identifier })
            allowed { permitted in
                guard permitted else { DispatchQueue.main.async { result(false) }; return }
                let now = Date().timeIntervalSince1970
                let future = Set(times.map { $0.int64Value }).filter { Double($0) / 1000 > now && $0 <= 4160000000000 }
                let group = DispatchGroup()
                let lock = NSLock()
                var succeeded = true
                for ms in future {
                    let content = UNMutableNotificationContent()
                    content.title = "Membership Hub"
                    content.body = UserDefaults.standard.bool(forKey: "hubNotificationEnglish") ? "A membership or offer is due. Open the app to view." : "有會員或優惠到期提醒，請開啟 APP 查看。"
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, Double(ms) / 1000 - Date().timeIntervalSince1970), repeats: false)
                    let request = UNNotificationRequest(identifier: prefix + String(ms), content: content, trigger: trigger)
                    group.enter()
                    center.add(request) { error in
                        lock.lock()
                        if error != nil { succeeded = false }
                        lock.unlock()
                        group.leave()
                    }
                }
                group.notify(queue: .main) { result(succeeded) }
            }
        }
    }
}
