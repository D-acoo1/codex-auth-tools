import Foundation
import SQLite3

// Synthetic metadata only: no real conversation, path, account or credential.
var assertions = 0
@MainActor func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    assertions += 1
    if !condition() { fatalError("FAIL: \(message)") }
}
let epoch = Date().timeIntervalSince1970.rounded(.down) - 10
let formatter = ISO8601DateFormatter()
formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
@MainActor func line(_ type: String, _ payload: [String: Any] = [:], at: Double = 8) -> Data {
    var data = try! JSONSerialization.data(withJSONObject: ["type": type,
        "timestamp": formatter.string(from: Date(timeIntervalSince1970: epoch + at)), "payload": payload])
    data.append(10); return data
}
@MainActor func record(_ type: String, _ payload: [String: Any] = [:], at: Double = 8) -> ActivityRecord {
    try! JSONDecoder().decode(ActivityRecord.self, from: line(type, payload, at: at))
}
@MainActor func start(_ turn: String = "turn-a", model: String = "model-a") -> ActivityRecord {
    record("turn_context", ["turn_id": turn, "model": model])
}
@MainActor func item(_ type: String = "Reasoning", from: Double, to: Double) -> ActivityRecord {
    record("event_msg", ["type": "item_completed", "item": ["type": type],
        "started_at_ms": (epoch + from) * 1000, "completed_at_ms": (epoch + to) * 1000])
}
@MainActor func usage(total: Int = 1400, output: Int = 1400, reasoning: Int? = nil, response: String = "response-a", legacy: Bool = false, at: Double = 8) -> ActivityRecord {
    let last = ["input_tokens": 24000, "cached_input_tokens": 22000, "output_tokens": output, "reasoning_output_tokens": reasoning ?? output]
    let all = ["output_tokens": total, "input_tokens": total + 50000]
    return legacy
        ? record("event_msg", ["type": "token_count", "info": ["last_token_usage": last, "total_token_usage": all]], at: at)
        : record("token_usage_record", ["response_id": response, "usage": last, "thread_token_usage": all], at: at)
}
@MainActor func measuredSession() -> ModelActivitySession {
    var s = ModelActivitySession(model: "model-a")
    s.consume(start()); s.consume(item(from: 0, to: 4))
    s.consume(item("AgentMessage", from: 5, to: 8)); s.consume(usage(reasoning: 1200))
    return s
}

var session = measuredSession()
expect(abs(session.sample!.tps! - 200) < 0.001, "model windows, not tool/wall time; reasoning counted once")
expect(session.sample?.input == 24000, "cache is a subset, not extra input")
expect(ModelActivitySession.unionDuration([(1, 5), (3, 7), (9, 10)]) == 7, "union overlapping intervals")
session.consume(usage(legacy: true))
expect(session.sample?.tps == 200, "dual carrier does not clear or duplicate the sample")
expect(session.recentSamples.count == 1, "dual carriers contribute only once to the average")
session.consume(item(from: 4, to: 6))
session.consume(usage(legacy: true))
session.consume(usage(total: 1600, output: 200, response: "response-b"))
expect(session.sample?.tps == 100, "late duplicate preserves the next response's timing")
session.consume(record("response_item", ["type": "custom_tool_call", "call_id": "call-a"]))
session.consume(record("response_item", ["type": "custom_tool_call", "call_id": "call-b"]))
expect(session.isWaiting, "parallel tool wait")
session.consume(record("response_item", ["type": "custom_tool_call_output", "call_id": "call-a"]))
expect(session.isWaiting, "one of two tools still pending")
session.consume(record("response_item", ["type": "custom_tool_call_output", "call_id": "call-b"]))
expect(!session.isWaiting, "tools complete")
session.consume(record("event_msg", ["type": "task_complete"]))
expect(!session.isOpen, "completed tasks are not live throughput")
session.consume(start("turn-b"))
expect(session.sample == nil, "new turn clears previous speed")
expect(session.recentSamples.count == 2, "a new turn preserves recent measurements for the average")
session.consume(item(from: 0, to: 4)); session.consume(usage())
expect(session.sample?.tps == 350, "new turn can reuse per-turn counters")
session.consume(start("turn-c", model: "model-b"))
expect(session.model == "model-b" && session.sample == nil, "model switch clears old sample")
expect(session.recentSamples.allSatisfy { $0.model == "model-a" }, "recent history stays attributed to its measured model")
for terminal in ["turn_aborted", "task_failed"] {
    session.consume(start())
    session.consume(record("event_msg", ["type": terminal]))
    expect(!session.isOpen, "interrupted/failed tasks close")
}
session.consume(start())
session.consume(record("response_item", ["type": "message", "role": "assistant", "phase": "final_answer"]))
expect(!session.isOpen, "assistant final answer closes a task")
let integerDate = try! JSONDecoder().decode(ActivityRecord.self,
    from: Data("{\"type\":\"event_msg\",\"timestamp\":\"2026-10-22T14:50:09Z\"}".utf8))
expect(integerDate.date == 1792680609, "ISO timestamp without fractional seconds")

var attached = ModelActivitySession(model: "model-a")
attached.consume(item(from: 0, to: 4)); attached.consume(usage())
expect(attached.sample?.tps == nil, "tail attach cannot assume a complete first response")
attached.consume(item(from: 0, to: 4)); attached.consume(usage(total: 2800, response: "response-b"))
expect(attached.sample?.tps == 350, "later complete response can be measured")
attached.invalidateTiming(); attached.consume(item(from: 0, to: 4)); attached.consume(usage(total: 4200, response: "response-c"))
expect(attached.sample?.tps == nil, "truncated/oversized record invalidates only its measurement")
attached.consume(usage(total: 5600, response: "response-d"))
expect(attached.sample?.tps == nil, "no timings means unavailable, not zero or fabricated TPS")
attached.consume(item(from: 2, to: 2)); attached.consume(usage(total: 7000, response: "response-e"))
expect(attached.sample?.tps == nil, "zero duration is not infinite TPS")
expect(attached.recentSamples.count == 1, "incomplete or invalid timings do not dilute the valid average")

// All recognized model items must be timed, not just one convenient subset.
for type in ["Reasoning", "AgentMessage", "Plan"] {
    let invalidTimings: [[String: Any]] = [
        ["completed_at_ms": (epoch + 8) * 1000],
        ["started_at_ms": (epoch + 5) * 1000],
        ["started_at_ms": (epoch + 8) * 1000, "completed_at_ms": (epoch + 7) * 1000],
        ["started_at_ms": (epoch + 5) * 1000, "completed_at_ms": (epoch + 5) * 1000],
        ["started_at_ms": 0, "completed_at_ms": (epoch + 8) * 1000],
        ["started_at_ms": (epoch + 5) * 1000, "completed_at_ms": (epoch + 14) * 1000]
    ]
    for (index, timing) in invalidTimings.enumerated() {
        for badFirst in [false, true] {
            var partial = ModelActivitySession(model: "model-a")
            partial.consume(start())
            var payload = timing
            payload["type"] = "item_completed"; payload["item"] = ["type": type]
            let bad = record("event_msg", payload)
            if badFirst { partial.consume(bad) }
            partial.consume(item(from: 0, to: 4))
            if !badFirst { partial.consume(bad) }
            partial.consume(usage(output: 800))
            expect(partial.sample?.tps == nil && partial.recentSamples.isEmpty,
                "\(type) invalid timing \(index), badFirst=\(badFirst): never divide full output by a partial interval")
            partial.consume(item(from: 0, to: 4))
            partial.consume(usage(total: 1800, output: 400, response: "complete"))
            expect(partial.sample?.tps == 100 && partial.recentSamples.count == 1,
                "a complete accounting boundary recovers after invalid timing")
        }
    }
}
var overflow = measuredSession()
for _ in 0..<129 { overflow.consume(item(from: 0, to: 1)) }
overflow.consume(item(from: 1, to: 4))
overflow.consume(usage(total: 2200, output: 800, response: "overflow"))
expect(overflow.sample?.tps == nil && overflow.recentSamples.count == 1,
    "item overflow stays invalid and preserves earlier valid history")

