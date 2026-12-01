import Foundation
import SQLite3
import Darwin

// Only metadata is decoded. Conversation text, tool arguments and tool results
// never become retained objects, and nothing collected here is sent or saved.
struct ActivityRecord: Decodable {
    let type: String
    let timestamp: String?
    let payload: Payload?

    struct Usage: Decodable {
        let input_tokens: Int?
        let output_tokens: Int?
        let reasoning_output_tokens: Int?
    }
    struct Info: Decodable {
        let last_token_usage: Usage?
        let total_token_usage: Usage?
    }
    struct Item: Decodable {
        let type: String?
    }
    struct Payload: Decodable {
        let type: String?
        let model: String?
        let turn_id: String?
        let response_id: String?
        let role: String?
        let phase: String?
        let call_id: String?
        let started_at_ms: Double?
        let completed_at_ms: Double?
        let usage: Usage?
        let info: Info?
        let item: Item?
    }

    var date: TimeInterval? {
        guard let timestamp else { return nil }
        return ActivityClock.parse(timestamp)
    }
}

private enum ActivityClock {
    static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    static let seconds = Date.ISO8601FormatStyle()
    static func parse(_ text: String) -> TimeInterval? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized: String
        if trimmed.count >= 19 {
            let idx = trimmed.index(trimmed.startIndex, offsetBy: 10)
            if trimmed[idx] == " " {
                var copy = trimmed
                copy.replaceSubrange(idx...idx, with: "T")
                normalized = copy
            } else {
                normalized = trimmed
            }
        } else {
            normalized = trimmed
        }
        return ((try? fractional.parse(normalized)) ?? (try? seconds.parse(normalized)))?.timeIntervalSince1970
    }
}

struct ModelActivityRow: Equatable, Sendable {
    let model: String
    let tasks: Int
    let generating: Int
    let inputTokens: Int?
    let inputTasks: Int
    let outputTPS: Double?
    let measuredTasks: Int
    var quietTasks: Int = 0
    var responseSamples: Int = 0
    var subagentTasks: Int = 0
    var toolWaitingTasks: Int = 0
}

struct ModelActivitySnapshot: Equatable, Sendable {
    enum Availability: String, Sendable { case starting, ready, unavailable }
    var availability: Availability = .starting
    var rows: [ModelActivityRow] = []
    var hasUnread = false
    var overallTPS: Double?
    var openScopes: Set<UUID> = []
    var measuredScopes: Set<UUID> = []
    var hasRunning: Bool { rows.contains { $0.tasks > $0.quietTasks } }
}

/// Response-sampled throughput, not a synthetic per-second token counter.
/// Codex's output count already includes reasoning; input already includes cache.
/// Model item intervals are unioned so overlapping reasoning/message carriers do
/// not double the denominator. Tool execution intervals are not model intervals.
struct ModelActivitySession {
    static let averageSeconds: TimeInterval = 60
    static let maximumSamples = 128
    struct Sample {
        let at: TimeInterval
        let model: String
        let input: Int?
        let output: Int
        let duration: TimeInterval?
        var tps: Double? { duration.map { Double(output) / $0 } }
    }
    var model: String
    var isOpen = false
    var isWaiting = false
    var sample: Sample?
    private(set) var recentSamples: [Sample] = []
    private(set) var turnID: String?
    private(set) var streamBoundaryAt: TimeInterval?
    private var intervals: [(start: Double, end: Double, reasoning: Bool)] = []
    private var hasOtherOutput = false
    private var reasoningItems = 0
    private var textItems = 0
    private(set) var lastOutputAt: TimeInterval?
    private var lastLegacyUsageKey: String?
    private var usesNativeUsage = false
    private var responseIDs: [String] = []
    private var hasAccountingBoundary = false
    fileprivate private(set) var pendingCalls = Set<String>()
    private var timingComplete = true
    // Ephemeral identity for one open task/model; never exported by diagnostics.
    private(set) var scope = UUID()
    private var ended = false {
        didSet { if ended && !oldValue { scope = UUID() } }
    }

    init(model: String) { self.model = model }

    mutating func pruneSamples(now: TimeInterval) {
        recentSamples.removeAll { now - $0.at > Self.averageSeconds }
    }

    private mutating func endOutput(at boundary: TimeInterval?) {
        lastOutputAt = nil
        streamBoundaryAt = boundary
    }

    mutating func invalidateTiming() {
        intervals.removeAll(keepingCapacity: true)
        endOutput(at: nil)
        timingComplete = false
    }

    fileprivate mutating func finishToolCall(_ id: String?, at time: TimeInterval?) {
        if !ended { isOpen = true }
        endOutput(at: time)
        if let id { pendingCalls.remove(id) }
        isWaiting = !pendingCalls.isEmpty
    }

