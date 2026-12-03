#if DEBUG
import Foundation
import WebKit

/// Csak fejlesztői buildben: a Documents/cmd.js fájlba írt JavaScriptet lefuttatja
/// a megadott fül webnézetében (első sor: `//tab:home`), az eredményt az out.txt-be írja.
/// Így a szimulátorban futó app oldalai kívülről vizsgálhatók.
enum DebugConsole {
    private static var timer: Timer?
    /// A nyitott hozzászólás-lap webnézete (`//tab:sheet`).
    static weak var sheetWebView: WKWebView?

    static func start(store: WebViewStore) {
        guard timer == nil else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let cmdURL = dir.appendingPathComponent("cmd.js")
        let outURL = dir.appendingPathComponent("out.txt")
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            guard let js = try? String(contentsOf: cmdURL, encoding: .utf8) else { return }
            try? FileManager.default.removeItem(at: cmdURL)
            var kind = AppTab.home
            if js.hasPrefix("//tab:sheet"), let sheet = sheetWebView {
                sheet.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
                    let text: String
                    switch result {
                    case .success(let value): text = "\(value)"
                    case .failure(let error): text = "ERROR: \(error)"
                    }
                    try? text.write(to: outURL, atomically: true, encoding: .utf8)
                }
                return
            }
            if let first = js.split(separator: "\n").first, first.hasPrefix("//tab:"),
               let parsed = AppTab(rawValue: String(first.dropFirst(6)).trimmingCharacters(in: .whitespaces)) {
                kind = parsed
            }
            store.tab(kind).webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
                let text: String
                switch result {
                case .success(let value): text = "\(value)"
                case .failure(let error): text = "ERROR: \(error)"
                }
                try? text.write(to: outURL, atomically: true, encoding: .utf8)
            }
        }
    }
}
#endif
