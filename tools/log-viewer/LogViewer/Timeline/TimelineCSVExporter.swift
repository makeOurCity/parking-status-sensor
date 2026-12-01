import Foundation

/// 満空タイムライン（#132）で取得した受信データを CSV に書き出す。
///
/// 1 行 = Lambda が受け取った 1 件（集計前の生データ）。先頭の 4 列は固定で、
/// 続けて受信した JSON の全項目を 1 項目 1 列で並べる（入れ子は `raw.red` のようにドットでつなぐ）。
/// 列は期間内に現れた項目の和集合で、名前順。その行に無い項目は空欄。
///
/// Foundation だけに依存する（XCTest で試験するため）。
enum TimelineCSVExporter {
    static let fixedHeader = ["受信時刻(JST)", "deviceId", "駐車場名", "状態"]
    /// JSON として読めなかった受信の本文を入れる列（読めた行は空欄）。
    static let unparsedColumn = "受信データ(解析不可)"

    /// Excel（日本語環境）で開いたときに文字化けしないよう、UTF-8 の BOM を付ける。
    static let byteOrderMark = "\u{FEFF}"

    /// 書き出す受信を選ぶ: `deviceIds` の機体で、`[from, through]` に受信したもの。
    /// 並びは機体（deviceId の名前順）→ 受信時刻順。
    static func events(_ events: [ReceivedEvent], deviceIds: Set<String>, from: Date, through: Date) -> [ReceivedEvent] {
        events
            .filter { deviceIds.contains($0.deviceId) && $0.receivedAt >= from && $0.receivedAt <= through }
            .sorted { ($0.deviceId, $0.receivedAt) < ($1.deviceId, $1.receivedAt) }
    }

    /// CSV の本文。改行は CRLF（RFC 4180）。先頭に BOM を付ける。
    /// - Parameters:
    ///   - events: 書き出す受信（並び順のまま書く）。
    ///   - names: `deviceId` → 駐車場名。未登録は空欄。
    static func csv(events: [ReceivedEvent], names: [String: String]) -> String {
        let flattened = events.map { event -> [String: String]? in
            event.payload.flatMap(flatten(json:))
        }
        // deviceId は固定列にあるので、JSON 側からは出さない。
        var keys = Set<String>()
        for fields in flattened { fields.map { keys.formUnion($0.keys) } }
        keys.remove("deviceId")
        let payloadColumns = keys.sorted()
        let hasUnparsed = zip(events, flattened).contains { $0.payload != nil && $1 == nil }

        var header = fixedHeader + payloadColumns
        if hasUnparsed { header.append(unparsedColumn) }
        var lines = [header.map(escape).joined(separator: ",")]

        for (event, fields) in zip(events, flattened) {
            var row = [
                receivedAtFormatter.string(from: event.receivedAt),
                event.deviceId,
                names[event.deviceId] ?? "",
                event.status.label,
            ]
            row += payloadColumns.map { fields?[$0] ?? "" }
            if hasUnparsed { row.append(fields == nil ? (event.payload ?? "") : "") }
            lines.append(row.map(escape).joined(separator: ","))
        }
        return byteOrderMark + lines.joined(separator: "\r\n") + "\r\n"
    }

    /// JSON オブジェクトを「ドットでつないだ項目名 → 値の文字列」にする。オブジェクトでなければ nil。
    /// 配列はそのまま JSON の文字列で 1 列に入れる。`null` は空欄。
    static func flatten(json: String) -> [String: String]? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any]
        else { return nil }
        var result: [String: String] = [:]
        func visit(_ value: Any, path: String) {
            switch value {
            case let dict as [String: Any]:
                for (key, child) in dict { visit(child, path: path.isEmpty ? key : "\(path).\(key)") }
            case let array as [Any]:
                result[path] = (try? JSONSerialization.data(withJSONObject: array, options: [.sortedKeys, .withoutEscapingSlashes]))
                    .flatMap { String(data: $0, encoding: .utf8) } ?? ""
            case is NSNull:
                result[path] = ""
            case let number as NSNumber:
                // JSON の true/false も NSNumber で来るので、型で見分ける。
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    result[path] = number.boolValue ? "true" : "false"
                } else {
                    result[path] = number.stringValue
                }
            case let string as String:
                result[path] = string
            default:
                result[path] = "\(value)"
            }
        }
        visit(object, path: "")
        return result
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

    private static let receivedAtFormatter = makeFormatter("yyyy-MM-dd HH:mm:ss")
    private static let fileStampFormatter = makeFormatter("yyyyMMdd-HHmm")
}