    mutating func consume(_ record: ActivityRecord) {
        guard let p = record.payload else {
            if record.type == "turn_context" { isOpen = true; ended = false; endOutput(at: record.date) }
            else if record.type == "token_usage_record" {
                invalidateTiming()
                hasAccountingBoundary = false
            }
            return
        }
        if let id = p.turn_id, id != turnID {
            scope = UUID()
            turnID = id
            isWaiting = false
            endOutput(at: record.date)
            hasOtherOutput = false
            reasoningItems = 0; textItems = 0
            intervals.removeAll(keepingCapacity: true)
            sample = nil
            lastLegacyUsageKey = nil
            usesNativeUsage = false
            responseIDs.removeAll(keepingCapacity: true)
            pendingCalls.removeAll(keepingCapacity: true)
            hasAccountingBoundary = false
            timingComplete = true
            ended = false
        }
        // Native accounting owns this turn. Legacy mirrors can arrive after the
        // next response's item timings and have unrelated cumulative totals.
        if usesNativeUsage, record.type == "event_msg", p.type == "token_count" { return }
        let at = record.type == "token_usage_record" || p.type == "token_count" || p.type == "item_completed"
            ? record.date : nil
        if let nextModel = p.model, !nextModel.isEmpty, nextModel != model {
            scope = UUID()
            model = nextModel
            sample = nil
            invalidateTiming()
        }
        if record.type == "turn_context" || (record.type == "event_msg" && p.type == "task_started") {
            isOpen = true
            endOutput(at: record.date)
            isWaiting = !pendingCalls.isEmpty
            ended = false
            // A complete turn start establishes the first request boundary.
            hasAccountingBoundary = true
        }
        if record.type == "event_msg" {
            switch p.type {
            case "task_complete", "turn_aborted", "task_failed":
                isOpen = false
                isWaiting = false
                ended = true
                endOutput(at: record.date)
                pendingCalls.removeAll(keepingCapacity: true)
            case "item_completed":
                if ["Reasoning", "AgentMessage", "Plan"].contains(p.item?.type ?? "") {
                    if !ended { isOpen = true }
                    if let start = p.started_at_ms, let end = p.completed_at_ms,
                       start > 0, end > start, let at, end / 1000 <= at + 5, intervals.count < 128 {
                        intervals.append((start / 1000, end / 1000, p.item?.type == "Reasoning"))
                        if !ended && !isWaiting { lastOutputAt = end / 1000 }
                    } else { invalidateTiming() }
                } else if p.item?.type == "ContextCompaction" {
                    invalidateTiming()
                }
            default: break
            }
        }
        if record.type == "response_item" {
            switch p.type {
            case "function_call", "custom_tool_call", "tool_search_call":
                hasOtherOutput = true
                endOutput(at: record.date)
                if !ended {
                    isOpen = true
                    isWaiting = true
                    if let id = p.call_id { pendingCalls.insert(id) }
                }
            case "function_call_output", "custom_tool_call_output", "tool_search_output":
                finishToolCall(p.call_id, at: record.date)
            case "reasoning":
                reasoningItems += 1
                if !ended && !isWaiting { isOpen = true; lastOutputAt = record.date }
            case "message":
                if p.role == "assistant" {
                    textItems += 1
                    if !ended && !isWaiting { isOpen = true; lastOutputAt = record.date }
                }
            default:
                // Unsupported output (e.g. a hosted tool) has no measured text interval.
                hasOtherOutput = true
                endOutput(at: record.date)
            }
        }
        if record.type == "event_msg", p.type == "agent_message", !ended, !isWaiting { lastOutputAt = record.date }
        if p.type == "agent_message" || (record.type == "response_item" && p.type == "message") {
            if p.phase == "final_answer", p.role == nil || p.role == "assistant" {
                isOpen = false; isWaiting = false; ended = true
                endOutput(at: record.date)
                pendingCalls.removeAll(keepingCapacity: true)
            }
        }

        let usage: ActivityRecord.Usage?
        let isNative = record.type == "token_usage_record"
        if isNative {
            if let id = p.response_id, responseIDs.contains(id) { return }
            usage = p.usage
        } else if record.type == "event_msg", p.type == "token_count" {
            usage = p.info?.last_token_usage
            // Legacy quota-only notifications do not settle a response.
            if usage == nil { return }
        } else { return }
        guard let usage, let output = usage.output_tokens, output >= 0, let at,
              !isNative || p.response_id?.isEmpty == false else {
            invalidateTiming()
            hasAccountingBoundary = false
            return
        }
        // Initial attachment can land inside an oversized tool result and see
        // only its following usage settlement. It is still turn activity;
        // observed completion remains authoritative over late accounting.
        if !ended { isOpen = true }
        if isNative, let id = p.response_id {
            responseIDs.append(id)
            if responseIDs.count > 16 { responseIDs.removeFirst() }
            let promoted = !usesNativeUsage && lastLegacyUsageKey != nil
            usesNativeUsage = true
            if promoted {
                // Counters cannot match pending intervals across sources. Wait
                // for a clean native boundary; keep already valid history.
                sample = nil
                invalidateTiming()
                hasAccountingBoundary = false
                return
            }
        } else {
            let total = p.info?.total_token_usage
            let key = "\(total?.output_tokens ?? -1):\(total?.input_tokens ?? -1):\(output):\(usage.input_tokens ?? -1)"
            if key == lastLegacyUsageKey, total != nil || intervals.isEmpty { return }
            lastLegacyUsageKey = key
        }
        // Settle accounting separately from lifecycle: a completed response does
        // not prove the next request has started producing output.
        endOutput(at: at)
        let reasoning = intervals.filter { $0.reasoning }
        let textCount = intervals.count - reasoning.count
        var measured = output
        var duration: Double = 0
        if hasAccountingBoundary, timingComplete, let r = usage.reasoning_output_tokens,
           (0...output).contains(r), reasoningItems <= reasoning.count {
            // Never charge tool arguments or untimed text to a reasoning span.
            // If only the reasoning bucket is attributable, use its counter AND
            // its intervals; do not mix a partial denominator with full output.
            if !hasOtherOutput && textItems <= textCount && (r == 0 || !reasoning.isEmpty)
                && (output == r || textCount > 0) {
                let matched = intervals.filter { output == 0 || ($0.reasoning ? r > 0 : output > r) }
                duration = Self.unionDuration(matched.map { ($0.start, $0.end) })
            } else if r > 0 {
                measured = r
                duration = Self.unionDuration(reasoning.map { ($0.start, $0.end) })
            }
        }
        let measurement = Sample(at: at, model: model,
            input: usage.input_tokens.flatMap { $0 >= 0 ? $0 : nil }, output: measured,
            duration: duration > 0 ? duration : nil)
        sample = measurement
        pruneSamples(now: at)
        if measurement.duration != nil {
            recentSamples.append(measurement)
            if recentSamples.count > Self.maximumSamples { recentSamples.removeFirst() }
        }
        intervals.removeAll(keepingCapacity: true)
        hasOtherOutput = false
        reasoningItems = 0; textItems = 0
        hasAccountingBoundary = true
        timingComplete = true
    }

    static func unionDuration(_ ranges: [(Double, Double)]) -> Double {
        let sorted = ranges.sorted { $0.0 < $1.0 }
        guard var current = sorted.first else { return 0 }
        var result = 0.0
        for range in sorted.dropFirst() {
            if range.0 <= current.1 { current.1 = max(current.1, range.1) }
            else { result += current.1 - current.0; current = range }
        }
        return result + current.1 - current.0
    }
}

struct ActivityThread {
    let id: String
    let updatedAt: TimeInterval
    let path: String
    let model: String
    let userVisible: Bool
}

