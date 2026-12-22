import UIKit
import WebKit

@main
class App: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = Scene.self
        return config
    }
}
class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        window = UIWindow(windowScene: scene)
        window?.rootViewController = Lab()
        window?.makeKeyAndVisible()
    }
    func sceneDidDisconnect(_ scene: UIScene) {
        (window?.rootViewController as? Lab)?.close()
        window = nil
    }
}
class Lab: UIViewController, WKScriptMessageHandler, WKNavigationDelegate {
    let web = WKWebView()
    var ring: FullRing?
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        let area = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([web.leadingAnchor.constraint(equalTo:area.leadingAnchor),web.trailingAnchor.constraint(equalTo:area.trailingAnchor),web.topAnchor.constraint(equalTo:area.topAnchor),web.bottomAnchor.constraint(equalTo:area.bottomAnchor)])
        web.configuration.userContentController.add(self,name:"IZ16")
        web.navigationDelegate = self
        ring = FullRing(account:"lab",events:{ [weak self] value in self?.send(value) }) { [weak self] error,_ in
            guard let file = Bundle.main.url(forResource:"lab",withExtension:"html"), error == nil else {
                self?.web.loadHTMLString("SDK initialization failed",baseURL:nil)
                return
            }
            self?.web.loadFileURL(file,allowingReadAccessTo:file)
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        decisionHandler((url?.isFileURL == true || url?.scheme == "about") ? .allow : .cancel)
    }
    private let traceChecks = CommandLine.arguments.contains("--trace-checks")
    private var lastStage = ""

    func send(_ json: String) {
        // Trace transitions only. Never print identifiers, readings or raw messages.
        if traceChecks,
           let event = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
           event["type"] as? String == "vitals",
           let value = event["value"] as? [String: Any],
           let kind = value["kind"] as? String {
            let progress = (value["progress"] as? Int ?? 0) / 10 * 10
            let done = value["completed"] as? Bool == true
            let failed = value["error"] is String
            let stage = "IZ16 check \(kind) progress=\(progress) completed=\(done) failed=\(failed)"
            if stage != lastStage {
                lastStage = stage
                print(stage)
            }
        }
        web.callAsyncJavaScript("window.receive(JSON.parse(payload))",arguments:["payload":json],in:nil,in:.page,completionHandler:nil)
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let raw = message.body as? String,
              let m = try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any],
              let id=m["id"] as? Int,let op=m["op"] as? String,let args=m["args"] as? [String:Any],
              let data=try? JSONSerialization.data(withJSONObject:args) else { return }
        let reply: FullRing.Reply = { [weak self] error,value in
            if self?.traceChecks == true { print("IZ16 reply", op, error == nil) }
            self?.send("{\"id\":\(id),\"error\":\(error != nil),\"value\":\(value ?? "null")}")
        }
        if op == "export",let report=args["report"] as? String {
            let url=FileManager.default.temporaryDirectory.appendingPathComponent("IZ16-iOS-\(Int(Date().timeIntervalSince1970)).json")
            do {
                try report.write(to:url,atomically:true,encoding:.utf8)
                let share=UIActivityViewController(activityItems:[url],applicationActivities:nil)
                share.popoverPresentationController?.sourceView=view
                present(share,animated:true)
                reply(nil,"true")
            } catch { reply("save",nil) }
        } else {
            ring?.call(op,String(decoding:data,as:UTF8.self),reply:reply)
        }
    }
    func close() {
        web.configuration.userContentController.removeScriptMessageHandler(forName:"IZ16")
        ring?.close { [self] _,_ in ring=nil }
    }
}
