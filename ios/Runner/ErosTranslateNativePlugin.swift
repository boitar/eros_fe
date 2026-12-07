import CoreML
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
    private static let coreMlChannelName = "eros_fe/coreml_translate"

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

        let coreMlHandler = ErosCoreMlChannelHandler()
        let coreMlChannel = FlutterMethodChannel(
            name: coreMlChannelName,
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(coreMlHandler, channel: coreMlChannel)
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
                guardBox.finish(translated)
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

// MARK: - CoreML On-Device Detection & OCR Engine

private enum ErosCoreMlError: LocalizedError {
    case unavailable
    case invalidArguments(String)
    case modelNotFound(String)
    case missingOutput(String)
    case invalidShape(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "CoreML translation requires iOS 16.0 or later"
        case .invalidArguments(let msg):
            return msg
        case .modelNotFound(let path):
            return "Compiled CoreML bundle not found or missing coremldata.bin: \(path)"
        case .missingOutput(let name):
            return "CoreML prediction missing expected output: \(name)"
        case .invalidShape(let msg):
            return msg
        }
    }
}

private final class ErosCoreMlChannelHandler: NSObject, FlutterPlugin {
    private let engine = ErosCoreMlEngine()

    static func register(with registrar: FlutterPluginRegistrar) {
        // Registered by ErosTranslateNativePlugin.register(with:).
    }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isAvailable":
            if #available(iOS 16.0, *) {
                result(true)
            } else {
                result(false)
            }

        case "cancelOcr":
            guard let args = call.arguments as? [String: Any],
                  let requestId = args["requestId"] as? String,
                  !requestId.isEmpty else {
                result(FlutterError(code: "invalid_arguments", message: "Missing requestId", details: nil))
                return
            }
            // Cancel synchronously on the caller thread without waiting behind the serial inference queue.
            engine.cancelOcr(requestId: requestId)
            result(nil)

        case "loadDetector":
            guard #available(iOS 16.0, *) else {
                result(FlutterError(code: "coreml_unavailable", message: ErosCoreMlError.unavailable.localizedDescription, details: nil))
                return
            }
            guard let args = call.arguments as? [String: Any],
                  let modelDir = args["modelDir"] as? String,
                  !modelDir.isEmpty else {
                result(FlutterError(code: "invalid_arguments", message: "Missing modelDir", details: nil))
                return
            }
            engine.loadDetectorAsync(modelDir: modelDir) { response in
                Self.replyOnMain(response, result: result)
            }

        case "runDetector":
            guard #available(iOS 16.0, *) else {
                result(FlutterError(code: "coreml_unavailable", message: ErosCoreMlError.unavailable.localizedDescription, details: nil))
                return
            }
            guard let args = call.arguments as? [String: Any],
                  let modelDir = args["modelDir"] as? String,
                  !modelDir.isEmpty,
                  let imagesTyped = args["images"] as? FlutterStandardTypedData else {
                result(FlutterError(code: "invalid_arguments", message: "Missing modelDir/images", details: nil))
                return
            }
            engine.runDetectorAsync(modelDir: modelDir, imagesData: imagesTyped.data) { response in
                Self.replyOnMain(response, result: result)
            }

        case "loadOcr":
            guard #available(iOS 16.0, *) else {
                result(FlutterError(code: "coreml_unavailable", message: ErosCoreMlError.unavailable.localizedDescription, details: nil))
                return
            }
            guard let args = call.arguments as? [String: Any],
                  let encoderDir = args["encoderDir"] as? String,
                  let crossProjDir = args["crossProjDir"] as? String,
                  let decoderDir = args["decoderDir"] as? String,
                  !encoderDir.isEmpty, !crossProjDir.isEmpty, !decoderDir.isEmpty else {
                result(FlutterError(code: "invalid_arguments", message: "Missing encoderDir/crossProjDir/decoderDir", details: nil))
                return
            }
            engine.loadOcrAsync(
                encoderDir: encoderDir,
                crossProjDir: crossProjDir,
                decoderDir: decoderDir
            ) { response in
                Self.replyOnMain(response, result: result)
            }

        case "runOcr":
            guard #available(iOS 16.0, *) else {
                result(FlutterError(code: "coreml_unavailable", message: ErosCoreMlError.unavailable.localizedDescription, details: nil))
                return
            }
            guard let args = call.arguments as? [String: Any],
                  let requestId = args["requestId"] as? String,
                  !requestId.isEmpty,
                  let encoderDir = args["encoderDir"] as? String,
                  let crossProjDir = args["crossProjDir"] as? String,
                  let decoderDir = args["decoderDir"] as? String,
                  let pixelValuesTyped = args["pixelValues"] as? FlutterStandardTypedData else {
                result(FlutterError(code: "invalid_arguments", message: "Missing runOcr arguments", details: nil))
                return
            }
            let maxTokens = (args["maxTokens"] as? NSNumber)?.intValue ?? 128
            let bosId = (args["bosId"] as? NSNumber)?.intValue ?? 2
            let eosId = (args["eosId"] as? NSNumber)?.intValue ?? 3
            let noRepeatNgram = (args["noRepeatNgram"] as? NSNumber)?.intValue ?? 3
            engine.runOcrAsync(
                requestId: requestId,
                encoderDir: encoderDir,
                crossProjDir: crossProjDir,
                decoderDir: decoderDir,
                pixelValuesData: pixelValuesTyped.data,
                maxTokens: maxTokens,
                bosId: bosId,
                eosId: eosId,
                noRepeatNgram: noRepeatNgram
            ) { response in
                Self.replyOnMain(response, result: result)
            }

        case "unloadDetector":
            engine.unloadDetectorAsync {
                DispatchQueue.main.async { result(nil) }
            }

        case "unloadOcr":
            engine.unloadOcrAsync {
                DispatchQueue.main.async { result(nil) }
            }

        case "unloadAll":
            engine.unloadAllAsync {
                DispatchQueue.main.async { result(nil) }
            }

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private static func replyOnMain(_ response: Result<Any?, Error>, result: @escaping FlutterResult) {
        DispatchQueue.main.async {
            switch response {
            case .success(let value):
                result(value)
            case .failure(let error):
                result(FlutterError(
                    code: "coreml_error",
                    message: error.localizedDescription,
                    details: nil
                ))
            }
        }
    }
}