/// Kernel-owned open file metadata, not a desktop conversation snapshot. An open
/// Codex writer lets a long/silent turn be discovered after Balance restarts.
enum ActivityProcesses {
    static func rolloutPaths() -> Set<String>? {
        let count = proc_listallpids(nil, 0)
        guard count > 0, count < 65_000 else { return nil }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let read = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard read > 0, read <= pids.count else { return nil }
        var paths = Set<String>()
        for pid in pids.prefix(Int(read)) where pid > 0 {
            var executable = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            guard proc_pidpath(pid, &executable, UInt32(executable.count)) > 0,
                  executable.withUnsafeBufferPointer({ String(cString: $0.baseAddress!) }).split(separator: "/").last == "codex" else { continue }
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            // A process can exit between queries. Keep the successful writers.
            guard size > 0 else { continue }
            let capacity = Int(size) / MemoryLayout<proc_fdinfo>.stride + 64
            guard capacity <= 16_384 else { return nil }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: capacity)
            let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(capacity * MemoryLayout<proc_fdinfo>.stride))
            guard bytes > 0 else { continue }
            for fd in fds.prefix(Int(bytes) / MemoryLayout<proc_fdinfo>.stride) where fd.proc_fdtype == PROX_FDTYPE_VNODE {
                var info = vnode_fdinfowithpath()
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info,
                    Int32(MemoryLayout<vnode_fdinfowithpath>.stride)) > 0 else { continue }
                let path = withUnsafeBytes(of: &info.pvip.vip_path) {
                    String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
                }
                if path.hasSuffix(".jsonl") { paths.insert(path) }
            }
        }
        return paths
    }

    static func antigravityRunning() -> Bool? {
        let count = proc_listallpids(nil, 0)
        guard count > 0, count < 65_000 else { return nil }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let read = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard read > 0, read <= pids.count else { return nil }
        for pid in pids.prefix(Int(read)) where pid > 0 {
            var executable = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            guard proc_pidpath(pid, &executable, UInt32(executable.count)) > 0 else { continue }
            let fullPath = executable.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            guard let name = fullPath.split(separator: "/").last else { continue }
            if name == "Antigravity" || name == "agy" {
                return true
            }
            if name.hasPrefix("language_server") && fullPath.lowercased().contains("antigravity") {
                return true
            }
        }
        return false
    }
}

