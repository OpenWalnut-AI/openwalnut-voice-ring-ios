import UIKit
import CoreBluetooth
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
        web.configuration.userContentController.add(self,name:"OpenWalnutVoiceRing")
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
    private var nearby: NearbyRings?
    private func scanNearby() {
        nearby?.stop()
        nearby = NearbyRings { [weak self] device in
            guard let self = self else { return }
            if self.traceChecks { print("OpenWalnut Voice Ring nearby candidate") }
            if let data = try? JSONSerialization.data(withJSONObject: ["type": "found", "value": device]) {
                self.send(String(decoding: data, as: UTF8.self))
            }
        }
        nearby?.start()
    }

    private let traceChecks = CommandLine.arguments.contains("--trace-checks")
    private var lastStage = ""
    private var lastAudioState = ""

    func send(_ json: String) {
        if traceChecks,
           let event = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
           event["type"] as? String == "state",
           let state = event["value"] as? [String: Any] {
            let summary = "OpenWalnutVoiceRing audio recording=\(state["recording"] as? Bool == true) received=\(state["hasAudio"] as? Bool == true) playing=\(state["playing"] is String)"
            if summary != lastAudioState {
                print(summary)
                lastAudioState = summary
            }
        }
        // Trace transitions only. Never print identifiers, readings or raw messages.
        if traceChecks,
           let event = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
           event["type"] as? String == "vitals",
           let value = event["value"] as? [String: Any],
           let kind = value["kind"] as? String {
            let progress = (value["progress"] as? Int ?? 0) / 10 * 10
            let done = value["completed"] as? Bool == true
            let failed = value["error"] is String
            let stage = "OpenWalnutVoiceRing check \(kind) progress=\(progress) completed=\(done) failed=\(failed)"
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
        if ["stopScan", "connect", "reconnect", "disconnect", "forget"].contains(op) {
            nearby?.stop()
        }
        let reply: FullRing.Reply = { [weak self] error,value in
            if op == "scan" && error == nil { self?.scanNearby() }
            if self?.traceChecks == true {
                print("OpenWalnutVoiceRing reply", op, error == nil)
                if op == "state", let value = value,
                   let state = try? JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any] {
                    print("OpenWalnutVoiceRing saved", state["savedId"] is String)
                }
            }
            self?.send("{\"id\":\(id),\"error\":\(error != nil),\"value\":\(value ?? "null")}")
        }
        if op == "demoLanguage" {
            let defaults = UserDefaults.standard
            if let language = args["language"] as? String, ["en", "zh"].contains(language) {
                defaults.set(language, forKey: "demoLanguage")
            }
            reply(nil, defaults.string(forKey: "demoLanguage") == "zh" ? #""zh""# : #""en""#)
            return
        }
        if op == "export",let report=args["report"] as? String {
            let url=FileManager.default.temporaryDirectory.appendingPathComponent("OpenWalnutVoiceRing-iOS-\(Int(Date().timeIntervalSince1970)).json")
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
        nearby?.stop()
        web.configuration.userContentController.removeScriptMessageHandler(forName:"OpenWalnutVoiceRing")
        ring?.close { [self] _,_ in ring=nil }
    }
}


// System-paired HID rings may stop advertising or only expose a cached name.
private final class NearbyRings: NSObject, CBCentralManagerDelegate {
    private let found: ([String: Any]) -> Void
    private var manager: CBCentralManager?
    private var seen = Set<UUID>()

    init(found: @escaping ([String: Any]) -> Void) {
        self.found = found
    }

    func start() {
        manager = CBCentralManager(delegate: self, queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.stop() }
    }

    func stop() {
        if manager?.isScanning == true { manager?.stopScan() }
        manager?.delegate = nil
        manager = nil
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central.state == .poweredOn else { return }
        for device in central.retrieveConnectedPeripherals(withServices: [CBUUID(string: "1812")]) {
            report(device, advertised: nil, rssi: nil)
        }
        central.scanForPeripherals(withServices: nil)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData data: [String: Any], rssi RSSI: NSNumber) {
        guard data[CBAdvertisementDataIsConnectable] as? Bool != false else { return }
        report(peripheral, advertised: data[CBAdvertisementDataLocalNameKey] as? String, rssi: RSSI)
    }

    private func report(_ device: CBPeripheral, advertised: String?, rssi: NSNumber?) {
        guard [advertised, device.name].compactMap({ $0 }).contains(where: {
            let normalized = $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            // The first four Unicode scalars identify the factory BLE name on existing devices.
            let factoryPrefix: [UInt32] = [73, 90, 49, 54]
            return normalized.hasPrefix("BCL603") ||
                normalized.hasPrefix("OPENWALNUT VOICE RING") ||
                normalized.unicodeScalars.prefix(4).map { $0.value } == factoryPrefix
        }), seen.insert(device.identifier).inserted else { return }
        var item: [String: Any] = ["name": "OpenWalnut Voice Ring", "id": device.identifier.uuidString]
        if let rssi = rssi { item["rssi"] = rssi }
        found(item)
    }
}