private final class ErosCoreMlEngine {
    private static let detectorInputCount = 1 * 3 * 640 * 640
    private static let detectorBoxesCount = 300 * 4
    private static let detectorProbsCount = 300 * 3
    private static let ocrInputCount = 1 * 3 * 224 * 224
    private static let ocrMaxSeqLen = 128

    private let queue = DispatchQueue(label: "cn.honjow.fehv.coreml", qos: .userInitiated)
    private let cancelLock = NSLock()
    private var activeRequestIds: Set<String> = []
    private var cancelledRequestIds: Set<String> = []

    // State owned exclusively by `queue`.
    private var detectorModel: MLModel?
    private var detectorPath: String?
    private var detectorUsingCpuFallback = false

    private var encoderModel: MLModel?
    private var encoderPath: String?
    private var encoderUsingCpuFallback = false

    private var crossProjModel: MLModel?
    private var crossProjPath: String?
    private var crossProjUsingCpuFallback = false

    private var decoderModel: MLModel?
    private var decoderPath: String?
    private var decoderUsingCpuFallback = false

    func cancelOcr(requestId: String) {
        cancelLock.lock()
        if activeRequestIds.contains(requestId) {
            cancelledRequestIds.insert(requestId)
        }
        cancelLock.unlock()
    }

    private func beginRequest(_ requestId: String) {
        cancelLock.lock()
        activeRequestIds.insert(requestId)
        cancelLock.unlock()
    }

    private func isCancelled(_ requestId: String) -> Bool {
        cancelLock.lock()
        let cancelled = cancelledRequestIds.contains(requestId)
        cancelLock.unlock()
        return cancelled
    }

    private func finishRequest(_ requestId: String) {
        cancelLock.lock()
        activeRequestIds.remove(requestId)
        cancelledRequestIds.remove(requestId)
        cancelLock.unlock()
    }

    func unloadDetectorAsync(completion: @escaping () -> Void) {
        queue.async {
            self.detectorModel = nil
            self.detectorPath = nil
            self.detectorUsingCpuFallback = false
            completion()
        }
    }

    func unloadOcrAsync(completion: @escaping () -> Void) {
        queue.async {
            self.encoderModel = nil
            self.encoderPath = nil
            self.encoderUsingCpuFallback = false
            self.crossProjModel = nil
            self.crossProjPath = nil
            self.crossProjUsingCpuFallback = false
            self.decoderModel = nil
            self.decoderPath = nil
            self.decoderUsingCpuFallback = false
            completion()
        }
    }

    func unloadAllAsync(completion: @escaping () -> Void) {
        queue.async {
            self.detectorModel = nil
            self.detectorPath = nil
            self.detectorUsingCpuFallback = false
            self.encoderModel = nil
            self.encoderPath = nil
            self.encoderUsingCpuFallback = false
            self.crossProjModel = nil
            self.crossProjPath = nil
            self.crossProjUsingCpuFallback = false
            self.decoderModel = nil
            self.decoderPath = nil
            self.decoderUsingCpuFallback = false
            self.cancelLock.lock()
            self.cancelledRequestIds.removeAll()
            self.cancelLock.unlock()
            completion()
        }
    }

