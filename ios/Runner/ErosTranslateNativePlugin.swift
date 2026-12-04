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
    #if canImport(Translation)
    @MainActor
    private var activeGuards: [UUID: ErosMainThreadResultGuard] = [:]
    #endif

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

    private static let availabilityTimeoutSeconds: TimeInterval = 15.0
    private static let languagePackTimeoutSeconds: TimeInterval = 30.0
    private static let translateTotalTimeoutSeconds: TimeInterval = 25.0
    private static let directTranslateTimeoutSeconds: TimeInterval = 10.0

    #if canImport(Translation)
    private func makeResultGuard(result: @escaping FlutterResult) -> ErosMainThreadResultGuard {
        let id = UUID()
        let guardBox = ErosMainThreadResultGuard(id: id, result: result) { [weak self] finishedId in
            self?.activeGuards.removeValue(forKey: finishedId)
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                self.activeGuards[id] = guardBox
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !guardBox.isCompleted else { return }
                    self.activeGuards[id] = guardBox
                }
            }
        }
        return guardBox
    }
    #endif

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
            let guardBox = makeResultGuard(result: result)
            guardBox.startTimeout(seconds: Self.availabilityTimeoutSeconds) {
                ["status": "unavailable"]
            }
            let work = Task {
                let availability = LanguageAvailability()
                let supported = await availability.supportedLanguages
                guard !Task.isCancelled else { return }
                let source = Self.resolveLanguage(from, supported: supported)
                let target = Self.resolveLanguage(to, supported: supported)
                let status = await availability.status(from: source, to: target)
                guard !Task.isCancelled else { return }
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
                guardBox.finish(["status": statusString])
            }
            guardBox.attachTask(work)
            return
        }
        #endif
        result(["status": "unsupported"])
    }

    private func handleRequestLanguagePack(from: String, to: String, result: @escaping FlutterResult) {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            let guardBox = makeResultGuard(result: result)
            // Start overall 30s timeout BEFORE the very first await so hangs
            // in supportedLanguages / availability never stall FlutterResult.
            guardBox.startTimeout(seconds: Self.languagePackTimeoutSeconds) {
                false
            }
            let work = Task {
                let availability = LanguageAvailability()
                let supported = await availability.supportedLanguages
                guard !Task.isCancelled else { return }
                let source = Self.resolveLanguage(from, supported: supported)
                let target = Self.resolveLanguage(to, supported: supported)
                await MainActor.run {
                    guard !guardBox.isCompleted else { return }
                    guard let presenter = Self.topViewController() else {
                        guardBox.finishOnMain(false)
                        return
                    }
                    let config = TranslationSession.Configuration(source: source, target: target)
                    let hostView = ErosTranslationTaskHostView(configuration: config) { session in
                        do {
                            try await session.prepareTranslation()
                            guardBox.finish(true)
                        } catch {
                            guardBox.finish(false)
                        }
                    }
                    let hosting = UIHostingController(rootView: hostView)
                    hosting.view.backgroundColor = .clear
                    hosting.view.isUserInteractionEnabled = false
                    hosting.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)

                    presenter.addChild(hosting)
                    presenter.view.addSubview(hosting.view)
                    hosting.didMove(toParent: presenter)
                    guardBox.attachHost(hosting)
                }
            }
            guardBox.attachTask(work)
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
            let guardBox = makeResultGuard(result: result)
            // Establish request-level 25s timeout BEFORE the very first await
            // so hangs in availability, direct 26+ session, or SwiftUI host all
            // resolve cleanly once on the main thread.
            guardBox.startTimeout(seconds: Self.translateTotalTimeoutSeconds) {
                FlutterError(
                    code: "translate_failed",
                    message: "Apple Translation timed out",
                    details: nil
                )
            }

            let work = Task {
                let availability = LanguageAvailability()
                let supported = await availability.supportedLanguages
                guard !Task.isCancelled else { return }
                let source = Self.resolveLanguage(from, supported: supported)
                let target = Self.resolveLanguage(to, supported: supported)
                let status = await availability.status(from: source, to: target)
                guard !Task.isCancelled else { return }

                switch status {
                case .unsupported:
                    guardBox.finish(FlutterError(
                        code: "unsupported_pair",
                        message: "Unsupported language pair: \(from) -> \(to)",
                        details: nil
                    ))
                    return
                case .supported:
                    guardBox.finish(FlutterError(
                        code: "language_pack_missing",
                        message: "Language pack not installed: \(from) -> \(to)",
                        details: nil
                    ))
                    return
                case .installed:
                    break
                @unknown default:
                    guardBox.finish(FlutterError(
                        code: "unsupported_pair",
                        message: "Unknown availability status for \(from) -> \(to)",
                        details: nil
                    ))
                    return
                }

                if #available(iOS 26.0, *) {
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        self.startDirectTranslateWithFallback(
                            source: source,
                            target: target,
                            texts: texts,
                            guardBox: guardBox
                        )
                    }
                    return
                }

                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.translateViaSwiftUIHost(
                        source: source,
                        target: target,
                        texts: texts,
                        priorError: nil,
                        guardBox: guardBox
                    )
                }
            }
            guardBox.attachTask(work)
            return
        }
        #endif
        result(FlutterError(code: "unsupported_pair", message: "iOS 18+ required", details: nil))
    }

    #if canImport(Translation)
    @available(iOS 26.0, *)
    @MainActor
    private func startDirectTranslateWithFallback(
        source: Locale.Language,
        target: Locale.Language,
        texts: [String],
        guardBox: ErosMainThreadResultGuard
    ) {
        guard !guardBox.isCompleted else { return }
        // Launch an unstructured direct task paired with a main-queue 10s
        // DispatchWorkItem instead of `withThrowingTaskGroup` so a hung
        // `session.translations(from:)` that ignores cooperative cancellation
        // can never block mounting the `.translationTask` fallback host.
        let directTask = Task {
            do {
                let session = TranslationSession(installedSource: source, target: target)
                let requests = texts.enumerated().map { idx, text in
                    TranslationSession.Request(sourceText: text, clientIdentifier: "\(idx)")
                }
                let responses = try await session.translations(from: requests)
                let translated = Self.orderResponses(responses, expectedCount: texts.count, fallback: texts)
                guardBox.finishFromDirect(translated)
            } catch {
                guardBox.triggerFallback(priorError: Self.formatError(error))
            }
        }
        guardBox.attachDirectFallback(
            directTask: directTask,
            timeoutSeconds: Self.directTranslateTimeoutSeconds
        ) { [weak self] activeGuard, priorError in
            guard let self else {
                activeGuard.finishOnMain(FlutterError(
                    code: "translate_failed",
                    message: priorError ?? "Translation plugin deallocated",
                    details: nil
                ))
                return
            }
            self.translateViaSwiftUIHost(
                source: source,
                target: target,
                texts: texts,
                priorError: priorError,
                guardBox: activeGuard
            )
        }
    }

    @available(iOS 18.0, *)
    @MainActor
    private func translateViaSwiftUIHost(
        source: Locale.Language,
        target: Locale.Language,
        texts: [String],
        priorError: String?,
        guardBox: ErosMainThreadResultGuard
    ) {
        guard !guardBox.isCompleted else { return }
        guard let presenter = Self.topViewController() else {
            let suffix = priorError.map { " (direct: \($0))" } ?? ""
            guardBox.finishOnMain(FlutterError(
                code: "unavailable",
                message: "No active UIViewController\(suffix)",
                details: nil
            ))
            return
        }
        let config = TranslationSession.Configuration(source: source, target: target)

        let hostView = ErosTranslationTaskHostView(configuration: config) { session in
            do {
                let requests = texts.enumerated().map { idx, text in
                    TranslationSession.Request(sourceText: text, clientIdentifier: "\(idx)")
                }
                let responses = try await session.translations(from: requests)
                let translated = Self.orderResponses(responses, expectedCount: texts.count, fallback: texts)
                guardBox.finishFromDirect(translated)
            } catch {
                let hostErr = Self.formatError(error)
                let fullMsg: String
                if let prior = priorError, !prior.isEmpty {
                    fullMsg = "direct: \(prior); host: \(hostErr)"
                } else {
                    fullMsg = hostErr
                }
                guardBox.finish(FlutterError(
                    code: "translate_failed",
                    message: fullMsg,
                    details: nil
                ))
            }
        }
        let hosting = UIHostingController(rootView: hostView)
        hosting.view.backgroundColor = .clear
        hosting.view.isUserInteractionEnabled = false
        hosting.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)

        presenter.addChild(hosting)
        presenter.view.addSubview(hosting.view)
        hosting.didMove(toParent: presenter)
        guardBox.attachHost(hosting)
    }

    @available(iOS 18.0, *)
    private static func resolveLanguage(
        _ identifier: String,
        supported: [Locale.Language]
    ) -> Locale.Language {
        let candidate = Locale.Language(identifier: identifier)
        let normId = identifier.lowercased().replacingOccurrences(of: "_", with: "-")
        if let exact = supported.first(where: {
            $0.minimalIdentifier.lowercased() == normId ||
            $0.maximalIdentifier.lowercased() == normId
        }) {
            return exact
        }
        if let langCode = candidate.languageCode {
            if let script = candidate.script,
               let scriptMatch = supported.first(where: {
                   $0.languageCode == langCode && $0.script == script
               }) {
                return scriptMatch
            }
            if let langMatch = supported.first(where: { $0.languageCode == langCode }) {
                return langMatch
            }
        }
        return candidate
    }

    private static func formatError(_ error: Error) -> String {
        let nsErr = error as NSError
        return "\(nsErr.domain)(\(nsErr.code)): \(nsErr.localizedDescription)"
    }
    #endif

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
/// Request-scoped coordinator that guarantees a single main-thread `FlutterResult`
/// callback, cancels all timers/tasks, tears down any mounted SwiftUI host
/// viewcontroller, and releases its strong registration in `activeGuards` once done.
private final class ErosMainThreadResultGuard: @unchecked Sendable {
    private let id: UUID
    private var result: FlutterResult?
    private var onFinish: (@MainActor (UUID) -> Void)?
    private var completed = false
    private var didFallback = false
    private var timeoutWorkItem: DispatchWorkItem?
    private var fallbackWorkItem: DispatchWorkItem?
    private var fallbackAction: (@MainActor (ErosMainThreadResultGuard, String?) -> Void)?
    private var task: Task<Void, Never>?
    private var directTask: Task<Void, Never>?
    private weak var hostViewController: UIViewController?

