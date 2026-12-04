import Foundation

struct AntigravityWindowQuota: Equatable, Sendable {
    var window: String
    var remainingFraction: Double?
    var remainingAmount: Int?
    var disabled: Bool
    var resetAt: Date?

    var shortPercentText: String {
        if disabled { return "—" }
        if let f = remainingFraction {
            if f <= 0 { return "0%" }
            if f < 0.01 { return "<1%" }
            if f < 1.0 && f >= 0.995 { return "99%" }
            return "\(Int((f * 100).rounded()))%"
        }
        if let amt = remainingAmount {
            return "\(amt)"
        }
        return "?"
    }

    var isExhausted: Bool {
        if disabled { return true }
        if let f = remainingFraction { return f <= 0 }
        if let amt = remainingAmount { return amt <= 0 }
        return false
    }
}

enum AntigravityPoolKind: Int, Equatable, Sendable {
    case gemini = 0
    case claude = 1
    case other = 2
}

struct AntigravityGroupQuota: Equatable, Sendable {
    var name: String
    var fiveHour: AntigravityWindowQuota?
    var weekly: AntigravityWindowQuota?

    var poolKind: AntigravityPoolKind {
        let lower = name.lowercased()
        if lower.contains("gemini") { return .gemini }
        if lower.contains("claude") || lower.contains("gpt") { return .claude }
        return .other
    }

    var sortRank: Int { poolKind.rawValue }

    var hasDepletedWindow: Bool {
        let fiveDepleted = (fiveHour?.disabled == false) && (fiveHour?.isExhausted == true)
        let weekDepleted = (weekly?.disabled == false) && (weekly?.isExhausted == true)
        return fiveDepleted || weekDepleted
    }
}

struct AntigravityStatusSegment: Equatable, Sendable {
    var kind: AntigravityPoolKind
    var text: String
    var isExhausted: Bool
}

struct AntigravityAccountQuota: Equatable, Sendable {
    var alias: String
    var email: String?
    var plan: String?
    var credits: Int?
    var updatedAt: Date?
    var isActive: Bool
    var isStale: Bool
    var groups: [AntigravityGroupQuota]

    var displayIdentity: String {
        let cleanAlias = (alias.isEmpty || alias == "(未命名)") ? nil : alias
        let cleanEmail = (email?.isEmpty == false) ? email : nil
        return [cleanAlias, cleanEmail].compactMap { $0 }.joined(separator: " · ")
    }

    var badgePlanText: String {
        let base: String
        switch (plan ?? "").trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Google AI Ultra": base = "ULTRA"
        case "Google AI Pro": base = "PRO"
        case "Free": base = "FREE"
        case "": base = "?"
        case let other: base = other.uppercased()
        }
        return isStale ? "\(base) !" : base
    }
}

struct AntigravityQuotaSnapshot: Equatable, Sendable {
    var accounts: [AntigravityAccountQuota] = []
    var pendingAlias: String? = nil

    var activeAccount: AntigravityAccountQuota? {
        accounts.first(where: \.isActive)
    }

    var hasDisplayableCurrent: Bool {
        activeAccount != nil || pendingAlias != nil
    }

    var statusBarSegments: [AntigravityStatusSegment] {
        guard let active = activeAccount,
              active.groups.contains(where: { $0.weekly != nil }) else {
            return []
        }
        return active.groups.map { group in
            AntigravityStatusSegment(
                kind: group.poolKind,
                text: group.weekly?.shortPercentText ?? "?",
                isExhausted: group.hasDepletedWindow
            )
        }
    }
}

final class AntigravityUsageFetcher: @unchecked Sendable {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let environment = ProcessInfo.processInfo.environment
    private let queue = DispatchQueue(label: "com.codexlocaltools.codex-balance.antigravity", qos: .utility)