    @available(iOS 16.0, *)
    func loadDetectorAsync(modelDir: String, completion: @escaping (Result<Any?, Error>) -> Void) {
        queue.async {
            do {
                try autoreleasepool {
                    _ = try self.ensureDetectorLoaded(modelDir: modelDir, forceCpuOnly: false)
                }
                completion(.success(nil))
            } catch {
                completion(.failure(error))
            }
        }
    }

    @available(iOS 16.0, *)
    func runDetectorAsync(
        modelDir: String,
        imagesData: Data,
        completion: @escaping (Result<Any?, Error>) -> Void
    ) {
        queue.async {
            do {
                let output = try autoreleasepool { () -> [String: Any] in
                    let expectedBytes = Self.detectorInputCount * MemoryLayout<Float>.size
                    guard imagesData.count == expectedBytes else {
                        throw ErosCoreMlError.invalidShape(
                            "Expected \(expectedBytes) bytes for detector images, got \(imagesData.count)"
                        )
                    }
                    let inputArray = try MLMultiArray(shape: [1, 3, 640, 640], dataType: .float32)
                    Self.writeFloat32Data(imagesData, count: Self.detectorInputCount, to: inputArray)
                    let provider = try MLDictionaryFeatureProvider(dictionary: [
                        "images": MLFeatureValue(multiArray: inputArray)
                    ])
                    let pred: MLFeatureProvider
                    do {
                        let model = try self.ensureDetectorLoaded(modelDir: modelDir, forceCpuOnly: false)
                        pred = try model.prediction(from: provider)
                    } catch {
                        if !self.detectorUsingCpuFallback {
                            let fallbackModel = try self.ensureDetectorLoaded(modelDir: modelDir, forceCpuOnly: true)
                            pred = try fallbackModel.prediction(from: provider)
                        } else {
                            throw error
                        }
                    }

                    guard let normBoxesArr = pred.featureValue(for: "norm_boxes")?.multiArrayValue else {
                        throw ErosCoreMlError.missingOutput("norm_boxes")
                    }
                    guard let probsArr = pred.featureValue(for: "probs")?.multiArrayValue else {
                        throw ErosCoreMlError.missingOutput("probs")
                    }

                    let normBoxes = try Self.readFloat32(from: normBoxesArr, expectedCount: Self.detectorBoxesCount)
                    let probs = try Self.readFloat32(from: probsArr, expectedCount: Self.detectorProbsCount)

                    let normBoxesData = normBoxes.withUnsafeBufferPointer { Data(buffer: $0) }
                    let probsData = probs.withUnsafeBufferPointer { Data(buffer: $0) }
                    return [
                        "normBoxes": FlutterStandardTypedData(float32: normBoxesData),
                        "probs": FlutterStandardTypedData(float32: probsData),
                    ]
                }
                completion(.success(output))
            } catch {
                completion(.failure(error))
            }
        }
    }

    @available(iOS 16.0, *)
    func loadOcrAsync(
        encoderDir: String,
        crossProjDir: String,
        decoderDir: String,
        completion: @escaping (Result<Any?, Error>) -> Void
    ) {
        queue.async {
            do {
                try autoreleasepool {
                    _ = try self.ensureEncoderLoaded(modelDir: encoderDir, forceCpuOnly: false)
                    _ = try self.ensureCrossProjLoaded(modelDir: crossProjDir, forceCpuOnly: false)
                    _ = try self.ensureDecoderLoaded(modelDir: decoderDir, forceCpuOnly: false)
                }
                completion(.success(nil))
            } catch {
                completion(.failure(error))
            }
        }
    }

