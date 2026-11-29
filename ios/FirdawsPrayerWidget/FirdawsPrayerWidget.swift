import SwiftUI
import WidgetKit

private enum PrayerWidgetStorage {
  static let appGroup = "group.com.islamic.app.islamicPrayerApp"
  static let payloadKey = "firdawsPrayerWidgetPayload"
  static let maximumAge: TimeInterval = 24 * 60 * 60

  static func readEntry(at now: Date) -> PrayerWidgetEntry {
    guard
      let defaults = UserDefaults(suiteName: appGroup),
      let data = defaults.data(forKey: payloadKey),
      let raw = try? JSONSerialization.jsonObject(with: data),
      let payload = raw as? [String: Any],
      (payload["version"] as? Int) == 1,
      let name = payload["prayerName"] as? String,
      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      let timeMillis = payload["prayerTimeMillis"] as? NSNumber,
      let updatedMillis = payload["updatedAtMillis"] as? NSNumber,
      let label = payload["prayerTimeLabel"] as? String
    else {
      return .unavailable(at: now)
    }

    let prayerDate = Date(timeIntervalSince1970: timeMillis.doubleValue / 1000)
    let updatedAt = Date(timeIntervalSince1970: updatedMillis.doubleValue / 1000)
    let age = now.timeIntervalSince(updatedAt)
    guard
      age >= 0,
      age <= maximumAge,
      prayerDate > now,
      !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      return .unavailable(at: now)
    }

    let city = (payload["cityName"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return PrayerWidgetEntry(
      date: now,
      isUnavailable: false,
      prayerName: name,
      prayerDate: prayerDate,
      prayerTimeLabel: label,
      cityName: (city?.isEmpty == false) ? city : nil,
      unavailableAt: min(prayerDate.addingTimeInterval(1), updatedAt.addingTimeInterval(maximumAge))
    )
  }
}

private struct PrayerWidgetEntry: TimelineEntry {
  let date: Date
  let isUnavailable: Bool
  let prayerName: String?
  let prayerDate: Date?
  let prayerTimeLabel: String?
  let cityName: String?
  let unavailableAt: Date?

  static func unavailable(at date: Date) -> PrayerWidgetEntry {
    PrayerWidgetEntry(
      date: date,
      isUnavailable: true,
      prayerName: nil,
      prayerDate: nil,
      prayerTimeLabel: nil,
      cityName: nil,
      unavailableAt: nil
    )
  }
}

private struct PrayerWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> PrayerWidgetEntry {
    PrayerWidgetEntry(
      date: Date(),
      isUnavailable: false,
      prayerName: "المغرب",
      prayerDate: Date().addingTimeInterval(60 * 60),
      prayerTimeLabel: "٦:٣٠ م",
      cityName: nil,
      unavailableAt: nil
    )
  }

  func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
    completion(PrayerWidgetStorage.readEntry(at: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
    let now = Date()
    let entry = PrayerWidgetStorage.readEntry(at: now)
    var entries = [entry]
    if let unavailableAt = entry.unavailableAt, unavailableAt > now {
      entries.append(.unavailable(at: unavailableAt))
    }
    completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(6 * 60 * 60))))
  }
}

private struct PrayerWidgetView: View {
  let entry: PrayerWidgetEntry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    ZStack {
      LinearGradient(
        colors: [Color(red: 0.04, green: 0.25, blue: 0.22), Color(red: 0.02, green: 0.14, blue: 0.17)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      if family == .systemMedium {
        mediumContent
      } else {
        smallContent
      }
    }
    .foregroundColor(.white)
    .environment(\.locale, Locale(identifier: "ar"))
    .environment(\.layoutDirection, .rightToLeft)
  }

  private var header: some View {
    HStack(spacing: 5) {
      Image(systemName: "moon.stars.fill")
        .font(.caption2)
        .foregroundColor(Color(red: 0.77, green: 0.83, blue: 0.48))
      Text("مواقيت الصلاة")
        .font(.caption.weight(.semibold))
        .lineLimit(1)
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder
  private var smallContent: some View {
    VStack(alignment: .leading, spacing: 7) {
      header
      Spacer(minLength: 0)
      if entry.isUnavailable {
        unavailableMessage
      } else {
        Text("الصلاة القادمة")
          .font(.caption2)
          .foregroundColor(.white.opacity(0.75))
        Text(entry.prayerName ?? "")
          .font(.title3.weight(.bold))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
        Text(entry.prayerTimeLabel ?? "")
          .font(.subheadline.weight(.medium))
        countdown
      }
      if let cityName = entry.cityName, !entry.isUnavailable {
        Text(cityName)
          .font(.caption2)
          .foregroundColor(.white.opacity(0.7))
          .lineLimit(1)
      }
    }
    .padding(14)
  }

  @ViewBuilder
  private var mediumContent: some View {
    VStack(alignment: .leading, spacing: 10) {
      header
      Spacer(minLength: 0)
      if entry.isUnavailable {
        unavailableMessage
      } else {
        HStack(alignment: .center, spacing: 12) {
          VStack(alignment: .leading, spacing: 6) {
            Text("الصلاة القادمة")
              .font(.caption)
              .foregroundColor(.white.opacity(0.75))
            Text(entry.prayerName ?? "")
              .font(.title2.weight(.bold))
              .lineLimit(1)
              .minimumScaleFactor(0.75)
            Text(entry.prayerTimeLabel ?? "")
              .font(.subheadline.weight(.medium))
          }
          Spacer(minLength: 2)
          VStack(spacing: 5) {
            Text("متبقٍ")
              .font(.caption2)
              .foregroundColor(.white.opacity(0.75))
            countdown
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        }
        if let cityName = entry.cityName {
          Text(cityName)
            .font(.caption2)
            .foregroundColor(.white.opacity(0.7))
            .lineLimit(1)
        }
      }
    }
    .padding(16)
  }

  private var countdown: some View {
    Group {
      if let prayerDate = entry.prayerDate {
        Text(prayerDate, style: .timer)
          .font(.system(.headline, design: .rounded).weight(.semibold))
          .monospacedDigit()
          .foregroundColor(Color(red: 0.82, green: 0.9, blue: 0.57))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
    }
  }

  private var unavailableMessage: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("المواقيت غير متاحة حاليًا")
        .font(.headline.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
      Text("افتح التطبيق لتحديث مواقيت الصلاة")
        .font(.caption)
        .foregroundColor(.white.opacity(0.75))
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

@main
struct FirdawsPrayerWidget: Widget {
  let kind = "FirdawsPrayerWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: PrayerWidgetProvider()) { entry in
      PrayerWidgetView(entry: entry)
    }
    .configurationDisplayName("مواقيت الصلاة")
    .description("الصلاة القادمة ووقتها والعد التنازلي")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