// Tool responses may have a timed reasoning item but no timing for the generated
// call arguments. Test both accounting carriers with the same response shape.
for legacy in [false, true] {
    for (reasoning, expected) in [(0, Double?.none), (460, 115.0), (990, nil)] {
        var mixed = ModelActivitySession(model: "model-a")
        mixed.consume(start())
        mixed.consume(item(from: 0, to: 4))
        mixed.consume(item("AgentMessage", from: 4, to: 8))
        mixed.consume(record("response_item", ["type": "custom_tool_call", "call_id": "a"]))
        mixed.consume(usage(output: 989, reasoning: reasoning, legacy: legacy))
        expect(mixed.sample?.tps == expected, "mixed scopes never inflate TPS; invalid breakdowns are rejected")
        expect(mixed.sample?.input == 24000, "unmeasured output does not discard input counters")
        expect(mixed.lastOutputAt == nil, "accounting cannot signal generation")
        mixed.consume(record("response_item", ["type": "reasoning"]))
        expect(mixed.isWaiting && mixed.lastOutputAt == nil, "late output cannot bypass a pending call")
        mixed.consume(record("response_item", ["type": "custom_tool_call_output", "call_id": "a"]))
        expect(!mixed.isWaiting && mixed.lastOutputAt == nil, "tool return alone has no output evidence")
    }
}
var mismatch = ModelActivitySession(model: "model-a")
mismatch.consume(start())
mismatch.consume(item(from: 0, to: 6.464))
mismatch.consume(usage(output: 989, reasoning: 0))
expect(mismatch.recentSamples.isEmpty, "989 non-reasoning tokens cannot be divided by 6.464 seconds of reasoning")
mismatch.consume(item(from: 0, to: 4))
mismatch.consume(record("token_usage_record", ["response_id": "no-split", "usage": ["output_tokens": 989]]))
expect(mismatch.recentSamples.isEmpty, "a missing counter is not zero or evidence of a matching scope")
mismatch.consume(item("AgentMessage", from: 4, to: 6))
mismatch.consume(usage(output: 200, reasoning: 0, response: "text-only"))
expect(mismatch.sample?.tps == 100, "complete text-only output recovers at the next boundary")
mismatch.consume(item(from: 0, to: 2))
mismatch.consume(record("response_item", ["type": "reasoning"]))
mismatch.consume(record("response_item", ["type": "reasoning"]))
mismatch.consume(usage(output: 300, response: "missing-item"))
expect(mismatch.sample?.tps == nil, "an untimed reasoning item invalidates the bucket")

// Cumulative native and legacy totals are different namespaces. A mirror may
// arrive after timing for the next response, so comparing those totals is unsafe.
for mirrorTotal in [400, 1400] {
    var native = ModelActivitySession(model: "model-a")
    native.consume(start()); native.consume(item(from: 0, to: 4))
    native.consume(usage(total: 400, output: 400, response: "native-a", at: 4))
    native.consume(item(from: 5, to: 7))
    native.consume(usage(total: mirrorTotal, output: 400, legacy: true, at: 7.1))
    native.consume(usage(total: 600, output: 200, response: "native-b", at: 7.2))
    expect(native.sample?.tps == 100 && native.recentSamples.count == 2,
        "late legacy total \(mirrorTotal) cannot steal native response timing")
    expect(native.recentSamples.reduce(0) { $0 + $1.output } == 600
        && native.recentSamples.reduce(0) { $0 + ($1.duration ?? 0) } == 6,
        "native-only weighted mean stays 600/6 rather than counting a legacy mirror")
    native.consume(item(from: 5, to: 7))
    native.consume(usage(total: 9999, output: 400, response: "native-a"))
    native.consume(usage(total: 600, output: 200, response: "native-c"))
    expect(native.sample?.tps == 100 && native.recentSamples.count == 3,
        "native response identity, not cumulative or equal per-response counts, owns deduplication")
}
var interrupted = measuredSession()
interrupted.invalidateTiming()
interrupted.consume(usage(total: 9999, legacy: true))
interrupted.consume(item(from: 0, to: 4))
interrupted.consume(usage(total: 1800, output: 400, response: "after-gap"))
expect(interrupted.sample?.tps == nil && interrupted.recentSamples.count == 1,
    "a late legacy mirror cannot revalidate timing after a skipped/malformed record")
interrupted.consume(item(from: 0, to: 4))
interrupted.consume(usage(total: 2200, output: 400, response: "after-boundary"))
expect(interrupted.sample?.tps == 100 && interrupted.recentSamples.count == 2,
    "native timing recovers at the next complete response without losing old valid samples")

var legacyOnly = ModelActivitySession(model: "model-a")
legacyOnly.consume(start()); legacyOnly.consume(item(from: 0, to: 4))
legacyOnly.consume(record("event_msg", ["type": "token_count"]))
legacyOnly.consume(usage(total: 400, output: 400, legacy: true))
expect(legacyOnly.sample?.tps == 100, "legacy-only sessions still measure complete responses")
legacyOnly.consume(item(from: 5, to: 7))
legacyOnly.consume(usage(total: 400, output: 400, legacy: true))
legacyOnly.consume(usage(total: 600, output: 200, legacy: true))
expect(legacyOnly.sample?.tps == 100 && legacyOnly.recentSamples.count == 2,
    "legacy-only duplicate totals preserve the following response interval")
legacyOnly.consume(item(from: 5, to: 7))
legacyOnly.consume(usage(total: 600, output: 0, legacy: true))
expect(legacyOnly.sample?.tps == 0, "a measured zero output is zero TPS, not unknown")

var promoted = ModelActivitySession(model: "model-a")
promoted.consume(start()); promoted.consume(item(from: 0, to: 4))
promoted.consume(usage(total: 1400, output: 400, legacy: true, at: 4))
promoted.consume(item(from: 5, to: 6))
promoted.consume(usage(total: 400, output: 400, response: "promoted-a", at: 6))
expect(promoted.sample == nil && promoted.recentSamples.count == 1,
    "source promotion drops ambiguous pending timing without erasing valid legacy history")
promoted.consume(usage(total: 1600, output: 200, legacy: true, at: 7))
promoted.consume(item(from: 6, to: 7))
promoted.consume(usage(total: 600, output: 200, response: "promoted-b", at: 7))
expect(promoted.sample?.tps == nil && promoted.recentSamples.count == 1,
    "partial timing across a source switch cannot become a complete next response")
promoted.consume(item(from: 8, to: 10))
promoted.consume(usage(total: 400, output: 400, response: "promoted-a", at: 10))
promoted.consume(usage(total: 800, output: 200, response: "promoted-c", at: 10))
expect(promoted.sample?.tps == 100 && promoted.recentSamples.count == 2,
    "native accounting recovers after a clean boundary and ignores repeated promotion IDs")