    @available(iOS 16.0, *)
    func runOcrAsync(
        requestId: String,
        encoderDir: String,
        crossProjDir: String,
        decoderDir: String,
        pixelValuesData: Data,
        maxTokens: Int,
        bosId: Int,
        eosId: Int,
        noRepeatNgram: Int,
        completion: @escaping (Result<Any?, Error>) -> Void
    ) {
        beginRequest(requestId)
        queue.async {
            defer { self.finishRequest(requestId) }
            do {
                if self.isCancelled(requestId) {
                    completion(.success(Self.cancelledOcrResult(steps: 0)))
                    return
                }
                let expectedBytes = Self.ocrInputCount * MemoryLayout<Float>.size
                guard pixelValuesData.count == expectedBytes else {
                    throw ErosCoreMlError.invalidShape(
                        "Expected \(expectedBytes) bytes for OCR pixel_values, got \(pixelValuesData.count)"
                    )
                }

                // 1. Encoder forward pass
                let encoderHidden: MLMultiArray = try autoreleasepool {
                    let pixelArray = try MLMultiArray(shape: [1, 3, 224, 224], dataType: .float32)
                    Self.writeFloat32Data(pixelValuesData, count: Self.ocrInputCount, to: pixelArray)
                    let encProvider = try MLDictionaryFeatureProvider(dictionary: [
                        "pixel_values": MLFeatureValue(multiArray: pixelArray)
                    ])
                    let encOut: MLFeatureProvider
                    do {
                        let enc = try self.ensureEncoderLoaded(modelDir: encoderDir, forceCpuOnly: false)
                        encOut = try enc.prediction(from: encProvider)
                    } catch {
                        if !self.encoderUsingCpuFallback {
                            let enc = try self.ensureEncoderLoaded(modelDir: encoderDir, forceCpuOnly: true)
                            encOut = try enc.prediction(from: encProvider)
                        } else {
                            throw error
                        }
                    }
                    guard let hidden = encOut.featureValue(for: "last_hidden_state")?.multiArrayValue else {
                        throw ErosCoreMlError.missingOutput("last_hidden_state")
                    }
                    return hidden
                }

                if self.isCancelled(requestId) {
                    completion(.success(Self.cancelledOcrResult(steps: 0)))
                    return
                }

                // 2. Cross-attention projection pass (runs once per crop)
                let (crossK0, crossV0, crossK1, crossV1): (MLMultiArray, MLMultiArray, MLMultiArray, MLMultiArray) = try autoreleasepool {
                    let projProvider = try MLDictionaryFeatureProvider(dictionary: [
                        "encoder_hidden_states": MLFeatureValue(multiArray: encoderHidden)
                    ])
                    let projOut: MLFeatureProvider
                    do {
                        let proj = try self.ensureCrossProjLoaded(modelDir: crossProjDir, forceCpuOnly: false)
                        projOut = try proj.prediction(from: projProvider)
                    } catch {
                        if !self.crossProjUsingCpuFallback {
                            let proj = try self.ensureCrossProjLoaded(modelDir: crossProjDir, forceCpuOnly: true)
                            projOut = try proj.prediction(from: projProvider)
                        } else {
                            throw error
                        }
                    }
                    guard let ck0 = projOut.featureValue(for: "cross_k0")?.multiArrayValue,
                          let cv0 = projOut.featureValue(for: "cross_v0")?.multiArrayValue,
                          let ck1 = projOut.featureValue(for: "cross_k1")?.multiArrayValue,
                          let cv1 = projOut.featureValue(for: "cross_v1")?.multiArrayValue else {
                        throw ErosCoreMlError.missingOutput("cross_k0/v0/k1/v1")
                    }
                    return (ck0, cv0, ck1, cv1)
                }

                if self.isCancelled(requestId) {
                    completion(.success(Self.cancelledOcrResult(steps: 0)))
                    return
                }

                // 3. Autoregressive KV-cache decoding loop (strictly inside Swift)
                let effectiveMaxTokens = max(1, min(maxTokens, Self.ocrMaxSeqLen))
                var pastK0 = try Self.makeZeroFloat32Array(shape: [1, 12, 128, 64])
                var pastV0 = try Self.makeZeroFloat32Array(shape: [1, 12, 128, 64])
                var pastK1 = try Self.makeZeroFloat32Array(shape: [1, 12, 128, 64])
                var pastV1 = try Self.makeZeroFloat32Array(shape: [1, 12, 128, 64])

                let inputIdsArr = try MLMultiArray(shape: [1, 1], dataType: .int32)
                let positionIdsArr = try MLMultiArray(shape: [1, 1], dataType: .int32)
                let selfAttnMaskArr = try MLMultiArray(shape: [1, 1, 1, 128], dataType: .float32)
                let writeMaskArr = try Self.makeZeroFloat32Array(shape: [1, 1, 128, 1])

                // Initialize self_attn_mask to -1e4; each step unlocks index `step` to 0.0.
                let negMask = [Float](repeating: -1e4, count: Self.ocrMaxSeqLen)
                negMask.withUnsafeBufferPointer { buf in
                    guard let ptr = buf.baseAddress else { return }
                    Self.writeFloat32(ptr, count: Self.ocrMaxSeqLen, to: selfAttnMaskArr)
                }

                var tokenIds: [Int32] = [Int32(bosId)]
                tokenIds.reserveCapacity(effectiveMaxTokens + 1)
                var logitsBuffer: [Float] = []
                var decoderSteps = 0
                var probSum = 0.0
                var generatedCount = 0

                for step in 0..<effectiveMaxTokens {
                    if self.isCancelled(requestId) {
                        completion(.success(Self.cancelledOcrResult(steps: decoderSteps)))
                        return
                    }

                    let stepResult: (nextToken: Int, prob: Double, pk0: MLMultiArray, pv0: MLMultiArray, pk1: MLMultiArray, pv1: MLMultiArray) = try autoreleasepool {
                        Self.setInt32Value(tokenIds.last ?? Int32(bosId), atLinearIndex: 0, in: inputIdsArr)
                        Self.setInt32Value(Int32(step), atLinearIndex: 0, in: positionIdsArr)
                        Self.setFloat32Value(0.0, atFlatIndex: step, in: selfAttnMaskArr)
                        if step > 0 {
                            Self.setFloat32Value(0.0, atFlatIndex: step - 1, in: writeMaskArr)
                        }
                        Self.setFloat32Value(1.0, atFlatIndex: step, in: writeMaskArr)

                        let decProvider = try MLDictionaryFeatureProvider(dictionary: [
                            "input_ids": MLFeatureValue(multiArray: inputIdsArr),
                            "position_ids": MLFeatureValue(multiArray: positionIdsArr),
                            "self_attn_mask": MLFeatureValue(multiArray: selfAttnMaskArr),
                            "write_mask": MLFeatureValue(multiArray: writeMaskArr),
                            "cross_k0": MLFeatureValue(multiArray: crossK0),
                            "cross_v0": MLFeatureValue(multiArray: crossV0),
                            "cross_k1": MLFeatureValue(multiArray: crossK1),
                            "cross_v1": MLFeatureValue(multiArray: crossV1),
                            "past_k0": MLFeatureValue(multiArray: pastK0),
                            "past_v0": MLFeatureValue(multiArray: pastV0),
                            "past_k1": MLFeatureValue(multiArray: pastK1),
                            "past_v1": MLFeatureValue(multiArray: pastV1),
                        ])

                        let decOut: MLFeatureProvider
                        do {
                            let dec = try self.ensureDecoderLoaded(modelDir: decoderDir, forceCpuOnly: false)
                            decOut = try dec.prediction(from: decProvider)
                        } catch {
                            if !self.decoderUsingCpuFallback {
                                let dec = try self.ensureDecoderLoaded(modelDir: decoderDir, forceCpuOnly: true)
                                decOut = try dec.prediction(from: decProvider)
                            } else {
                                throw error
                            }
                        }

                        guard let logitsArr = decOut.featureValue(for: "logits")?.multiArrayValue,
                              let nk0 = decOut.featureValue(for: "present_k0")?.multiArrayValue,
                              let nv0 = decOut.featureValue(for: "present_v0")?.multiArrayValue,
                              let nk1 = decOut.featureValue(for: "present_k1")?.multiArrayValue,
                              let nv1 = decOut.featureValue(for: "present_v1")?.multiArrayValue else {
                            throw ErosCoreMlError.missingOutput("logits/present_kv")
                        }

                        let vocabSize = logitsArr.shape.last?.intValue ?? 0
                        guard vocabSize > 0 else {
                            throw ErosCoreMlError.invalidShape("Invalid decoder logits shape: \(logitsArr.shape)")
                        }
                        if logitsBuffer.count != vocabSize {
                            logitsBuffer = [Float](repeating: 0, count: vocabSize)
                        }
                        try Self.readLastAxisFloat32(from: logitsArr, count: vocabSize, into: &logitsBuffer)

                        // Select next token skipping no-repeat n-grams while computing softmax
                        // confidence strictly over the raw, unmasked logits.
                        let selection = Self.selectNextToken(
                            logits: logitsBuffer,
                            tokenIds: tokenIds,
                            noRepeatNgram: noRepeatNgram
                        )
                        return (selection.tokenId, selection.prob, nk0, nv0, nk1, nv1)
                    }

                    pastK0 = stepResult.pk0
                    pastV0 = stepResult.pv0
                    pastK1 = stepResult.pk1
                    pastV1 = stepResult.pv1
                    decoderSteps += 1

                    if stepResult.nextToken == eosId {
                        break
                    }
                    tokenIds.append(Int32(stepResult.nextToken))
                    probSum += stepResult.prob
                    generatedCount += 1
                }

                let tokenData = tokenIds.withUnsafeBufferPointer { Data(buffer: $0) }
                let confidence = generatedCount > 0 ? (probSum / Double(generatedCount)) : 0.0
                completion(.success([
                    "tokenIds": FlutterStandardTypedData(int32: tokenData),
                    "decoderSteps": decoderSteps,
                    "confidence": confidence,
                    "cancelled": false,
                ]))
            } catch {
                completion(.failure(error))
            }
        }
    }