/// A read-only SQLite connection, never a sqlite3 child process. Reopening per
/// discovery also handles Codex replacing the database during an upgrade.
enum ActivityDatabase {
    static func threads(at url: URL) -> [ActivityThread]? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }; return nil
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 30)
        var schema: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(threads)", -1, &schema, nil) == SQLITE_OK else { return nil }
        var columns = Set<String>()
        while sqlite3_step(schema) == SQLITE_ROW {
            if let name = sqlite3_column_text(schema, 1) { columns.insert(String(cString: name)) }
        }
        sqlite3_finalize(schema)
        guard columns.contains("id"), columns.contains("updated_at"), columns.contains("rollout_path") else { return nil }
        func column(_ name: String) -> String { columns.contains(name) ? "IFNULL(\(name), '')" : "''" }
        let sql = """
        SELECT id, updated_at, \(column("rollout_path")), \(column("model")),
            \(column("thread_source")), \(column("agent_nickname")), \(column("agent_role")), \(column("agent_path"))
        FROM threads \(columns.contains("archived") ? "WHERE archived = 0" : "")
        ORDER BY updated_at DESC LIMIT 250
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        func text(_ index: Int32) -> String {
            sqlite3_column_text(statement, index).map { String(cString: $0) } ?? ""
        }
        var rows: [ActivityThread] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            let rawPath = text(2)
            rows.append(ActivityThread(id: text(0), updatedAt: sqlite3_column_double(statement, 1),
                path: rawPath.isEmpty ? "" : URL(fileURLWithPath: rawPath).resolvingSymlinksInPath().path,
                model: text(3), userVisible: text(4).lowercased() != "subagent"
                    && text(5).isEmpty && text(6).isEmpty && text(7).isEmpty))
            status = sqlite3_step(statement)
        }
        return status == SQLITE_DONE ? rows : nil
    }
}

/// Bounded append reader. Attach once to a 256 KiB tail; thereafter read only
/// new bytes. Oversized content lines are skipped without accumulating text.
final class ActivityRollout {
    static let tailBytes = 256 * 1024
    static let maximumLineBytes = 256 * 1024
    let fd: Int32
    let inode: UInt64
    private(set) var offset: Int64
    private(set) var modifiedAt: TimeInterval
    private(set) var bytesRead = 0
    var session: ModelActivitySession
    var source: DispatchSourceFileSystemObject?
    private var pending = Data()
    private var skippingLine = false
    private var oversizedReturn: (id: String, at: TimeInterval)?
    private let decoder = JSONDecoder()

    init?(path: String, model: String) {
        fd = Darwin.open(path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { Darwin.close(fd); return nil }
        inode = UInt64(info.st_ino)
        offset = max(0, info.st_size - Int64(Self.tailBytes))
        skippingLine = offset > 0
        modifiedAt = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9
        session = ModelActivitySession(model: model)
    }

    deinit {
        if let source { source.cancel() } else { Darwin.close(fd) }
    }

    /// Returns true if a bounded batch left more bytes to read.
    @discardableResult func drain() -> Bool {
        var info = stat()
        guard fstat(fd, &info) == 0 else { return false }
        modifiedAt = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9
        if info.st_size < offset {
            offset = 0; pending.removeAll(keepingCapacity: true); skippingLine = false
            oversizedReturn = nil
            session = ModelActivitySession(model: session.model)
        }
        let target = min(info.st_size, offset + Int64(Self.tailBytes))
        guard target > offset else { return false }
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while offset < target {
            let count = pread(fd, &buffer, min(buffer.count, Int(target - offset)), off_t(offset))
            guard count > 0 else { break }
            offset += Int64(count); bytesRead += count
            ingest(Data(buffer.prefix(count)))
        }
        return offset < info.st_size
    }

    // Native tool returns put their lifecycle metadata before the output body.
    // Decode only that envelope; never search the result text for a call ID.
    private func toolReturnHeader(_ chunk: Data.SubSequence) -> (String, TimeInterval)? {
        guard !session.pendingCalls.isEmpty else { return nil }
        var prefix = Data(pending.prefix(2048))
        prefix.append(chunk.prefix(2048 - prefix.count))
        let text = String(decoding: prefix, as: UTF8.self)
        guard let field = text.range(of: #",\s*"output"\s*:"#, options: .regularExpression),
              let record = try? decoder.decode(ActivityRecord.self, from: Data((text[..<field.lowerBound] + "}}").utf8)),
              record.type == "response_item", let p = record.payload,
              ["function_call_output", "custom_tool_call_output", "tool_search_output"].contains(p.type),
              p.turn_id == nil || p.turn_id == session.turnID,
              let id = p.call_id, session.pendingCalls.contains(id), let at = record.date else { return nil }
        return (id, at)
    }

    func ingest(_ bytes: Data) {
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let end = bytes[start...].firstIndex(of: 10) ?? bytes.endIndex
            if !skippingLine {
                if pending.count + end - start <= Self.maximumLineBytes { pending.append(bytes[start..<end]) }
                else {
                    oversizedReturn = toolReturnHeader(bytes[start..<end])
                    pending = Data(); skippingLine = true
                    if oversizedReturn == nil { session.invalidateTiming() }
                }
            }
            if end == bytes.endIndex { break }
            if let result = oversizedReturn {
                session.finishToolCall(result.id, at: result.at)
                oversizedReturn = nil
            } else if !skippingLine, !pending.isEmpty {
                if let record = try? decoder.decode(ActivityRecord.self, from: pending) { session.consume(record) }
                else { session.invalidateTiming() }
            }
            if pending.count > 16 * 1024 { pending = Data() }
            else { pending.removeAll(keepingCapacity: true) }
            skippingLine = false
            start = end + 1
        }
    }
}

struct AntigravityStepRecord: Decodable {
    struct ToolStub: Decodable {}
    let step_index: Int?
    let type: String
    let status: String?
    let created_at: String?
    let model: String?
    let input_tokens: Int?
    let cache_read_tokens: Int?
    let output_tokens: Int?
    let tool_calls: [ToolStub]?

    var date: TimeInterval? {
        created_at.flatMap(ActivityClock.parse)
    }
}

struct AntigravityConversationRow {
    let id: String
    let status: String
    let updatedAt: TimeInterval
    let path: String
    let userVisible: Bool
    let stepCount: Int

    var isRunning: Bool {
        status == "CASCADE_RUN_STATUS_RUNNING"
    }
}

enum AntigravityActivityDatabase {
    static func conversations(at home: URL) -> [AntigravityConversationRow]? {
        let dbURL = home.appendingPathComponent("conversation_summaries.db")
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 30)
        var schema: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(conversation_summaries)", -1, &schema, nil) == SQLITE_OK else { return nil }
        var columns = Set<String>()
        while sqlite3_step(schema) == SQLITE_ROW {
            if let name = sqlite3_column_text(schema, 1) { columns.insert(String(cString: name)) }
        }
        sqlite3_finalize(schema)
        guard columns.contains("conversation_id"),
              columns.contains("status"),
              columns.contains("last_modified_time") else { return nil }
        func col(_ name: String) -> String { columns.contains(name) ? "IFNULL(\(name), '')" : "''" }
        let stepCol = columns.contains("step_count") ? "IFNULL(step_count, 0)" : "0"
        let killedWhere = columns.contains("killed") ? "WHERE IFNULL(killed, 0) = 0" : ""
        let sql = """
        SELECT conversation_id, status, last_modified_time, \(col("parent_conversation_id")), \(stepCol)
        FROM conversation_summaries \(killedWhere)
        ORDER BY last_modified_time DESC LIMIT 250
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        func text(_ index: Int32) -> String {
            sqlite3_column_text(stmt, index).map { String(cString: $0) } ?? ""
        }
        let brainRoot = home.appendingPathComponent("brain", isDirectory: true)
        var rows: [AntigravityConversationRow] = []
        var rc = sqlite3_step(stmt)
        while rc == SQLITE_ROW {
            let id = text(0)
            if !id.isEmpty {
                let rawModified = text(2)
                let updatedAt = ActivityClock.parse(rawModified) ?? sqlite3_column_double(stmt, 2)
                let parentID = text(3)
                let steps = Int(sqlite3_column_int64(stmt, 4))
                let transcriptPath = brainRoot
                    .appendingPathComponent(id, isDirectory: true)
                    .appendingPathComponent(".system_generated/logs/transcript.jsonl")
                    .resolvingSymlinksInPath()
                    .path
                rows.append(AntigravityConversationRow(
                    id: id,
                    status: text(1),
                    updatedAt: updatedAt,
                    path: transcriptPath,
                    userVisible: parentID.isEmpty,
                    stepCount: steps
                ))
            }
            rc = sqlite3_step(stmt)
        }
        return rc == SQLITE_DONE ? rows : nil
    }

    static func parseAnnotation(_ data: Data) -> (archived: Bool, lastViewedAt: TimeInterval?) {
        let raw = String(decoding: data.prefix(16 * 1024), as: UTF8.self)
        var stripped = String()
        stripped.reserveCapacity(raw.count)
        var inQuotes = false
        var escaped = false
        for ch in raw {
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" && inQuotes {
                escaped = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                continue
            }
            if !inQuotes {
                stripped.append(ch)
            }
        }
        let archived = stripped.range(of: #"\barchived\s*:\s*true\b"#, options: .regularExpression) != nil
        var viewed: TimeInterval?
        if let blockRange = stripped.range(of: #"last_user_view_time\s*:\s*\{[^}]*\}"#, options: .regularExpression) {
            let block = String(stripped[blockRange])
            if let secRange = block.range(of: #"\bseconds\s*:\s*(\d+)"#, options: .regularExpression) {
                let digits = block[secRange].filter(\.isNumber)
                if let sec = Double(digits) {
                    var nanos = 0.0
                    if let nanoRange = block.range(of: #"\bnanos\s*:\s*(\d+)"#, options: .regularExpression) {
                        nanos = Double(block[nanoRange].filter(\.isNumber)) ?? 0
                    }
                    viewed = sec + nanos / 1_000_000_000.0
                }
            }
        }
        return (archived, viewed)
    }
}