promoted.consume(start("legacy-next-turn")); promoted.consume(item(from: 0, to: 4))
promoted.consume(usage(total: 400, output: 400, legacy: true))
expect(promoted.sample?.tps == 100 && promoted.recentSamples.count == 3,
    "a new turn can resume from a legacy-only writer without losing recent history")

// Unusable native accounting is not evidence to disable a working legacy writer,
// nor is it safe to carry its pending timing into a later response.
for invalidUsage in [
    try! JSONDecoder().decode(ActivityRecord.self, from: Data("{\"type\":\"token_usage_record\"}".utf8)),
    record("token_usage_record", ["usage": ["output_tokens": 400]]),
    record("token_usage_record", ["response_id": "", "usage": ["output_tokens": 400]]),
    record("token_usage_record", ["response_id": "bad"]),
    record("token_usage_record", ["response_id": "bad", "usage": ["output_tokens": -1]]),
    try! JSONDecoder().decode(ActivityRecord.self,
        from: Data("{\"type\":\"token_usage_record\",\"timestamp\":\"bad\",\"payload\":{\"response_id\":\"bad\",\"usage\":{\"output_tokens\":400}}}".utf8))
] {
    var malformed = ModelActivitySession(model: "model-a")
    malformed.consume(start()); malformed.consume(item(from: 0, to: 4))
    malformed.consume(invalidUsage)
    malformed.consume(item(from: 5, to: 7))
    malformed.consume(usage(total: 400, output: 400, legacy: true))
    expect(malformed.sample?.tps == nil && malformed.recentSamples.isEmpty,
        "unusable accounting invalidates timing and the unknown next-response boundary")
    malformed.consume(item(from: 5, to: 7))
    malformed.consume(usage(total: 600, output: 200, legacy: true))
    expect(malformed.sample?.tps == 100,
        "malformed native accounting does not promote away from valid legacy support")
}
var bounded = ModelActivitySession(model: "model-a")
bounded.consume(start())
for index in 0..<150 {
    bounded.consume(item(from: 0, to: 1))
    bounded.consume(usage(total: 1000 + index, output: 100 + index, response: "bounded-\(index)"))
}
expect(bounded.recentSamples.count == ModelActivitySession.maximumSamples, "high-frequency response history is bounded")
bounded.pruneSamples(now: epoch + 69)
expect(bounded.recentSamples.isEmpty, "expired history releases memory")

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
let rollout = root.appendingPathComponent("append.jsonl")
try! line("turn_context", ["model": "model-a"]).write(to: rollout)
var reader = ActivityRollout(path: rollout.path, model: "model-a")!
reader.drain()
let baseline = reader.bytesRead
reader.drain()
expect(reader.bytesRead == baseline, "unchanged files cost zero additional read bytes")
let pending = line("event_msg", ["type": "task_complete"])
let handle = try! FileHandle(forWritingTo: rollout)
try! handle.seekToEnd(); try! handle.write(contentsOf: pending.dropLast())
reader.drain()
expect(reader.session.isOpen, "partial JSONL is held until newline")
try! handle.write(contentsOf: Data([10])); reader.drain()
expect(!reader.session.isOpen, "append completes a split record")
try! handle.truncate(atOffset: 0); try! handle.seek(toOffset: 0)
try! handle.write(contentsOf: line("turn_context")); reader.drain()
expect(reader.session.isOpen && reader.offset < Int64(baseline + pending.count), "truncation resets the reader")
try! handle.close()
let oversized = Data(repeating: 65, count: ActivityRollout.maximumLineBytes + 64 * 1024) + Data([10])
reader.ingest(oversized)
reader.ingest(line("event_msg", ["type": "task_complete"]))
expect(!reader.session.isOpen, "oversized content does not prevent later lifecycle events")
reader.ingest(line("turn_context", ["model": "模型-🧪"]))
let unicode = line("turn_context", ["model": "模型-🚀"])
for byte in unicode { reader.ingest(Data([byte])) }
expect(reader.session.model == "模型-🚀", "split UTF-8 is decoded only at record boundaries")

// Warm attachment: a call is already pending when its multi-batch return arrives.
let returnStamp = formatter.string(from: Date(timeIntervalSince1970: epoch + 8))
@MainActor func largeReturn(_ type: String, id: String, kib: Int, carrier: String = "response_item") -> Data {
    let header = #"{"timestamp":"\#(returnStamp)","ordinal":9,"type":"\#(carrier)","payload":{"type":"\#(type)","id":"item","call_id":"\#(id)", "output" :""#
    return Data(header.utf8) + Data(repeating: 120, count: kib * 1024) + Data("\"},\"metadata\":{}}\n".utf8)
}
reader.session = measuredSession()
reader.ingest(line("response_item", ["type":"function_call", "call_id":"a"]))
reader.ingest(line("response_item", ["type":"custom_tool_call", "call_id":"b"]))
reader.ingest(largeReturn("custom_tool_call_output", id: "a", kib: 305, carrier: "event_msg"))
reader.ingest(largeReturn("custom_tool_call_output", id: "unrelated", kib: 305))
reader.ingest(largeReturn("custom_tool_call_output", id: "b", kib: 1247))
expect(reader.session.isWaiting, "only the matched parallel call finishes; unknown calls and other carriers cannot release a wait")
let splitReturn = largeReturn("function_call_output", id: "a", kib: 305)
for chunk in stride(from: 0, to: splitReturn.count - 1, by: 8191) {
    reader.ingest(splitReturn[chunk..<min(chunk + 8191, splitReturn.count - 1)])
}
expect(reader.session.isWaiting, "an unterminated oversized result does not finish its call")
reader.ingest(Data([10]))
expect(!reader.session.isWaiting && reader.session.lastOutputAt == nil, "large results end the wait without starting generation")
expect(reader.session.recentSamples.count == 1, "tool results neither erase settled samples nor create new ones")
reader.ingest(line("response_item", ["type":"reasoning"]))
expect(reader.session.lastOutputAt != nil, "the next genuine output is visible after both large returns")
reader.ingest(line("response_item", ["type":"tool_search_call", "call_id":"s"]))
reader.ingest(largeReturn("tool_search_output", id: "s", kib: 300))
expect(!reader.session.isWaiting, "a matching search-tool output envelope is recognized too")

// Initial attachment may see only a settlement after a tool record larger than
// the tail window. Recover lifecycle without reading that tool payload.
for legacy in [false, true] {
    var unknown = ModelActivitySession(model: "model-a")
    unknown.consume(usage(legacy: legacy))
    expect(unknown.isOpen, "a valid settlement confirms an otherwise unknown open turn")
    expect(unknown.recentSamples.isEmpty, "settlement-only attachment cannot invent TPS timings")
    unknown.consume(record("event_msg", ["type": "task_complete"]))
    unknown.consume(usage(response: "late", legacy: legacy))
    expect(!unknown.isOpen, "settlement cannot reopen an explicitly completed turn")
}
var quotaOnly = ModelActivitySession(model: "model-a")
quotaOnly.consume(record("event_msg", ["type": "token_count"]))
quotaOnly.consume(record("token_usage_record", ["response_id": "invalid", "usage": ["output_tokens": -1]]))
expect(!quotaOnly.isOpen, "quota-only or invalid accounting does not claim a task")
let largeTool = root.appendingPathComponent("large-tool.jsonl")
try! (line("response_item", ["type": "custom_tool_call_output", "output": String(repeating: "x", count: ActivityRollout.tailBytes + 2048)])
    + line("event_msg", ["type": "token_count", "info": ["last_token_usage": ["output_tokens": 100]]])).write(to: largeTool)