    private static func cancelledOcrResult(steps: Int) -> [String: Any] {
        [
            "tokenIds": FlutterStandardTypedData(int32: Data()),
            "decoderSteps": steps,
            "confidence": 0.0,
            "cancelled": true,
        ]
    }

    /// Selects the highest-logit non-banned token while computing its softmax
    /// probability against the original, unmasked `logits` (matching `ocr_manga_ocr.dart`).
    static func selectNextToken(
        logits: [Float],
        tokenIds: [Int32],
        noRepeatNgram: Int
    ) -> (tokenId: Int, prob: Double) {
        let vocabSize = logits.count
        guard vocabSize > 0 else { return (0, 0.0) }

        var banned: Set<Int> = []
        if noRepeatNgram > 1 && tokenIds.count >= noRepeatNgram {
            let prefixLen = noRepeatNgram - 1
            let currentStart = tokenIds.count - prefixLen
            let searchLimit = tokenIds.count - noRepeatNgram
            for i in 0...searchLimit {
                var matches = true
                for j in 0..<prefixLen {
                    if tokenIds[i + j] != tokenIds[currentStart + j] {
                        matches = false
                        break
                    }
                }
                if matches {
                    let bannedId = Int(tokenIds[i + prefixLen])
                    if bannedId >= 0 && bannedId < vocabSize {
                        banned.insert(bannedId)
                    }
                }
            }
        }

        var rawBestIdx = 0
        var rawMaxLogit = -Float.greatestFiniteMagnitude
        var allowedBestIdx = -1
        var allowedMaxLogit = -Float.greatestFiniteMagnitude

        for i in 0..<vocabSize {
            let val = logits[i]
            if val > rawMaxLogit {
                rawMaxLogit = val
                rawBestIdx = i
            }
            if !banned.contains(i) && val > allowedMaxLogit {
                allowedMaxLogit = val
                allowedBestIdx = i
            }
        }

        let chosenIdx = allowedBestIdx >= 0 ? allowedBestIdx : rawBestIdx
        var expSum = 0.0
        for i in 0..<vocabSize {
            expSum += exp(Double(logits[i] - rawMaxLogit))
        }
        let prob = expSum > 0.0
            ? (exp(Double(logits[chosenIdx] - rawMaxLogit)) / expSum)
            : 0.0
        return (chosenIdx, prob)
    }

