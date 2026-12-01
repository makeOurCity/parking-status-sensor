import Foundation

enum CloudWatchLogsError: LocalizedError {
    case malformedResponse
    case apiError(String)
    case queryFailed(String)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .malformedResponse: return "CloudWatch Logsから予期しない応答がありました。"
        case .apiError(let message): return message
        case .queryFailed(let status): return "クエリが失敗しました（\(status)）。"
        case .timedOut: return "クエリがタイムアウトしました。"
        }
    }
}

/// Reads the parking-status Lambda bridge's CloudWatch Logs via Logs Insights.
///
/// This is the *only* real data source right now — Lambda (`bridge/handler.py`) is
/// still a stub (Issue #7 not yet implemented), so there is no Orion state to read
/// instead. See docs/ios-app-cognito.md and docs/iot-core.md.
struct CloudWatchLogsService {
    let auth: CognitoAuthService

    private static let logRecordFilter = "telemetry received"
    private static let deviceIdParse = #"parse @message /"deviceId":\s*"(?<deviceId>[^"]+)"/"#
    private static let statusParse = #"parse @message /"status":\s*"(?<status>[^"]+)"/"#

    // MARK: - Public queries

    /// Current status + last-received time + bootCount + transport for
    /// every device seen within `lookback`. One query, grouped `by
    /// deviceId`, so this doesn't scale per-device.
    ///
    /// Deliberately does *not* include the reset-time lookup — see
    /// `fetchResetTimestamps`. That query needs a 400-day lookback (a device
    /// may not have hard-reset in months) and turned out to account for
    /// ~90% of this app's CloudWatch Logs Insights scan volume when it ran
    /// on every poll (#77). Callers that need reset timestamps should fetch
    /// this cheaply and call `fetchResetTimestamps()` only when they
    /// actually need to (see `DashboardViewModel`).
    func fetchDeviceStatuses(lookback: TimeInterval = 3 * 24 * 3600) async throws -> [DeviceStatusRow] {
        let statusQuery = """
        fields @timestamp, @message
        | filter @message like /\(Self.logRecordFilter)/
        | \(Self.deviceIdParse)
        | parse @message /"status":\\s*"(?<rawStatus>[^"]+)"/
        | parse @message /"bootCount":\\s*(?<bootCountRaw>\\d+)/
        | parse @message /"transport":\\s*"(?<transportRaw>[^"]+)"/
        | stats latest(@timestamp) as lastSeen, latest(rawStatus) as currentStatus, latest(bootCountRaw) as currentBootCount, latest(transportRaw) as currentTransport by deviceId
        """
        let rows = try await runQuery(statusQuery, lookback: lookback)
        return rows.compactMap { row -> DeviceStatusRow? in
            guard let deviceId = row["deviceId"],
                  let lastSeenMs = row["lastSeen"].flatMap(Double.init)
            else { return nil }
            let status = row["currentStatus"].flatMap(DeviceOperationalStatus.parse) ?? .unknown
            return DeviceStatusRow(
                deviceId: deviceId,
                status: status,
                lastSeen: Date(timeIntervalSince1970: lastSeenMs / 1000),
                bootCount: row["currentBootCount"].flatMap(Int.init),
                transport: row["currentTransport"]
            )
        }
        .sorted { $0.deviceId < $1.deviceId }
    }

    /// The most recent bootCount==1 timestamp per device — the start of each
    /// device's current reset epoch (see `BootStatusInfo`'s doc comment).
    /// This is the expensive query (400-day lookback by default): call it
    /// sparingly (app start, manual refresh, or when `fetchDeviceStatuses`
    /// shows a device's bootCount just dropped), not on every poll.
    func fetchResetTimestamps(lookback: TimeInterval = 400 * 24 * 3600) async throws -> [String: Date] {
        let resetQuery = """
        fields @timestamp, @message
        | filter @message like /\(Self.logRecordFilter)/
        | \(Self.deviceIdParse)
        | parse @message /"bootCount":\\s*(?<bootCount>\\d+)/
        | filter bootCount = 1
        | stats latest(@timestamp) as resetTimestamp by deviceId
        """
        let rows = try await runQuery(resetQuery, lookback: lookback)
        var result: [String: Date] = [:]
        for row in rows {
            if let deviceId = row["deviceId"], let ms = row["resetTimestamp"].flatMap(Double.init) {
                result[deviceId] = Date(timeIntervalSince1970: ms / 1000)
            }
        }
        return result
    }

    /// Most recent N telemetry log lines across all devices.
    func fetchRecentLogs(limit: Int = 5, lookback: TimeInterval = 3 * 24 * 3600) async throws -> [LogEntry] {
        let query = """
        fields @timestamp, @message
        | filter @message like /\(Self.logRecordFilter)/
        | \(Self.deviceIdParse)
        | \(Self.statusParse)
        | sort @timestamp desc
        | limit \(limit)
        """
        let rows = try await runQuery(query, lookback: lookback)
        return rows.compactMap(LogEntry.init(row:))
    }