let tailOnly = ActivityRollout(path: largeTool.path, model: "model-a")!
tailOnly.drain()
expect(tailOnly.session.isOpen, "actual tail reader recovers after an oversized tool result")
expect(tailOnly.bytesRead <= ActivityRollout.tailBytes && tailOnly.session.recentSamples.isEmpty,
    "lifecycle recovery neither enlarges the tail nor fabricates a response speed")

let home = root.appendingPathComponent("home", isDirectory: true)
try! FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
let monitor = ModelActivityMonitor(home: home, openRollouts: { nil }, onUpdate: { _ in })
expect(monitor.collectOnce().availability == .unavailable, "missing database is distinct from idle")
let dbURL = home.appendingPathComponent("state_5.sqlite")
var db: OpaquePointer?
expect(sqlite3_open(dbURL.path, &db) == SQLITE_OK, "create fixture database")
@MainActor func sql(_ value: String) { expect(sqlite3_exec(db, value, nil, nil, nil) == SQLITE_OK, "SQL fixture") }
sql("CREATE TABLE threads (id TEXT, updated_at INTEGER, rollout_path TEXT, archived INTEGER, model TEXT, thread_source TEXT, agent_role TEXT)")
@MainActor func evidence(_ seconds: Double) -> Data {
    line("event_msg", ["type": "agent_message", "phase": "commentary"], at: seconds)
}
var synthetic = line("turn_context", ["model": "model-a", "turn_id": "fixture-turn"])
synthetic += line("event_msg", ["type": "item_completed", "item": ["type": "Reasoning"], "started_at_ms": epoch * 1000, "completed_at_ms": (epoch + 4) * 1000])
synthetic += line("token_usage_record", ["response_id": "r", "usage": ["reasoning_output_tokens": 400, "input_tokens": 24000, "output_tokens": 400], "thread_token_usage": ["input_tokens": 24000, "output_tokens": 400]])
synthetic += evidence(8)
let first = home.appendingPathComponent("first.jsonl")
try! synthetic.write(to: first)
let second = home.appendingPathComponent("second.jsonl")
try! line("turn_context", ["model": "model-a"]).write(to: second)
let third = home.appendingPathComponent("third.jsonl")
try! synthetic.write(to: third)
sql("INSERT INTO threads VALUES ('a', \(Int(epoch + 10)), '\(first.path)', 0, 'model-a', 'user', '')")
sql("INSERT INTO threads VALUES ('b', \(Int(epoch + 10)), '\(second.path)', 0, 'model-a', 'subagent', 'worker')")
sql("INSERT INTO threads VALUES ('c', \(Int(epoch + 10)), '\(third.path)', 0, 'model-a', 'user', '')")
sql("INSERT INTO threads VALUES ('archived', \(Int(epoch + 10)), '', 1, 'model-a', 'user', '')")
let other = home.appendingPathComponent("other-model.jsonl")
try! line("turn_context", ["model": "model-b"]).write(to: other)
sql("INSERT INTO threads VALUES ('other', \(Int(epoch + 10)), '\(other.path)', 0, 'model-b', 'user', '')")
let stateURL = home.appendingPathComponent(".codex-global-state.json")
func unread(_ ids: [String]) {
    try! JSONSerialization.data(withJSONObject: ["electron-persisted-atom-state": ["unread-thread-ids-by-host-v1": ["local": ids]]]).write(to: stateURL)
}
unread(["a", "b", "archived"])
let now = epoch + 10
// TPS eligibility is per live task, not per model. Other tasks of the same
// model can be waiting, finished or orphaned without affecting its rate.
let eligibilityHome = root.appendingPathComponent("eligibility-home", isDirectory: true)
try! FileManager.default.createDirectory(at: eligibilityHome, withIntermediateDirectories: true)
var eligibilityDB: OpaquePointer?
expect(sqlite3_open(eligibilityHome.appendingPathComponent("state_5.sqlite").path, &eligibilityDB) == SQLITE_OK, "open eligibility database")
expect(sqlite3_exec(eligibilityDB, "CREATE TABLE threads (id TEXT, updated_at INTEGER, rollout_path TEXT, archived INTEGER, model TEXT, thread_source TEXT)", nil, nil, nil) == SQLITE_OK, "create eligibility table")
@MainActor func eligibilityFile(_ id: String, model: String = "model-a", output: Int, seconds: Double, terminal: String? = nil) -> URL {
    let url = eligibilityHome.appendingPathComponent(id + ".jsonl")
    var data = line("turn_context", ["model": model, "turn_id": id], at: 0)
        + line("event_msg", ["type": "item_completed", "item": ["type": "Reasoning"],
            "started_at_ms": epoch * 1000, "completed_at_ms": (epoch + seconds) * 1000], at: seconds)
        + line("token_usage_record", ["response_id": id, "usage": ["reasoning_output_tokens": output, "output_tokens": output]], at: 8)
    data += evidence(8)
    if let terminal { data += line("event_msg", ["type": terminal], at: 9) }
    try! data.write(to: url)
    expect(sqlite3_exec(eligibilityDB, "INSERT INTO threads VALUES ('\(id)', \(Int(now)), '\(url.path)', 0, '\(model)', 'user')", nil, nil, nil) == SQLITE_OK, "insert eligibility task")
    return url
}
@MainActor func appendEligibility(_ url: URL, _ data: Data) {
    let h = try! FileHandle(forWritingTo: url)
    try! h.seekToEnd(); try! h.write(contentsOf: data); try! h.close()
}
let generatingFile = eligibilityFile("generating", output: 400, seconds: 4)
let waitingFile = eligibilityFile("waiting", output: 1800, seconds: 2)
appendEligibility(waitingFile, line("response_item", ["type": "function_call", "call_id": "approval"], at: 9))
let finishedFile = eligibilityFile("finished", output: 10000, seconds: 1, terminal: "task_complete")
let orphanFile = eligibilityFile("orphan", output: 16000, seconds: 1)
let otherGenerating = eligibilityFile("other-generating", model: "model-b", output: 600, seconds: 3)
let stoppedModel = eligibilityFile("stopped-model", model: "model-c", output: 9000, seconds: 1, terminal: "turn_aborted")
let eligiblePaths: Set<String> = [generatingFile.path, waitingFile.path, finishedFile.path, otherGenerating.path, stoppedModel.path]
let eligibility = ModelActivityMonitor(home: eligibilityHome, openRollouts: { eligiblePaths }, onUpdate: { _ in })
let eligible = eligibility.collectOnce(now: now)
expect(eligible.rows.map(\.model) == ["model-a", "model-b"], "finished-only models disappear immediately, not after the average window")
expect(eligible.openScopes.count == 3 && eligible.measuredScopes.count == 2 &&
    eligible.measuredScopes.isSubset(of: eligible.openScopes), "only distinct owned tasks with measured output supply menu contributors")
let eligibleA = eligible.rows[0]
expect(eligibleA.tasks == 2 && eligibleA.generating == 1, "same-model waiting task remains visible but is not generating")
expect(eligibleA.outputTPS == 100 && eligibleA.responseSamples == 1 && eligibleA.measuredTasks == 1,
    "same-model waiting, finished and orphan samples never contribute to TPS")
expect(abs(eligible.overallTPS! - 1000.0 / 7) < 0.001,
    "only generating tasks contribute output and duration to the cross-model weighted mean")