    // MARK: - Model Loading & ComputeUnit Routing

    private static func validateCompiledBundle(at modelDir: String) throws -> URL {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: modelDir, isDirectory: &isDir),
              isDir.boolValue else {
            throw ErosCoreMlError.modelNotFound(modelDir)
        }
        let coremlDataPath = (modelDir as NSString).appendingPathComponent("coremldata.bin")
        var dataIsDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: coremlDataPath, isDirectory: &dataIsDir),
              !dataIsDir.boolValue else {
            throw ErosCoreMlError.modelNotFound(modelDir)
        }
        return URL(fileURLWithPath: modelDir, isDirectory: true)
    }

    @available(iOS 16.0, *)
    private static func loadCompiledModel(
        at modelDir: String,
        preferredUnits: MLComputeUnits,
        forceCpuOnly: Bool
    ) throws -> (model: MLModel, usedCpuFallback: Bool) {
        let url = try validateCompiledBundle(at: modelDir)
        if !forceCpuOnly {
            let config = MLModelConfiguration()
            config.computeUnits = preferredUnits
            do {
                let model = try MLModel(contentsOf: url, configuration: config)
                return (model, false)
            } catch {
                // One-time automatic fallback to CPU-only if preferred units fail.
            }
        }
        let cpuConfig = MLModelConfiguration()
        cpuConfig.computeUnits = .cpuOnly
        let model = try MLModel(contentsOf: url, configuration: cpuConfig)
        return (model, true)
    }

    @available(iOS 16.0, *)
    private func ensureDetectorLoaded(modelDir: String, forceCpuOnly: Bool) throws -> MLModel {
        if !forceCpuOnly, let cached = detectorModel, detectorPath == modelDir {
            return cached
        }
        if forceCpuOnly, let cached = detectorModel, detectorPath == modelDir, detectorUsingCpuFallback {
            return cached
        }
        // Detector MUST use .cpuAndGPU (never .all, which triggers CoreML -5 on iOS).
        let loaded = try Self.loadCompiledModel(
            at: modelDir,
            preferredUnits: .cpuAndGPU,
            forceCpuOnly: forceCpuOnly
        )
        detectorModel = loaded.model
        detectorPath = modelDir
        detectorUsingCpuFallback = loaded.usedCpuFallback
        return loaded.model
    }

    @available(iOS 16.0, *)
    private func ensureEncoderLoaded(modelDir: String, forceCpuOnly: Bool) throws -> MLModel {
        if !forceCpuOnly, let cached = encoderModel, encoderPath == modelDir {
            return cached
        }
        if forceCpuOnly, let cached = encoderModel, encoderPath == modelDir, encoderUsingCpuFallback {
            return cached
        }
        let loaded = try Self.loadCompiledModel(
            at: modelDir,
            preferredUnits: .cpuAndNeuralEngine,
            forceCpuOnly: forceCpuOnly
        )
        encoderModel = loaded.model
        encoderPath = modelDir
        encoderUsingCpuFallback = loaded.usedCpuFallback
        return loaded.model
    }

    @available(iOS 16.0, *)
    private func ensureCrossProjLoaded(modelDir: String, forceCpuOnly: Bool) throws -> MLModel {
        if !forceCpuOnly, let cached = crossProjModel, crossProjPath == modelDir {
            return cached
        }
        if forceCpuOnly, let cached = crossProjModel, crossProjPath == modelDir, crossProjUsingCpuFallback {
            return cached
        }
        let loaded = try Self.loadCompiledModel(
            at: modelDir,
            preferredUnits: .cpuAndNeuralEngine,
            forceCpuOnly: forceCpuOnly
        )
        crossProjModel = loaded.model
        crossProjPath = modelDir
        crossProjUsingCpuFallback = loaded.usedCpuFallback
        return loaded.model
    }

    @available(iOS 16.0, *)
    private func ensureDecoderLoaded(modelDir: String, forceCpuOnly: Bool) throws -> MLModel {
        if !forceCpuOnly, let cached = decoderModel, decoderPath == modelDir {
            return cached
        }
        if forceCpuOnly, let cached = decoderModel, decoderPath == modelDir, decoderUsingCpuFallback {
            return cached
        }
        // Decoder MUST use .cpuAndNeuralEngine (never .all).
        let loaded = try Self.loadCompiledModel(
            at: modelDir,
            preferredUnits: .cpuAndNeuralEngine,
            forceCpuOnly: forceCpuOnly
        )
        decoderModel = loaded.model
        decoderPath = modelDir
        decoderUsingCpuFallback = loaded.usedCpuFallback
        return loaded.model
    }

    // MARK: - Stride-Safe MLMultiArray Utilities

    private static func isContiguous(_ array: MLMultiArray) -> Bool {
        let shape = array.shape.map { $0.intValue }
        let strides = array.strides.map { $0.intValue }
        guard shape.count == strides.count else { return false }
        var expectedStride = 1
        for dim in stride(from: shape.count - 1, through: 0, by: -1) {
            if shape[dim] > 1 && strides[dim] != expectedStride {
                return false
            }
            expectedStride *= max(1, shape[dim])
        }
        return true
    }

    private static func flatOffset(for linearIndex: Int, shape: [Int], strides: [Int]) -> Int {
        var remaining = linearIndex
        var offset = 0
        for dim in stride(from: shape.count - 1, through: 0, by: -1) {
            let dimSize = max(1, shape[dim])
            let coord = remaining % dimSize
            remaining /= dimSize
            offset += coord * strides[dim]
        }
        return offset
    }

    private static func makeZeroFloat32Array(shape: [NSNumber]) throws -> MLMultiArray {
        let arr = try MLMultiArray(shape: shape, dataType: .float32)
        if isContiguous(arr) {
            memset(arr.dataPointer, 0, arr.count * MemoryLayout<Float>.size)
        } else {
            let dims = arr.shape.map { $0.intValue }
            let strides = arr.strides.map { $0.intValue }
            let ptr = arr.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<arr.count {
                ptr[flatOffset(for: i, shape: dims, strides: strides)] = 0.0
            }
        }
        return arr
    }

    private static func writeFloat32Data(_ data: Data, count: Int, to array: MLMultiArray) {
        let byteCount = count * MemoryLayout<Float>.size
        guard data.count >= byteCount else { return }
        data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            if array.dataType == .float32 && isContiguous(array) {
                memcpy(array.dataPointer, base, byteCount)
                return
            }
            let dims = array.shape.map { $0.intValue }
            let strides = array.strides.map { $0.intValue }
            if array.dataType == .float32 {
                let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
                for i in 0..<count {
                    let val = rawBuffer.loadUnaligned(
                        fromByteOffset: i * MemoryLayout<Float>.size,
                        as: Float.self
                    )
                    ptr[flatOffset(for: i, shape: dims, strides: strides)] = val
                }
                return
            }
            for i in 0..<count {
                let val = rawBuffer.loadUnaligned(
                    fromByteOffset: i * MemoryLayout<Float>.size,
                    as: Float.self
                )
                array[flatOffset(for: i, shape: dims, strides: strides)] = NSNumber(value: val)
            }
        }
    }

    private static func writeFloat32(_ src: UnsafePointer<Float>, count: Int, to array: MLMultiArray) {
        if array.dataType == .float32 && isContiguous(array) {
            memcpy(array.dataPointer, src, count * MemoryLayout<Float>.size)
            return
        }
        let dims = array.shape.map { $0.intValue }
        let strides = array.strides.map { $0.intValue }
        if array.dataType == .float32 {
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<count {
                ptr[flatOffset(for: i, shape: dims, strides: strides)] = src[i]
            }
            return
        }
        for i in 0..<count {
            array[flatOffset(for: i, shape: dims, strides: strides)] = NSNumber(value: src[i])
        }
    }

    private static func setFloat32Value(_ value: Float, atFlatIndex index: Int, in array: MLMultiArray) {
        let offset: Int
        if isContiguous(array) {
            offset = index
        } else {
            let dims = array.shape.map { $0.intValue }
            let strides = array.strides.map { $0.intValue }
            offset = flatOffset(for: index, shape: dims, strides: strides)
        }
        if array.dataType == .float32 {
            array.dataPointer.assumingMemoryBound(to: Float.self)[offset] = value
        } else {
            array[offset] = NSNumber(value: value)
        }
    }

    private static func setInt32Value(_ value: Int32, atLinearIndex index: Int, in array: MLMultiArray) {
        let offset: Int
        if isContiguous(array) {
            offset = index
        } else {
            let dims = array.shape.map { $0.intValue }
            let strides = array.strides.map { $0.intValue }
            offset = flatOffset(for: index, shape: dims, strides: strides)
        }
        if array.dataType == .int32 {
            array.dataPointer.assumingMemoryBound(to: Int32.self)[offset] = value
        } else {
            array[offset] = NSNumber(value: value)
        }
    }

    private static func readFloat32(from array: MLMultiArray, expectedCount: Int) throws -> [Float] {
        guard array.count == expectedCount else {
            throw ErosCoreMlError.invalidShape(
                "Unexpected MLMultiArray element count: expected \(expectedCount), got \(array.count)"
            )
        }
        var out = [Float](repeating: 0, count: expectedCount)
        if array.dataType == .float32 && isContiguous(array) {
            out.withUnsafeMutableBytes { dst in
                guard let base = dst.baseAddress else { return }
                memcpy(base, array.dataPointer, expectedCount * MemoryLayout<Float>.size)
            }
            return out
        }
        let dims = array.shape.map { $0.intValue }
        let strides = array.strides.map { $0.intValue }
        switch array.dataType {
        case .float32:
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<expectedCount {
                out[i] = ptr[flatOffset(for: i, shape: dims, strides: strides)]
            }
        case .float16:
            #if arch(arm64)
            let ptr = array.dataPointer.assumingMemoryBound(to: Float16.self)
            for i in 0..<expectedCount {
                out[i] = Float(ptr[flatOffset(for: i, shape: dims, strides: strides)])
            }
            #else
            for i in 0..<expectedCount {
                out[i] = array[flatOffset(for: i, shape: dims, strides: strides)].floatValue
            }
            #endif
        default:
            for i in 0..<expectedCount {
                out[i] = array[flatOffset(for: i, shape: dims, strides: strides)].floatValue
            }
        }
        return out
    }

    private static func readLastAxisFloat32(
        from array: MLMultiArray,
        count: Int,
        into buffer: inout [Float]
    ) throws {
        guard array.count >= count, let lastStride = array.strides.last?.intValue else {
            throw ErosCoreMlError.invalidShape("Invalid last-axis MLMultiArray shape: \(array.shape)")
        }
        if array.dataType == .float32 && lastStride == 1 {
            buffer.withUnsafeMutableBytes { dst in
                guard let base = dst.baseAddress else { return }
                memcpy(base, array.dataPointer, count * MemoryLayout<Float>.size)
            }
            return
        }
        switch array.dataType {
        case .float32:
            let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<count {
                buffer[i] = ptr[i * lastStride]
            }
        case .float16:
            #if arch(arm64)
            let ptr = array.dataPointer.assumingMemoryBound(to: Float16.self)
            for i in 0..<count {
                buffer[i] = Float(ptr[i * lastStride])
            }
            #else
            for i in 0..<count {
                buffer[i] = array[i * lastStride].floatValue
            }
            #endif
        default:
            for i in 0..<count {
                buffer[i] = array[i * lastStride].floatValue
            }
        }
    }
}
