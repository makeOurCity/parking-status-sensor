import Foundation

/// 満空タイムライン（#132）の集計結果を CSV に書き出す。
///
/// 1 行 = 1 デバイス・1 日の同じ状態が続く区間（画面に描いている区間と同じ）。
/// 0:00 をまたぐ区間は日ごとに分ける（終了 = 翌日 00:00、次の行が同じ状態で 00:00 から始まる）。
/// 設置前・未来のマスは画面と同じく出さない。
///
/// Foundation だけに依存する（XCTest で試験するため）。
enum TimelineCSVExporter {
    static let header = ["deviceId", "駐車場名", "日付", "開始", "終了", "長さ(分)", "状態"]

    /// Excel（日本語環境）で開いたときに文字化けしないよう、UTF-8 の BOM を付ける。
    static let byteOrderMark = "\u{FEFF}"

    /// CSV の本文。改行は CRLF（RFC 4180）。先頭に BOM を付ける。
    /// - Parameters:
    ///   - timelines: 書き出すデバイス（並び順のまま書く）。
    ///   - names: `deviceId` → 駐車場名。未登録は空欄。
    static func csv(timelines: [DeviceTimeline], names: [String: String]) -> String {
        var lines = [header.map(escape).joined(separator: ",")]
        let binSeconds = TimelineAggregator.binMinutes * 60
        for timeline in timelines {
            let name = names[timeline.deviceId] ?? ""
            for day in timeline.days {
                for run in day.runs {
                    let start = Date(timeIntervalSince1970: TimeInterval(day.day.startEpoch + run.startBin * binSeconds))
                    let end = Date(timeIntervalSince1970: TimeInterval(day.day.startEpoch + run.endBin * binSeconds))
                    let fields = [
                        timeline.deviceId,
                        name,
                        dateFormatter.string(from: day.day.startDate),
                        dateTimeFormatter.string(from: start),
                        dateTimeFormatter.string(from: end),
                        String(run.binCount * TimelineAggregator.binMinutes),
                        run.state.label,
                    ]
                    lines.append(fields.map(escape).joined(separator: ","))
                }
            }
        }
        return byteOrderMark + lines.joined(separator: "\r\n") + "\r\n"
    }

    /// 例: `parking-timeline_30d_20261201-1530.csv`（作成時刻は JST）。
    static func fileName(period: TimelinePeriod, createdAt: Date) -> String {
        "parking-timeline_\(period.rawValue)d_\(fileStampFormatter.string(from: createdAt)).csv"
    }

    /// RFC 4180: `,` `"` 改行を含むフィールドは `"` で囲み、`"` は `""` にする。
    static func escape(_ field: String) -> String {
        // "\r\n" は 1 文字（書記素クラスタ）なので、Character でなく Unicode スカラーで調べる。
        guard field.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // 端末のタイムゾーン設定に依存しないよう、固定オフセット +9 時間で書く。
    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: JSTDay.offsetSeconds)
        formatter.dateFormat = format
        return formatter
    }

    private static let dateFormatter = makeFormatter("yyyy-MM-dd")
    private static let dateTimeFormatter = makeFormatter("yyyy-MM-dd HH:mm")
    private static let fileStampFormatter = makeFormatter("yyyyMMdd-HHmm")
}