appendEligibility(generatingFile, line("event_msg", ["type": "item_completed", "item": ["type": "AgentMessage"],
    "started_at_ms": (epoch + 8) * 1000, "completed_at_ms": (epoch + 9) * 1000], at: 9)
    + line("token_usage_record", ["response_id": "weighted", "usage": ["reasoning_output_tokens": 0, "output_tokens": 300]], at: 10) + evidence(10))
let weightedEligible = eligibility.collectOnce(now: now)
expect(weightedEligible.rows.map(\.outputTPS) == [140, 200], "per-model means use only their generating tasks and retain unequal response durations")
expect(weightedEligible.overallTPS == 162.5, "overall TPS is (700+600)/(5+3), not the mean or sum of model means")
appendEligibility(generatingFile, line("response_item", ["type": "custom_tool_call", "call_id": "parallel-a"], at: 11)
    + line("response_item", ["type": "custom_tool_call", "call_id": "parallel-b"], at: 11))
let toolWait = eligibility.collectOnce(now: epoch + 11)
expect(toolWait.rows[0].generating == 0 && toolWait.rows[0].outputTPS == nil && toolWait.rows[0].responseSamples == 0,
    "tool execution or approval removes a task's speed without discarding its task row")
expect(toolWait.openScopes == eligible.openScopes && toolWait.measuredScopes.count == 1 &&
    toolWait.measuredScopes.isSubset(of: eligible.measuredScopes), "a tool wait preserves task identity but stops supplying measurements")
expect(toolWait.overallTPS == 200, "one model waiting cannot dilute the other generating model")
appendEligibility(generatingFile, line("response_item", ["type": "custom_tool_call_output", "call_id": "parallel-a"], at: 12))
expect(eligibility.collectOnce(now: epoch + 12).rows[0].outputTPS == nil, "one outstanding parallel tool keeps the task out of TPS")
appendEligibility(generatingFile, line("response_item", ["type": "custom_tool_call_output", "call_id": "parallel-b"], at: 13))
expect(eligibility.collectOnce(now: epoch + 13).rows[0].outputTPS == nil, "the last tool returning is not generation")
appendEligibility(generatingFile, evidence(13))
expect(eligibility.collectOnce(now: epoch + 13).rows[0].outputTPS == 140,
    "resuming generation reuses that task's recent valid mean without inventing a zero")
appendEligibility(generatingFile, line("event_msg", ["type": "task_complete"], at: 14))
let onlyWaiting = eligibility.collectOnce(now: epoch + 14)
expect(onlyWaiting.rows[0].tasks == 1 && onlyWaiting.rows[0].generating == 0 && onlyWaiting.rows[0].outputTPS == nil,
    "completion removes the finished task immediately even when the model still has a waiting task")
appendEligibility(otherGenerating, line("event_msg", ["type": "task_failed"], at: 14))
expect(eligibility.collectOnce(now: epoch + 14).overallTPS == nil, "no generating task produces unknown overall TPS, not a retained mean or fake zero")
appendEligibility(waitingFile, line("event_msg", ["type": "turn_aborted"], at: 15))
expect(eligibility.collectOnce(now: epoch + 15).rows.isEmpty, "all terminated tasks leave no stale model rows")
appendEligibility(generatingFile, line("turn_context", ["turn_id": "switched", "model": "model-z"], at: 16))
let switchedEligibility = eligibility.collectOnce(now: epoch + 16)
expect(switchedEligibility.openScopes.count == 1 && switchedEligibility.openScopes.isDisjoint(with: eligible.openScopes),
    "a new turn on a reused rollout cannot inherit the menu display")
var menuScope = ModelActivitySession(model: "model-a")
menuScope.consume(start()); let firstScope = menuScope.scope
menuScope.consume(record("turn_context", ["model": "model-b"]))
expect(menuScope.scope != firstScope, "a model switch invalidates the old display scope within the same turn")
let secondScope = menuScope.scope
menuScope.consume(start("next-turn"))
expect(menuScope.scope != secondScope, "a different turn on the same rollout has its own display scope")
let thirdScope = menuScope.scope
menuScope.consume(record("event_msg", ["type": "task_complete"]))
menuScope.consume(record("turn_context", [:]))
expect(menuScope.isOpen && menuScope.scope != thirdScope, "a legacy restart without a turn ID cannot retain a completed readout")
expect(switchedEligibility.rows.map(\.model) == ["model-z"] && switchedEligibility.overallTPS == nil,
    "a generating task on a new model cannot inherit another model's recent samples")
appendEligibility(generatingFile, line("token_usage_record", ["response_id": "switched-boundary", "usage": ["output_tokens": 50]], at: 16)
    + line("event_msg", ["type": "item_completed", "item": ["type": "AgentMessage"],
    "started_at_ms": (epoch + 16) * 1000, "completed_at_ms": (epoch + 18) * 1000], at: 18)
    + line("token_usage_record", ["response_id": "measured-zero", "usage": ["reasoning_output_tokens": 0, "output_tokens": 0]], at: 18) + evidence(18))
expect(eligibility.collectOnce(now: epoch + 18).overallTPS == 0, "a valid zero-output response is still a real zero")
let quietEligibility = ModelActivityMonitor(home: eligibilityHome, openRollouts: { nil }, onUpdate: { _ in })
_ = quietEligibility.collectOnce(now: epoch + 18)
for url in [generatingFile, orphanFile] {
    try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: epoch - 1000)], ofItemAtPath: url.path)
}
// The actual monitor can retain an already observed silent turn when process
// inspection is unavailable, but it must not treat it as currently generating.
let quietSnapshot = quietEligibility.collectOnce(now: epoch + 30)
expect(!quietSnapshot.rows.isEmpty && quietSnapshot.rows.allSatisfy { $0.quietTasks == $0.tasks && $0.generating == 0 && $0.outputTPS == nil }
    && quietSnapshot.overallTPS == nil, "quiet log-only tasks cannot carry a live speed even before their samples expire")
// A live stream may be halfway through a response with nothing new in the rollout.
let streamFile = eligibilityFile("stream", output: 400, seconds: 4)
appendEligibility(streamFile, line("response_item", ["type":"custom_tool_call_output", "call_id":"prior-tool"], at: 10))
let streamPath = streamFile.path
let streamMonitor = ModelActivityMonitor(home: eligibilityHome, openRollouts: { [streamPath] }, onUpdate: { _ in })
@MainActor func stream(_ t: Double) -> ModelActivitySnapshot { streamMonitor.collectOnce(now: epoch + t) }
expect(stream(11).overallTPS == nil, "a tool return with a recent sample is not generation")
let traceURL = eligibilityHome.appendingPathComponent("logs_2.sqlite")
expect(!FileManager.default.fileExists(atPath: traceURL.path), "optional read does not create a trace database")
var logs: OpaquePointer?
expect(sqlite3_open(traceURL.path, &logs) == SQLITE_OK, "open synthetic trace")
expect(sqlite3_exec(logs, "CREATE TABLE logs(id INTEGER PRIMARY KEY, ts INTEGER, ts_nanos INTEGER, thread_id TEXT, target TEXT, feedback_log_body TEXT); CREATE INDEX idx_logs_thread_id_ts ON logs(thread_id,ts DESC,ts_nanos DESC,id DESC)", nil, nil, nil) == SQLITE_OK, "create indexed trace")
@MainActor func mark(_ t: Int, _ kind: String = "reasoning", thread: String = "stream", turn: String = "stream", model: String = "model-a", done: Bool = false) {
    let phase = done ? ":receiving_stream:handle_responses{from=\"output_item_done\"}:handle_output_item_done" : ""
    let body = "run:try_run_sampling_request{turn_id=\(turn) model=\(model)}\(phase): Output item item_type=\"\(kind)\" item_id=\"synthetic\""
    expect(sqlite3_exec(logs, "INSERT INTO logs(ts,ts_nanos,thread_id,target,feedback_log_body) VALUES(\(Int(epoch)+t),0,'\(thread)','codex_core::stream_events_utils','\(body)')", nil, nil, nil) == SQLITE_OK, "append trace metadata")
}
mark(9); expect(stream(11).overallTPS == nil, "a stale start cannot cross the tool-return boundary")
mark(11, thread: "another"); mark(11, turn: "different"); mark(11, model: "different")
expect(stream(12).overallTPS == nil, "only this thread, turn and model can reactivate its own samples")
mark(12)
let early = stream(13)
expect(early.rows.first?.generating == 1 && early.rows.first?.responseSamples == 1 && early.overallTPS == 100,
    "the open reasoning item shows the existing 400/4 average before it finishes or settles")