struct AntigravityActivitySession {
    var model: String
    var isOpen = false
    var isWaiting = false
    var sample: ModelActivitySession.Sample?
    private(set) var recentSamples: [ModelActivitySession.Sample] = []
    private(set) var lastOutputAt: TimeInterval?
    private(set) var scope = UUID()
    private var pendingPlanner: (step: Int, startAt: TimeInterval, model: String, input: Int?, output: Int, expectedTools: Int)?
    private var expectedTools = 0
    private var completedToolSteps = Set<Int>()
    private var latestToolEndAt: TimeInterval?
    private var seenPlannerSteps = Set<Int>()

    init(model: String = "") {
        self.model = model
    }

    mutating func pruneSamples(now: TimeInterval) {
        recentSamples.removeAll { now - $0.at > ModelActivitySession.averageSeconds }
    }

    mutating func invalidatePending() {
        pendingPlanner = nil
    }

    mutating func consume(_ record: AntigravityStepRecord, toolCompletedAt: TimeInterval?) {
        switch record.type {
        case "USER_INPUT":
            scope = UUID()
            isOpen = true
            isWaiting = false
            pendingPlanner = nil
            expectedTools = 0
            completedToolSteps.removeAll(keepingCapacity: true)
            latestToolEndAt = nil
            sample = nil
            lastOutputAt = record.date
        case "SYSTEM_MESSAGE", "CHECKPOINT":
            if !isWaiting, let at = record.date {
                isOpen = true
                lastOutputAt = at
            }
        case "PLANNER_RESPONSE":
            if let idx = record.step_index, !seenPlannerSteps.insert(idx).inserted {
                return
            }
            if seenPlannerSteps.count > 256 {
                seenPlannerSteps.removeAll(keepingCapacity: true)
                if let idx = record.step_index { seenPlannerSteps.insert(idx) }
            }
            isOpen = true
            if let nextModel = record.model, !nextModel.isEmpty, nextModel != model {
                scope = UUID()
                model = nextModel
                sample = nil
            }
            let totalInput = record.input_tokens.flatMap { inp -> Int? in
                guard inp >= 0 else { return nil }
                return inp + max(0, record.cache_read_tokens ?? 0)
            }
            let out = max(0, record.output_tokens ?? 0)
            let tools = record.tool_calls?.count ?? 0
            expectedTools = tools
            completedToolSteps.removeAll(keepingCapacity: true)
            latestToolEndAt = nil
            if let startAt = record.date {
                pendingPlanner = (record.step_index ?? -1, startAt, model, totalInput, out, tools)
                sample = ModelActivitySession.Sample(at: startAt, model: model, input: totalInput, output: out, duration: nil)
            } else {
                pendingPlanner = nil
            }
            isWaiting = tools > 0
            lastOutputAt = nil
        case "GENERIC":
            if let p = pendingPlanner {
                let endAt = record.date
                let dur: TimeInterval?
                if let endAt, endAt > p.startAt, endAt - p.startAt <= 600 {
                    dur = endAt - p.startAt
                } else {
                    dur = nil
                }
                let settledAt = endAt ?? p.startAt
                let measurement = ModelActivitySession.Sample(at: settledAt, model: p.model, input: p.input, output: p.output, duration: dur)
                sample = measurement
                pruneSamples(now: settledAt)
                if measurement.duration != nil {
                    recentSamples.append(measurement)
                    if recentSamples.count > ModelActivitySession.maximumSamples {
                        recentSamples.removeFirst()
                    }
                }
                pendingPlanner = nil
            }
            let key = record.step_index ?? completedToolSteps.count
            completedToolSteps.insert(key)
            if let endAt = toolCompletedAt ?? record.date {
                latestToolEndAt = max(latestToolEndAt ?? endAt, endAt)
            }
            if expectedTools > 0 && completedToolSteps.count >= expectedTools {
                isWaiting = false
                lastOutputAt = latestToolEndAt ?? record.date
            }
        case "ERROR_MESSAGE":
            pendingPlanner = nil
            isWaiting = false
            lastOutputAt = nil
        default:
            break
        }
    }

    mutating func syncLifecycle(isRunning: Bool, updatedAt: TimeInterval, fileModifiedAt: TimeInterval) {
        if let p = pendingPlanner, p.expectedTools == 0 {
            let candidateEnd = max(updatedAt, fileModifiedAt)
            if candidateEnd > p.startAt, candidateEnd - p.startAt <= 600 {
                let measurement = ModelActivitySession.Sample(
                    at: candidateEnd,
                    model: p.model,
                    input: p.input,
                    output: p.output,
                    duration: candidateEnd - p.startAt
                )
                sample = measurement
                pruneSamples(now: candidateEnd)
                recentSamples.append(measurement)
                if recentSamples.count > ModelActivitySession.maximumSamples {
                    recentSamples.removeFirst()
                }
                pendingPlanner = nil
            }
        }
        if isRunning {
            isOpen = true
        } else if isOpen {
            isOpen = false
            isWaiting = false
            lastOutputAt = nil
            scope = UUID()
        }
    }
}

final class AntigravityRollout {
    static let tailBytes = ActivityRollout.tailBytes
    static let maximumLineBytes = ActivityRollout.maximumLineBytes
    let fd: Int32
    let inode: UInt64
    private(set) var offset: Int64
    private(set) var modifiedAt: TimeInterval
    var session = AntigravityActivitySession()
    var source: DispatchSourceFileSystemObject?
    private var pending = Data()
    private var skippingLine = false
    private var oversizedGeneric: (record: AntigravityStepRecord, completedAt: TimeInterval?)?
    private let decoder = JSONDecoder()