    /// All telemetry log lines for a single device, newest first.
    func fetchDeviceLogs(deviceId: String, limit: Int = 200, lookback: TimeInterval = 14 * 24 * 3600) async throws -> [LogEntry] {
        let safeDeviceId = deviceId.replacingOccurrences(of: "\"", with: "")
        let query = """
        fields @timestamp, @message
        | filter @message like /\(Self.logRecordFilter)/
        | \(Self.deviceIdParse)
        | \(Self.statusParse)
        | filter deviceId = "\(safeDeviceId)"
        | sort @timestamp desc
        | limit \(limit)
        """
        let rows = try await runQuery(query, lookback: lookback)
        return rows.compactMap(LogEntry.init(row:))
    }

    /// Every telemetry receipt in `[start, end]` (oldest first) — receive time,
    /// deviceId, status and the full JSON payload, for the timeline screen (#132)
    /// and its CSV export. Returning `@message` doesn't change the bytes Insights
    /// scans (billing, #77); it only makes the result larger.
    ///
    /// Logs Insights returns at most 10,000 rows per query. If a query comes back
    /// full, this continues from the last row's second until a page comes back
    /// short; rows repeated at the seam are harmless (the aggregation drops
    /// same-second duplicates). Nothing is returned until every page succeeded.
    func fetchReceivedEvents(from start: Date, to end: Date) async throws -> [ReceivedEvent] {
        // StartQuery's startTime/endTime are whole epoch seconds, both inclusive.
        let queryEnd = Date(timeIntervalSince1970: ceil(end.timeIntervalSince1970))
        var cursor = Date(timeIntervalSince1970: floor(start.timeIntervalSince1970))
        var events: [ReceivedEvent] = []

        for _ in 0..<Self.maxReceivedEventPages {
            let rows = try await runQuery(Self.receivedEventsQuery, start: cursor, end: queryEnd)
            events += rows.compactMap(ReceivedEvent.init(row:))
            guard rows.count >= Self.insightsRowLimit else { return events }

            guard let lastRow = rows.last,
                  let lastTimestamp = lastRow["@timestamp"].flatMap(LogEntry.timestampFormatter.date(from:))
            else { throw CloudWatchLogsError.malformedResponse }
            let next = Date(timeIntervalSince1970: floor(lastTimestamp.timeIntervalSince1970))
            // A full page that all sits in one second can't be continued.
            guard next > cursor else {
                throw CloudWatchLogsError.apiError("同じ秒に \(Self.insightsRowLimit) 件以上のログがあり、続きを取得できません。")
            }
            cursor = next
        }
        throw CloudWatchLogsError.apiError("ログの件数が多すぎて取得を打ち切りました。")
    }

    // MARK: - Logs Insights plumbing

    /// Insights' default and per-page result cap (the `limit` command's own default
    /// is also 10,000, so stating it just makes the page size explicit).
    private static let insightsRowLimit = 10_000
    private static let maxReceivedEventPages = 20

    private static let receivedEventsQuery = """
    fields @timestamp, @message
    | filter @message like /\(logRecordFilter)/
    | \(deviceIdParse)
    | \(statusParse)
    | sort @timestamp asc
    | limit \(insightsRowLimit)
    | display @timestamp, deviceId, status, @message
    """

    private func runQuery(_ queryString: String, lookback: TimeInterval) async throws -> [[String: String]] {
        let end = Date()
        return try await runQuery(queryString, start: end.addingTimeInterval(-lookback), end: end)
    }

    private func runQuery(_ queryString: String, start: Date, end: Date) async throws -> [[String: String]] {
        let credentials = try await auth.credentialsForCloudWatch()

        let queryId = try await startQuery(queryString: queryString, start: start, end: end, credentials: credentials)
        return try await pollResults(queryId: queryId, credentials: credentials)
    }

    private func startQuery(queryString: String, start: Date, end: Date, credentials: AWSTemporaryCredentials) async throws -> String {
        let body: [String: Any] = [
            "logGroupName": AWSConfig.logGroupName,
            "startTime": Int(start.timeIntervalSince1970),
            "endTime": Int(end.timeIntervalSince1970),
            "queryString": queryString,
        ]
        let response = try await call(action: "StartQuery", body: body, credentials: credentials)
        guard let queryId = response["queryId"] as? String else {
            throw CloudWatchLogsError.malformedResponse
        }
        return queryId
    }