mark(14, done: true); expect(stream(15).overallTPS == nil, "an output_item_done trace is not another start")
mark(15,"message"); expect(stream(16).overallTPS == 100, "assistant text starts work just like reasoning")
mark(16,"custom_tool_call"); expect(stream(17).overallTPS == nil, "tool argument generation cannot revive a model speed")
mark(17); appendEligibility(streamFile, line("response_item", ["type":"function_call","call_id":"wait"], at: 18))
mark(19); expect(stream(20).rows.first?.generating == 0, "a trace cannot override a tool wait")
appendEligibility(streamFile, line("response_item", ["type":"function_call_output","call_id":"wait"], at: 21))
expect(stream(22).overallTPS == nil, "returning from the tool cannot replay the preceding start")
mark(22)
expect(stream(23).overallTPS == 100, "new output after tool return restores the eligible mean")
expect(stream(90).rows.first?.generating == 0 && stream(90).overallTPS == nil, "an unmatched start expires with the observation window")
mark(91); let unmeasuredStream = stream(92)
expect(unmeasuredStream.rows.first?.generating == 1 && unmeasuredStream.overallTPS == nil,
    "a real stream without a measurement is not zero and cannot invent TPS")
appendEligibility(streamFile, line("event_msg", ["type":"task_complete"], at: 93)); mark(94)
expect(stream(95).rows.isEmpty, "late stream events cannot reopen a completed task")
sqlite3_close(logs)
sqlite3_close(eligibilityDB)
var snapshot = monitor.collectOnce(now: now)
expect(snapshot.availability == .ready && snapshot.rows.count == 2, "same model grouped, different models separated")
let group = snapshot.rows[0]
expect(group.tasks == 3 && group.measuredTasks == 2 && group.outputTPS == 100 && group.responseSamples == 2, "same-model concurrent speeds are averaged, not added")
expect(snapshot.overallTPS == 100, "unknown model speeds do not count as zero in the overall mean")
expect(group.inputTokens == 48000, "per-task inputs summed without caching twice")
expect(group.inputTasks == 2, "input coverage is distinct from task count")
expect(snapshot.hasUnread && snapshot.hasRunning, "unread and running are independent")
unread(["b", "archived"])
snapshot = monitor.collectOnce(now: now)
expect(!snapshot.hasUnread && snapshot.hasRunning, "subagent/archived unread excluded, active subagent included")
snapshot = monitor.collectOnce(now: now + 16)
expect(snapshot.rows[0].outputTPS == 100 && snapshot.rows[0].inputTokens == 48000, "the average survives the former 15-second expiry")
snapshot = monitor.collectOnce(now: now + 80)
expect(snapshot.rows[0].outputTPS == nil && snapshot.rows[0].responseSamples == 0, "averages expire after a minute rather than showing stale speed")
expect(!snapshot.hasRunning && snapshot.rows.allSatisfy { $0.quietTasks == $0.tasks }, "silent open turns stay visible as unknown, not live")

// Exercise the actual monitor across responses, turn boundaries, completion and
// model switches, not merely a view that holds onto an old string.
let averageHome = root.appendingPathComponent("average-home", isDirectory: true)
try! FileManager.default.createDirectory(at: averageHome, withIntermediateDirectories: true)
let averageFile = averageHome.appendingPathComponent("average.jsonl")
try! synthetic.write(to: averageFile)
var averageDB: OpaquePointer?
expect(sqlite3_open(averageHome.appendingPathComponent("state_5.sqlite").path, &averageDB) == SQLITE_OK, "open average fixture")
expect(sqlite3_exec(averageDB, "CREATE TABLE threads (id TEXT, updated_at INTEGER, rollout_path TEXT, archived INTEGER, model TEXT, thread_source TEXT, agent_role TEXT)", nil, nil, nil) == SQLITE_OK, "create average table")
expect(sqlite3_exec(averageDB, "INSERT INTO threads VALUES ('average', \(Int(now)), '\(averageFile.path)', 0, 'model-a', 'user', '')", nil, nil, nil) == SQLITE_OK, "insert average fixture")
sqlite3_close(averageDB)
let averageMonitor = ModelActivityMonitor(home: averageHome, openRollouts: { nil }, onUpdate: { _ in })
@MainActor func averageRows(_ seconds: Double) -> ModelActivitySnapshot { averageMonitor.collectOnce(now: epoch + seconds) }
@MainActor func appendAverage(_ data: Data) {
    let h = try! FileHandle(forWritingTo: averageFile)
    try! h.seekToEnd(); try! h.write(contentsOf: data); try! h.close()
}
expect(averageRows(10).rows.first?.outputTPS == 100, "first valid response is immediately available")
appendAverage(line("event_msg", ["type": "item_completed", "item": ["type": "AgentMessage"],
    "started_at_ms": (epoch + 8) * 1000, "completed_at_ms": (epoch + 9) * 1000], at: 9)
    + line("token_usage_record", ["response_id": "weighted", "usage": ["reasoning_output_tokens": 0, "input_tokens": 1000, "output_tokens": 300],
        "thread_token_usage": ["input_tokens": 25000, "output_tokens": 700]], at: 12) + evidence(12))
expect(averageRows(12).rows.first?.outputTPS == 140, "duration-weighted average is (400+300)/(4+1), not (100+300)/2")
expect(averageRows(12).rows.first?.responseSamples == 2, "polling does not multiply responses")
appendAverage(line("turn_context", ["model": "model-a", "turn_id": "next-turn"], at: 13))
expect(averageRows(13).rows.first?.outputTPS == nil, "opening a new turn does not prove output")
appendAverage(line("response_item", ["type": "custom_tool_call", "call_id": "tool"], at: 13))
expect(averageRows(13).rows.first?.generating == 0 && averageRows(13).rows.first?.outputTPS == nil, "tool wait excludes all samples from the displayed mean")
appendAverage(line("event_msg", ["type": "task_complete"], at: 14))
let completed = averageRows(14)
expect(completed.rows.isEmpty && completed.overallTPS == nil, "completed tasks leave neither a stale row nor a recent overall speed")
expect(!completed.hasRunning, "completed tasks do not light the running indicator")
appendAverage(line("turn_context", ["model": "model-b", "turn_id": "other-model"], at: 15))
let switched = averageRows(15)
expect(switched.rows.map(\.model) == ["model-b"] && switched.rows[0].outputTPS == nil, "old model average never becomes the new model's speed or an idle row")
appendAverage(line("event_msg", ["type": "turn_aborted"], at: 16))
expect(averageRows(26).rows.isEmpty, "turn termination immediately clears displayed rates")
appendAverage(line("turn_context", ["model": "model-a", "turn_id": "resumed"], at: 27))
expect(averageRows(27).rows.first?.outputTPS == nil, "old history stays hidden before fresh output")
appendAverage(evidence(27))
expect(averageRows(27).rows.first?.outputTPS == 140, "same-model generation can resume using its own unexpired history")
expect(averageRows(69).rows.first?.outputTPS == 300 && averageRows(69).rows.first?.responseSamples == 1, "window expiry removes only expired responses")
expect(averageRows(73).rows.first?.tasks == 1 && averageRows(73).rows.first?.outputTPS == nil, "an active model with expired samples stays visible without a stale speed")
expect(averageRows(73).overallTPS == nil, "no valid sample means an unknown overall speed, not zero")

