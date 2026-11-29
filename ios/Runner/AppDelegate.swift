import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let widgetChannelName = "com.islamic.app/firdaws_native"
  private static let appGroup = "group.com.islamic.app.islamicPrayerApp"
  private static let widgetPayloadKey = "firdawsPrayerWidgetPayload"
  private static let widgetKind = "FirdawsPrayerWidget"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: Self.widgetChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "getDeviceTimeZoneId":
        result(TimeZone.current.identifier)
      case "updatePrayerWidget":
        self?.storePrayerWidgetPayload(call.arguments, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func storePrayerWidgetPayload(_ arguments: Any?, result: @escaping FlutterResult) {
    guard
      let arguments = arguments as? [String: Any],
      let version = arguments["version"] as? Int,
      version == 1,
      let prayerName = arguments["prayerName"] as? String,
      !prayerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      let prayerTimeMillis = arguments["prayerTimeMillis"] as? NSNumber,
      let prayerTimeLabel = arguments["prayerTimeLabel"] as? String,
      !prayerTimeLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      let updatedAtMillis = arguments["updatedAtMillis"] as? NSNumber,
      let defaults = UserDefaults(suiteName: Self.appGroup)
    else {
      result(FlutterError(
        code: "invalid_widget_payload",
        message: "Expected a valid version 1 prayer-widget payload.",
        details: nil
      ))
      return
    }

    // Copy only the documented fields: no coordinates or prayer schedule are shared with the widget.
    var payload: [String: Any] = [
      "version": 1,
      "prayerName": prayerName.trimmingCharacters(in: .whitespacesAndNewlines),
      "prayerTimeMillis": prayerTimeMillis,
      "prayerTimeLabel": prayerTimeLabel.trimmingCharacters(in: .whitespacesAndNewlines),
      "updatedAtMillis": updatedAtMillis,
    ]
    if let cityName = arguments["cityName"] as? String {
      let trimmedCity = cityName.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmedCity.isEmpty {
        payload["cityName"] = trimmedCity
      }
    }

    do {
      let data = try JSONSerialization.data(withJSONObject: payload)
      defaults.set(data, forKey: Self.widgetPayloadKey)
      WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
      result(true)
    } catch {
      result(FlutterError(
        code: "widget_payload_encoding_failed",
        message: "Could not save the prayer-widget payload.",
        details: error.localizedDescription
      ))
    }
  }
}
