import StoreKit

extension AppDelegate {
    static func registerProStore(_ messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "membership_hub/pro_store", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, reply in
            guard call.method == "restore" || call.method == "check" else {
                reply(FlutterMethodNotImplemented)
                return
            }
            guard #available(iOS 16.0, *) else { reply("unavailable"); return }
            let userRequestedSync = call.method == "restore"
            Task { @MainActor in
                do {
                    if userRequestedSync { try await AppStore.sync() }
                    var outcome = "absent"
                    for await evidence in StoreKit.Transaction.currentEntitlements {
                        switch evidence {
                        case .verified(let item):
                            if item.productID == "membership_hub_pro_test",
                               item.productType == .nonConsumable,
                               item.revocationDate == nil,
                               item.environment == .sandbox || item.environment == .xcode {
                                reply("verified")
                                return
                            }
                        case .unverified(let item, _):
                            if item.productID == "membership_hub_pro_test" { outcome = "unavailable" }
                        }
                    }
                    reply(outcome)
                } catch { reply("unavailable") }
            }
        }
    }
}
