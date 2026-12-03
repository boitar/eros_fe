import Flutter
import Foundation
import Network
import SwiftUI
import UIKit

#if canImport(Translation)
import Translation
#endif

/// Native translation (Apple Translation framework, iOS 18+ / iOS 26+) and
/// device condition / iCloud backup exclusion bridge for image translation.
final class ErosTranslateNativePlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
    private static let translateChannelName = "eros/translate-native"
    private static let conditionEventChannelName = "eros/device-condition"
    private static let conditionControlChannelName = "eros/device-condition/control"

    private var eventSink: FlutterEventSink?
    private var observers: [NSObjectProtocol] = []
    private var pathMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "com.honjow.fehviewer.translate.network")
    private var isWifi: Bool = true
    private var isMetered: Bool = false

    static func register(with registrar: FlutterPluginRegistrar) {
        let plugin = ErosTranslateNativePlugin()

        let translateChannel = FlutterMethodChannel(
            name: translateChannelName,
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(plugin, channel: translateChannel)

        let controlChannel = FlutterMethodChannel(
            name: conditionControlChannelName,
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(plugin, channel: controlChannel)

        let eventChannel = FlutterEventChannel(
            name: conditionEventChannelName,
            binaryMessenger: registrar.messenger()
        )
        eventChannel.setStreamHandler(plugin)
    }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isSupported":
            result(isAppleTranslationSupported())
        case "availability":
            guard let args = call.arguments as? [String: Any],
                  let from = args["from"] as? String,
                  let to = args["to"] as? String else {
                result(FlutterError(code: "invalid_arguments", message: "Missing from/to", details: nil))
                return
            }
            handleAvailability(from: from, to: to, result: result)
        case "requestLanguagePack":
            guard let args = call.arguments as? [String: Any],
                  let from = args["from"] as? String,
                  let to = args["to"] as? String else {
                result(FlutterError(code: "invalid_arguments", message: "Missing from/to", details: nil))
                return
            }
            handleRequestLanguagePack(from: from, to: to, result: result)
        case "translateBatch":
            guard let args = call.arguments as? [String: Any],
                  let from = args["from"] as? String,
                  let to = args["to"] as? String,
                  let texts = args["texts"] as? [String] else {
                result(FlutterError(code: "invalid_arguments", message: "Missing from/to/texts", details: nil))
                return
            }
            handleTranslateBatch(from: from, to: to, texts: texts, result: result)
        case "deleteLanguagePack":
            // System translation packs are managed in iOS Settings.
            result(nil)
        case "getCurrent":
            result(currentConditionMap())
        case "excludeFromBackup":
            guard let args = call.arguments as? [String: Any],
                  let path = args["path"] as? String else {
                result(FlutterError(code: "invalid_arguments", message: "Missing path", details: nil))
                return
            }
            handleExcludeFromBackup(path: path, result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - Device Condition Stream

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        stopObserving()
        eventSink = events
        startObserving()
        events(currentConditionMap())
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        stopObserving()
        eventSink = nil
        return nil
    }

    private func startObserving() {
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: ProcessInfo.thermalStateDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.publishCondition()
            }
        )
        observers.append(
            center.addObserver(
                forName: Notification.Name.NSProcessInfoPowerStateDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.publishCondition()
            }
        )

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let wifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            let metered = path.isExpensive || path.isConstrained
            DispatchQueue.main.async {
                self.isWifi = wifi
                self.isMetered = metered
                self.publishCondition()
            }
        }
        monitor.start(queue: monitorQueue)
        pathMonitor = monitor
    }

    private func stopObserving() {
        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    private func publishCondition() {
        eventSink?(currentConditionMap())
    }

    private func currentConditionMap() -> [String: Any] {
        let thermal: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            thermal = "nominal"
        case .fair:
            thermal = "fair"
        case .serious:
            thermal = "serious"
        case .critical:
            thermal = "critical"
        @unknown default:
            thermal = "nominal"
        }
        return [
            "thermal": thermal,
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "wifi": isWifi,
            "metered": isMetered,
        ]
    }

    private func handleExcludeFromBackup(path: String, result: @escaping FlutterResult) {
        var url = URL(fileURLWithPath: path)
        do {
            if !FileManager.default.fileExists(atPath: path) {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            result(nil)
        } catch {
            result(FlutterError(
                code: "exclude_backup_failed",
                message: error.localizedDescription,
                details: nil
            ))
        }
    }

    // MARK: - Apple Translation Framework

    private func isAppleTranslationSupported() -> Bool {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            return true
        }
        #endif
        return false
    }

    private func handleAvailability(from: String, to: String, result: @escaping FlutterResult) {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            Task {
                let availability = LanguageAvailability()
                let source = Locale.Language(identifier: from)
                let target = Locale.Language(identifier: to)
                let status = await availability.status(from: source, to: target)
                let statusString: String
                switch status {
                case .installed:
                    statusString = "ready"
                case .supported:
                    statusString = "needsLanguagePack"
                case .unsupported:
                    statusString = "unsupported"
                @unknown default:
                    statusString = "unsupported"
                }
                DispatchQueue.main.async {
                    result(["status": statusString])
                }
            }
            return
        }
        #endif
        result(["status": "unsupported"])
    }

    private func handleRequestLanguagePack(from: String, to: String, result: @escaping FlutterResult) {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            DispatchQueue.main.async {
                guard let presenter = Self.topViewController() else {
                    result(false)
                    return
                }
                let source = Locale.Language(identifier: from)
                let target = Locale.Language(identifier: to)
                let config = TranslationSession.Configuration(source: source, target: target)

                var completed = false
                weak var hostingRef: UIViewController?

                let finish: (Bool) -> Void = { ok in
                    guard !completed else { return }
                    completed = true
                    DispatchQueue.main.async {
                        if let vc = hostingRef {
                            vc.willMove(toParent: nil)
                            vc.view.removeFromSuperview()
                            vc.removeFromParent()
                        }
                        result(ok)
                    }
                }

                let hostView = ErosTranslationTaskHostView(configuration: config) { session in
                    do {
                        try await session.prepareTranslation()
                        finish(true)
                    } catch {
                        finish(false)
                    }
                }
                let hosting = UIHostingController(rootView: hostView)
                hosting.view.backgroundColor = .clear
                hosting.view.isUserInteractionEnabled = false
                hosting.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
                hostingRef = hosting

                presenter.addChild(hosting)
                presenter.view.addSubview(hosting.view)
                hosting.didMove(toParent: presenter)
            }
            return
        }
        #endif
        result(false)
    }

    private func handleTranslateBatch(
        from: String,
        to: String,
        texts: [String],
        result: @escaping FlutterResult
    ) {
        if texts.isEmpty {
            result([String]())
            return
        }
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            Task {
                let availability = LanguageAvailability()
                let source = Locale.Language(identifier: from)
                let target = Locale.Language(identifier: to)
                let status = await availability.status(from: source, to: target)

                switch status {
                case .unsupported:
                    DispatchQueue.main.async {
                        result(FlutterError(code: "unsupported_pair", message: "Unsupported pair", details: nil))
                    }
                    return
                case .supported:
                    DispatchQueue.main.async {
                        result(FlutterError(code: "language_pack_missing", message: "Language pack not installed", details: nil))
                    }
                    return
                case .installed:
                    break
                @unknown default:
                    DispatchQueue.main.async {
                        result(FlutterError(code: "unsupported_pair", message: "Unknown status", details: nil))
                    }
                    return
                }

                if #available(iOS 26.0, *) {
                    do {
                        let session = TranslationSession(installedSource: source, target: target)
                        let requests = texts.enumerated().map { idx, text in
                            TranslationSession.Request(sourceText: text, clientIdentifier: "\(idx)")
                        }
                        let responses = try await session.translations(from: requests)
                        let translated = Self.orderResponses(responses, expectedCount: texts.count, fallback: texts)
                        DispatchQueue.main.async {
                            result(translated)
                        }
                    } catch {
                        DispatchQueue.main.async {
                            result(FlutterError(
                                code: "translate_failed",
                                message: error.localizedDescription,
                                details: nil
                            ))
                        }
                    }
                    return
                }

                // iOS 18.0 - 25.x: drive TranslationSession via a transparent SwiftUI host.
                DispatchQueue.main.async {
                    guard let presenter = Self.topViewController() else {
                        result(FlutterError(code: "unavailable", message: "No active UIViewController", details: nil))
                        return
                    }
                    let config = TranslationSession.Configuration(source: source, target: target)
                    var completed = false
                    weak var hostingRef: UIViewController?

                    let finish: (Result<[String], Error>) -> Void = { outcome in
                        guard !completed else { return }
                        completed = true
                        DispatchQueue.main.async {
                            if let vc = hostingRef {
                                vc.willMove(toParent: nil)
                                vc.view.removeFromSuperview()
                                vc.removeFromParent()
                            }
                            switch outcome {
                            case .success(let list):
                                result(list)
                            case .failure(let error):
                                result(FlutterError(
                                    code: "translate_failed",
                                    message: error.localizedDescription,
                                    details: nil
                                ))
                            }
                        }
                    }

                    let hostView = ErosTranslationTaskHostView(configuration: config) { session in
                        do {
                            let requests = texts.enumerated().map { idx, text in
                                TranslationSession.Request(sourceText: text, clientIdentifier: "\(idx)")
                            }
                            let responses = try await session.translations(from: requests)
                            let translated = Self.orderResponses(responses, expectedCount: texts.count, fallback: texts)
                            finish(.success(translated))
                        } catch {
                            finish(.failure(error))
                        }
                    }
                    let hosting = UIHostingController(rootView: hostView)
                    hosting.view.backgroundColor = .clear
                    hosting.view.isUserInteractionEnabled = false
                    hosting.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
                    hostingRef = hosting

                    presenter.addChild(hosting)
                    presenter.view.addSubview(hosting.view)
                    hosting.didMove(toParent: presenter)
                }
            }
            return
        }
        #endif
        result(FlutterError(code: "unsupported_pair", message: "iOS 18+ required", details: nil))
    }

    #if canImport(Translation)
    @available(iOS 18.0, *)
    private static func orderResponses(
        _ responses: [TranslationSession.Response],
        expectedCount: Int,
        fallback: [String]
    ) -> [String] {
        var ordered = fallback
        for (idx, response) in responses.enumerated() {
            if let rawId = response.clientIdentifier, let parsed = Int(rawId), parsed >= 0, parsed < expectedCount {
                ordered[parsed] = response.targetText
            } else if idx < expectedCount {
                ordered[idx] = response.targetText
            }
        }
        return ordered
    }
    #endif

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

#if canImport(Translation)
@available(iOS 18.0, *)
private struct ErosTranslationTaskHostView: View {
    let configuration: TranslationSession.Configuration
    let action: @Sendable (TranslationSession) async -> Void

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(configuration) { session in
                await action(session)
            }
    }
}
#endif
