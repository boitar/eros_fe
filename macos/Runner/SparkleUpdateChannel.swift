import Cocoa
import FlutterMacOS
import Sparkle

/// Sparkle owns verification, extraction and installation. Flutter owns the prompts.
@MainActor
final class SparkleUpdateChannel: NSObject, SPUUserDriver, SPUUpdaterDelegate {
  private let channel: FlutterMethodChannel
  private lazy var updater = SPUUpdater(hostBundle: .main, applicationBundle: .main,
                                        userDriver: self, delegate: self)
  private var started = false
  private var releaseURL: URL?
  private var tag = ""
  private var version = ""
  private var assets = Set<String>()
  private var requestID = 0
  private var downloadResult: FlutterResult?
  private var installReply: ((SPUUserUpdateChoice) -> Void)?
  private var installDeferredUntilQuit = false
  private var received: UInt64 = 0
  private var expected: UInt64 = 0

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "cn.honjow.fehv/app_update", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, let args = call.arguments as? [String: Any],
            let id = args["requestId"] as? Int, let tag = args["tag"] as? String else {
        result(FlutterError(code: "invalid", message: "Invalid update request", details: nil))
        return
      }
      switch call.method {
      case "download": self.download(args, tag: tag, id: id, result: result)
      case "install": self.install(args, tag: tag, id: id, result: result)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func download(_ args: [String: Any], tag: String, id: Int, result: @escaping FlutterResult) {
    guard let version = args["version"] as? String,
          tag.range(of: #"^[vV][0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9]+)?$"#, options: .regularExpression) != nil,
          tag.dropFirst().split(separator: "+").first.map(String.init) == version,
          let names = args["assets"] as? [String], names.contains("appcast.xml"),
          let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
          Data(base64Encoded: key)?.count == 32 else {
      result(FlutterError(code: "unavailable", message: "This release requires a manual update", details: nil))
      return
    }
    if self.tag == tag, installReply != nil { requestID = id; result(nil); return }
    guard !updater.sessionInProgress else {
      if let cancel = installReply { installReply = nil; cancel(.skip) }
      result(FlutterError(code: "busy", message: "Finish the previous check and retry", details: nil))
      return
    }
    self.tag = tag
    self.version = version
    assets = Set(names)
    requestID = id
    received = 0
    expected = 0
    releaseURL = URL(string: "https://github.com/boitar/eros_fe/releases/download/")!.appendingPathComponent(tag)
    downloadResult = result
    do {
      if !started { try updater.start(); started = true }
      updater.checkForUpdates()
    } catch { fail("unavailable", "Sparkle could not start for this installation") }
  }

  private func install(_ args: [String: Any], tag: String, id: Int, result: FlutterResult) {
    guard self.tag == tag, requestID == id, let reply = installReply else {
      result(FlutterError(code: "not_staged", message: "Download the update again", details: nil)); return
    }
    switch args["restart"] as? String {
    case "now":
      installReply = nil
      installDeferredUntilQuit = false
      result(nil)
      reply(.install)
    case "later":
      installDeferredUntilQuit = true
      result(nil)
    default:
      result(FlutterError(code: "invalid", message: "Unknown restart mode", details: nil))
    }
  }

  func installDeferredUpdateForTermination() -> Bool {
    guard installDeferredUntilQuit, let reply = installReply else { return false }
    installDeferredUntilQuit = false
    installReply = nil
    reply(.install)
    return true
  }

  func feedURLString(for updater: SPUUpdater) -> String? {
    releaseURL?.appendingPathComponent("appcast.xml").absoluteString
  }

  func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState,
                       reply: @escaping (SPUUserUpdateChoice) -> Void) {
    let archivePrefix = "Eros-FE_\(version)+"
    let archives = assets.filter { $0.hasPrefix(archivePrefix) && $0.hasSuffix("-macos.zip") }
    let archive = archives.first
    let expectedBuild = archive.flatMap { name -> String? in
      let buildStart = name.index(name.startIndex, offsetBy: archivePrefix.count)
      let buildEnd = name.index(name.endIndex, offsetBy: -"-macos.zip".count)
      return buildStart < buildEnd ? String(name[buildStart..<buildEnd]) : nil
    }
    let releaseBuild = tag.split(separator: "+").dropFirst().first.map(String.init)
    let wanted = archive.flatMap { releaseURL?.appendingPathComponent($0) }
    guard archives.count == 1, let url = item.fileURL, let wanted,
          url.scheme == wanted.scheme,
          url.host == wanted.host, url.port == wanted.port, url.path == wanted.path,
          url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
          expectedBuild == item.versionString,
          (releaseBuild.map { $0 == item.versionString } ?? true),
          item.displayVersionString == version.components(separatedBy: "-")[0] else {
      fail("unavailable", "The appcast does not match the selected release"); reply(.dismiss); return
    }
    reply(.install)
  }

  private func fail(_ code: String, _ message: String) {
    let result = downloadResult
    downloadResult = nil
    installReply = nil
    installDeferredUntilQuit = false
    result?(FlutterError(code: code, message: message, details: nil))
  }

  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    installReply = reply
    let result = downloadResult
    downloadResult = nil
    result?(nil)
  }

  func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) { expected = length }
  func showDownloadDidReceiveData(ofLength length: UInt64) {
    received += length
    let fraction: Any = expected > 0 ? min(1, Double(received) / Double(expected)) as Any : NSNull()
    channel.invokeMethod("progress", arguments: ["requestId": requestID, "fraction": fraction])
  }
  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    fail("update_failed", error.localizedDescription); acknowledgement()
  }
  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    fail("unavailable", error.localizedDescription); acknowledgement()
  }
  func dismissUpdateInstallation() { fail("cancelled", "The update session ended. Try again.") }
  func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }
  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}
  func showDownloadInitiated(cancellation: @escaping () -> Void) {}
  func showDownloadDidStartExtractingUpdate() {}
  func showExtractionReceivedProgress(_ progress: Double) {}
  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
  func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void) {}
  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
}
