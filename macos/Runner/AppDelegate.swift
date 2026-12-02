import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  weak var sparkleUpdateChannel: SparkleUpdateChannel?

  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if sparkleUpdateChannel?.installDeferredUpdateForTermination() == true {
      // Sparkle must receive its retained choice before its installer sends
      // the termination request that hands off the staged update.
      return .terminateCancel
    }
    return super.applicationShouldTerminate(sender)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