    init?(path: String) {
        fd = Darwin.open(path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { Darwin.close(fd); return nil }
        inode = UInt64(info.st_ino)
        offset = max(0, info.st_size - Int64(Self.tailBytes))
        skippingLine = offset > 0
        modifiedAt = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9
    }

    deinit {
        if let source { source.cancel() } else { Darwin.close(fd) }
    }

    @discardableResult func drain() -> Bool {
        var info = stat()
        guard fstat(fd, &info) == 0 else { return false }
        modifiedAt = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9
        if info.st_size < offset {
            offset = 0; pending.removeAll(keepingCapacity: true); skippingLine = false
            oversizedGeneric = nil
            session = AntigravityActivitySession(model: session.model)
        }
        let target = min(info.st_size, offset + Int64(Self.tailBytes))
        guard target > offset else { return false }
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while offset < target {
            let count = pread(fd, &buffer, min(buffer.count, Int(target - offset)), off_t(offset))
            guard count > 0 else { break }
            offset += Int64(count)
            ingest(Data(buffer.prefix(count)))
        }
        return offset < info.st_size
    }

    private static func extractCompletedAt(from prefixData: Data) -> TimeInterval? {
        let head = String(decoding: prefixData.prefix(360), as: UTF8.self)
        guard let marker = head.range(of: "Completed At: ") else { return nil }
        let tail = head[marker.upperBound...]
        let token = tail.prefix { $0 != "\\" && $0 != "\n" && $0 != "\r" && $0 != "\"" }
        return ActivityClock.parse(String(token))
    }

    private func genericHeader(_ chunk: Data.SubSequence) -> (AntigravityStepRecord, TimeInterval?)? {
        var prefix = Data(pending.prefix(512))
        if prefix.count < 512 {
            prefix.append(chunk.prefix(512 - prefix.count))
        }
        let completedAt = Self.extractCompletedAt(from: prefix)
        let text = String(decoding: prefix, as: UTF8.self)
        guard let field = text.range(of: #",\s*"content"\s*:"#, options: .regularExpression),
              let record = try? decoder.decode(AntigravityStepRecord.self, from: Data((text[..<field.lowerBound] + "}").utf8)),
              record.type == "GENERIC" else { return nil }
        return (record, completedAt)
    }

    func ingest(_ bytes: Data) {
        var start = bytes.startIndex
        while start < bytes.endIndex {
            let end = bytes[start...].firstIndex(of: 10) ?? bytes.endIndex
            if !skippingLine {
                if pending.count + end - start <= Self.maximumLineBytes {
                    pending.append(bytes[start..<end])
                } else {
                    oversizedGeneric = genericHeader(bytes[start..<end])
                    pending = Data()
                    skippingLine = true
                    if oversizedGeneric == nil { session.invalidatePending() }
                }
            }
            if end == bytes.endIndex { break }
            if let generic = oversizedGeneric {
                session.consume(generic.record, toolCompletedAt: generic.completedAt)
                oversizedGeneric = nil
            } else if !skippingLine, !pending.isEmpty {
                let completedAt = Self.extractCompletedAt(from: pending)
                if let record = try? decoder.decode(AntigravityStepRecord.self, from: pending) {
                    session.consume(record, toolCompletedAt: completedAt)
                } else {
                    session.invalidatePending()
                }
            }
            if pending.count > 16 * 1024 { pending = Data() }
            else { pending.removeAll(keepingCapacity: true) }
            skippingLine = false
            start = end + 1
        }
    }
}

/// One serial, low-priority collector shared by the task lights and model panel.
/// No recursive directory scans, network requests, hooks, or extra processes.
final class ModelActivityMonitor: @unchecked Sendable {
    static let activeSeconds: TimeInterval = 75
    static let sampleSeconds = ModelActivitySession.averageSeconds
    let home: URL
    let antigravityHome: URL?
    private let queue = DispatchQueue(label: "CodexBalance.model-activity", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var files: [String: ActivityRollout] = [:]
    private var threads: [ActivityThread] = []
    private var unread = Set<String>()
    private var globalStamp: Date?
    private var available = false
    private var writerPaths: Set<String>?
    private var agFiles: [String: AntigravityRollout] = [:]
    private var agRows: [AntigravityConversationRow] = []
    private var agAnnotations: [String: (stamp: Date, archived: Bool, lastViewedAt: TimeInterval?)] = [:]
    private var agAvailable = false
    private var agAlive: Bool? = false
    private var stopped = true
    private var flushScheduled = false
    private var lastSnapshot: ModelActivitySnapshot?
    private var streamStarts: [UUID: TimeInterval] = [:]
    private let onUpdate: @MainActor @Sendable (ModelActivitySnapshot) -> Void
    private let openRollouts: @Sendable () -> Set<String>?
    private let antigravityRunning: @Sendable () -> Bool?

    init(
        home: URL,
        antigravityHome: URL? = nil,
        openRollouts: @escaping @Sendable () -> Set<String>? = ActivityProcesses.rolloutPaths,
        antigravityRunning: @escaping @Sendable () -> Bool? = ActivityProcesses.antigravityRunning,
        onUpdate: @escaping @MainActor @Sendable (ModelActivitySnapshot) -> Void
    ) {
        self.home = home
        self.antigravityHome = antigravityHome
        self.onUpdate = onUpdate
        self.openRollouts = openRollouts
        self.antigravityRunning = antigravityRunning
    }

    func start() {
        queue.async { [self] in
            guard stopped else { return }
            stopped = false
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(200))
            timer.setEventHandler { [weak self] in self?.discover() }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async { [self] in
            stopped = true; timer?.cancel(); timer = nil; files.removeAll(); agFiles.removeAll()
        }
    }

    // Also used by the read-only diagnostic entry point and isolated tests.
    func collectOnce(now: TimeInterval = Date().timeIntervalSince1970) -> ModelActivitySnapshot {
        discover(now: now, watch: false)
        return snapshot(now: now)
    }

    private func discover(now: TimeInterval = Date().timeIntervalSince1970, watch: Bool = true) {
        let dbRows = ActivityDatabase.threads(at: home.appendingPathComponent("state_5.sqlite"))
        available = dbRows != nil
        if let dbRows { threads = dbRows }
        writerPaths = openRollouts()
        readUnread()
        let candidates = threads.filter { !$0.path.isEmpty }
        let paths = Set(candidates.map(\.path))
        for path in Array(files.keys) where !paths.contains(path) { files.removeValue(forKey: path) }
        for thread in candidates {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: thread.path),
                  let modified = attributes[.modificationDate] as? Date,
                  let inode = attributes[.systemFileNumber] as? NSNumber else { files.removeValue(forKey: thread.path); continue }
            if files[thread.path]?.inode != inode.uint64Value { files.removeValue(forKey: thread.path) }
            guard writerPaths?.contains(thread.path) == true || now - modified.timeIntervalSince1970 <= Self.activeSeconds,
                  modified.timeIntervalSince1970 <= now + 5 else {
                if writerPaths != nil || files[thread.path]?.session.isOpen != true {
                    files.removeValue(forKey: thread.path)
                }
                continue
            }
            if files[thread.path] == nil, let file = ActivityRollout(path: thread.path, model: thread.model) {
                files[thread.path] = file
                if watch {
                    let fd = file.fd
                    let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename], queue: queue)
                    source.setEventHandler { [weak self] in self?.scheduleFlush() }
                    source.setCancelHandler { Darwin.close(fd) }
                    file.source = source
                    source.resume()
                }
            }
        }
        discoverAntigravity(now: now, watch: watch)
        drain()
        refreshStreamStarts(now: now)
        if watch { publish(now: now) }
    }