// The real append reader/monitor must retain a valid mean through an incomplete
// response, then resume measurements without carrying its partial intervals.
let integrityMonitor = ModelActivityMonitor(home: home, openRollouts: { nil }, onUpdate: { _ in })
expect(integrityMonitor.collectOnce(now: now).rows.first?.outputTPS == 100,
    "append integrity fixture starts with a valid recent mean")
let amended = try! FileHandle(forWritingTo: first)
try! amended.seekToEnd()
try! amended.write(contentsOf: line("event_msg", ["type": "item_completed", "item": ["type": "Reasoning"],
    "started_at_ms": (epoch + 10) * 1000, "completed_at_ms": (epoch + 12) * 1000], at: 14)
    + line("event_msg", ["type": "item_completed", "item": ["type": "AgentMessage"],
        "completed_at_ms": (epoch + 13) * 1000], at: 14)
    + line("token_usage_record", ["response_id": "partial", "usage": ["output_tokens": 800]], at: 14) + evidence(14))
let partialMean = integrityMonitor.collectOnce(now: epoch + 14)
expect(partialMean.rows.first?.outputTPS == 100 && partialMean.rows.first?.responseSamples == 2,
    "an invalid response leaves the observed monitor's prior weighted mean intact")
try! amended.write(contentsOf: line("event_msg", ["type": "item_completed", "item": ["type": "AgentMessage"],
    "started_at_ms": (epoch + 14) * 1000, "completed_at_ms": (epoch + 16) * 1000], at: 16)
    + line("event_msg", ["type": "token_count", "info": ["last_token_usage": ["output_tokens": 800],
        "total_token_usage": ["output_tokens": 1200]]], at: 16)
    + line("token_usage_record", ["response_id": "recovered", "usage": ["reasoning_output_tokens": 0, "output_tokens": 400]], at: 16) + evidence(16))
try! amended.close()
let recoveredMean = integrityMonitor.collectOnce(now: epoch + 16)
expect(recoveredMean.rows.first?.outputTPS == 120 && recoveredMean.rows.first?.responseSamples == 3,
    "append recovery yields (400+400+400)/(4+4+2), without the bad response or delayed mirror")
expect(recoveredMean.overallTPS == 120, "menu-bar overall mean uses the same recovered samples")

// Runtime writer ownership is independent of a 75-second log silence. Balance
// must attach a live long task on startup, and never count an orphan as running.
try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: epoch - 1000)], ofItemAtPath: second.path)
let owned = ModelActivityMonitor(home: home, openRollouts: { [second.resolvingSymlinksInPath().path] }, onUpdate: { _ in })
let longTask = owned.collectOnce(now: now)
expect(longTask.rows.first(where: { $0.model == "model-a" })?.tasks == 1,
    "a live writer's silent turn is discovered on initial attach")
expect(longTask.hasRunning && longTask.rows.first?.quietTasks == 0,
    "an attached long task is not demoted merely because no log was written for 75 seconds")
expect(longTask.rows.first?.subagentTasks == 1,
    "subagent counts are separately identifiable instead of silently matching the sidebar")
let orphan = ModelActivityMonitor(home: home, openRollouts: { [] }, onUpdate: { _ in }).collectOnce(now: epoch + 16)
expect(orphan.rows.allSatisfy { $0.tasks == 0 } && !orphan.hasRunning,
    "fresh orphan logs cannot claim a live task when no Codex process owns them")
expect(orphan.rows.isEmpty && orphan.overallTPS == nil, "unowned sessions contribute neither rows nor historical TPS")
try! FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: second.path)
for terminal in ["task_complete", "turn_aborted", "task_failed"] {
    var ended = ModelActivitySession(model: "model-a")
    ended.consume(start()); ended.consume(record("event_msg", ["type": terminal]))
    ended.consume(item(from: 0, to: 4))
    ended.consume(record("response_item", ["type": "custom_tool_call_output", "call_id": "late"]))
    ended.consume(record("response_item", ["type": "reasoning"]))
    expect(!ended.isOpen && !ended.isWaiting, "late records never reopen a terminated turn")
    ended.consume(start("fresh-turn")); ended.consume(item(from: 0, to: 4))
    expect(ended.isOpen, "a genuinely new turn resumes lifecycle detection")
}
var finalAnswer = measuredSession()
finalAnswer.consume(record("response_item", ["type": "message", "role": "assistant", "phase": "final_answer"]))
finalAnswer.consume(item("AgentMessage", from: 5, to: 8))
finalAnswer.consume(usage(total: 1600, output: 200, reasoning: 0, response: "late-accounting"))
expect(!finalAnswer.isOpen, "final-answer accounting order never reopens a finished task")
expect(finalAnswer.recentSamples.count == 2, "finished response accounting may still update the recent average")

// A fresh append after attach must be visible without rereading the history.
try! (line("turn_context", ["model": "model-a", "turn_id": "live"])
    + line("event_msg", ["type": "item_completed", "item": ["type": "Reasoning"],
        "started_at_ms": epoch * 1000, "completed_at_ms": (epoch + 4) * 1000])
    + line("token_usage_record", ["response_id": "live", "usage": ["reasoning_output_tokens": 800, "output_tokens": 800]]) + evidence(8)).write(to: first)