    init(
        id: UUID,
        result: @escaping FlutterResult,
        onFinish: @escaping @MainActor (UUID) -> Void
    ) {
        self.id = id
        self.result = result
        self.onFinish = onFinish
    }

    @MainActor
    var isCompleted: Bool { completed }

    func startTimeout(seconds: TimeInterval, payload: @escaping @Sendable () -> Any?) {
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.finishOnMain(payload())
            }
        }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard !self.completed else { return }
                self.timeoutWorkItem?.cancel()
                self.timeoutWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
            }
        }
    }

    func attachTask(_ task: Task<Void, Never>) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.completed {
                    task.cancel()
                    return
                }
                self.task = task
            }
        }
    }

    @MainActor
    func attachDirectFallback(
        directTask: Task<Void, Never>,
        timeoutSeconds: TimeInterval,
        onFallback: @escaping @MainActor (ErosMainThreadResultGuard, String?) -> Void
    ) {
        if completed {
            directTask.cancel()
            return
        }
        self.directTask = directTask
        self.fallbackAction = onFallback
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.triggerFallbackOnMain(priorError: "Direct TranslationSession timed out")
            }
        }
        self.fallbackWorkItem?.cancel()
        self.fallbackWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + timeoutSeconds, execute: item)
    }

    func triggerFallback(priorError: String?) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.triggerFallbackOnMain(priorError: priorError)
            }
        }
    }

    @MainActor
    func triggerFallbackOnMain(priorError: String?) {
        guard !completed, !didFallback else { return }
        didFallback = true
        fallbackWorkItem?.cancel()
        fallbackWorkItem = nil
        directTask?.cancel()
        directTask = nil
        let action = fallbackAction
        fallbackAction = nil
        action?(self, priorError)
    }

    @MainActor
    func attachHost(_ vc: UIViewController) {
        if completed {
            vc.willMove(toParent: nil)
            vc.view.removeFromSuperview()
            vc.removeFromParent()
            return
        }
        hostViewController = vc
    }

    func finishFromDirect(_ value: Any?) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard !self.completed, !self.didFallback else { return }
                self.finishOnMain(value)
            }
        }
    }

    func finish(_ value: Any?) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.finishOnMain(value)
            }
        }
    }

    @MainActor
    func finishOnMain(_ value: Any?) {
        guard !completed else { return }
        completed = true
        didFallback = true
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        fallbackWorkItem?.cancel()
        fallbackWorkItem = nil
        fallbackAction = nil
        task?.cancel()
        task = nil
        directTask?.cancel()
        directTask = nil
        if let vc = hostViewController {
            vc.willMove(toParent: nil)
            vc.view.removeFromSuperview()
            vc.removeFromParent()
            hostViewController = nil
        }
        let completion = onFinish
        onFinish = nil
        let callback = result
        result = nil
        completion?(id)
        callback?(value)
    }
}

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