    private func discoverAntigravity(now: TimeInterval, watch: Bool) {
        guard let agHome = antigravityHome else {
            agAvailable = false
            agRows.removeAll()
            agFiles.removeAll()
            return
        }
        let rows = AntigravityActivityDatabase.conversations(at: agHome)
        agAvailable = rows != nil
        if let rows { agRows = rows }
        agAlive = antigravityRunning()

        let annotationsDir = agHome.appendingPathComponent("annotations", isDirectory: true)
        let knownIDs = Set(agRows.map(\.id))
        for id in Array(agAnnotations.keys) where !knownIDs.contains(id) {
            agAnnotations.removeValue(forKey: id)
        }
        var nonArchived: [AntigravityConversationRow] = []
        nonArchived.reserveCapacity(agRows.count)
        for row in agRows {
            let pbURL = annotationsDir.appendingPathComponent("\(row.id).pbtxt")
            if let stamp = (try? FileManager.default.attributesOfItem(atPath: pbURL.path)[.modificationDate]) as? Date {
                if agAnnotations[row.id]?.stamp != stamp, let data = try? Data(contentsOf: pbURL) {
                    let parsed = AntigravityActivityDatabase.parseAnnotation(data)
                    agAnnotations[row.id] = (stamp, parsed.archived, parsed.lastViewedAt)
                }
            } else {
                agAnnotations.removeValue(forKey: row.id)
            }
            if agAnnotations[row.id]?.archived == true { continue }
            nonArchived.append(row)
        }
        agRows = nonArchived

        let candidatePaths = Set(agRows.map(\.path))
        for path in Array(agFiles.keys) where !candidatePaths.contains(path) {
            agFiles.removeValue(forKey: path)
        }
        for row in agRows {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: row.path),
                  let modified = attributes[.modificationDate] as? Date,
                  let inode = attributes[.systemFileNumber] as? NSNumber else {
                agFiles.removeValue(forKey: row.path)
                continue
            }
            if agFiles[row.path]?.inode != inode.uint64Value {
                agFiles.removeValue(forKey: row.path)
            }
            let liveRunning = row.isRunning && (agAlive ?? true)
            guard liveRunning || now - modified.timeIntervalSince1970 <= Self.activeSeconds,
                  modified.timeIntervalSince1970 <= now + 5 else {
                if agAlive != nil || agFiles[row.path]?.session.isOpen != true {
                    agFiles.removeValue(forKey: row.path)
                }
                continue
            }
            if agFiles[row.path] == nil, let file = AntigravityRollout(path: row.path) {
                agFiles[row.path] = file
                if watch {
                    let fd = file.fd
                    let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename], queue: queue)
                    source.setEventHandler { [weak self] in self?.scheduleFlush() }
                    source.setCancelHandler { Darwin.close(fd) }
                    file.source = source
                    source.resume()
                }
            }
        }
    }

    /// Rollouts can first mention reasoning/text when the item is already complete.
    /// Recognize an open item in this turn's native trace without extracting its body.
    private func refreshStreamStarts(now: TimeInterval) {
        streamStarts.removeAll(keepingCapacity: true)
        let candidates = threads.compactMap { thread -> (ActivityThread, ActivityRollout)? in
            guard let file = files[thread.path], file.session.isOpen, !file.session.isWaiting,
                  (writerPaths?.contains(thread.path) ?? true) else { return nil }
            return (thread, file)
        }
        guard !candidates.isEmpty else { return }
        var db: OpaquePointer?
        defer { if let db { sqlite3_close(db) } }
        let url = home.appendingPathComponent("logs_2.sqlite")
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else { return }
        let sql = """
        SELECT ts + ts_nanos / 1000000000.0,
               NOT instr(body, ': ToolCall:') AND (instr(body, ?3 || 'reasoning" item_id="') OR instr(body, ?3 || 'message" item_id="'))
          FROM (SELECT id, ts, ts_nanos, CASE WHEN target = 'codex_core::stream_events_utils'
                    THEN substr(feedback_log_body, 1, 4096) END AS body
                  FROM logs INDEXED BY idx_logs_thread_id_ts
                 WHERE thread_id = ?1 AND ts >= ?2
                 ORDER BY ts DESC, ts_nanos DESC, id DESC LIMIT 96)
         WHERE instr(body, ': Output item item_type=') OR instr(body, ': ToolCall:')
         ORDER BY ts DESC, ts_nanos DESC, id DESC LIMIT 1
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (thread, file) in candidates {
            guard let turn = file.session.turnID else { continue }
            let start = ":try_run_sampling_request{turn_id=\(turn) model=\(file.session.model)}: Output item item_type=\""
            sqlite3_reset(stmt)
            sqlite3_bind_text(stmt, 1, thread.id, -1, transient)
            sqlite3_bind_int64(stmt, 2, Int64(now - Self.sampleSeconds))
            sqlite3_bind_text(stmt, 3, start, -1, transient)
            if sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_int(stmt, 1) != 0 {
                streamStarts[file.session.scope] = sqlite3_column_double(stmt, 0)
            }
        }
    }

    private func scheduleFlush() {
        guard !stopped, !flushScheduled else { return }
        flushScheduled = true
        queue.asyncAfter(deadline: .now() + .milliseconds(150)) { [weak self] in
            guard let self else { return }
            self.flushScheduled = false
            guard !self.stopped else { return }
            self.drain()
            self.publish(now: Date().timeIntervalSince1970)
        }
    }

    private func drain() {
        var more = false
        for file in files.values { if file.drain() { more = true } }
        let agByPath = Dictionary(uniqueKeysWithValues: agRows.map { ($0.path, $0) })
        for (path, file) in agFiles {
            if file.drain() { more = true }
            if let row = agByPath[path] {
                let running = row.isRunning && (agAlive ?? true)
                file.session.syncLifecycle(isRunning: running, updatedAt: row.updatedAt, fileModifiedAt: file.modifiedAt)
            }
        }
        if more { scheduleFlush() }
    }

    private struct GlobalState: Decodable {
        struct Persisted: Decodable {
            let unread: [String: [String]]?
            enum CodingKeys: String, CodingKey { case unread = "unread-thread-ids-by-host-v1" }
        }
        let persisted: Persisted?
        enum CodingKeys: String, CodingKey { case persisted = "electron-persisted-atom-state" }
    }

    private func readUnread() {
        let path = home.appendingPathComponent(".codex-global-state.json")
        let stamp = (try? FileManager.default.attributesOfItem(atPath: path.path)[.modificationDate]) as? Date
        guard stamp != globalStamp else { return }
        globalStamp = stamp
        guard let data = try? Data(contentsOf: path), let state = try? JSONDecoder().decode(GlobalState.self, from: data) else {
            unread.removeAll(); return
        }
        unread = Set(state.persisted?.unread?.values.flatMap { $0 } ?? [])
    }

    private struct UnifiedTask {
        let model: String
        let scope: UUID
        let isGenerating: Bool
        let isWaiting: Bool
        let isQuiet: Bool
        let isSubagent: Bool
        let sample: ModelActivitySession.Sample?
        let recentSamples: [ModelActivitySession.Sample]
    }

    private func snapshot(now: TimeInterval) -> ModelActivitySnapshot {
        for file in files.values { file.session.pruneSamples(now: now) }
        for file in agFiles.values { file.session.pruneSamples(now: now) }

        let subagentPaths = Set(threads.filter { !$0.userVisible }.map(\.path))
        var unified: [UnifiedTask] = []

        for (path, file) in files where file.session.isOpen && (writerPaths?.contains(path) ?? true) {
            let session = file.session
            let start = streamStarts[session.scope].flatMap { ts in
                ts > (session.streamBoundaryAt ?? .infinity) ? ts : nil
            }
            let at = max(start ?? -.infinity, session.lastOutputAt ?? -.infinity)
            let generating = !session.isWaiting
                && now >= at && now - at <= Self.sampleSeconds
                && (writerPaths != nil || now - file.modifiedAt <= Self.activeSeconds)
            unified.append(UnifiedTask(
                model: session.model.isEmpty ? "Codex" : session.model,
                scope: session.scope,
                isGenerating: generating,
                isWaiting: session.isWaiting,
                isQuiet: writerPaths == nil && now - file.modifiedAt > Self.activeSeconds,
                isSubagent: subagentPaths.contains(path),
                sample: session.sample,
                recentSamples: session.recentSamples
            ))
        }

        let agSubagentPaths = Set(agRows.filter { !$0.userVisible }.map(\.path))
        let agRunningPaths = Set(agRows.filter(\.isRunning).map(\.path))
        if agAlive != false {
            for (path, file) in agFiles where file.session.isOpen && agRunningPaths.contains(path) {
                let session = file.session
                let at = session.lastOutputAt ?? -.infinity
                let generating = !session.isWaiting
                    && now >= at && now - at <= Self.sampleSeconds
                    && (agAlive != nil || now - file.modifiedAt <= Self.activeSeconds)
                unified.append(UnifiedTask(
                    model: session.model.isEmpty ? "Antigravity" : session.model,
                    scope: session.scope,
                    isGenerating: generating,
                    isWaiting: session.isWaiting,
                    isQuiet: agAlive == nil && now - file.modifiedAt > Self.activeSeconds,
                    isSubagent: agSubagentPaths.contains(path),
                    sample: session.sample,
                    recentSamples: session.recentSamples
                ))
            }
        }

        let grouped = Dictionary(grouping: unified, by: \.model)
        var totalOutput = 0.0, totalDuration = 0.0
        var measuredScopes = Set<UUID>()
        let rows = grouped.map { model, members -> ModelActivityRow in
            let generating = members.filter(\.isGenerating)
            let samples = members.compactMap(\.sample).filter { now >= $0.at && now - $0.at <= Self.sampleSeconds }
            let inputs = samples.compactMap(\.input)
            let responses = generating.flatMap { member in
                member.recentSamples.filter { ($0.model.isEmpty ? model : $0.model) == model && now >= $0.at }.map { (member.scope, $0) }
            }
            let duration = responses.reduce(0.0) { $0 + ($1.1.duration ?? 0) }
            let output = responses.reduce(0.0) { $0 + Double($1.1.output) }
            let contributors = Set(responses.map { $0.0 })
            measuredScopes.formUnion(contributors)
            totalOutput += output
            totalDuration += duration
            return ModelActivityRow(
                model: model,
                tasks: members.count,
                generating: generating.count,
                inputTokens: inputs.isEmpty ? nil : inputs.reduce(0, +),
                inputTasks: inputs.count,
                outputTPS: duration > 0 ? output / duration : nil,
                measuredTasks: contributors.count,
                quietTasks: members.filter(\.isQuiet).count,
                responseSamples: responses.count,
                subagentTasks: members.filter(\.isSubagent).count,
                toolWaitingTasks: members.filter(\.isWaiting).count
            )
        }.sorted { $0.model.localizedStandardCompare($1.model) == .orderedAscending }

        let codexHasUnread = (!available && threads.isEmpty && !unread.isEmpty)
            || threads.contains { $0.userVisible && unread.contains($0.id) && now >= $0.updatedAt && now - $0.updatedAt <= 86_400 }
        let agHasUnread = agRows.contains { row in
            guard row.userVisible, !row.isRunning, row.stepCount > 0,
                  now >= row.updatedAt, now - row.updatedAt <= 86_400,
                  let viewed = agAnnotations[row.id]?.lastViewedAt else { return false }
            return row.updatedAt - viewed > 1.0
        }
        let isReady = antigravityHome == nil ? available : (available || agAvailable)
        return ModelActivitySnapshot(
            availability: isReady ? .ready : .unavailable,
            rows: rows,
            hasUnread: codexHasUnread || agHasUnread,
            overallTPS: totalDuration > 0 ? totalOutput / totalDuration : nil,
            openScopes: Set(unified.map(\.scope)),
            measuredScopes: measuredScopes
        )
    }

    private func publish(now: TimeInterval) {
        let next = snapshot(now: now)
        guard next != lastSnapshot else { return }
        lastSnapshot = next
        let callback = onUpdate
        DispatchQueue.main.async { callback(next) }
    }
}