    private func pollResults(queryId: String, credentials: AWSTemporaryCredentials) async throws -> [[String: String]] {
        for _ in 0..<20 {
            let response = try await call(action: "GetQueryResults", body: ["queryId": queryId], credentials: credentials)
            let status = response["status"] as? String ?? ""
            switch status {
            case "Complete":
                let rawResults = response["results"] as? [[[String: Any]]] ?? []
                return rawResults.map(Self.flatten(row:))
            case "Failed", "Cancelled", "Timeout":
                throw CloudWatchLogsError.queryFailed(status)
            default:
                try await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        throw CloudWatchLogsError.timedOut
    }

    private static func flatten(row: [[String: Any]]) -> [String: String] {
        var dict: [String: String] = [:]
        for field in row {
            if let name = field["field"] as? String, let value = field["value"] as? String {
                dict[name] = value
            }
        }
        return dict
    }

    private func call(action: String, body: [String: Any], credentials: AWSTemporaryCredentials) async throws -> [String: Any] {
        let url = URL(string: "https://logs.\(AWSConfig.region).amazonaws.com/")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-amz-json-1.1", forHTTPHeaderField: "Content-Type")
        request.setValue("Logs_20140328.\(action)", forHTTPHeaderField: "X-Amz-Target")

        let payload = try JSONSerialization.data(withJSONObject: body)
        request.httpBody = payload

        let signer = SigV4Signer(
            accessKeyId: credentials.accessKeyId,
            secretAccessKey: credentials.secretKey,
            sessionToken: credentials.sessionToken,
            region: AWSConfig.region,
            service: "logs"
        )
        signer.sign(request: &request, payload: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw CloudWatchLogsError.malformedResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (json["message"] as? String) ?? (json["__type"] as? String) ?? "HTTP \(http.statusCode)"
            throw CloudWatchLogsError.apiError(message)
        }
        return json
    }
}

// MARK: - Device master (DynamoDB)

enum DeviceMasterError: LocalizedError {
    case malformedResponse
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .malformedResponse:
            return "デバイスマスターの応答を解釈できませんでした"
        case .apiError(let message):
            return "デバイスマスターの取得に失敗しました: \(message)"
        }
    }
}

/// Last successfully read deviceId -> name map, kept so a launch, a background
/// refresh or a failed read still has names to show.
enum DeviceNamesCache {
    private static let defaultsKey = "deviceNames.cache"

    private struct Stored: Codable {
        let fetchedAt: Date
        let names: [String: String]
    }

    static func load() -> (names: DeviceNames, fetchedAt: Date)? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else { return nil }
        return (DeviceNames(stored.names), stored.fetchedAt)
    }

    static func save(_ names: DeviceNames, at date: Date = Date()) {
        guard let data = try? JSONEncoder().encode(Stored(fetchedAt: date, names: names.names)) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}

/// Reads the device master table (deviceId -> parking lot name, #108) with the same
/// Cognito credentials and SigV4 signing as the CloudWatch Logs calls. The table
/// holds a handful of items, so a full `Scan` is fine.
struct DeviceMasterService {
    let auth: CognitoAuthService

    /// The deviceId -> name map, reusing the cached copy while it is younger than
    /// `maxAge`. Never throws: if the table can't be read (not allowed, offline, ...)
    /// it returns the stale cache, or an empty map, and the UI falls back to deviceIds.
    func names(maxAge: TimeInterval = AWSConfig.deviceNamesCacheTTL) async -> DeviceNames {
        let cached = DeviceNamesCache.load()
        if let cached, Date().timeIntervalSince(cached.fetchedAt) < maxAge {
            return cached.names
        }
        do {
            let fresh = try await fetchNames()
            DeviceNamesCache.save(fresh)
            return fresh
        } catch {
            print("DeviceMasterService: could not read the device master: \(error)")
            return cached?.names ?? DeviceNames()
        }
    }

    func fetchNames() async throws -> DeviceNames {
        let credentials = try await auth.credentialsForCloudWatch()
        var items: [[String: Any]] = []
        var startKey: [String: Any]?
        repeat {
            // `name` is a DynamoDB reserved word, hence the placeholder.
            var body: [String: Any] = [
                "TableName": AWSConfig.deviceMasterTable,
                "ProjectionExpression": "deviceId, #n",
                "ExpressionAttributeNames": ["#n": "name"],
            ]
            if let startKey { body["ExclusiveStartKey"] = startKey }
            let json = try await scan(body: body, credentials: credentials)
            items += (json["Items"] as? [[String: Any]]) ?? []
            startKey = json["LastEvaluatedKey"] as? [String: Any]
        } while startKey != nil
        return DeviceNames.parse(scanItems: items)
    }

    private func scan(body: [String: Any], credentials: AWSTemporaryCredentials) async throws -> [String: Any] {
        let url = URL(string: "https://dynamodb.\(AWSConfig.region).amazonaws.com/")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-amz-json-1.0", forHTTPHeaderField: "Content-Type")
        request.setValue("DynamoDB_20120810.Scan", forHTTPHeaderField: "X-Amz-Target")

        let payload = try JSONSerialization.data(withJSONObject: body)
        request.httpBody = payload

        let signer = SigV4Signer(
            accessKeyId: credentials.accessKeyId,
            secretAccessKey: credentials.secretKey,
            sessionToken: credentials.sessionToken,
            region: AWSConfig.region,
            service: "dynamodb"
        )
        signer.sign(request: &request, payload: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw DeviceMasterError.malformedResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (json["message"] as? String) ?? (json["__type"] as? String) ?? "HTTP \(http.statusCode)"
            throw DeviceMasterError.apiError(message)
        }
        return json
    }
}