var observed: [ModelActivitySnapshot] = []
let live = ModelActivityMonitor(home: home, openRollouts: { nil }) { observed.append($0) }
live.start()
let started = Date()
while observed.isEmpty && Date().timeIntervalSince(started) < 3 { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
expect(observed.last?.rows.first?.tasks == 3, "background collector initial delivery")
expect(observed.last?.overallTPS == 150, "background collector begins with both generating sessions' unequal speeds")
let file = try! FileHandle(forWritingTo: third)
try! file.seekToEnd(); try! file.write(contentsOf: line("event_msg", ["type": "task_complete"]))
try! file.close()
let changed = Date()
while observed.last?.rows.first?.tasks == 3 && Date().timeIntervalSince(changed) < 2.8 { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
expect(observed.last?.rows.first?.tasks == 2, "vnode append notification removes completed task")
expect(observed.last?.rows.first?.measuredTasks == 1 && observed.last?.rows.first?.responseSamples == 1,
    "vnode completion removes finished samples: measured=\(observed.last!.rows[0].measuredTasks), samples=\(observed.last!.rows[0].responseSamples), TPS=\(String(describing: observed.last!.overallTPS))")
expect(observed.last!.overallTPS == 200,
    "event-driven overall TPS keeps only the other generating session's weighted mean")
expect(Date().timeIntervalSince(changed) < 1, "known-file update is event-driven, not waiting for discovery")
live.stop()
RunLoop.current.run(until: Date().addingTimeInterval(0.2))
sqlite3_close(db)

let agHome = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("ag-home", isDirectory: true)
try! FileManager.default.createDirectory(at: agHome.appendingPathComponent("annotations"), withIntermediateDirectories: true)
var agDB: OpaquePointer?
expect(sqlite3_open(agHome.appendingPathComponent("conversation_summaries.db").path, &agDB) == SQLITE_OK, "open synthetic Antigravity DB")
expect(sqlite3_exec(agDB, """
CREATE TABLE conversation_summaries (
    conversation_id TEXT PRIMARY KEY,
    status TEXT NOT NULL,
    last_modified_time TEXT NOT NULL,
    parent_conversation_id TEXT NOT NULL DEFAULT '',
    step_count INTEGER NOT NULL DEFAULT 0,
    killed NUMERIC NOT NULL DEFAULT 0
);
""", nil, nil, nil) == SQLITE_OK, "create synthetic Antigravity schema")

@MainActor func agStamp(_ offset: Double) -> String {
    formatter.string(from: Date(timeIntervalSince1970: epoch + offset))
}
@MainActor func agSQLStamp(_ offset: Double) -> String {
    agStamp(offset).replacingOccurrences(of: "T", with: " ")
}
@MainActor func writeAGTranscript(_ id: String, lines: [[String: Any]]) {
    let dir = agHome.appendingPathComponent("brain/\(id)/.system_generated/logs", isDirectory: true)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var raw = Data()
    for item in lines {
        raw.append(try! JSONSerialization.data(withJSONObject: item))
        raw.append(10)
    }
    try! raw.write(to: dir.appendingPathComponent("transcript.jsonl"))
}

writeAGTranscript("ag-gen", lines: [
    ["step_index": 0, "type": "USER_INPUT", "status": "DONE", "created_at": agStamp(0)],
    ["step_index": 1, "type": "PLANNER_RESPONSE", "status": "DONE", "created_at": agStamp(1),
     "model": "gemini-4-carbon-high", "input_tokens": 5000, "cache_read_tokens": 25000, "output_tokens": 500,
     "tool_calls": [["name": "read_file"]]],
    ["step_index": 2, "type": "GENERIC", "status": "DONE", "created_at": agStamp(11),
     "content": "Created At: \(agStamp(11))\nCompleted At: \(agStamp(13))\nOK"]
])
writeAGTranscript("ag-wait", lines: [
    ["step_index": 0, "type": "USER_INPUT", "status": "DONE", "created_at": agStamp(2)],
    ["step_index": 1, "type": "PLANNER_RESPONSE", "status": "DONE", "created_at": agStamp(3),
     "model": "claude-sonnet-4-6", "input_tokens": 4000, "cache_read_tokens": 10000, "output_tokens": 300,
     "tool_calls": [["name": "run_command"], ["name": "read_file"]]],
    ["step_index": 2, "type": "GENERIC", "status": "DONE", "created_at": agStamp(8),
     "content": "Created At: \(agStamp(8))\nCompleted At: \(agStamp(9))\nOK"]
])
writeAGTranscript("ag-unread", lines: [
    ["step_index": 0, "type": "USER_INPUT", "status": "DONE", "created_at": agStamp(0)],
    ["step_index": 1, "type": "PLANNER_RESPONSE", "status": "DONE", "created_at": agStamp(2),
     "model": "gemini-4-carbon-high", "input_tokens": 1000, "cache_read_tokens": 0, "output_tokens": 200, "tool_calls": []]
])
writeAGTranscript("ag-archived", lines: [
    ["step_index": 0, "type": "USER_INPUT", "status": "DONE", "created_at": agStamp(0)],
    ["step_index": 1, "type": "PLANNER_RESPONSE", "status": "DONE", "created_at": agStamp(2),
     "model": "gemini-archived", "input_tokens": 1000, "cache_read_tokens": 0, "output_tokens": 200, "tool_calls": []]
])
expect(sqlite3_exec(agDB, """
INSERT INTO conversation_summaries VALUES
  ('ag-gen', 'CASCADE_RUN_STATUS_RUNNING', '\(agSQLStamp(13))', '', 3, 0),
  ('ag-wait', 'CASCADE_RUN_STATUS_RUNNING', '\(agSQLStamp(9))', 'ag-gen', 3, 0),
  ('ag-unread', 'CASCADE_RUN_STATUS_IDLE', '\(agSQLStamp(12))', '', 2, 0),
  ('ag-archived', 'CASCADE_RUN_STATUS_RUNNING', '\(agSQLStamp(13))', '', 2, 0);
""", nil, nil, nil) == SQLITE_OK, "insert synthetic Antigravity rows")
try! Data("title:\"Unread\" last_user_view_time:{seconds:\(Int(epoch + 5)) nanos:0}".utf8)
    .write(to: agHome.appendingPathComponent("annotations/ag-unread.pbtxt"))
try! Data("title:\"Archived archived:false\" archived:true last_user_view_time:{seconds:\(Int(epoch + 1)) nanos:0}".utf8)
    .write(to: agHome.appendingPathComponent("annotations/ag-archived.pbtxt"))

let unifiedSnap = ModelActivityMonitor(
    home: home,
    antigravityHome: agHome,
    openRollouts: { [first.resolvingSymlinksInPath().path] },
    antigravityRunning: { true },
    onUpdate: { _ in }
).collectOnce(now: epoch + 15)
expect(unifiedSnap.availability == .ready, "unified collector ready")
expect(unifiedSnap.hasUnread, "unread Antigravity idle conversation lights red lamp")
expect(!unifiedSnap.rows.contains { $0.model == "gemini-archived" }, "archived Antigravity conversation excluded even if quotes mention archived:false")
let gemRow = unifiedSnap.rows.first { $0.model == "gemini-4-carbon-high" }
expect(gemRow != nil && gemRow?.tasks == 1 && gemRow?.generating == 1, "active Antigravity generating task included")
expect(gemRow?.inputTokens == 30000, "Antigravity input tokens include cache_read_tokens")
expect(abs((gemRow?.outputTPS ?? 0) - 50.0) < 0.01, "Antigravity TPS excludes tool execution duration (500 / 10s = 50 TPS)")
let claudeRow = unifiedSnap.rows.first { $0.model == "claude-sonnet-4-6" }
expect(claudeRow != nil && claudeRow?.toolWaitingTasks == 1 && claudeRow?.generating == 0 && claudeRow?.outputTPS == nil,
    "Antigravity multi-tool pending turn marked waiting without retained TPS")
expect(claudeRow?.subagentTasks == 1, "Antigravity child conversation counted as subagent")
let codexRow = unifiedSnap.rows.first { $0.model == "model-a" }
expect(codexRow != nil && abs((codexRow?.outputTPS ?? 0) - 200.0) < 0.01, "Codex generating row coexists in unified list")
expect(abs((unifiedSnap.overallTPS ?? 0) - (1300.0 / 14.0)) < 0.01,
    "overall TPS combines Codex (800/4s) and Antigravity (500/10s) by duration-weighted total without vendor split")

let stoppedAG = ModelActivityMonitor(
    home: agHome.appendingPathComponent("missing-codex"),
    antigravityHome: agHome,
    openRollouts: { [] },
    antigravityRunning: { false },
    onUpdate: { _ in }
).collectOnce(now: epoch + 15)
expect(stoppedAG.rows.isEmpty && !stoppedAG.hasRunning && stoppedAG.hasUnread,
    "when Antigravity process is not running, stale RUNNING rows do not claim active tasks while unread still works")

sqlite3_close(agDB)
print("model-activity: \(assertions) assertions passed")
