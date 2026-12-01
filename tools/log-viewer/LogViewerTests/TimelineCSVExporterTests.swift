import XCTest
@testable import LogViewer

/// 満空タイムラインの CSV 書き出し（受信 1 件 = 1 行）の試験。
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

    private func received(_ at: String, _ status: DeviceOperationalStatus, device: String = "dev-a", payload: String?) -> ReceivedEvent {
        ReceivedEvent(deviceId: device, receivedAt: jst(at), status: status, payload: payload)
    }

    func testOneRowPerEventWithAllPayloadFields() {
        let events = [
            received("2026-11-10 10:00:05", .full, payload: #"{"deviceId":"dev-a","status":"full","raw":{"red":820,"green":150},"threshold":100,"power":{"bootCount":3,"resetReason":"deep_sleep"}}"#),
            // 項目が違う受信（LoRaWAN の network など）も同じ表に並べる。無い項目は空欄。
            received("2026-11-10 10:05:00", .open, payload: #"{"deviceId":"dev-a","status":"available","raw":{"red":140,"green":800},"network":{"rssi":-101,"snr":-7.5},"sync":true,"note":null}"#),
        ]
        let result = lines(TimelineCSVExporter.csv(events: events, names: ["dev-a": "第1駐車場"]))
        XCTAssertEqual(result, [
            "受信時刻(JST),deviceId,駐車場名,状態,network.rssi,network.snr,note,power.bootCount,power.resetReason,raw.green,raw.red,status,sync,threshold",
            "2026-11-10 10:00:05,dev-a,第1駐車場,満,,,,3,deep_sleep,150,820,full,,100",
            "2026-11-10 10:05:00,dev-a,第1駐車場,空,-101,-7.5,,,,800,140,available,true,",
        ])
    }

    func testArraysStayInOneQuotedColumn() {
        let events = [received("2026-11-10 10:00:00", .unknown, payload: #"{"pot":[1,2,3]}"#)]
        let result = lines(TimelineCSVExporter.csv(events: events, names: [:]))
        XCTAssertEqual(result, [
            "受信時刻(JST),deviceId,駐車場名,状態,pot",
            "2026-11-10 10:00:00,dev-a,,不明,\"[1,2,3]\"",
        ])
    }

    func testUnparsablePayloadGoesToItsOwnColumn() {
        let events = [
            received("2026-11-10 10:00:00", .full, payload: #"{"threshold":100}"#),
            received("2026-11-10 10:10:00", .open, payload: "{broken"),
            received("2026-11-10 10:20:00", .open, payload: nil),
        ]
        let result = lines(TimelineCSVExporter.csv(events: events, names: [:]))
        XCTAssertEqual(result, [
            "受信時刻(JST),deviceId,駐車場名,状態,threshold,受信データ(解析不可)",
            "2026-11-10 10:00:00,dev-a,,満,100,",
            "2026-11-10 10:10:00,dev-a,,空,,{broken",
            "2026-11-10 10:20:00,dev-a,,空,,",
        ])
    }

    func testEmptyEventsGiveHeaderOnly() {
        XCTAssertEqual(lines(TimelineCSVExporter.csv(events: [], names: [:])), [
            "受信時刻(JST),deviceId,駐車場名,状態",
        ])
    }

    func testEventSelectionFiltersAndSorts() {
        let all = [
            received("2026-11-10 12:00:00", .open, device: "b", payload: nil),
            received("2026-11-10 11:00:00", .open, device: "b", payload: nil),
            received("2026-11-10 13:00:00", .open, device: "a", payload: nil),
            received("2026-11-09 23:59:59", .open, device: "a", payload: nil), // 期間前
            received("2026-11-10 14:00:00", .open, device: "a", payload: nil), // 取得済みの範囲より後
            received("2026-11-10 12:30:00", .open, device: "z", payload: nil), // 表示していない機体
        ]
        let picked = TimelineCSVExporter.events(
            all, deviceIds: ["a", "b"], from: jst("2026-11-10 00:00:00"), through: jst("2026-11-10 13:30:00")
        )
        XCTAssertEqual(picked.map(\.deviceId), ["a", "b", "b"])
        XCTAssertEqual(picked.map(\.receivedAt), [jst("2026-11-10 13:00:00"), jst("2026-11-10 11:00:00"), jst("2026-11-10 12:00:00")])
    }

    func testRowKeepsJSONPartOfMessage() throws {
        let parsed = try XCTUnwrap(ReceivedEvent(row: [
            "@timestamp": "2026-11-10 01:00:00.000", "deviceId": "x", "status": "full",
            "@message": "[INFO]\t2026-11-10T01:00:00.000Z\treq-1\tparking-status telemetry received: {\"deviceId\":\"x\",\"status\":\"full\"}\n",
        ]))
        XCTAssertEqual(parsed.payload, #"{"deviceId":"x","status":"full"}"#)
        // @message が無い行（古いクエリ結果など）は payload なし。
        XCTAssertNil(ReceivedEvent(row: ["@timestamp": "2026-11-10 01:00:00.000", "deviceId": "x", "status": "full"])?.payload)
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
