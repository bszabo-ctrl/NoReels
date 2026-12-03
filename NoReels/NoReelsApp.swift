import SwiftUI

@main
struct NoReelsApp: App {
    @State private var model: AppModel
    @State private var store: WebViewStore

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        _store = State(initialValue: WebViewStore(config: model.config, account: model.currentAccount))
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
                .environment(model)
                .tint(Color("AccentColor"))
        }
    }
}