    private func resolveCLI() -> String? {
        if let envBin = environment["CODEX_AC_BIN"] {
            if envBin.isEmpty { return nil }
            let expanded = (envBin as NSString).expandingTildeInPath
            return FileManager.default.isExecutableFile(atPath: expanded) ? expanded : nil
        }
        if let codexOverride = environment["CODEX_HOME"], !codexOverride.isEmpty,
           environment["CODEX_AC_HOME"] != nil {
            return nil
        }
        let candidates = [
            home.appendingPathComponent(".local/bin/codex-ac").path,
            home.appendingPathComponent(".local/bin/ca").path,
            "/opt/homebrew/bin/codex-ac",
            "/usr/local/bin/codex-ac"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func fetch(
        cachedOnly: Bool = false,
        force: Bool = false,
        completion: @escaping @Sendable (AntigravityQuotaSnapshot?) -> Void
    ) {
        queue.async { [self] in
            completion(self.runSync(cachedOnly: cachedOnly, force: force, timeout: cachedOnly ? 4 : 20))
        }
    }

    func runSync(cachedOnly: Bool = false, force: Bool = false, timeout: TimeInterval = 20) -> AntigravityQuotaSnapshot? {
        guard let cli = resolveCLI() else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cli)
        var args = ["ag", "ll", "--active-only", "--json"]
        if cachedOnly {
            args.append("--cached")
        } else if force {
            args.append("--refresh")
        }
        process.arguments = args
        var env = environment
        let extraPath = "\(home.path)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = extraPath + ":" + existing
        } else {
            env["PATH"] = extraPath
        }
        process.environment = env

        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let done = DispatchSemaphore(value: 0)
        final class DataBox: @unchecked Sendable { var data = Data() }
        let box = DataBox()
        DispatchQueue.global(qos: .utility).async {
            box.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }

        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0, !box.data.isEmpty else {
            return nil
        }
        return Self.parse(box.data)
    }

    static func parse(_ data: Data) -> AntigravityQuotaSnapshot? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let pending = (root["pending"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let rawAccounts = (root["accounts"] as? [[String: Any]]) ?? []
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        func parseISO(_ raw: Any?) -> Date? {
            guard let text = raw as? String, !text.isEmpty else { return nil }
            return iso.date(from: text) ?? isoPlain.date(from: text)
        }

        var accounts: [AntigravityAccountQuota] = []
        for item in rawAccounts {
            guard let alias = item["alias"] as? String, !alias.isEmpty else { continue }
            let active = (item["active"] as? Bool) == true
            let stale = (item["stale"] as? Bool) == true
            let email = item["email"] as? String
            let plan = item["plan"] as? String
            let credits = (item["credits"] as? NSNumber)?.intValue
            let updatedAt = (item["updated_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            let rawGroups = (item["groups"] as? [[String: Any]]) ?? []
            var groups: [AntigravityGroupQuota] = []
            for rawGroup in rawGroups {
                guard let groupName = rawGroup["name"] as? String, !groupName.isEmpty else { continue }
                let rawBuckets = (rawGroup["buckets"] as? [[String: Any]]) ?? []
                var fiveHour: AntigravityWindowQuota?
                var weekly: AntigravityWindowQuota?
                for bucket in rawBuckets {
                    guard let win = bucket["window"] as? String else { continue }
                    let frac = (bucket["remaining_fraction"] as? NSNumber)?.doubleValue
                    let amt = (bucket["remaining_amount"] as? NSNumber)?.intValue
                    let disabled = (bucket["disabled"] as? Bool) == true
                    let resetAt = parseISO(bucket["reset_time"])
                    let q = AntigravityWindowQuota(
                        window: win,
                        remainingFraction: frac,
                        remainingAmount: amt,
                        disabled: disabled,
                        resetAt: resetAt
                    )
                    if win == "5h" {
                        fiveHour = q
                    } else if win == "weekly" {
                        weekly = q
                    }
                }
                groups.append(AntigravityGroupQuota(name: groupName, fiveHour: fiveHour, weekly: weekly))
            }
            let orderedGroups = groups.enumerated().sorted { lhs, rhs in
                if lhs.element.sortRank != rhs.element.sortRank {
                    return lhs.element.sortRank < rhs.element.sortRank
                }
                return lhs.offset < rhs.offset
            }.map(\.element)
            accounts.append(AntigravityAccountQuota(
                alias: alias,
                email: email,
                plan: plan,
                credits: credits,
                updatedAt: updatedAt,
                isActive: active,
                isStale: stale,
                groups: orderedGroups
            ))
        }
        let snapshot = AntigravityQuotaSnapshot(accounts: accounts, pendingAlias: pending)
        return snapshot.hasDisplayableCurrent ? snapshot : nil
    }
}
