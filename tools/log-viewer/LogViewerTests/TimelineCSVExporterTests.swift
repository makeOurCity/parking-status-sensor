import XCTest
@testable import LogViewer

/// 満空タイムラインの CSV 書き出しの試験。
final class TimelineCSVExporterTests: XCTestCase {
    private func lines(_ csv: String) -> [String] {
        XCTAssertTrue(csv.hasPrefix(TimelineCSVExporter.byteOrderMark))
        XCTAssertTrue(csv.hasSuffix("\r\n"))
        // Swift では "\r\n" が 1 文字（書記素クラスタ）なので、文字数でなく区切りで分ける。
        var parts = String(csv.dropFirst()).components(separatedBy: "\r\n")
        XCTAssertEqual(parts.last, "")
        parts.removeLast()
        return parts
    }

    func testRowsPerRunWithJSTTimes() {
        let timeline = DeviceTimeline(
            deviceId: "dev-a",
            days: [
                DayTimeline(day: jstDay("2026-11-10"), runs: [seg(60, 72, .full), seg(72, 144, .open)], countedBins: 84, noDataBins: 0),
                DayTimeline(day: jstDay("2026-11-11"), runs: [seg(0, 6, .open), seg(6, 9, .noData)], countedBins: 9, noDataBins: 3),
            ],
            firstReceivedAt: jst("2026-11-10 10:00:00")
        )
        let result = lines(TimelineCSVExporter.csv(timelines: [timeline], names: ["dev-a": "第1駐車場"]))
        XCTAssertEqual(result, [
            "deviceId,駐車場名,日付,開始,終了,長さ(分),状態",
            "dev-a,第1駐車場,2026-11-10,2026-11-10 10:00,2026-11-10 12:00,120,満",
            // 24:00 は翌日 00:00 と書く。
            "dev-a,第1駐車場,2026-11-10,2026-11-10 12:00,2026-11-11 00:00,720,空",
            "dev-a,第1駐車場,2026-11-11,2026-11-11 00:00,2026-11-11 01:00,60,空",
            "dev-a,第1駐車場,2026-11-11,2026-11-11 01:00,2026-11-11 01:30,30,データなし",
        ])
    }

    func testUnknownNameIsBlankAndDeviceOrderIsKept() {
        let day = jstDay("2026-11-10")
        let timelines = [
            DeviceTimeline(deviceId: "z", days: [DayTimeline(day: day, runs: [seg(0, 1, .unknown)], countedBins: 1, noDataBins: 0)], firstReceivedAt: nil),
            DeviceTimeline(deviceId: "a", days: [DayTimeline(day: day, runs: [], countedBins: 0, noDataBins: 0)], firstReceivedAt: nil),
        ]
        let result = lines(TimelineCSVExporter.csv(timelines: timelines, names: [:]))
        // runs が空の日（設置前・未来）は行を出さない。
        XCTAssertEqual(result.dropFirst(), ["z,,2026-11-10,2026-11-10 00:00,2026-11-10 00:10,10,不明"])
    }

    func testEmptyTimelinesGiveHeaderOnly() {
        XCTAssertEqual(lines(TimelineCSVExporter.csv(timelines: [], names: [:])), [
            "deviceId,駐車場名,日付,開始,終了,長さ(分),状態",
        ])
    }

    func testEscape() {
        XCTAssertEqual(TimelineCSVExporter.escape("plain"), "plain")
        XCTAssertEqual(TimelineCSVExporter.escape("A,B"), "\"A,B\"")
        XCTAssertEqual(TimelineCSVExporter.escape("say \"hi\""), "\"say \"\"hi\"\"\"")
        XCTAssertEqual(TimelineCSVExporter.escape("1行目\n2行目"), "\"1行目\n2行目\"")
        XCTAssertEqual(TimelineCSVExporter.escape("a\r\nb"), "\"a\r\nb\"")
    }

    func testFileNameUsesJST() {
        // UTC 2026-11-30 15:30 = JST 2026-12-01 00:30
        XCTAssertEqual(
            TimelineCSVExporter.fileName(period: .days30, createdAt: jst("2026-12-01 00:30:00")),
            "parking-timeline_30d_20261201-0030.csv"
        )
    }
}
