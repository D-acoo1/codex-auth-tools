import AppKit
import Foundation
import QuartzCore

struct APIUsageSummary: Sendable {
    var mode: String? = nil
    var status: String? = nil
    var valid: Bool? = nil
    var unit: String? = nil
    var remaining: Double? = nil
    var balance: Double? = nil
    var quotaLimit: Double? = nil
    var quotaUsed: Double? = nil
    var quotaRemaining: Double? = nil
    var todayCost: Double? = nil
    var todayActualCost: Double? = nil
    var totalCost: Double? = nil
    var totalActualCost: Double? = nil
    var todayTokens: Int64? = nil
    var totalTokens: Int64? = nil
    var todayInputTokens: Int64? = nil
    var todayOutputTokens: Int64? = nil
    var totalInputTokens: Int64? = nil
    var totalOutputTokens: Int64? = nil
    var todayRequests: Int64? = nil
    var totalRequests: Int64? = nil
    var rpm: Int64? = nil
    var tpm: Int64? = nil
    var error: String? = nil

    var displayRemaining: Double? {
        quotaRemaining ?? remaining ?? balance
    }

    var displayTodayCost: Double? {
        todayActualCost ?? todayCost
    }

    var displayTotalCost: Double? {
        totalActualCost ?? totalCost
    }
}

struct ResetCredit: Sendable {
    var title: String?
    var status: String?
    var grantedAt: Date?
    var expiresAt: Date?

    func asDictionary() -> [String: Any] {
        var d: [String: Any] = [:]
        if let title { d["title"] = title }
        if let status { d["status"] = status }
        if let grantedAt { d["granted_at"] = ISO8601DateFormatter().string(from: grantedAt) }
        if let expiresAt { d["expires_at"] = ISO8601DateFormatter().string(from: expiresAt) }
        return d
    }
}

private struct ResetCreditDetails: Sendable {
    var availableCount: Int?
    var credits: [ResetCredit]
}

struct CodexUsageSummary: Sendable {
    var title: String
    var email: String
    var alias: String?
    var accountID: String?
    var plan: String
    var allowed: Bool
    var limitReached: Bool
    var primaryUnlimited: Bool = false
    var primaryUsed: Int?
    var primaryWindowSeconds: Int?
    var primaryResetAfterSeconds: Int?
    var primaryResetAt: TimeInterval?
    var secondaryUsed: Int?
    var secondaryWindowSeconds: Int?
    var secondaryResetAfterSeconds: Int?
    var secondaryResetAt: TimeInterval?
    var creditsBalance: String?
    var creditsUnlimited: Bool
    var resetCreditsAvailable: Int?
    var resetCredits: [ResetCredit] = []
    var sparkPrimaryUnlimited: Bool = false
    var sparkPrimaryUsed: Int?
    var sparkSecondaryUsed: Int?
    var fetchedAt: Date
    var kind: String = "chatgpt"
    var baseURL: String? = nil
    var apiUsage: APIUsageSummary? = nil

    var isAPIAccount: Bool { kind == "api" }

    var primaryRemaining: Int? { primaryUsed.map { max(0, 100 - $0) } }
    var secondaryRemaining: Int? { secondaryUsed.map { max(0, 100 - $0) } }
    var sparkPrimaryRemaining: Int? { sparkPrimaryUsed.map { max(0, 100 - $0) } }
    var sparkSecondaryRemaining: Int? { sparkSecondaryUsed.map { max(0, 100 - $0) } }

    func asDictionary() -> [String: Any] {
        var d: [String: Any] = [
            "ok": true,
            "title": title,
            "email": email,
            "plan": plan,
            "allowed": allowed,
            "limit_reached": limitReached,
            "fetched_at": ISO8601DateFormatter().string(from: fetchedAt),
            "kind": kind
        ]
        if let v = baseURL { d["base_url"] = v }
        if let v = alias { d["alias"] = v }
        if let v = accountID { d["account_id"] = v }
        if let usage = apiUsage {
            if let v = usage.mode { d["api_mode"] = v }
            if let v = usage.status { d["api_status"] = v }
            if let v = usage.valid { d["api_valid"] = v }
            if let v = usage.unit { d["api_unit"] = v }
            if let v = usage.displayRemaining { d["api_remaining"] = v }
            if let v = usage.balance { d["api_balance"] = v }
            if let v = usage.quotaLimit { d["api_quota_limit"] = v }
            if let v = usage.quotaUsed { d["api_quota_used"] = v }
            if let v = usage.quotaRemaining { d["api_quota_remaining"] = v }
            if let v = usage.todayActualCost { d["api_today_actual_cost"] = v }
            if let v = usage.totalActualCost { d["api_total_actual_cost"] = v }
            if let v = usage.todayCost { d["api_today_cost"] = v }
            if let v = usage.totalCost { d["api_total_cost"] = v }
            if let v = usage.todayTokens { d["api_today_tokens"] = v }
            if let v = usage.totalTokens { d["api_total_tokens"] = v }
            if let v = usage.todayInputTokens { d["api_today_input_tokens"] = v }
            if let v = usage.todayOutputTokens { d["api_today_output_tokens"] = v }
            if let v = usage.totalInputTokens { d["api_total_input_tokens"] = v }
            if let v = usage.totalOutputTokens { d["api_total_output_tokens"] = v }
            if let v = usage.todayRequests { d["api_today_requests"] = v }
            if let v = usage.totalRequests { d["api_total_requests"] = v }
            if let v = usage.rpm { d["api_rpm"] = v }
            if let v = usage.tpm { d["api_tpm"] = v }
            if let v = usage.error { d["api_usage_error"] = v }
        }
        d["primary_unlimited"] = primaryUnlimited
        if let v = primaryUsed { d["primary_used_percent"] = v }
        if let v = primaryRemaining { d["primary_remaining_percent"] = v }
        if let v = primaryResetAfterSeconds { d["primary_reset_after_seconds"] = v }
        if let v = primaryResetAt { d["primary_reset_at"] = Int(v) }
        if let v = secondaryUsed { d["secondary_used_percent"] = v }
        if let v = secondaryRemaining { d["secondary_remaining_percent"] = v }
        if let v = secondaryResetAfterSeconds { d["secondary_reset_after_seconds"] = v }
        if let v = secondaryResetAt { d["secondary_reset_at"] = Int(v) }
        if let v = creditsBalance { d["credits_balance"] = v }
        d["credits_unlimited"] = creditsUnlimited
        if let v = resetCreditsAvailable { d["rate_limit_reset_credits_available"] = v }
        if !resetCredits.isEmpty { d["rate_limit_reset_credits"] = resetCredits.map { $0.asDictionary() } }
        d["spark_primary_unlimited"] = sparkPrimaryUnlimited
        if let v = sparkPrimaryUsed { d["spark_primary_used_percent"] = v }
        if let v = sparkPrimaryRemaining { d["spark_primary_remaining_percent"] = v }
        if let v = sparkSecondaryUsed { d["spark_secondary_used_percent"] = v }
        if let v = sparkSecondaryRemaining { d["spark_secondary_remaining_percent"] = v }
        return d
    }
}

enum UsageError: Error, CustomStringConvertible, Sendable {
    case missingRegistry(String)
    case missingActiveAccount
    case missingAuthFile(String)
    case missingToken
    case badHTTP(Int, String)
    case badJSON
    case network(String)

    var description: String {
        let l = L10n.shared
        switch self {
        case .missingRegistry(let p): return l.template("missingRegistry", ["path": p])
        case .missingActiveAccount: return l.t("missingActiveAccount")
        case .missingAuthFile(let p): return l.template("missingAuthFile", ["path": p])
        case .missingToken: return l.t("missingToken")
        case .badHTTP(let code, let body): return l.template("badHTTP", ["code": "\(code)", "body": String(body.prefix(180))])
        case .badJSON: return l.t("badJSON")
        case .network(let msg): return msg
        }
    }
}

private struct CodexAuthContext: Sendable {
    let kind: String
    let accessToken: String?
    let alias: String?
    let accountID: String?
    let baseURL: String?
    let keyHelper: String?
    let usageURL: URL?

    var isAPIAccount: Bool { kind == "api" }
}


final class CodexUsageFetcher: @unchecked Sendable {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let usageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    private let resetCreditsURL = URL(string: "https://chatgpt.com/backend-api/wham/rate-limit-reset-credits")!
    private let environment = ProcessInfo.processInfo.environment

    private var codexHome: URL {
        if let value = environment["CODEX_HOME"], !value.isEmpty {
            return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent(".codex", isDirectory: true)
    }

    private var acHome: URL {
        if let value = environment["CODEX_AC_HOME"], !value.isEmpty {
            return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent(".codex-ac", isDirectory: true)
    }

    private var stateDir: URL {
        if let value = environment["CODEX_BALANCE_STATE_DIR"], !value.isEmpty {
            return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent("Library/Application Support/CodexBalance", isDirectory: true)
    }
    var stateFile: URL { stateDir.appendingPathComponent("last-status.json") }

    func fetch(completion: @escaping @Sendable (Result<CodexUsageSummary, UsageError>) -> Void) {
        do {
            let auth = try loadAuthContext()
            if auth.isAPIAccount {
                fetchAPIUsage(auth: auth, completion: completion)
                return
            }
            guard let accessToken = auth.accessToken, !accessToken.isEmpty else {
                throw UsageError.missingToken
            }
            var request = URLRequest(url: usageURL)
            request.httpMethod = "GET"
            request.timeoutInterval = 25
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("codex-balance-menubar/1.0", forHTTPHeaderField: "User-Agent")
            if let accountID = auth.accountID, !accountID.isEmpty {
                request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
            }

            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error = error {
                    completion(.failure(.network(error.localizedDescription)))
                    return
                }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                guard (200..<300).contains(status) else {
                    completion(.failure(.badHTTP(status, body)))
                    return
                }
                do {
                    let summary = try self.parseUsage(data ?? Data(), auth: auth)
                    self.enrichWithResetCreditsIfNeeded(summary, accessToken: accessToken, accountID: auth.accountID) { enriched in
                        self.writeState(enriched.asDictionary())
                        completion(.success(enriched))
                    }
                } catch {
                    completion(.failure(.badJSON))
                }
            }.resume()
        } catch let error as UsageError {
            completion(.failure(error))
        } catch {
            completion(.failure(.network(error.localizedDescription)))
        }
    }

    private func enrichWithResetCreditsIfNeeded(
        _ summary: CodexUsageSummary,
        accessToken: String,
        accountID: String?,
        completion: @escaping @Sendable (CodexUsageSummary) -> Void
    ) {
        guard (summary.resetCreditsAvailable ?? 0) > 0 else {
            completion(summary)
            return
        }
        fetchResetCredits(accessToken: accessToken, accountID: accountID) { details in
            guard let details else {
                completion(summary)
                return
            }
            var enriched = summary
            if let availableCount = details.availableCount {
                enriched.resetCreditsAvailable = availableCount
            }
            enriched.resetCredits = details.credits
            completion(enriched)
        }
    }

    private func fetchResetCredits(
        accessToken: String,
        accountID: String?,
        completion: @escaping @Sendable (ResetCreditDetails?) -> Void
    ) {
        var request = URLRequest(url: resetCreditsURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("codex-balance-menubar/1.0", forHTTPHeaderField: "User-Agent")
        if let accountID, !accountID.isEmpty {
            request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        URLSession.shared.dataTask(with: request) { data, response, error in
            guard error == nil,
                  let status = (response as? HTTPURLResponse)?.statusCode,
                  (200..<300).contains(status),
                  let data,
                  let details = try? self.parseResetCredits(data) else {
                completion(nil)
                return
            }
            completion(details)
        }.resume()
    }

    func fetchSync(timeout: TimeInterval = 30) -> Result<CodexUsageSummary, UsageError> {
        final class Box: @unchecked Sendable {
            var result: Result<CodexUsageSummary, UsageError>?
        }
        let semaphore = DispatchSemaphore(value: 0)
        let box = Box()
        fetch { res in
            box.result = res
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            return .failure(.network(L10n.shared.t("requestTimeout")))
        }
        return box.result ?? .failure(.network(L10n.shared.t("requestFailed")))
    }

    private func loadAuthContext() throws -> CodexAuthContext {
        // API/relay profiles selected by `ca s <alias>` are represented in config.toml.
        // Detect them before reading ChatGPT OAuth tokens so Codex Balance follows ca.
        if let api = readAPIContextFromConfig() {
            return api
        }

        // `ca current` switches ChatGPT accounts by replacing ~/.codex/auth.json.
        // Read that file first so the menu bar always follows the account selected by ca.
        let currentAuthURL = codexHome.appendingPathComponent("auth.json")
        if let context = try? readAuthContext(from: currentAuthURL) {
            return context
        }

        let registryURL = codexHome.appendingPathComponent("accounts/registry.json")
        guard FileManager.default.fileExists(atPath: registryURL.path) else {
            throw UsageError.missingRegistry(registryURL.path)
        }
        let registryData = try Data(contentsOf: registryURL)
        guard let registry = try JSONSerialization.jsonObject(with: registryData) as? [String: Any],
              let activeKey = registry["active_account_key"] as? String,
              !activeKey.isEmpty else {
            throw UsageError.missingActiveAccount
        }
        let encoded = base64URL(activeKey)
        let authURL = codexHome.appendingPathComponent("accounts/\(encoded).auth.json")
        guard FileManager.default.fileExists(atPath: authURL.path) else {
            throw UsageError.missingAuthFile(authURL.path)
        }
        return try readAuthContext(from: authURL)
    }

    private func readAuthContext(from url: URL) throws -> CodexAuthContext {
        let authData = try Data(contentsOf: url)
        guard let auth = try JSONSerialization.jsonObject(with: authData) as? [String: Any],
              let tokens = auth["tokens"] as? [String: Any],
              let accessToken = tokens["access_token"] as? String,
              !accessToken.isEmpty else {
            throw UsageError.missingToken
        }
        let accountID = tokens["account_id"] as? String
        return CodexAuthContext(
            kind: "chatgpt",
            accessToken: accessToken,
            alias: accountAlias(for: accountID),
            accountID: accountID,
            baseURL: nil,
            keyHelper: nil,
            usageURL: nil
        )
    }

    private func readAPIContextFromConfig() -> CodexAuthContext? {
        let provider = currentModelProvider()
        let providerBaseURL = provider.flatMap { baseURLForProvider($0) }
        let providerKeyHelper = provider.flatMap { authCommandForProvider($0) }
        let topLevelBaseURL = currentOpenAIBaseURL()
        let authMode = currentAuthMode()
        let baseURL = providerBaseURL ?? topLevelBaseURL
        let match = apiAccountFromRegistry(provider: provider, baseURL: baseURL)
        let usageURL = match?.usageURL ?? defaultAPIUsageURL(from: match?.baseURL ?? baseURL)

        if match != nil || authMode == "apikey" || providerBaseURL != nil || topLevelBaseURL != nil {
            return CodexAuthContext(
                kind: "api",
                accessToken: nil,
                alias: match?.alias,
                accountID: nil,
                baseURL: match?.baseURL ?? baseURL,
                keyHelper: match?.keyHelper ?? providerKeyHelper,
                usageURL: usageURL
            )
        }
        return nil
    }

    private func currentModelProvider() -> String? {
        let config = codexHome.appendingPathComponent("config.toml")
        guard let lines = try? String(contentsOf: config, encoding: .utf8).components(separatedBy: .newlines) else { return nil }
        var inTable = false
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("[") { inTable = true }
            if inTable { continue }
            if let value = tomlStringValue(line, key: "model_provider") { return value }
        }
        return nil
    }

    private func currentOpenAIBaseURL() -> String? {
        let config = codexHome.appendingPathComponent("config.toml")
        guard let lines = try? String(contentsOf: config, encoding: .utf8).components(separatedBy: .newlines) else { return nil }
        var inTable = false
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("[") { inTable = true }
            if inTable { continue }
            if let value = tomlStringValue(line, key: "openai_base_url") { return normalizeBaseURL(value) }
        }
        return nil
    }

    private func baseURLForProvider(_ provider: String) -> String? {
        let config = codexHome.appendingPathComponent("config.toml")
        guard let lines = try? String(contentsOf: config, encoding: .utf8).components(separatedBy: .newlines) else { return nil }
        var inTarget = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                let table = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                inTarget = table == "model_providers.\(provider)"
                continue
            }
            if inTarget, let value = tomlStringValue(line, key: "base_url") {
                return normalizeBaseURL(value)
            }
        }
        return nil
    }

    private func authCommandForProvider(_ provider: String) -> String? {
        let config = codexHome.appendingPathComponent("config.toml")
        guard let lines = try? String(contentsOf: config, encoding: .utf8).components(separatedBy: .newlines) else { return nil }
        var inTarget = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                let table = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                inTarget = table == "model_providers.\(provider).auth"
                continue
            }
            if inTarget, let value = tomlStringValue(line, key: "command") {
                return value
            }
        }
        return nil
    }

    private func currentAuthMode() -> String? {
        let authURL = codexHome.appendingPathComponent("auth.json")
        guard let data = try? Data(contentsOf: authURL),
              let auth = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return auth["auth_mode"] as? String
    }

    private struct APIAccountMatch {
        let alias: String?
        let baseURL: String?
        let keyHelper: String?
        let usageURL: URL?
    }

    private func apiAccountFromRegistry(provider: String?, baseURL: String?) -> APIAccountMatch? {
        let registryURL = acHome.appendingPathComponent("registry.json")
        guard let data = try? Data(contentsOf: registryURL),
              let registry = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accounts = registry["accounts"] as? [String: Any] else { return nil }
        let activeAlias = registry["active_alias"] as? String
        if let activeAlias,
           let rec = accounts[activeAlias] as? [String: Any],
           isAPIRecord(rec),
           apiRecord(rec, matchesProvider: provider, baseURL: baseURL) {
            let recBaseURL = normalizeBaseURL(rec["base_url"] as? String) ?? baseURL
            return APIAccountMatch(alias: activeAlias, baseURL: recBaseURL, keyHelper: rec["key_helper"] as? String, usageURL: usageURL(from: rec, baseURL: recBaseURL))
        }
        for (alias, raw) in accounts {
            guard let rec = raw as? [String: Any], isAPIRecord(rec) else { continue }
            if apiRecord(rec, matchesProvider: provider, baseURL: baseURL) {
                let recBaseURL = normalizeBaseURL(rec["base_url"] as? String) ?? baseURL
                return APIAccountMatch(alias: alias, baseURL: recBaseURL, keyHelper: rec["key_helper"] as? String, usageURL: usageURL(from: rec, baseURL: recBaseURL))
            }
        }
        return nil
    }

    private func isAPIRecord(_ rec: [String: Any]) -> Bool {
        return rec["kind"] as? String == "api"
    }

    private func apiRecord(_ rec: [String: Any], matchesProvider provider: String?, baseURL: String?) -> Bool {
        if let provider {
            var ids: [String] = []
            if let id = rec["provider_id"] as? String { ids.append(id) }
            if let legacy = rec["legacy_provider_ids"] as? [String] { ids.append(contentsOf: legacy) }
            if ids.contains(provider) { return true }
        }
        if let baseURL, let recBase = normalizeBaseURL(rec["base_url"] as? String), recBase == normalizeBaseURL(baseURL) {
            return true
        }
        return false
    }

    private func usageURL(from rec: [String: Any], baseURL: String?) -> URL? {
        if let raw = rec["usage_url"] as? String,
           let url = URL(string: raw),
           let scheme = url.scheme?.lowercased(),
           ["http", "https"].contains(scheme) {
            return url
        }
        return defaultAPIUsageURL(from: baseURL)
    }

    private func defaultAPIUsageURL(from baseURL: String?) -> URL? {
        guard let baseURL = normalizeBaseURL(baseURL) else { return nil }
        return URL(string: baseURL + "/usage")
    }

    private func tomlStringValue(_ line: String, key: String) -> String? {
        let pattern = #"^\s*"# + NSRegularExpression.escapedPattern(for: key) + #"\s*=\s*[\"']([^\"']+)[\"']"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }

    private func normalizeBaseURL(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return String(value.drop { $0 == " " || $0 == "\t" }).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func apiDisplayName(from baseURL: String?) -> String {
        guard let baseURL, !baseURL.isEmpty else { return L10n.shared.t("apiRelay") }
        var display = baseURL
        for prefix in ["https://", "http://"] {
            if display.hasPrefix(prefix) { display.removeFirst(prefix.count) }
        }
        return "api:" + display
    }

    private func fetchAPIUsage(auth: CodexAuthContext, completion: @escaping @Sendable (Result<CodexUsageSummary, UsageError>) -> Void) {
        guard let usageURL = auth.usageURL, let keyHelper = auth.keyHelper, !keyHelper.isEmpty else {
            let usage = APIUsageSummary(error: L10n.shared.t("relayMissingConfig"))
            let summary = apiSummary(auth: auth, apiUsage: usage)
            writeState(summary.asDictionary())
            completion(.success(summary))
            return
        }

        let apiKey: String
        do {
            apiKey = try readAPIKey(command: keyHelper)
        } catch {
            let usage = APIUsageSummary(error: L10n.shared.t("apiKeyUnreadable"))
            let summary = apiSummary(auth: auth, apiUsage: usage)
            writeState(summary.asDictionary())
            completion(.success(summary))
            return
        }

        var request = URLRequest(url: usageURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("codex-balance-menubar/1.0", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { data, response, error in
            let usage: APIUsageSummary
            if let error = error {
                usage = APIUsageSummary(error: error.localizedDescription)
            } else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                if (200..<300).contains(status) {
                    usage = (try? self.parseAPIUsage(data ?? Data())) ?? APIUsageSummary(error: L10n.shared.t("relayBadFormat"))
                } else {
                    usage = APIUsageSummary(error: L10n.shared.template("badHTTP", ["code": "\(status)", "body": String(body.prefix(80))]))
                }
            }
            let summary = self.apiSummary(auth: auth, apiUsage: usage)
            self.writeState(summary.asDictionary())
            completion(.success(summary))
        }.resume()
    }

    private func readAPIKey(command: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()

        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            process.waitUntilExit()
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + 5) == .timedOut {
            process.terminate()
            throw UsageError.network(L10n.shared.t("requestTimeout"))
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let key = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else {
            throw UsageError.missingToken
        }
        return key
    }

    private func apiSummary(auth: CodexAuthContext, apiUsage: APIUsageSummary?) -> CodexUsageSummary {
        let title: String
        if let apiUsage, apiUsage.error == nil {
            let balance = formatAPIAmount(apiUsage.displayRemaining, unit: apiUsage.unit)
            let tokens = compactNumber(apiUsage.todayTokens ?? apiUsage.totalTokens)
            title = "API \(balance) / \(tokens)"
        } else {
            title = "API / -"
        }
        return CodexUsageSummary(
            title: title,
            email: apiDisplayName(from: auth.baseURL),
            alias: auth.alias,
            accountID: nil,
            plan: "API",
            allowed: true,
            limitReached: false,
            primaryUsed: nil,
            primaryWindowSeconds: nil,
            primaryResetAfterSeconds: nil,
            primaryResetAt: nil,
            secondaryUsed: nil,
            secondaryWindowSeconds: nil,
            secondaryResetAfterSeconds: nil,
            secondaryResetAt: nil,
            creditsBalance: nil,
            creditsUnlimited: false,
            resetCreditsAvailable: nil,
            sparkPrimaryUsed: nil,
            sparkSecondaryUsed: nil,
            fetchedAt: Date(),
            kind: "api",
            baseURL: auth.baseURL,
            apiUsage: apiUsage
        )
    }

    private func accountAlias(for accountID: String?) -> String? {
        guard let accountID else { return nil }
        let registryURL = codexHome.appendingPathComponent("accounts/registry.json")
        guard let data = try? Data(contentsOf: registryURL),
              let registry = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accounts = registry["accounts"] as? [[String: Any]] else {
            return nil
        }
        return accounts.first { ($0["chatgpt_account_id"] as? String) == accountID }?["alias"] as? String
    }

    private func base64URL(_ text: String) -> String {
        let b64 = Data(text.utf8).base64EncodedString()
        return b64.replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func parseAPIUsage(_ data: Data) throws -> APIUsageSummary {
        guard let rawRoot = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError.badJSON
        }
        let root = (rawRoot["data"] as? [String: Any]) ?? rawRoot
        let quota = root["quota"] as? [String: Any]
        let usage = root["usage"] as? [String: Any]
        let today = usage?["today"] as? [String: Any]
        let total = usage?["total"] as? [String: Any]

        return APIUsageSummary(
            mode: root["mode"] as? String,
            status: root["status"] as? String,
            valid: bool(root["isValid"]) ?? bool(root["is_valid"]),
            unit: (quota?["unit"] as? String) ?? (root["unit"] as? String),
            remaining: double(root["remaining"]),
            balance: double(root["balance"]),
            quotaLimit: double(quota?["limit"]),
            quotaUsed: double(quota?["used"]),
            quotaRemaining: double(quota?["remaining"]),
            todayCost: double(today?["cost"]),
            todayActualCost: double(today?["actual_cost"]) ?? double(root["today_actual_cost"]),
            totalCost: double(total?["cost"]),
            totalActualCost: double(total?["actual_cost"]) ?? double(root["total_actual_cost"]),
            todayTokens: int64(today?["total_tokens"]) ?? int64(root["today_tokens"]),
            totalTokens: int64(total?["total_tokens"]) ?? int64(root["total_tokens"]),
            todayInputTokens: int64(today?["input_tokens"]),
            todayOutputTokens: int64(today?["output_tokens"]),
            totalInputTokens: int64(total?["input_tokens"]),
            totalOutputTokens: int64(total?["output_tokens"]),
            todayRequests: int64(today?["requests"]) ?? int64(root["today_requests"]),
            totalRequests: int64(total?["requests"]) ?? int64(root["total_requests"]),
            rpm: int64(usage?["rpm"]) ?? int64(root["rpm"]),
            tpm: int64(usage?["tpm"]) ?? int64(root["tpm"]),
            error: nil
        )
    }

    private func parseUsage(_ data: Data, auth: CodexAuthContext) throws -> CodexUsageSummary {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError.badJSON
        }
        let email = root["email"] as? String ?? "unknown"
        let plan = root["plan_type"] as? String ?? "unknown"
        let rateLimit = root["rate_limit"] as? [String: Any] ?? [:]
        let allowed = bool(rateLimit["allowed"]) ?? false
        let limitReached = bool(rateLimit["limit_reached"]) ?? false
        let windows = normalizedRateLimitWindows(rateLimit)
        let primary = windows.fiveHour
        let secondary = windows.weekly
        let primaryUnlimited = primary == nil && secondary != nil
        let pUsed = int(primary?["used_percent"])
        let sUsed = int(secondary?["used_percent"])
        let pRemain = pUsed.map { max(0, 100 - $0) }
        let sRemain = sUsed.map { max(0, 100 - $0) }
        let primaryTitle = primaryUnlimited ? "∞" : pRemain.map { "\($0)%" } ?? "?"
        let secondaryTitle = sRemain.map { "\($0)%" } ?? "?"
        let title = "5h \(primaryTitle) / 7d \(secondaryTitle)"

        let credits = root["credits"] as? [String: Any] ?? [:]
        let resetCredits = root["rate_limit_reset_credits"] as? [String: Any] ?? [:]
        let additional = root["additional_rate_limits"] as? [[String: Any]] ?? []
        let spark = additional.first { (($0["limit_name"] as? String) ?? "").localizedCaseInsensitiveContains("Spark") }
        let sparkRate = spark?["rate_limit"] as? [String: Any]
        let sparkWindows = normalizedRateLimitWindows(sparkRate ?? [:])
        let sparkPrimary = sparkWindows.fiveHour
        let sparkSecondary = sparkWindows.weekly
        let sparkPrimaryUnlimited = sparkPrimary == nil && sparkSecondary != nil

        return CodexUsageSummary(
            title: title,
            email: email,
            alias: auth.alias,
            accountID: auth.accountID,
            plan: plan,
            allowed: allowed,
            limitReached: limitReached,
            primaryUnlimited: primaryUnlimited,
            primaryUsed: pUsed,
            primaryWindowSeconds: int(primary?["limit_window_seconds"]),
            primaryResetAfterSeconds: int(primary?["reset_after_seconds"]),
            primaryResetAt: double(primary?["reset_at"]),
            secondaryUsed: sUsed,
            secondaryWindowSeconds: int(secondary?["limit_window_seconds"]),
            secondaryResetAfterSeconds: int(secondary?["reset_after_seconds"]),
            secondaryResetAt: double(secondary?["reset_at"]),
            creditsBalance: credits["balance"] as? String,
            creditsUnlimited: bool(credits["unlimited"]) ?? false,
            resetCreditsAvailable: int(resetCredits["available_count"]),
            sparkPrimaryUnlimited: sparkPrimaryUnlimited,
            sparkPrimaryUsed: int(sparkPrimary?["used_percent"]),
            sparkSecondaryUsed: int(sparkSecondary?["used_percent"]),
            fetchedAt: Date(),
            kind: "chatgpt",
            baseURL: nil
        )
    }

    private func normalizedRateLimitWindows(_ rateLimit: [String: Any]) -> (fiveHour: [String: Any]?, weekly: [String: Any]?) {
        let candidates: [(fallbackToFiveHour: Bool, window: [String: Any]?)] = [
            (true, rateLimit["primary_window"] as? [String: Any]),
            (false, rateLimit["secondary_window"] as? [String: Any])
        ]
        var fiveHour: [String: Any]?
        var weekly: [String: Any]?

        for candidate in candidates {
            guard let window = candidate.window else { continue }
            guard let seconds = int(window["limit_window_seconds"]) else {
                if candidate.fallbackToFiveHour {
                    fiveHour = fiveHour ?? window
                } else {
                    weekly = weekly ?? window
                }
                continue
            }
            if isWindow(seconds, closeTo: 5 * 60 * 60) {
                fiveHour = fiveHour ?? window
            } else if isWindow(seconds, closeTo: 7 * 24 * 60 * 60) {
                weekly = weekly ?? window
            }
        }
        return (fiveHour, weekly)
    }

    private func isWindow(_ seconds: Int, closeTo expected: Int) -> Bool {
        abs(seconds - expected) <= expected / 4
    }

    private func parseResetCredits(_ data: Data) throws -> ResetCreditDetails {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError.badJSON
        }
        let rawCredits = root["credits"] as? [[String: Any]] ?? []
        let credits = rawCredits.map {
            ResetCredit(
                title: $0["title"] as? String,
                status: $0["status"] as? String,
                grantedAt: date($0["granted_at"]),
                expiresAt: date($0["expires_at"])
            )
        }
        return ResetCreditDetails(
            availableCount: int(root["available_count"]),
            credits: credits
        )
    }

    private func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) }
        return nil
    }

    private func int64(_ value: Any?) -> Int64? {
        if let value = value as? Int64 { return value }
        if let value = value as? Int { return Int64(value) }
        if let value = value as? NSNumber { return value.int64Value }
        if let value = value as? String { return Int64(value) }
        return nil
    }

    private func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String { return Double(value) }
        return nil
    }

    private func date(_ value: Any?) -> Date? {
        if let value = value as? Date { return value }
        if let seconds = double(value), seconds > 0 { return Date(timeIntervalSince1970: seconds) }
        guard let string = value as? String, !string.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        return ISO8601DateFormatter().date(from: string)
    }

    private func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        if let value = value as? String { return ["true", "1", "yes"].contains(value.lowercased()) }
        return nil
    }

    private func formatAPIAmount(_ value: Double?, unit: String?) -> String {
        guard let value else { return "—" }
        if value < 0 { return L10n.shared.t("unlimited") }
        let absValue = abs(value)
        let decimals = absValue >= 100 ? 1 : (absValue >= 1 ? 2 : 4)
        let number = String(format: "%.\(decimals)f", value)
        switch (unit ?? "").uppercased() {
        case "USD", "$":
            return "$" + number
        case "CNY", "RMB", "¥":
            return "¥" + number
        case "":
            return number
        default:
            return number + " " + (unit ?? "")
        }
    }

    private func compactNumber(_ value: Int64?) -> String {
        guard let value else { return "—" }
        let number = Double(value)
        if value >= 1_000_000_000 {
            return String(format: "%.1fB", number / 1_000_000_000)
        }
        if value >= 1_000_000 {
            return String(format: "%.1fM", number / 1_000_000)
        }
        if value >= 1_000 {
            return String(format: "%.1fK", number / 1_000)
        }
        return "\(value)"
    }

    private func writeState(_ dictionary: [String: Any]) {
        do {
            try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: dictionary, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: stateFile, options: .atomic)
        } catch {
            // The state file is for local diagnostics; write failures must not affect the menu bar.
        }
    }
}


enum CardThemeMode: String {
    case system
    case light
    case dark

    private static let storageKey = "CodexBalance.cardThemeMode"

    static var stored: CardThemeMode {
        if let raw = UserDefaults.standard.string(forKey: storageKey), let mode = CardThemeMode(rawValue: raw) {
            return mode
        }
        return .system
    }

    func save() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
        } else {
            UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
        }
    }

    func next(systemUsesDark: Bool) -> CardThemeMode {
        switch self {
        case .system:
            return systemUsesDark ? .light : .dark
        case .light:
            return .dark
        case .dark:
            return .system
        }
    }

    var usesLightThemeOverride: Bool? {
        switch self {
        case .system: return nil
        case .light: return true
        case .dark: return false
        }
    }

    func buttonTitle() -> String {
        let code = L10n.shared.effectiveCode
        let isChinese = code.hasPrefix("zh")
        switch self {
        case .system:
            return "🌗 " + L10n.shared.t("auto")
        case .light:
            return isChinese ? "☀️ 明亮" : "☀️ Light"
        case .dark:
            return isChinese ? "🌙 暗黑" : "🌙 Dark"
        }
    }

    func usesLightTheme(for appearance: NSAppearance) -> Bool {
        usesLightThemeOverride ?? (appearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua)
    }
}

final class UsageCardView: NSView {
    enum TrainKind {
        case steam
        case bullet
        case metro
        case freight
    }

    struct TrainStyle {
        let kind: TrainKind
        let locomotiveBody: NSColor
        let locomotiveCab: NSColor
        let carA: NSColor
        let carB: NSColor
        let window: NSColor
        let headlight: NSColor
        let outline: NSColor
        let groove: NSColor
        let coupler: NSColor
        let accent: NSColor
    }

    static let trainStyles: [TrainStyle] = [
        TrainStyle(
            kind: .steam,
            locomotiveBody: NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.09, alpha: 0.98),
            locomotiveCab: NSColor(calibratedRed: 0.17, green: 0.23, blue: 0.19, alpha: 0.98),
            carA: NSColor(calibratedRed: 0.76, green: 0.66, blue: 0.43, alpha: 0.96),
            carB: NSColor(calibratedRed: 0.45, green: 0.34, blue: 0.22, alpha: 0.96),
            window: NSColor(calibratedRed: 0.96, green: 0.90, blue: 0.72, alpha: 0.82),
            headlight: NSColor(calibratedRed: 0.93, green: 0.72, blue: 0.34, alpha: 0.95),
            outline: NSColor(white: 0, alpha: 0.30),
            groove: NSColor(white: 0, alpha: 0.18),
            coupler: NSColor(calibratedRed: 0.86, green: 0.77, blue: 0.58, alpha: 0.55),
            accent: NSColor(calibratedRed: 0.73, green: 0.55, blue: 0.25, alpha: 0.92)
        ),
        TrainStyle(
            kind: .bullet,
            locomotiveBody: NSColor(calibratedRed: 0.91, green: 0.95, blue: 0.90, alpha: 0.98),
            locomotiveCab: NSColor(calibratedRed: 0.80, green: 0.87, blue: 0.82, alpha: 0.98),
            carA: NSColor(calibratedRed: 0.88, green: 0.93, blue: 0.89, alpha: 0.96),
            carB: NSColor(calibratedRed: 0.77, green: 0.84, blue: 0.79, alpha: 0.96),
            window: NSColor(calibratedRed: 0.06, green: 0.19, blue: 0.17, alpha: 0.82),
            headlight: NSColor(calibratedRed: 0.96, green: 0.84, blue: 0.48, alpha: 0.88),
            outline: NSColor(white: 1, alpha: 0.28),
            groove: NSColor(calibratedRed: 0.25, green: 0.52, blue: 0.40, alpha: 0.26),
            coupler: NSColor(white: 1, alpha: 0.40),
            accent: NSColor(calibratedRed: 0.46, green: 0.73, blue: 0.56, alpha: 0.96)
        ),
        TrainStyle(
            kind: .metro,
            locomotiveBody: NSColor(calibratedRed: 0.72, green: 0.78, blue: 0.75, alpha: 0.97),
            locomotiveCab: NSColor(calibratedRed: 0.18, green: 0.34, blue: 0.33, alpha: 0.96),
            carA: NSColor(calibratedRed: 0.70, green: 0.77, blue: 0.74, alpha: 0.96),
            carB: NSColor(calibratedRed: 0.50, green: 0.60, blue: 0.56, alpha: 0.96),
            window: NSColor(calibratedRed: 0.04, green: 0.19, blue: 0.19, alpha: 0.78),
            headlight: NSColor(calibratedRed: 0.78, green: 0.95, blue: 0.84, alpha: 0.82),
            outline: NSColor(white: 0, alpha: 0.18),
            groove: NSColor(white: 0, alpha: 0.13),
            coupler: NSColor(white: 1, alpha: 0.42),
            accent: NSColor(calibratedRed: 0.35, green: 0.71, blue: 0.62, alpha: 0.92)
        ),
        TrainStyle(
            kind: .freight,
            locomotiveBody: NSColor(calibratedRed: 0.36, green: 0.29, blue: 0.22, alpha: 0.98),
            locomotiveCab: NSColor(calibratedRed: 0.63, green: 0.37, blue: 0.23, alpha: 0.96),
            carA: NSColor(calibratedRed: 0.60, green: 0.36, blue: 0.24, alpha: 0.96),
            carB: NSColor(calibratedRed: 0.39, green: 0.46, blue: 0.32, alpha: 0.96),
            window: NSColor(calibratedRed: 0.95, green: 0.83, blue: 0.60, alpha: 0.72),
            headlight: NSColor(calibratedRed: 0.95, green: 0.74, blue: 0.39, alpha: 0.88),
            outline: NSColor(white: 0, alpha: 0.22),
            groove: NSColor(white: 0, alpha: 0.17),
            coupler: NSColor(calibratedRed: 0.88, green: 0.72, blue: 0.52, alpha: 0.48),
            accent: NSColor(calibratedRed: 0.84, green: 0.64, blue: 0.36, alpha: 0.88)
        )
    ]

    static let trainThemeNames = ["space", "rpg", "tools", "elemental", "flying-sword"]

    static var styleCount: Int { trainThemeNames.count }
    static let maximumTrainSegmentCount = 5

    private struct TrainSegment: Hashable {
        let index: Int
    }

    private var summary: CodexUsageSummary?
    private var errorText: String?
    private var antigravity: AntigravityQuotaSnapshot?
    private weak var resetCreditsTarget: AnyObject?
    private let resetCreditsAction: Selector?
    private let resetCreditsButton = NSButton()
    private var trainStyleIndex: Int
    private let trainStartTime: TimeInterval
    private let themeMode: CardThemeMode
    private var trainSegmentMask: Int
    private let onTrainClick: () -> Void
    private let fastestTrainPeriod: TimeInterval = 4.5
    private let slowestTrainPeriod: TimeInterval = 24.0
    private var trainLayer: CALayer?
    private var staticCardImage: NSImage?
    private var staticCardAppearanceKey: String?
    private var trainSegmentImageCache: [TrainSegment: NSImage] = [:]
    private let trainSegmentSize = NSSize(width: 38, height: 34)
    private var trainSegmentSpacing: CGFloat {
        isFlyingSwordTheme ? 62 : 30
    }
    private let trainTrackInset: CGFloat = 0
    private let trainTrackRadius: CGFloat = 18

    private var trainStyle: TrainStyle {
        Self.trainStyles[trainStyleIndex % Self.trainStyles.count]
    }

    private var trainThemeName: String {
        Self.trainThemeNames[trainStyleIndex % Self.trainThemeNames.count]
    }

    private var isFlyingSwordTheme: Bool {
        trainThemeName == "flying-sword"
    }

    private var trainVisualRotationOffset: CGFloat {
        isFlyingSwordTheme ? CGFloat.pi : 0
    }

    static func preferredHeight(for antigravity: AntigravityQuotaSnapshot?) -> CGFloat {
        guard let antigravity, antigravity.hasDisplayableCurrent else {
            return 160
        }
        let groupCount = max(1, antigravity.activeAccount?.groups.count ?? 1)
        let agBandHeight = 44 + max(44, CGFloat(groupCount) * 32)
        return 180 + agBandHeight
    }

    var resetTriggerFrame: NSRect {
        let bTop = bounds.height - 22
        return NSRect(x: 288, y: bTop - 90, width: 98, height: 16)
    }

    init(
        summary: CodexUsageSummary?,
        errorText: String?,
        antigravity: AntigravityQuotaSnapshot? = nil,
        resetCreditsTarget: AnyObject? = nil,
        resetCreditsAction: Selector? = nil,
        trainStyleIndex: Int,
        trainStartTime: TimeInterval,
        themeMode: CardThemeMode,
        trainSegmentMask: Int,
        onTrainClick: @escaping () -> Void
    ) {
        self.summary = summary
        self.errorText = errorText
        self.antigravity = antigravity
        self.resetCreditsTarget = resetCreditsTarget
        self.resetCreditsAction = resetCreditsAction
        self.trainStyleIndex = trainStyleIndex
        self.trainStartTime = trainStartTime
        self.themeMode = themeMode
        self.trainSegmentMask = trainSegmentMask & ((1 << Self.maximumTrainSegmentCount) - 1)
        self.onTrainClick = onTrainClick
        let height = Self.preferredHeight(for: antigravity)
        super.init(frame: NSRect(x: 0, y: 0, width: 410, height: height))
        wantsLayer = true
        layer?.masksToBounds = false
        resetCreditsButton.isBordered = false
        resetCreditsButton.alignment = .right
        resetCreditsButton.target = resetCreditsTarget
        resetCreditsButton.action = resetCreditsAction
        resetCreditsButton.toolTip = L10n.shared.effectiveCode.hasPrefix("zh")
            ? "查看每张重置券的到期日期和时间"
            : "Show each reset credit expiration date and time"
        addSubview(resetCreditsButton)
        configureResetCreditsButton()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var frame: NSRect {
        didSet {
            if frame.size != oldValue.size {
                staticCardImage = nil
                staticCardAppearanceKey = nil
                configureResetCreditsButton()
                if window != nil {
                    stopTrainAnimation()
                    startTrainAnimation()
                }
            }
        }
    }

    func updateAntigravity(_ next: AntigravityQuotaSnapshot?) {
        guard next != antigravity else { return }
        antigravity = next
        staticCardImage = nil
        staticCardAppearanceKey = nil
        needsDisplay = true
        if window != nil {
            stopTrainAnimation()
            startTrainAnimation()
        }
    }

    private func configureResetCreditsButton() {
        guard let summary, !summary.isAPIAccount,
              let count = summary.resetCreditsAvailable, count > 0,
              resetCreditsTarget != nil, resetCreditsAction != nil else {
            resetCreditsButton.isHidden = true
            return
        }
        resetCreditsButton.isHidden = false
        resetCreditsButton.frame = resetTriggerFrame
        let text = L10n.shared.t("resetCredits") + " \(count)"
        let tint = usesLightCardTheme
            ? NSColor(calibratedRed: 0.12, green: 0.38, blue: 0.72, alpha: 1.0)
            : NSColor(calibratedRed: 0.62, green: 0.90, blue: 1.0, alpha: 1.0)
        let style = NSMutableParagraphStyle()
        style.alignment = .right
        resetCreditsButton.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: tint,
            .paragraphStyle: style
        ])
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopTrainAnimation()
        } else {
            configureResetCreditsButton()
            startTrainAnimation()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        staticCardImage = nil
        staticCardAppearanceKey = nil
        configureResetCreditsButton()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        staticCardSnapshot().draw(in: bounds)
    }

    private func staticCardSnapshot() -> NSImage {
        let cacheKey = cardCacheKey()
        if let staticCardImage, staticCardAppearanceKey == cacheKey {
            return staticCardImage
        }
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        drawStaticCard()
        image.unlockFocus()
        staticCardImage = image
        staticCardAppearanceKey = cacheKey
        return image
    }

    private func cardCacheKey() -> String {
        themeMode.rawValue + ":" + cardAppearanceKey().rawValue + ":\(Int(bounds.height))"
    }

    private func cardAppearanceKey() -> NSAppearance.Name {
        effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ?? effectiveAppearance.name
    }

    private var usesLightCardTheme: Bool {
        themeMode.usesLightTheme(for: effectiveAppearance)
    }

    private func drawStaticCard() {
        let card = bounds.insetBy(dx: 10, dy: 10)
        let path = NSBezierPath(roundedRect: card, xRadius: 18, yRadius: 18)
        let palette = cardPalette()
        if usesLightCardTheme {
            let ceramicTop = NSColor(calibratedRed: 0.965, green: 0.943, blue: 0.900, alpha: 1.0)
            let ceramicBottom = NSColor(calibratedRed: 0.900, green: 0.862, blue: 0.805, alpha: 1.0)
            NSGradient(colors: [ceramicTop, ceramicBottom])?.draw(in: path, angle: -92)
            NSColor(calibratedWhite: 1.0, alpha: 0.42).setStroke()
            let highlight = NSBezierPath(roundedRect: card.insetBy(dx: 1.0, dy: 1.0), xRadius: 17, yRadius: 17)
            highlight.lineWidth = 1
            highlight.stroke()
            NSColor(calibratedRed: 0.36, green: 0.32, blue: 0.27, alpha: 0.16).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else {
            NSColor(calibratedRed: 0.06, green: 0.43, blue: 0.18, alpha: 1.0).setFill()
            path.fill()
        }

        let bTop = card.maxY - 12
        drawCodexBand(topY: bTop, palette: palette)

        if let antigravity, antigravity.hasDisplayableCurrent {
            let divY = bTop - 124
            palette.divider.setStroke()
            let hLine = NSBezierPath()
            hLine.move(to: NSPoint(x: 24, y: divY))
            hLine.line(to: NSPoint(x: 386, y: divY))
            hLine.lineWidth = 1
            hLine.stroke()
            drawAntigravityBand(topY: divY - 10, minY: card.minY + 12, snapshot: antigravity, palette: palette)
        }
    }

    private func drawBandHeader(provider: String, identity: String, badge: String, badgeColor: NSColor, y: CGFloat, palette: CardPalette) {
        let attr = NSMutableAttributedString(string: provider, attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .bold),
            .foregroundColor: palette.headerTitle
        ])
        if !identity.isEmpty {
            attr.append(NSAttributedString(string: "  " + identity, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: palette.title
            ]))
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingMiddle
        attr.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: attr.length))
        attr.draw(in: NSRect(x: 24, y: y, width: 272, height: 18))

        if !badge.isEmpty {
            drawText(badge, x: 300, y: y, width: 86, height: 18, font: .systemFont(ofSize: 11, weight: .semibold), color: badgeColor, alignment: .right)
        }
    }

    private func drawCodexBand(topY bTop: CGFloat, palette: CardPalette) {
        guard let summary else {
            drawBandHeader(provider: "Codex", identity: "", badge: "", badgeColor: palette.muted, y: bTop - 18, palette: palette)
            let msg = errorText ?? L10n.shared.t("loading")
            drawText(msg, x: 24, y: bTop - 68, width: 362, height: 20, font: .systemFont(ofSize: 12, weight: .medium), color: errorText == nil ? palette.muted : palette.error)
            return
        }

        let identity: String
        if summary.isAPIAccount {
            let host = summary.baseURL.map { $0.replacingOccurrences(of: "https://", with: "").replacingOccurrences(of: "http://", with: "") }
            identity = [summary.alias, host].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        } else {
            identity = [summary.alias, summary.email].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        }
        let planUpper = summary.plan.uppercased()
        let badge: String
        let badgeColor: NSColor
        if summary.isAPIAccount {
            badge = "API"
            badgeColor = palette.muted
        } else if !summary.allowed || summary.limitReached {
            badge = L10n.shared.t("limitReached") + " · " + planUpper
            badgeColor = palette.error
        } else {
            badge = planUpper
            badgeColor = palette.muted
        }
        drawBandHeader(provider: "Codex", identity: identity, badge: badge, badgeColor: badgeColor, y: bTop - 18, palette: palette)

        drawVerticalDivider(x: 144, minY: bTop - 98, maxY: bTop - 28, color: palette.divider)
        drawVerticalDivider(x: 276, minY: bTop - 98, maxY: bTop - 28, color: palette.divider)

        if summary.isAPIAccount {
            let api = summary.apiUsage
            drawColumnAt(icon: .none, label: "Bal", value: apiAmount(api?.displayRemaining, unit: api?.unit), x: 24, labelY: bTop - 42, valueY: bTop - 72, labelColor: palette.label, valueColor: palette.primaryValue)
            drawColumnAt(icon: .none, label: "Cost", value: apiAmount(api?.displayTodayCost, unit: api?.unit), x: 156, labelY: bTop - 42, valueY: bTop - 72, labelColor: palette.label, valueColor: palette.secondaryValue)
            drawColumnAt(icon: .none, label: "Tok", value: compactNumber(api?.todayTokens ?? api?.totalTokens), x: 288, labelY: bTop - 42, valueY: bTop - 72, labelColor: palette.label, valueColor: palette.tertiaryValue)
            drawText(L10n.shared.t("total") + " " + apiAmount(api?.displayTotalCost, unit: api?.unit), x: 24, y: bTop - 91, width: 116, height: 14, font: .systemFont(ofSize: 10, weight: .regular), color: palette.muted)
            drawText(L10n.shared.t("total") + " " + compactNumber(api?.totalTokens), x: 156, y: bTop - 91, width: 116, height: 14, font: .systemFont(ofSize: 10, weight: .regular), color: palette.muted)
            if let apiErr = api?.error {
                drawText(apiErr, x: 24, y: bTop - 107, width: 250, height: 14, font: .systemFont(ofSize: 9.5, weight: .regular), color: palette.error)
            }
        } else {
            let pColor = (!summary.primaryUnlimited && (summary.primaryRemaining ?? 1) == 0) ? palette.error : palette.primaryValue
            let sColor = ((summary.secondaryRemaining ?? 1) == 0) ? palette.error : palette.secondaryValue
            drawColumnAt(icon: .timer, label: "5h", value: quotaValue(summary.primaryRemaining, unlimited: summary.primaryUnlimited), x: 24, labelY: bTop - 42, valueY: bTop - 72, labelColor: palette.label, valueColor: pColor)
            drawColumnAt(icon: .week, label: "7d", value: percent(summary.secondaryRemaining), x: 156, labelY: bTop - 42, valueY: bTop - 72, labelColor: palette.label, valueColor: sColor)
            let credits = formattedCredits(summary)
            let creditsSize: CGFloat = credits.count > 8 ? 17.5 : (credits.count > 6 ? 20.5 : 24)
            drawColumnAt(icon: .none, label: L10n.shared.t("credits"), value: credits, x: 288, width: 98, labelY: bTop - 42, valueY: bTop - 72, valueSize: creditsSize, labelColor: palette.label, valueColor: palette.tertiaryValue)

            if !summary.primaryUnlimited, let pReset = summary.primaryResetAfterSeconds {
                drawResetBlockAt(seconds: pReset, timestamp: summary.primaryResetAt, x: 24, topY: bTop - 91, color: palette.muted)
            } else if summary.sparkPrimaryUsed != nil || (summary.sparkSecondaryUsed ?? 0) > 0 {
                let sp = quotaValue(summary.sparkPrimaryRemaining, unlimited: summary.sparkPrimaryUnlimited)
                let ss = percent(summary.sparkSecondaryRemaining)
                drawText("Spark 5h \(sp)", x: 24, y: bTop - 91, width: 116, height: 14, font: .systemFont(ofSize: 9.5, weight: .regular), color: palette.muted)
                drawText("Spark 7d \(ss)", x: 24, y: bTop - 106, width: 116, height: 14, font: .systemFont(ofSize: 9.5, weight: .regular), color: palette.muted)
            }
            if let sReset = summary.secondaryResetAfterSeconds {
                drawResetBlockAt(seconds: sReset, timestamp: summary.secondaryResetAt, x: 156, topY: bTop - 91, color: palette.muted)
            }
        }

        let hasCouponButton = !resetCreditsButton.isHidden
        let stampY = hasCouponButton ? (bTop - 106) : (bTop - 91)
        if let errorText {
            drawText(errorText, x: 288, y: stampY, width: 98, height: 14, font: .systemFont(ofSize: 9.5, weight: .regular), color: palette.error, alignment: .right)
        } else {
            drawText(timeString(summary.fetchedAt), x: 288, y: stampY, width: 98, height: 14, font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular), color: palette.muted, alignment: .right)
        }
    }

    private func drawAntigravityBand(topY aTop: CGFloat, minY: CGFloat, snapshot: AntigravityQuotaSnapshot, palette: CardPalette) {
        let chinese = L10n.shared.effectiveCode.hasPrefix("zh")
        guard let account = snapshot.activeAccount else {
            let pending = snapshot.pendingAlias ?? ""
            drawBandHeader(provider: "Antigravity", identity: pending, badge: "", badgeColor: palette.muted, y: aTop - 18, palette: palette)
            let text = chinese ? "等待 Google 登录…" : "Waiting for Google sign-in…"
            drawText(text, x: 24, y: aTop - 54, width: 362, height: 18, font: .systemFont(ofSize: 11.5, weight: .medium), color: palette.muted)
            return
        }

        drawBandHeader(
            provider: "Antigravity",
            identity: account.displayIdentity,
            badge: account.badgePlanText,
            badgeColor: account.isStale ? palette.error : palette.muted,
            y: aTop - 18,
            palette: palette
        )

        drawIcon(.timer, in: NSRect(x: 24, y: aTop - 39, width: 13, height: 13), color: palette.label)
        drawText("5h", x: 41, y: aTop - 41, width: 88, height: 15, font: .systemFont(ofSize: 10.5, weight: .medium), color: palette.label)
        drawIcon(.week, in: NSRect(x: 156, y: aTop - 39, width: 13, height: 13), color: palette.label)
        drawText("7d", x: 173, y: aTop - 41, width: 88, height: 15, font: .systemFont(ofSize: 10.5, weight: .medium), color: palette.label)
        drawText(L10n.shared.t("credits"), x: 288, y: aTop - 41, width: 98, height: 15, font: .systemFont(ofSize: 10.5, weight: .medium), color: palette.label)

        drawVerticalDivider(x: 144, minY: minY + 4, maxY: aTop - 27, color: palette.divider)
        drawVerticalDivider(x: 276, minY: minY + 4, maxY: aTop - 27, color: palette.divider)

        let creditsText = account.credits.map(String.init) ?? "—"
        let creditsSize: CGFloat = creditsText.count > 7 ? 18 : 22
        drawText(creditsText, x: 288, y: aTop - 69, width: 98, height: 26, font: .monospacedDigitSystemFont(ofSize: creditsSize, weight: .bold), color: palette.tertiaryValue)
        if let updated = account.updatedAt {
            drawText(timeString(updated), x: 288, y: minY, width: 98, height: 14, font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular), color: palette.muted, alignment: .right)
        }

        if account.groups.isEmpty {
            drawText(chinese ? "未采集" : "Uncollected", x: 24, y: aTop - 68, width: 240, height: 18, font: .systemFont(ofSize: 11.5, weight: .medium), color: palette.muted)
            return
        }

        for (idx, group) in account.groups.enumerated() {
            let gTop = aTop - 44 - CGFloat(idx) * 32
            let fiveText = group.fiveHour?.shortPercentText ?? "—"
            let fiveColor = (group.fiveHour?.isExhausted == true) ? palette.error : palette.primaryValue
            drawText(group.name, x: 24, y: gTop - 17, width: 68, height: 15, font: .systemFont(ofSize: 10.5, weight: .medium), color: palette.title)
            drawText(fiveText, x: 84, y: gTop - 18, width: 54, height: 18, font: .monospacedDigitSystemFont(ofSize: 15, weight: .bold), color: fiveColor, alignment: .right)
            if let r5 = group.fiveHour?.resetAt, let p5 = resetPoint(r5.timeIntervalSince1970) {
                drawText(p5, x: 24, y: gTop - 30, width: 114, height: 12, font: .monospacedDigitSystemFont(ofSize: 9.5, weight: .regular), color: palette.muted, alignment: .right)
            }

            let weekText = group.weekly?.shortPercentText ?? "—"
            let weekColor = (group.weekly?.isExhausted == true) ? palette.error : palette.secondaryValue
            drawText(group.name, x: 156, y: gTop - 17, width: 68, height: 15, font: .systemFont(ofSize: 10.5, weight: .medium), color: palette.title)
            drawText(weekText, x: 216, y: gTop - 18, width: 54, height: 18, font: .monospacedDigitSystemFont(ofSize: 15, weight: .bold), color: weekColor, alignment: .right)
            if let rw = group.weekly?.resetAt, let pw = resetPoint(rw.timeIntervalSince1970) {
                drawText(pw, x: 156, y: gTop - 30, width: 114, height: 12, font: .monospacedDigitSystemFont(ofSize: 9.5, weight: .regular), color: palette.muted, alignment: .right)
            }
        }
    }

    private func formattedCredits(_ summary: CodexUsageSummary) -> String {
        if summary.creditsUnlimited { return "∞" }
        guard let raw = summary.creditsBalance?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "0"
        }
        guard let val = Double(raw) else { return raw }
        if abs(val) < 0.005 { return "0" }
        if abs(val - val.rounded()) < 0.005 { return String(format: "%.0f", val.rounded()) }
        if abs(val) >= 100 { return String(format: "%.1f", val) }
        return String(format: "%.2f", val)
    }

    private struct CardPalette {
        let headerTitle: NSColor
        let title: NSColor
        let muted: NSColor
        let label: NSColor
        let primaryValue: NSColor
        let secondaryValue: NSColor
        let tertiaryValue: NSColor
        let divider: NSColor
        let error: NSColor
    }

    private func cardPalette() -> CardPalette {
        if usesLightCardTheme {
            return CardPalette(
                headerTitle: NSColor(calibratedRed: 0.14, green: 0.13, blue: 0.11, alpha: 0.94),
                title: NSColor(calibratedRed: 0.17, green: 0.16, blue: 0.14, alpha: 0.80),
                muted: NSColor(calibratedRed: 0.20, green: 0.18, blue: 0.16, alpha: 0.56),
                label: NSColor(calibratedRed: 0.20, green: 0.18, blue: 0.16, alpha: 0.58),
                primaryValue: NSColor(calibratedRed: 0.18, green: 0.43, blue: 0.32, alpha: 1.0),
                secondaryValue: NSColor(calibratedRed: 0.46, green: 0.32, blue: 0.52, alpha: 1.0),
                tertiaryValue: NSColor(calibratedRed: 0.25, green: 0.47, blue: 0.43, alpha: 1.0),
                divider: NSColor(calibratedRed: 0.30, green: 0.26, blue: 0.22, alpha: 0.14),
                error: NSColor(calibratedRed: 0.62, green: 0.30, blue: 0.22, alpha: 1.0)
            )
        }
        return CardPalette(
            headerTitle: NSColor(white: 1, alpha: 0.94),
            title: NSColor(white: 1, alpha: 0.74),
            muted: NSColor(white: 1, alpha: 0.56),
            label: NSColor(white: 1, alpha: 0.62),
            primaryValue: NSColor(calibratedRed: 0.20, green: 0.92, blue: 0.44, alpha: 1),
            secondaryValue: NSColor(calibratedRed: 0.76, green: 0.48, blue: 1.0, alpha: 1),
            tertiaryValue: NSColor(calibratedRed: 0.46, green: 0.94, blue: 0.72, alpha: 1),
            divider: NSColor(white: 1, alpha: 0.18),
            error: NSColor(calibratedRed: 1, green: 0.72, blue: 0.52, alpha: 1)
        )
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            super.rightMouseDown(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        let card = bounds.insetBy(dx: 10, dy: 10)
        if card.contains(point) {
            if trainSegmentMask != 0 {
                onTrainClick()
            }
            return
        }
        super.mouseDown(with: event)
    }

    func updateTrainPresentation(styleIndex: Int, segmentMask: Int) {
        let nextStyleIndex = max(0, styleIndex) % Self.styleCount
        let nextSegmentMask = segmentMask & ((1 << Self.maximumTrainSegmentCount) - 1)
        guard nextStyleIndex != trainStyleIndex || nextSegmentMask != trainSegmentMask else { return }
        stopTrainAnimation()
        trainStyleIndex = nextStyleIndex
        trainSegmentMask = nextSegmentMask
        trainSegmentImageCache.removeAll()
        startTrainAnimation()
    }

    private func startTrainAnimation() {
        guard trainSegmentMask != 0, trainLayer == nil, let hostLayer = layer else { return }
        let card = bounds.insetBy(dx: 10, dy: 10)
        let track = trainTrackRect(in: card)

        let containerLayer = CALayer()
        containerLayer.name = "train"
        containerLayer.frame = bounds
        containerLayer.masksToBounds = false
        hostLayer.addSublayer(containerLayer)
        trainLayer = containerLayer

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for item in trainSegments() {
            let segmentLayer = makeTrainSegmentLayer(item.segment)
            let pose = currentTrainPose(in: card, distanceOffset: item.offset)
            segmentLayer.position = pose.point
            segmentLayer.transform = CATransform3DMakeRotation(trainVisualAngle(pose.angle), 0, 0, 1)
            containerLayer.addSublayer(segmentLayer)
            if !isTrainBrokenDown {
                addTrainLoopAnimation(to: segmentLayer, on: track, distanceOffset: item.offset)
            }
        }
        CATransaction.commit()
    }

    private func stopTrainAnimation() {
        trainLayer?.removeAllAnimations()
        trainLayer?.removeFromSuperlayer()
        trainLayer = nil
    }

    private func trainSegments() -> [(segment: TrainSegment, offset: CGFloat)] {
        let selected = (0..<Self.maximumTrainSegmentCount).filter { index in
            (trainSegmentMask & (1 << index)) != 0
        }
        return selected.enumerated().map { position, index in
            (TrainSegment(index: index), -CGFloat(position) * trainSegmentSpacing)
        }.reversed()
    }

    private func makeTrainSegmentLayer(_ segment: TrainSegment) -> CALayer {
        let image = trainSegmentImage(segment)
        let segmentLayer = CALayer()
        segmentLayer.name = "trainSegment"
        segmentLayer.bounds = NSRect(origin: .zero, size: image.size)
        segmentLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        segmentLayer.contentsGravity = .resizeAspect
        segmentLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        segmentLayer.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        if isFlyingSwordTheme {
            addFlyingSwordEffects(to: segmentLayer, segment: segment)
        } else {
            segmentLayer.shouldRasterize = true
            segmentLayer.rasterizationScale = segmentLayer.contentsScale
        }
        return segmentLayer
    }

    private func addFlyingSwordEffects(to layer: CALayer, segment: TrainSegment) {
        layer.masksToBounds = false
        layer.shadowColor = flyingSwordGlowColor(segment.index).cgColor
        layer.shadowOffset = .zero
        layer.shadowOpacity = 0.26
        layer.shadowRadius = 3.5

        addFlyingSwordShadowPulse(to: layer, segment: segment)
        addFlyingSwordEnergyLines(to: layer, segment: segment)
        addFlyingSwordGlint(to: layer, segment: segment)
        addFlyingSwordSpark(to: layer, segment: segment)
    }

    private func addFlyingSwordShadowPulse(to layer: CALayer, segment: TrainSegment) {
        let delay = Double(segment.index) * 0.18
        let opacity = CAKeyframeAnimation(keyPath: "shadowOpacity")
        opacity.values = [0.18, 0.42, 0.24, 0.32]
        opacity.keyTimes = [0, 0.34, 0.68, 1]
        opacity.duration = 1.6
        opacity.repeatCount = .infinity
        opacity.beginTime = CACurrentMediaTime() + delay
        opacity.isRemovedOnCompletion = false
        layer.add(opacity, forKey: "swordGlowOpacity")

        let radius = CAKeyframeAnimation(keyPath: "shadowRadius")
        radius.values = [2.4, 5.2, 3.0, 4.0]
        radius.keyTimes = [0, 0.34, 0.68, 1]
        radius.duration = 1.6
        radius.repeatCount = .infinity
        radius.beginTime = CACurrentMediaTime() + delay
        radius.isRemovedOnCompletion = false
        layer.add(radius, forKey: "swordGlowRadius")
    }

    private func addFlyingSwordEnergyLines(to layer: CALayer, segment: TrainSegment) {
        let bounds = layer.bounds
        let color = flyingSwordGlowColor(segment.index)
        let lineOffsets: [CGFloat] = [-5, 4]
        for (lineIndex, offset) in lineOffsets.enumerated() {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: bounds.maxX - 18, y: bounds.midY + offset * 0.20))
            path.addCurve(
                to: CGPoint(x: bounds.maxX - 64, y: bounds.midY + offset),
                control1: CGPoint(x: bounds.maxX - 30, y: bounds.midY - offset * 1.2),
                control2: CGPoint(x: bounds.maxX - 48, y: bounds.midY + offset * 1.8)
            )

            let line = CAShapeLayer()
            line.name = "swordEnergyLine"
            line.frame = bounds
            line.path = path
            line.fillColor = NSColor.clear.cgColor
            line.strokeColor = color.withAlphaComponent(lineIndex == 0 ? 0.38 : 0.28).cgColor
            line.lineWidth = lineIndex == 0 ? 1.15 : 0.85
            line.lineCap = .round
            line.shadowColor = color.cgColor
            line.shadowOffset = .zero
            line.shadowOpacity = 0.30
            line.shadowRadius = 2.0
            line.opacity = 0.0
            layer.addSublayer(line)

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.0, 0.42, 0.20, 0.0]
            fade.keyTimes = [0, 0.28, 0.70, 1]
            let draw = CAKeyframeAnimation(keyPath: "strokeEnd")
            draw.values = [0.20, 1.0, 0.72]
            draw.keyTimes = [0, 0.54, 1]
            let group = CAAnimationGroup()
            group.animations = [fade, draw]
            group.duration = 1.65
            group.repeatCount = .infinity
            group.beginTime = CACurrentMediaTime() + Double(segment.index) * 0.16 + Double(lineIndex) * 0.28
            group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            group.isRemovedOnCompletion = false
            line.add(group, forKey: "energyLine")
        }
    }

    private func addFlyingSwordGlint(to layer: CALayer, segment: TrainSegment) {
        let bounds = layer.bounds
        let glint = CAGradientLayer()
        glint.name = "swordGlint"
        glint.frame = CGRect(x: bounds.midX - 9, y: bounds.midY - 10, width: 12, height: 20)
        glint.startPoint = CGPoint(x: 0, y: 0.5)
        glint.endPoint = CGPoint(x: 1, y: 0.5)
        glint.colors = [
            NSColor.white.withAlphaComponent(0.0).cgColor,
            NSColor.white.withAlphaComponent(0.62).cgColor,
            flyingSwordGlowColor(segment.index).withAlphaComponent(0.20).cgColor,
            NSColor.white.withAlphaComponent(0.0).cgColor
        ]
        glint.locations = [0, 0.42, 0.56, 1]
        glint.transform = CATransform3DMakeRotation(CGFloat.pi / 5, 0, 0, 1)
        glint.opacity = 0
        layer.addSublayer(glint)

        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = bounds.midX + 24
        move.toValue = bounds.midX - 18
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.58, 0]
        fade.keyTimes = [0, 0.48, 1]
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = 2.8
        group.repeatCount = .infinity
        group.beginTime = CACurrentMediaTime() + 0.65 + Double(segment.index) * 0.24
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        group.isRemovedOnCompletion = false
        glint.add(group, forKey: "glintSweep")
    }

    private func addFlyingSwordSpark(to layer: CALayer, segment: TrainSegment) {
        let bounds = layer.bounds
        let color = flyingSwordGlowColor(segment.index)
        for sparkIndex in 0..<2 {
            let spark = CALayer()
            spark.name = "swordSpark"
            let size = CGFloat(1.4 + Double(sparkIndex) * 0.6)
            spark.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            spark.cornerRadius = size / 2
            spark.backgroundColor = (sparkIndex == 0 ? NSColor.white : color).withAlphaComponent(0.72).cgColor
            spark.position = CGPoint(x: bounds.midX - CGFloat(10 + sparkIndex * 13), y: bounds.midY + CGFloat(sparkIndex == 0 ? -7 : 7))
            spark.opacity = 0
            layer.addSublayer(spark)

            let drift = CAKeyframeAnimation(keyPath: "position")
            drift.values = [
                NSValue(point: NSPoint(x: bounds.midX + CGFloat(18 - sparkIndex * 3), y: bounds.midY + CGFloat(sparkIndex == 0 ? -3 : 3))),
                NSValue(point: NSPoint(x: bounds.midX - CGFloat(3 + sparkIndex * 8), y: bounds.midY + CGFloat(sparkIndex == 0 ? -9 : 9))),
                NSValue(point: NSPoint(x: bounds.midX - CGFloat(24 + sparkIndex * 9), y: bounds.midY + CGFloat(sparkIndex == 0 ? -2 : 2)))
            ]
            drift.keyTimes = [0, 0.48, 1]
            drift.calculationMode = .paced

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.62, 0]
            fade.keyTimes = [0, 0.40, 1]

            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [0.5, 1.10, 0.25]
            scale.keyTimes = [0, 0.40, 1]

            let group = CAAnimationGroup()
            group.animations = [drift, fade, scale]
            group.duration = 1.55 + Double(sparkIndex) * 0.20
            group.repeatCount = .infinity
            group.beginTime = CACurrentMediaTime() + Double(segment.index) * 0.18 + Double(sparkIndex) * 0.42
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            group.isRemovedOnCompletion = false
            spark.add(group, forKey: "sparkDrift")
        }
    }

    private func flyingSwordGlowColor(_ index: Int) -> NSColor {
        if index % 2 == 0 {
            return NSColor(calibratedRed: 1.00, green: 0.74, blue: 0.18, alpha: 1.0)
        }
        return NSColor(calibratedRed: 0.28, green: 0.88, blue: 1.00, alpha: 1.0)
    }

    private func addTrainLoopAnimation(to layer: CALayer, on track: NSRect, distanceOffset: CGFloat) {
        let period = currentTrainPeriod
        let keyframes = trainLoopKeyframes(on: track, distanceOffset: distanceOffset)
        let linearTiming = CAMediaTimingFunction(name: .linear)

        let position = CAKeyframeAnimation(keyPath: "position")
        position.values = keyframes.points
        position.keyTimes = keyframes.times
        position.calculationMode = .linear
        position.timingFunction = linearTiming
        position.duration = period

        let rotation = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        rotation.values = keyframes.angles
        rotation.keyTimes = keyframes.times
        rotation.calculationMode = .linear
        rotation.timingFunction = linearTiming
        rotation.duration = period

        let group = CAAnimationGroup()
        group.animations = [position, rotation]
        group.duration = period
        group.repeatCount = .infinity
        group.timingFunction = linearTiming
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards

        let elapsed = max(0, Date.timeIntervalSinceReferenceDate - trainStartTime)
        let phase = elapsed.truncatingRemainder(dividingBy: period)
        group.beginTime = CACurrentMediaTime() - phase
        layer.add(group, forKey: "trainLoop")
    }

    private func trainLoopKeyframes(on track: NSRect, distanceOffset: CGFloat) -> (points: [NSValue], angles: [NSNumber], times: [NSNumber]) {
        let radius = trainTrackRadius
        let perimeter = roundedRectPerimeter(track, radius: radius)
        let sampleCount = 240
        var points: [NSValue] = []
        var angles: [NSNumber] = []
        var times: [NSNumber] = []
        points.reserveCapacity(sampleCount + 1)
        angles.reserveCapacity(sampleCount + 1)
        times.reserveCapacity(sampleCount + 1)

        var previousAngle: CGFloat?
        for index in 0...sampleCount {
            let progress = CGFloat(index) / CGFloat(sampleCount)
            let pose = trainPose(on: track, radius: radius, distance: (1 - progress) * perimeter - distanceOffset)
            var angle = pose.angle
            if let previousAngle {
                while angle - previousAngle > CGFloat.pi {
                    angle -= 2 * CGFloat.pi
                }
                while angle - previousAngle < -CGFloat.pi {
                    angle += 2 * CGFloat.pi
                }
            }
            points.append(NSValue(point: pose.point))
            angles.append(NSNumber(value: Double(trainVisualAngle(angle))))
            times.append(NSNumber(value: Double(progress)))
            previousAngle = angle
        }

        return (points, angles, times)
    }

    private func trainVisualAngle(_ angle: CGFloat) -> CGFloat {
        angle + trainVisualRotationOffset
    }

    private func trainSegmentImage(_ segment: TrainSegment) -> NSImage {
        if let cached = trainSegmentImageCache[segment] {
            return cached
        }

        if let image = loadTrainSegmentImage(segment) {
            trainSegmentImageCache[segment] = image
            return image
        }

        let image = NSImage(size: trainSegmentSize)
        image.lockFocus()
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: trainSegmentSize.width / 2, yBy: trainSegmentSize.height / 2)
        transform.concat()

        if segment.index == 0 {
            drawLocomotive(at: NSPoint(x: 0, y: 0), angle: 0)
            if isTrainBrokenDown {
                drawBreakdownSmoke(near: NSPoint(x: 0, y: 0))
            }
        } else if segment.index % 2 == 1 {
            drawTrainCar(at: NSPoint(x: 0, y: 0), angle: 0, color: trainStyle.carA)
        } else {
            drawTrainCar(at: NSPoint(x: 0, y: 0), angle: 0, color: trainStyle.carB)

        }
        NSGraphicsContext.restoreGraphicsState()
        image.unlockFocus()
        trainSegmentImageCache[segment] = image
        return image
    }


    private func loadTrainSegmentImage(_ segment: TrainSegment) -> NSImage? {
        let fileManager = FileManager.default
        let env = ProcessInfo.processInfo.environment
        let roots: [URL] = [
            env["CODEX_BALANCE_ASSET_DIR"].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) },
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/CodexBalance/train-themes", isDirectory: true)
        ].compactMap { $0 }

        for root in roots {
            let url = root
                .appendingPathComponent(trainThemeName, isDirectory: true)
                .appendingPathComponent("\(segment.index).png")
            if let image = NSImage(contentsOf: url), image.isValid {
                if isFlyingSwordTheme,
                   let representation = image.representations.first,
                   representation.pixelsWide >= 200,
                   representation.pixelsHigh >= 70 {
                    image.size = NSSize(
                        width: CGFloat(representation.pixelsWide) / 2,
                        height: CGFloat(representation.pixelsHigh) / 2
                    )
                }
                return image
            }
        }
        return nil

    }

    private func currentTrainPoses(in card: NSRect) -> [(point: NSPoint, angle: CGFloat)] {
        trainSegments().map { currentTrainPose(in: card, distanceOffset: $0.offset) }
    }

    private func currentTrainPose(in card: NSRect, distanceOffset: CGFloat) -> (point: NSPoint, angle: CGFloat) {
        let track = trainTrackRect(in: card)
        let elapsed = Date.timeIntervalSinceReferenceDate - trainStartTime
        let period = currentTrainPeriod
        let progress: CGFloat
        if isTrainBrokenDown {
            progress = 0
        } else {
            progress = CGFloat((elapsed.truncatingRemainder(dividingBy: period)) / period)
        }
        let radius = trainTrackRadius
        let perimeter = roundedRectPerimeter(track, radius: radius)
        let headDistance = (1 - progress) * perimeter
        return trainPose(on: track, radius: radius, distance: headDistance - distanceOffset)
    }

    private var weeklyRemainingForSpeed: CGFloat {
        var candidates: [CGFloat] = []
        if let codex = summary?.secondaryRemaining {
            candidates.append(CGFloat(codex))
        }
        if let active = antigravity?.activeAccount {
            for group in active.groups {
                if let weekly = group.weekly, !weekly.disabled, let frac = weekly.remainingFraction {
                    candidates.append(CGFloat(frac * 100))
                }
            }
        }
        return max(0, min(100, candidates.min() ?? 100))
    }

    private var isTrainBrokenDown: Bool {
        weeklyRemainingForSpeed <= 0
    }

    private var currentTrainPeriod: TimeInterval {
        let ratio = TimeInterval(weeklyRemainingForSpeed / 100)
        return slowestTrainPeriod - (slowestTrainPeriod - fastestTrainPeriod) * ratio
    }

    private func isPointOnTrain(_ point: NSPoint, in card: NSRect) -> Bool {
        currentTrainPoses(in: card).contains { pose in
            let dx = point.x - pose.point.x
            let dy = point.y - pose.point.y
            return sqrt(dx * dx + dy * dy) <= 20
        }
    }

    private func trainTrackRect(in card: NSRect) -> NSRect {
        card.insetBy(dx: trainTrackInset, dy: trainTrackInset)
    }

    private func roundedRectPerimeter(_ rect: NSRect, radius: CGFloat) -> CGFloat {
        let r = min(radius, rect.width / 2, rect.height / 2)
        return max(0, 2 * (rect.width + rect.height - 4 * r) + 2 * CGFloat.pi * r)
    }

    private func trainPose(on rect: NSRect, radius: CGFloat, distance: CGFloat) -> (point: NSPoint, angle: CGFloat) {
        let r = min(radius, rect.width / 2, rect.height / 2)
        let top = rect.width - 2 * r
        let side = rect.height - 2 * r
        let arc = CGFloat.pi * r / 2
        let perimeter = roundedRectPerimeter(rect, radius: r)
        var d = distance.truncatingRemainder(dividingBy: perimeter)
        if d < 0 { d += perimeter }

        if d <= top {
            return (NSPoint(x: rect.minX + r + d, y: rect.maxY), 0)
        }
        d -= top
        if d <= arc {
            return cornerPose(center: NSPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: CGFloat.pi / 2, clockwiseDistance: d)
        }
        d -= arc
        if d <= side {
            return (NSPoint(x: rect.maxX, y: rect.maxY - r - d), -CGFloat.pi / 2)
        }
        d -= side
        if d <= arc {
            return cornerPose(center: NSPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: 0, clockwiseDistance: d)
        }
        d -= arc
        if d <= top {
            return (NSPoint(x: rect.maxX - r - d, y: rect.minY), CGFloat.pi)
        }
        d -= top
        if d <= arc {
            return cornerPose(center: NSPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: -CGFloat.pi / 2, clockwiseDistance: d)
        }
        d -= arc
        if d <= side {
            return (NSPoint(x: rect.minX, y: rect.minY + r + d), CGFloat.pi / 2)
        }
        d -= side
        return cornerPose(center: NSPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: CGFloat.pi, clockwiseDistance: d)
    }

    private func cornerPose(center: NSPoint, radius: CGFloat, startAngle: CGFloat, clockwiseDistance: CGFloat) -> (point: NSPoint, angle: CGFloat) {
        let theta = startAngle - clockwiseDistance / radius
        let point = NSPoint(x: center.x + radius * cos(theta), y: center.y + radius * sin(theta))
        return (point, theta - CGFloat.pi / 2)
    }

    private func drawTrainCar(at point: NSPoint, angle: CGFloat, color: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: point.x, yBy: point.y)
        transform.rotate(byRadians: angle)
        transform.concat()

        switch trainStyle.kind {
        case .steam:
            drawSteamCar(color: color)
        case .bullet:
            drawBulletCar(color: color)
        case .metro:
            drawMetroCar(color: color)
        case .freight:
            drawFreightCar(color: color)
        }

        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawLocomotive(at point: NSPoint, angle: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: point.x, yBy: point.y)
        transform.rotate(byRadians: angle)
        transform.concat()

        switch trainStyle.kind {
        case .steam:
            drawSteamLocomotive()
        case .bullet:
            drawBulletLocomotive()
        case .metro:
            drawMetroLocomotive()
        case .freight:
            drawFreightLocomotive()
        }

        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawSteamCar(color: NSColor) {
        color.setFill()
        let body = NSBezierPath(roundedRect: NSRect(x: -6.1, y: -4.0, width: 12.2, height: 8.0), xRadius: 1.7, yRadius: 1.7)
        body.fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -5.0, y: -2.6, width: 10.0, height: 1.4), xRadius: 0.7, yRadius: 0.7).fill()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: -3.9, y: 0.2, width: 2.4, height: 1.9), xRadius: 0.6, yRadius: 0.6).fill()
        NSBezierPath(roundedRect: NSRect(x: 1.4, y: 0.2, width: 2.4, height: 1.9), xRadius: 0.6, yRadius: 0.6).fill()
        strokeRounded(NSRect(x: -6.1, y: -4.0, width: 12.2, height: 8.0), radius: 1.7, width: 0.75)
    }

    private func drawBulletCar(color: NSColor) {
        color.setFill()
        let body = NSBezierPath(roundedRect: NSRect(x: -6.3, y: -3.7, width: 12.6, height: 7.4), xRadius: 3.3, yRadius: 3.3)
        body.fill()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: -4.5, y: 0.2, width: 9.0, height: 1.8), xRadius: 0.9, yRadius: 0.9).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -4.8, y: -2.3, width: 9.6, height: 1.0), xRadius: 0.5, yRadius: 0.5).fill()
        strokeRounded(NSRect(x: -6.3, y: -3.7, width: 12.6, height: 7.4), radius: 3.3, width: 0.65)
    }

    private func drawMetroCar(color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: -6.0, y: -4.0, width: 12.0, height: 8.0), xRadius: 2.2, yRadius: 2.2).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -5.0, y: -3.0, width: 10.0, height: 1.1), xRadius: 0.5, yRadius: 0.5).fill()
        trainStyle.window.setFill()
        for x in stride(from: -4.2, through: 2.2, by: 3.2) {
            NSBezierPath(roundedRect: NSRect(x: x, y: 0.1, width: 2.0, height: 2.0), xRadius: 0.5, yRadius: 0.5).fill()
        }
        strokeRounded(NSRect(x: -6.0, y: -4.0, width: 12.0, height: 8.0), radius: 2.2, width: 0.7)
    }

    private func drawFreightCar(color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: -6.0, y: -4.0, width: 12.0, height: 8.0), xRadius: 1.2, yRadius: 1.2).fill()
        drawRoofGrooves(in: NSRect(x: -5.2, y: -3.0, width: 10.4, height: 6.0), spacing: 3.0)
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -3.0, y: -1.1, width: 6.0, height: 2.2), xRadius: 0.8, yRadius: 0.8).fill()
        strokeRounded(NSRect(x: -6.0, y: -4.0, width: 12.0, height: 8.0), radius: 1.2, width: 0.75)
    }

    private func drawSteamLocomotive() {
        trainStyle.locomotiveBody.setFill()
        NSBezierPath(roundedRect: NSRect(x: -7.0, y: -4.2, width: 13.4, height: 8.4), xRadius: 2.6, yRadius: 2.6).fill()
        trainStyle.locomotiveCab.setFill()
        NSBezierPath(roundedRect: NSRect(x: -5.1, y: -3.0, width: 5.6, height: 6.0), xRadius: 1.5, yRadius: 1.5).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 1.0, y: -2.0, width: 3.0, height: 4.0), xRadius: 1.3, yRadius: 1.3).fill()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: -3.9, y: -1.4, width: 2.6, height: 2.8), xRadius: 0.7, yRadius: 0.7).fill()
        trainStyle.headlight.setFill()
        NSBezierPath(ovalIn: NSRect(x: 5.5, y: -1.7, width: 3.4, height: 3.4)).fill()
        trainStyle.outline.setFill()
        NSBezierPath(roundedRect: NSRect(x: 3.7, y: -3.2, width: 2.0, height: 6.4), xRadius: 0.8, yRadius: 0.8).fill()
        strokeRounded(NSRect(x: -7.0, y: -4.2, width: 13.4, height: 8.4), radius: 2.6, width: 0.8)
    }

    private func drawBulletLocomotive() {
        let body = NSBezierPath()
        body.move(to: NSPoint(x: -7.1, y: -3.9))
        body.line(to: NSPoint(x: 2.5, y: -3.9))
        body.curve(to: NSPoint(x: 8.1, y: 0), controlPoint1: NSPoint(x: 5.2, y: -3.7), controlPoint2: NSPoint(x: 7.2, y: -1.6))
        body.curve(to: NSPoint(x: 2.5, y: 3.9), controlPoint1: NSPoint(x: 7.2, y: 1.6), controlPoint2: NSPoint(x: 5.2, y: 3.7))
        body.line(to: NSPoint(x: -7.1, y: 3.9))
        body.curve(to: NSPoint(x: -7.1, y: -3.9), controlPoint1: NSPoint(x: -8.0, y: 2.5), controlPoint2: NSPoint(x: -8.0, y: -2.5))
        body.close()
        trainStyle.locomotiveBody.setFill()
        body.fill()
        trainStyle.outline.setStroke()
        body.lineWidth = 0.7
        body.stroke()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: -4.4, y: 0.3, width: 7.2, height: 1.8), xRadius: 0.9, yRadius: 0.9).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -5.4, y: -2.4, width: 8.6, height: 1.0), xRadius: 0.5, yRadius: 0.5).fill()
        trainStyle.headlight.setFill()
        NSBezierPath(ovalIn: NSRect(x: 5.5, y: -0.9, width: 1.8, height: 1.8)).fill()
    }

    private func drawMetroLocomotive() {
        trainStyle.locomotiveBody.setFill()
        NSBezierPath(roundedRect: NSRect(x: -6.8, y: -4.2, width: 13.2, height: 8.4), xRadius: 2.0, yRadius: 2.0).fill()
        trainStyle.locomotiveCab.setFill()
        NSBezierPath(roundedRect: NSRect(x: 1.5, y: -3.0, width: 4.6, height: 6.0), xRadius: 1.4, yRadius: 1.4).fill()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: 2.4, y: -1.7, width: 2.7, height: 3.4), xRadius: 0.8, yRadius: 0.8).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: -5.5, y: -3.0, width: 7.0, height: 1.1), xRadius: 0.5, yRadius: 0.5).fill()
        trainStyle.headlight.setFill()
        NSBezierPath(ovalIn: NSRect(x: 5.3, y: -2.6, width: 1.4, height: 1.4)).fill()
        NSBezierPath(ovalIn: NSRect(x: 5.3, y: 1.2, width: 1.4, height: 1.4)).fill()
        strokeRounded(NSRect(x: -6.8, y: -4.2, width: 13.2, height: 8.4), radius: 2.0, width: 0.75)
    }

    private func drawFreightLocomotive() {
        trainStyle.locomotiveBody.setFill()
        NSBezierPath(roundedRect: NSRect(x: -7.0, y: -4.1, width: 13.6, height: 8.2), xRadius: 1.4, yRadius: 1.4).fill()
        trainStyle.locomotiveCab.setFill()
        NSBezierPath(roundedRect: NSRect(x: -4.8, y: -3.0, width: 4.9, height: 6.0), xRadius: 1.1, yRadius: 1.1).fill()
        trainStyle.window.setFill()
        NSBezierPath(roundedRect: NSRect(x: -3.8, y: -1.5, width: 2.4, height: 3.0), xRadius: 0.6, yRadius: 0.6).fill()
        trainStyle.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 1.0, y: -1.3, width: 4.2, height: 2.6), xRadius: 0.9, yRadius: 0.9).fill()
        trainStyle.headlight.setFill()
        NSBezierPath(ovalIn: NSRect(x: 5.5, y: -1.4, width: 2.8, height: 2.8)).fill()
        drawRoofGrooves(in: NSRect(x: -6.0, y: -3.2, width: 11.0, height: 6.4), spacing: 3.0)
        strokeRounded(NSRect(x: -7.0, y: -4.1, width: 13.6, height: 8.2), radius: 1.4, width: 0.8)
    }

    private func drawTriangle(points: [NSPoint], fill: NSColor, stroke: NSColor? = nil, lineWidth: CGFloat = 0.6) {
        guard points.count >= 3 else { return }
        let path = NSBezierPath()
        path.move(to: points[0])
        for point in points.dropFirst() {
            path.line(to: point)
        }
        path.close()
        fill.setFill()
        path.fill()
        if let stroke {
            stroke.setStroke()
            path.lineWidth = lineWidth
            path.stroke()
        }
    }

    private func drawBreakdownSmoke(near point: NSPoint) {
        NSGraphicsContext.saveGraphicsState()
        NSColor(white: 1, alpha: 0.78).setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x + 10, y: point.y + 2, width: 4.8, height: 4.8)).fill()
        NSColor(white: 1, alpha: 0.52).setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x + 15, y: point.y + 8, width: 3.8, height: 3.8)).fill()
        NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.28, alpha: 0.88).setFill()
        let spark = NSBezierPath()
        spark.move(to: NSPoint(x: point.x + 10, y: point.y - 9))
        spark.line(to: NSPoint(x: point.x + 14, y: point.y - 4))
        spark.line(to: NSPoint(x: point.x + 11.5, y: point.y - 4.2))
        spark.line(to: NSPoint(x: point.x + 15, y: point.y + 1))
        spark.line(to: NSPoint(x: point.x + 9.5, y: point.y - 5.2))
        spark.line(to: NSPoint(x: point.x + 12, y: point.y - 5.0))
        spark.close()
        spark.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCoupler(from start: NSPoint, to end: NSPoint) {
        trainStyle.coupler.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1
        path.move(to: start)
        path.line(to: end)
        path.stroke()
    }

    private func drawRoofGrooves(in rect: NSRect, spacing: CGFloat = 2.4) {
        trainStyle.groove.setStroke()
        for offset in stride(from: rect.minX + spacing, through: rect.maxX - spacing, by: spacing) {
            let path = NSBezierPath()
            path.lineWidth = 0.45
            path.move(to: NSPoint(x: offset, y: rect.minY + 1.5))
            path.line(to: NSPoint(x: offset, y: rect.maxY - 1.5))
            path.stroke()
        }
    }

    private func drawCornerLight(x: CGFloat, y: CGFloat) {
        trainStyle.headlight.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)).fill()
    }

    private func strokeRounded(_ rect: NSRect, radius: CGFloat, width: CGFloat) {
        trainStyle.outline.setStroke()
        let outline = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        outline.lineWidth = width
        outline.stroke()
    }

    private enum ColumnIcon {
        case timer
        case week
        case none
    }

    private func drawColumnAt(
        icon: ColumnIcon,
        label: String,
        value: String,
        x: CGFloat,
        width: CGFloat = 112,
        labelY: CGFloat,
        valueY: CGFloat,
        valueSize: CGFloat = 24,
        labelColor: NSColor,
        valueColor: NSColor
    ) {
        if icon != .none {
            drawIcon(icon, in: NSRect(x: x, y: labelY + 2, width: 14, height: 14), color: labelColor)
            drawText(label, x: x + 18, y: labelY, width: width - 18, height: 16, font: .systemFont(ofSize: 11, weight: .medium), color: labelColor)
        } else {
            drawText(label, x: x, y: labelY, width: width, height: 16, font: .systemFont(ofSize: 11, weight: .medium), color: labelColor)
        }
        drawText(value, x: x, y: valueY, width: width, height: 28, font: .monospacedDigitSystemFont(ofSize: valueSize, weight: .bold), color: valueColor)
    }

    private func drawIcon(_ icon: ColumnIcon, in rect: NSRect, color: NSColor) {
        switch icon {
        case .timer:
            drawTimerIcon(in: rect, color: color)
        case .week:
            drawWeekIcon(in: rect, color: color)
        case .none:
            return
        }
    }

    private func drawTimerIcon(in rect: NSRect, color: NSColor) {
        color.setStroke()
        color.setFill()
        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2))
        circle.lineWidth = 1.4
        circle.stroke()
        let knob = NSBezierPath(roundedRect: NSRect(x: rect.midX - 2, y: rect.maxY - 2.5, width: 4, height: 2), xRadius: 1, yRadius: 1)
        knob.fill()
        let hand = NSBezierPath()
        hand.lineWidth = 1.3
        hand.move(to: NSPoint(x: rect.midX, y: rect.midY))
        hand.line(to: NSPoint(x: rect.midX, y: rect.midY + 3.2))
        hand.move(to: NSPoint(x: rect.midX, y: rect.midY))
        hand.line(to: NSPoint(x: rect.midX + 2.5, y: rect.midY - 1.4))
        hand.stroke()
    }

    private func drawWeekIcon(in rect: NSRect, color: NSColor) {
        color.setStroke()
        let body = NSBezierPath(roundedRect: rect.insetBy(dx: 1.2, dy: 1.2), xRadius: 2.2, yRadius: 2.2)
        body.lineWidth = 1.2
        body.stroke()
        color.withAlphaComponent(0.32).setFill()
        NSBezierPath(roundedRect: NSRect(x: rect.minX + 1.2, y: rect.maxY - 5, width: rect.width - 2.4, height: 3.4), xRadius: 1.4, yRadius: 1.4).fill()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        ("7" as NSString).draw(in: NSRect(x: rect.minX, y: rect.minY + 1.0, width: rect.width, height: rect.height - 3.5), withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .bold),
            .foregroundColor: color,
            .paragraphStyle: style
        ])
    }

    private func drawVerticalDivider(x: CGFloat, minY: CGFloat, maxY: CGFloat, color: NSColor) {
        color.setStroke()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: x, y: minY))
        path.line(to: NSPoint(x: x, y: maxY))
        path.lineWidth = 1
        path.stroke()
    }

    private func drawResetBlockAt(seconds: Int, timestamp: TimeInterval?, x: CGFloat, topY: CGFloat, color: NSColor) {
        drawText(duration(seconds), x: x, y: topY, width: 116, height: 14, font: .systemFont(ofSize: 10, weight: .regular), color: color)
        let point = resetPoint(timestamp) ?? L10n.shared.t("unknown")
        drawText(point, x: x, y: topY - 14, width: 116, height: 14, font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular), color: color)
    }


    private func percent(_ value: Int?) -> String {
        value.map { "\($0)%" } ?? "?"
    }

    private func quotaValue(_ value: Int?, unlimited: Bool) -> String {
        unlimited ? "∞" : percent(value)
    }

    private func apiAmount(_ value: Double?, unit: String?) -> String {
        guard let value else { return "—" }
        if value < 0 { return L10n.shared.t("unlimited") }
        let absValue = abs(value)
        let decimals = absValue >= 100 ? 1 : (absValue >= 1 ? 2 : 4)
        let number = String(format: "%.\(decimals)f", value)
        switch (unit ?? "").uppercased() {
        case "USD", "$":
            return "$" + number
        case "CNY", "RMB", "¥":
            return "¥" + number
        case "":
            return number
        default:
            return number + " " + (unit ?? "")
        }
    }

    private func compactNumber(_ value: Int64?) -> String {
        guard let value else { return "—" }
        let number = Double(value)
        if value >= 1_000_000_000 { return String(format: "%.1fB", number / 1_000_000_000) }
        if value >= 1_000_000 { return String(format: "%.1fM", number / 1_000_000) }
        if value >= 1_000 { return String(format: "%.1fK", number / 1_000) }
        return "\(value)"
    }

    private func drawText(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        (text as NSString).draw(in: NSRect(x: x, y: y, width: width, height: height), withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ])
    }

    private func duration(_ seconds: Int) -> String {
        L10n.shared.duration(seconds)
    }

    private func timeString(_ date: Date) -> String {
        L10n.shared.timeString(date)
    }

    private func resetTimeSuffix(_ timestamp: TimeInterval?) -> String {
        resetPoint(timestamp).map { " · " + $0 } ?? ""
    }

    private func resetPoint(_ timestamp: TimeInterval?) -> String? {
        L10n.shared.resetPoint(timestamp)
    }
}

final class ThemePanelView: NSView {
    let themeMode: CardThemeMode
    var contextMenuProvider: (() -> NSMenu)?

    init(frame frameRect: NSRect, themeMode: CardThemeMode, contextMenuProvider: (() -> NSMenu)? = nil) {
        self.themeMode = themeMode
        self.contextMenuProvider = contextMenuProvider
        super.init(frame: frameRect)
        wantsLayer = true
        // NSPopover owns the outer rounded shape. A second content mask exposes
        // its differently colored material between the two corner radii.
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        contextMenuProvider?()
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = contextMenuProvider?() {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        super.rightMouseDown(with: event)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let light = themeMode.usesLightTheme(for: effectiveAppearance)
        if light {
            NSColor(calibratedRed: 0.970, green: 0.950, blue: 0.910, alpha: 1.0).setFill()
            bounds.fill()
        } else {
            NSColor(calibratedWhite: 0.07, alpha: 1.0).setFill()
            bounds.fill()
        }
    }
}

final class ResetCreditsBubbleView: NSView {
    private struct LineParts {
        let expirationDate: String
        let expirationTime: String?
    }

    private static let minimumWidth: CGFloat = 104
    private static let maximumWidth: CGFloat = 160
    private static let horizontalTextPadding: CGFloat = 24

    private let summary: CodexUsageSummary
    private let panelLight: Bool
    private let arrowTipX: CGFloat
    private let pointsUp: Bool
    private let arrowHeight: CGFloat = 7

    fileprivate static func preferredWidth(for summary: CodexUsageSummary) -> CGFloat {
        let dateFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let timeFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        let widestLine = lineParts(for: summary)
            .map { line in
                let dateWidth = (line.expirationDate as NSString).size(withAttributes: [.font: dateFont]).width
                let timeWidth = line.expirationTime.map {
                    (("  " + $0) as NSString).size(withAttributes: [.font: timeFont]).width
                } ?? 0
                return ceil(dateWidth + timeWidth)
            }
            .max() ?? 0
        return min(maximumWidth, max(minimumWidth, widestLine + horizontalTextPadding))
    }

    init(frame frameRect: NSRect, summary: CodexUsageSummary, panelLight: Bool, arrowTipX: CGFloat, pointsUp: Bool = false) {
        self.summary = summary
        self.panelLight = panelLight
        self.arrowTipX = arrowTipX
        self.pointsUp = pointsUp
        super.init(frame: frameRect)
        wantsLayer = false
        addDateLines()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let arrowHalfWidth: CGFloat = 7
        let bodyRect = pointsUp
            ? NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - arrowHeight)
            : NSRect(x: 0, y: arrowHeight, width: bounds.width, height: bounds.height - arrowHeight)
        let fill = panelLight ? NSColor(calibratedWhite: 1.0, alpha: 0.96) : NSColor(calibratedWhite: 0.08, alpha: 0.97)
        let stroke = panelLight ? NSColor(calibratedWhite: 0.0, alpha: 0.14) : NSColor.white.withAlphaComponent(0.16)
        let arrowX = max(14, min(bounds.width - 14, arrowTipX))
        let path = NSBezierPath()
        let minX = bodyRect.minX + 0.5
        let maxX = bodyRect.maxX - 0.5
        let minY = bodyRect.minY + 0.5
        let maxY = bodyRect.maxY - 0.5
        let radius: CGFloat = 9
        path.move(to: NSPoint(x: minX + radius, y: minY))
        if !pointsUp {
            path.line(to: NSPoint(x: arrowX - arrowHalfWidth, y: minY))
            path.line(to: NSPoint(x: arrowX, y: 0.5))
            path.line(to: NSPoint(x: arrowX + arrowHalfWidth, y: minY))
        }
        path.line(to: NSPoint(x: maxX - radius, y: minY))
        path.curve(
            to: NSPoint(x: maxX, y: minY + radius),
            controlPoint1: NSPoint(x: maxX - radius * 0.45, y: minY),
            controlPoint2: NSPoint(x: maxX, y: minY + radius * 0.45)
        )
        path.line(to: NSPoint(x: maxX, y: maxY - radius))
        path.curve(
            to: NSPoint(x: maxX - radius, y: maxY),
            controlPoint1: NSPoint(x: maxX, y: maxY - radius * 0.45),
            controlPoint2: NSPoint(x: maxX - radius * 0.45, y: maxY)
        )
        if pointsUp {
            path.line(to: NSPoint(x: arrowX + arrowHalfWidth, y: maxY))
            path.line(to: NSPoint(x: arrowX, y: bounds.height - 0.5))
            path.line(to: NSPoint(x: arrowX - arrowHalfWidth, y: maxY))
        }
        path.line(to: NSPoint(x: minX + radius, y: maxY))
        path.curve(
            to: NSPoint(x: minX, y: maxY - radius),
            controlPoint1: NSPoint(x: minX + radius * 0.45, y: maxY),
            controlPoint2: NSPoint(x: minX, y: maxY - radius * 0.45)
        )
        path.line(to: NSPoint(x: minX, y: minY + radius))
        path.curve(
            to: NSPoint(x: minX + radius, y: minY),
            controlPoint1: NSPoint(x: minX, y: minY + radius * 0.45),
            controlPoint2: NSPoint(x: minX + radius * 0.45, y: minY)
        )
        path.close()
        fill.setFill()
        stroke.setStroke()
        path.fill()
        path.lineWidth = 1
        path.stroke()
    }

    private func addDateLines() {
        let lines = Self.lineParts(for: summary)
        let lineHeight: CGFloat = 15
        let lineGap: CGFloat = 2
        let bodyHeight = bounds.height - arrowHeight
        let totalLineHeight = CGFloat(lines.count) * lineHeight + CGFloat(max(0, lines.count - 1)) * lineGap
        let baseOffset = pointsUp ? 0 : arrowHeight
        let firstLineY = baseOffset + max(0, (bodyHeight - totalLineHeight) / 2)
        for (index, line) in lines.enumerated() {
            let field = NSTextField(labelWithString: "")
            field.frame = NSRect(
                x: 10,
                y: firstLineY + CGFloat(lines.count - 1 - index) * (lineHeight + lineGap),
                width: bounds.width - 20,
                height: lineHeight
            )
            field.attributedStringValue = Self.attributedLine(line, panelLight: panelLight)
            field.alignment = .center
            field.lineBreakMode = .byTruncatingTail
            addSubview(field)
        }
    }

    private static func lineParts(for summary: CodexUsageSummary) -> [LineParts] {
        let credits = summary.resetCredits.isEmpty ? [] : Array(summary.resetCredits.prefix(5))
        guard !credits.isEmpty else {
            return [LineParts(expirationDate: L10n.shared.t("unknown"), expirationTime: nil)]
        }
        return credits.map {
            LineParts(
                expirationDate: dateText($0.expiresAt),
                expirationTime: timeText($0.expiresAt)
            )
        }
    }

    private static func attributedLine(_ line: LineParts, panelLight: Bool) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let dateColor = panelLight
            ? NSColor(calibratedWhite: 0.16, alpha: 0.84)
            : NSColor.white.withAlphaComponent(0.90)
        let timeColor = panelLight
            ? NSColor(calibratedWhite: 0.16, alpha: 0.54)
            : NSColor.white.withAlphaComponent(0.58)
        let result = NSMutableAttributedString(string: line.expirationDate, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: dateColor,
            .paragraphStyle: paragraph
        ])
        if let expirationTime = line.expirationTime {
            result.append(NSAttributedString(string: "  " + expirationTime, attributes: [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: timeColor,
                .paragraphStyle: paragraph
            ]))
        }
        return result
    }

    private static func dateText(_ date: Date?) -> String {
        formatted(date, format: "M.d")
    }

    private static func timeText(_ date: Date?) -> String? {
        guard let date else { return nil }
        return formatted(date, format: "HH:mm")
    }

    private static func formatted(_ date: Date?, format: String) -> String {
        guard let date else { return L10n.shared.t("unknown") }
        let formatter = DateFormatter()
        formatter.locale = L10n.shared.locale
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

final class ResetCreditsDismissOverlayView: NSButton {
    var passthroughRects: [NSRect]
    private let onDismiss: () -> Void
    private var didDismiss = false

    init(frame frameRect: NSRect, passthroughRects: [NSRect], onDismiss: @escaping () -> Void) {
        self.passthroughRects = passthroughRects
        self.onDismiss = onDismiss
        super.init(frame: frameRect)
        title = ""
        target = self
        action = #selector(performDismiss(_:))
        isBordered = false
        isTransparent = true
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        if passthroughRects.contains(where: { $0.insetBy(dx: -4, dy: -4).contains(point) }) {
            return nil
        }
        return self
    }

    @objc private func performDismiss(_ sender: Any?) {
        dismissOnce()
    }

    override func mouseDown(with event: NSEvent) {
        dismissOnce()
    }

    override func rightMouseDown(with event: NSEvent) {
        dismissOnce()
    }

    override func otherMouseDown(with event: NSEvent) {
        dismissOnce()
    }

    private func dismissOnce() {
        guard !didDismiss else { return }
        didDismiss = true
        onDismiss()
    }
}

final class CodexPanelViewController: NSViewController {
    private static let bottomInset: CGFloat = 12
    private static let cardGap: CGFloat = 4
    private static var verticalChrome: CGFloat { bottomInset + cardGap }

    private weak var cardView: UsageCardView?
    private var modelActivityView: ModelActivityView?
    private weak var resetCreditsBubble: ResetCreditsBubbleView?
    private weak var resetCreditsOverlay: ResetCreditsDismissOverlayView?
    private let bubbleSummary: CodexUsageSummary?
    private let maxVisibleRowsOverride: Int?

    static func defaultMaxVisibleRows(cardHeight: CGFloat, screenVisibleHeight: CGFloat? = NSScreen.main?.visibleFrame.height) -> Int {
        let usableScreen = (screenVisibleHeight ?? 920) - 60
        let maxList = max(ModelActivityView.rowStride * 2, usableScreen - verticalChrome - cardHeight - ModelActivityView.chromeHeight)
        return max(2, min(15, Int(floor(maxList / ModelActivityView.rowStride))))
    }

    static func preferredHeight(
        for antigravity: AntigravityQuotaSnapshot?,
        modelActivity: ModelActivitySnapshot = ModelActivitySnapshot(),
        maxVisibleRows: Int? = nil
    ) -> CGFloat {
        let cardHeight = UsageCardView.preferredHeight(for: antigravity)
        let resolvedMaxRows = maxVisibleRows ?? defaultMaxVisibleRows(cardHeight: cardHeight)
        let activityHeight = ModelActivityView.preferredHeight(forRowCount: modelActivity.rows.count, maxVisibleRows: resolvedMaxRows)
        return verticalChrome + activityHeight + cardHeight
    }

    init(
        summary: CodexUsageSummary?,
        errorText: String?,
        target: AnyObject,
        resetCreditsAction: Selector,
        trainStyleIndex: Int,
        trainStartTime: TimeInterval,
        themeMode: CardThemeMode,
        trainSegmentMask: Int,
        showResetCreditsDetail: Bool,
        dismissResetCredits: @escaping () -> Void,
        trainClickAction: @escaping () -> Void,
        contextMenuProvider: (() -> NSMenu)? = nil,
        modelActivity: ModelActivitySnapshot = ModelActivitySnapshot(),
        antigravity: AntigravityQuotaSnapshot? = nil,
        maxVisibleRows: Int? = nil
    ) {
        self.bubbleSummary = summary
        self.maxVisibleRowsOverride = maxVisibleRows
        super.init(nibName: nil, bundle: nil)
        let cardHeight = UsageCardView.preferredHeight(for: antigravity)
        let resolvedMaxRows = maxVisibleRows ?? Self.defaultMaxVisibleRows(cardHeight: cardHeight)
        let activityHeight = ModelActivityView.preferredHeight(forRowCount: modelActivity.rows.count, maxVisibleRows: resolvedMaxRows)
        let panelHeight = Self.verticalChrome + activityHeight + cardHeight
        let root = ThemePanelView(
            frame: NSRect(x: 0, y: 0, width: 410, height: panelHeight),
            themeMode: themeMode,
            contextMenuProvider: contextMenuProvider
        )
        root.appearance = panelAppearance(for: themeMode)
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor
        let panelLight = themeMode.usesLightTheme(for: root.effectiveAppearance)
        let primaryTextColor = panelLight ? NSColor(calibratedRed: 0.16, green: 0.15, blue: 0.13, alpha: 0.86) : NSColor.labelColor
        let secondaryTextColor = panelLight ? NSColor(calibratedRed: 0.22, green: 0.20, blue: 0.18, alpha: 0.62) : NSColor.secondaryLabelColor

        let card = UsageCardView(
            summary: summary,
            errorText: errorText,
            antigravity: antigravity,
            resetCreditsTarget: (summary?.resetCreditsAvailable ?? 0) > 0 ? target : nil,
            resetCreditsAction: resetCreditsAction,
            trainStyleIndex: trainStyleIndex,
            trainStartTime: trainStartTime,
            themeMode: themeMode,
            trainSegmentMask: trainSegmentMask,
            onTrainClick: trainClickAction
        )
        card.frame = NSRect(x: 0, y: Self.verticalChrome + activityHeight, width: 410, height: cardHeight)
        root.addSubview(card)
        cardView = card

        let activity = ModelActivityView(
            frame: NSRect(x: 22, y: Self.bottomInset, width: 366, height: activityHeight),
            primary: primaryTextColor,
            secondary: secondaryTextColor,
            light: panelLight,
            maxVisibleRows: resolvedMaxRows
        )
        activity.update(modelActivity, maxVisibleRows: resolvedMaxRows)
        root.addSubview(activity)
        modelActivityView = activity

        if showResetCreditsDetail,
           let summary,
           (summary.resetCreditsAvailable ?? 0) > 0 {
            addResetCreditsBubble(root, card: card, summary: summary, panelLight: panelLight, dismiss: dismissResetCredits)
        }

        self.view = root
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateTrainPresentation(styleIndex: Int, segmentMask: Int) {
        cardView?.updateTrainPresentation(styleIndex: styleIndex, segmentMask: segmentMask)
    }

    @discardableResult
    func updateModelActivity(_ snapshot: ModelActivitySnapshot) -> CGFloat {
        let cardHeight = cardView?.frame.height ?? 160
        let resolvedMaxRows = maxVisibleRowsOverride ?? Self.defaultMaxVisibleRows(cardHeight: cardHeight)
        let activityHeight = ModelActivityView.preferredHeight(forRowCount: snapshot.rows.count, maxVisibleRows: resolvedMaxRows)
        let panelHeight = Self.verticalChrome + activityHeight + cardHeight
        if abs(view.frame.height - panelHeight) > 0.5 {
            view.frame.size.height = panelHeight
            modelActivityView?.frame = NSRect(x: 22, y: Self.bottomInset, width: 366, height: activityHeight)
            cardView?.frame = NSRect(x: 0, y: Self.verticalChrome + activityHeight, width: 410, height: cardHeight)
            repositionResetCreditsBubble()
        }
        modelActivityView?.update(snapshot, maxVisibleRows: resolvedMaxRows)
        return panelHeight
    }

    func updateAntigravity(_ snapshot: AntigravityQuotaSnapshot?) -> Bool {
        guard let cardView else { return false }
        let wantedHeight = UsageCardView.preferredHeight(for: snapshot)
        guard abs(cardView.frame.height - wantedHeight) < 0.5 else { return false }
        cardView.updateAntigravity(snapshot)
        return true
    }

    private func panelAppearance(for mode: CardThemeMode) -> NSAppearance? {
        switch mode {
        case .system:
            return nil
        case .light:
            return NSAppearance(named: .aqua)
        case .dark:
            return NSAppearance(named: .darkAqua)
        }
    }

    private static func resetBubbleGeometry(in root: NSView, card: UsageCardView, summary: CodexUsageSummary) -> (triggerFrame: NSRect, bubbleFrame: NSRect, arrowTipX: CGFloat, pointsUp: Bool) {
        let lineCount = max(1, min(5, summary.resetCredits.count))
        let triggerFrame = card.convert(card.resetTriggerFrame, to: root)
        let bubbleWidth = ResetCreditsBubbleView.preferredWidth(for: summary)
        let bubbleHeight = 15 + CGFloat(lineCount * 17)
        let bubbleX = max(12, min(root.bounds.width - bubbleWidth - 12, triggerFrame.maxX - bubbleWidth))
        let fitsAbove = triggerFrame.maxY + 1 + bubbleHeight <= root.bounds.height - 6
        let bubbleY = fitsAbove ? (triggerFrame.maxY + 1) : (triggerFrame.minY - bubbleHeight + 2)
        let bubbleFrame = NSRect(x: bubbleX, y: bubbleY, width: bubbleWidth, height: bubbleHeight)
        let triggerTextCenterX = triggerFrame.maxX - 20
        return (triggerFrame, bubbleFrame, triggerTextCenterX - bubbleFrame.minX, !fitsAbove)
    }

    private func repositionResetCreditsBubble() {
        guard let card = cardView,
              let summary = bubbleSummary,
              let bubble = resetCreditsBubble else { return }
        let geom = Self.resetBubbleGeometry(in: view, card: card, summary: summary)
        bubble.frame = geom.bubbleFrame
        if let overlay = resetCreditsOverlay {
            overlay.frame = view.bounds
            overlay.passthroughRects = [geom.triggerFrame, geom.bubbleFrame]
        }
    }

    private func addResetCreditsBubble(_ root: NSView, card: UsageCardView, summary: CodexUsageSummary, panelLight: Bool, dismiss: @escaping () -> Void) {
        let geom = Self.resetBubbleGeometry(in: root, card: card, summary: summary)
        let bubble = ResetCreditsBubbleView(
            frame: geom.bubbleFrame,
            summary: summary,
            panelLight: panelLight,
            arrowTipX: geom.arrowTipX,
            pointsUp: geom.pointsUp
        )
        bubble.alphaValue = 0
        var overlay: ResetCreditsDismissOverlayView?
        var isDismissing = false
        overlay = ResetCreditsDismissOverlayView(frame: root.bounds, passthroughRects: [geom.triggerFrame, geom.bubbleFrame]) {
            guard !isDismissing else { return }
            isDismissing = true
            dismiss()
            overlay?.isHidden = true
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                bubble.animator().alphaValue = 0
            }
        }
        if let overlay {
            root.addSubview(overlay)
            resetCreditsOverlay = overlay
        }
        root.addSubview(bubble)
        resetCreditsBubble = bubble
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.10
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bubble.animator().alphaValue = 1
        }
    }
}

struct StatusBarElements: OptionSet, Equatable, Sendable {
    let rawValue: Int

    static let codexQuota  = StatusBarElements(rawValue: 1 << 0)
    static let geminiQuota = StatusBarElements(rawValue: 1 << 1)
    static let claudeQuota = StatusBarElements(rawValue: 1 << 2)
    static let taskLights  = StatusBarElements(rawValue: 1 << 3)
    static let modelTPS    = StatusBarElements(rawValue: 1 << 4)

    static let all: StatusBarElements = [.codexQuota, .geminiQuota, .claudeQuota, .taskLights, .modelTPS]
}

@preconcurrency @MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, @unchecked Sendable {
    fileprivate struct TaskLightState: Equatable {
        let hasUnread: Bool
        let hasRunning: Bool

        static let idle = TaskLightState(hasUnread: false, hasRunning: false)

        static func from(_ raw: String?) -> TaskLightState {
            let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            if ["idle", "none", "empty", "green"].contains(value) {
                return .idle
            }
            let hasUnread = ["unread", "done", "completed", "complete", "finished", "red"].contains { value.contains($0) }
            let hasRunning = ["running", "busy", "in_progress", "in-progress", "yellow"].contains { value.contains($0) }
            if hasUnread || hasRunning {
                return TaskLightState(hasUnread: hasUnread, hasRunning: hasRunning)
            }
            return .idle
        }

        var rawValue: String {
            var parts: [String] = []
            if hasUnread { parts.append("unread") }
            if hasRunning { parts.append("running") }
            return parts.isEmpty ? "idle" : parts.joined(separator: "+")
        }
    }

    private static let trainStyleIndexKey = "CodexBalance.trainStyleIndex"
    private static let trainSegmentMaskKey = "CodexBalance.trainSegmentMask"
    private static let lastTrainSegmentMaskKey = "CodexBalance.lastNonzeroTrainSegmentMask"
    private static let legacyTrainSegmentCountKey = "CodexBalance.trainSegmentCount"
    fileprivate static let statusBarElementsKey = "CodexBalance.statusBarElements"

    fileprivate static func normalizedStatusBarElements(_ raw: Int) -> StatusBarElements {
        let clean = StatusBarElements(rawValue: raw & StatusBarElements.all.rawValue)
        return clean.isEmpty ? .all : clean
    }

    fileprivate static func storedStatusBarElements() -> StatusBarElements {
        guard UserDefaults.standard.object(forKey: statusBarElementsKey) != nil else { return .all }
        return normalizedStatusBarElements(UserDefaults.standard.integer(forKey: statusBarElementsKey))
    }

    private static func storedTrainStyleIndex() -> Int {
        let value = UserDefaults.standard.integer(forKey: trainStyleIndexKey)
        guard value >= 0 else { return 0 }
        return value % UsageCardView.styleCount
    }

    private static var allTrainSegmentMask: Int {
        (1 << UsageCardView.maximumTrainSegmentCount) - 1
    }

    private static func normalizedTrainSegmentMask(_ mask: Int) -> Int {
        mask & allTrainSegmentMask
    }

    private static func storedTrainSegmentMask() -> Int {
        guard UserDefaults.standard.object(forKey: trainSegmentMaskKey) != nil else {
            if UserDefaults.standard.object(forKey: legacyTrainSegmentCountKey) != nil {
                let count = max(0, min(UsageCardView.maximumTrainSegmentCount, UserDefaults.standard.integer(forKey: legacyTrainSegmentCountKey)))
                return count == 0 ? 0 : (1 << count) - 1
            }
            return 0
        }
        return normalizedTrainSegmentMask(UserDefaults.standard.integer(forKey: trainSegmentMaskKey))
    }

    private static func storedLastNonzeroTrainSegmentMask() -> Int {
        let current = storedTrainSegmentMask()
        if current != 0 { return current }
        let stored = normalizedTrainSegmentMask(UserDefaults.standard.integer(forKey: lastTrainSegmentMaskKey))
        return stored == 0 ? allTrainSegmentMask : stored
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let fetcher = CodexUsageFetcher()
    private let antigravityFetcher = AntigravityUsageFetcher()
    private var timer: Timer?
    private var taskLightTimer: Timer?
    private var modelActivity = ModelActivitySnapshot()
    private var displayedTPSReadout = (text: "", live: false)
    private var heldTPS: (value: Double, scopes: Set<UUID>, expiry: DispatchWorkItem)?
    private var activityMonitor: ModelActivityMonitor?
    private var outsideClickMonitor: Any?
    private var lastSummary: CodexUsageSummary?
    private var lastAntigravity: AntigravityQuotaSnapshot?
    private var antigravityRefreshInFlight = false
    private var lastError: String?
    private var taskLightState: TaskLightState = .idle
    private var trainStyleIndex = AppDelegate.storedTrainStyleIndex()
    private var trainSegmentMask = AppDelegate.storedTrainSegmentMask()
    private var lastNonzeroTrainSegmentMask = AppDelegate.storedLastNonzeroTrainSegmentMask()
    private var statusBarElements = AppDelegate.storedStatusBarElements()
    private var cardThemeMode = CardThemeMode.stored
    private var resetCreditsDetailVisible = false
    private let trainStartTime = Date.timeIntervalSinceReferenceDate
    private let taskStatusFile = AppDelegate.defaultTaskStatusFile()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        taskLightState = readManualTaskLightState(requireOverride: true) ?? .idle
        updateStatusButton(title: "5h … / 7d …")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(handleStatusItemClick(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .applicationDefined
        popover.delegate = self
        updatePopoverContent()
        antigravityFetcher.fetch(cachedOnly: true) { [weak self] cached in
            guard let cached else { return }
            DispatchQueue.main.async {
                guard let self, self.lastAntigravity == nil else { return }
                self.lastAntigravity = cached
                self.refreshStatusItemTitle()
                if self.popover.isShown {
                    self.updatePopoverContent()
                }
            }
        }
        let monitor = ModelActivityMonitor(
            home: Self.defaultCodexHome(),
            antigravityHome: Self.defaultAntigravityHome()
        ) { [weak self] snapshot in
            self?.updateModelActivity(snapshot)
        }
        activityMonitor = monitor
        monitor.start()
        refresh(nil)
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let delegate = self else { return }
            Task { @MainActor in
                delegate.refresh(nil)
            }
        }
        taskLightTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let delegate = self else { return }
            Task { @MainActor in
                delegate.refreshActivityStatus()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        activityMonitor?.stop()
    }

    @objc private func refresh(_ sender: Any?) {
        refreshData(forceAntigravity: false)
    }

    private func refreshData(forceAntigravity: Bool) {
        refreshStatusItemTitle()
        refreshAntigravity(force: forceAntigravity)
        fetcher.fetch { [weak self] result in
            guard let delegate = self else { return }
            DispatchQueue.main.async { [delegate] in
                switch result {
                case .success(let summary):
                    delegate.lastSummary = summary
                    delegate.lastError = nil
                    delegate.updateStatusButton(summary: summary)
                case .failure(let error):
                    delegate.lastError = error.description
                    delegate.refreshStatusItemTitle()
                }
                if delegate.popover.isShown == true {
                    delegate.updatePopoverContent()
                }
            }
        }
    }

    private func refreshAntigravity(force: Bool) {
        if antigravityRefreshInFlight && !force { return }
        antigravityRefreshInFlight = true
        antigravityFetcher.fetch(cachedOnly: false, force: force) { [weak self] snapshot in
            DispatchQueue.main.async {
                guard let self else { return }
                self.antigravityRefreshInFlight = false
                guard snapshot != self.lastAntigravity else { return }
                if let snapshot {
                    self.lastAntigravity = snapshot
                    self.refreshStatusItemTitle()
                    if self.popover.isShown {
                        if let panel = self.popover.contentViewController as? CodexPanelViewController,
                           panel.updateAntigravity(snapshot) {
                            return
                        } else {
                            self.updatePopoverContent()
                        }
                    }
                } else if self.lastAntigravity != nil {
                    self.antigravityFetcher.fetch(cachedOnly: true) { [weak self] cached in
                        DispatchQueue.main.async {
                            guard let self, cached == nil, self.lastAntigravity != nil else { return }
                            self.lastAntigravity = nil
                            self.refreshStatusItemTitle()
                            if self.popover.isShown {
                                self.updatePopoverContent()
                            }
                        }
                    }
                }
            }
        }
    }

    private func refreshStatusItemTitle() {
        if let summary = lastSummary {
            updateStatusButton(summary: summary)
        } else {
            updateStatusButton(title: lastError == nil ? "5h … / 7d …" : "5h ? / 7d ?")
        }
    }


    @objc private func handleStatusItemClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || event?.type == .rightMouseDown
            || (event?.modifierFlags.contains(.control) == true)
        if isRightClick {
            showStatusItemContextMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func showStatusItemContextMenu() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            closePopover(nil)
        }
        let menu = buildContextMenu()
        let y = button.isFlipped ? button.bounds.maxY + 2 : -2
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: button)
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            closePopover(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        closeResetCreditsPopover()
        updatePopoverContent()
        refresh(nil)
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        installOutsideClickMonitor()
    }

    private func closePopover(_ sender: Any?) {
        closeResetCreditsPopover()
        popover.performClose(sender)
        removeOutsideClickMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        if notification.object as? NSPopover === popover {
            closeResetCreditsPopover()
            removeOutsideClickMonitor()
        }
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.popover.isShown else { return }
                self.closePopover(nil)
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }

    private func updatePopoverContent() {
        popover.contentViewController = CodexPanelViewController(
            summary: lastSummary,
            errorText: lastError,
            target: self,
            resetCreditsAction: #selector(showResetCreditsFromPopover(_:)),
            trainStyleIndex: trainStyleIndex,
            trainStartTime: trainStartTime,
            themeMode: cardThemeMode,
            trainSegmentMask: trainSegmentMask,
            showResetCreditsDetail: resetCreditsDetailVisible,
            dismissResetCredits: { [weak self] in
                self?.resetCreditsDetailVisible = false
            },
            trainClickAction: { [weak self] in
                self?.cycleTrainStyle()
            },
            contextMenuProvider: { [weak self] in
                self?.buildContextMenu() ?? NSMenu()
            },
            modelActivity: modelActivity,
            antigravity: lastAntigravity
        )
        popover.contentSize = NSSize(
            width: 410,
            height: CodexPanelViewController.preferredHeight(for: lastAntigravity, modelActivity: modelActivity)
        )
    }

    fileprivate func buildContextMenu() -> NSMenu {
        let l = L10n.shared
        let isChinese = l.effectiveCode.hasPrefix("zh")
        let menu = NSMenu()
        menu.autoenablesItems = false

        let refreshItem = NSMenuItem(title: l.t("refresh"), action: #selector(refreshFromPopover(_:)), keyEquivalent: "")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let usageItem = NSMenuItem(title: l.t("usagePage"), action: #selector(openUsagePageFromPopover(_:)), keyEquivalent: "")
        usageItem.target = self
        menu.addItem(usageItem)

        menu.addItem(.separator())

        let barTitle = isChinese ? "状态栏展示" : "Menu Bar"
        let barMenu = NSMenu(title: barTitle)
        barMenu.autoenablesItems = false
        let barQuotaItems: [(String, StatusBarElements)] = [
            (isChinese ? "Codex 额度" : "Codex Quota", .codexQuota),
            (isChinese ? "Gemini 额度" : "Gemini Quota", .geminiQuota),
            (isChinese ? "Claude/GPT 额度" : "Claude/GPT Quota", .claudeQuota)
        ]
        for (title, element) in barQuotaItems {
            let item = NSMenuItem(title: title, action: #selector(toggleStatusBarElementFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = element.rawValue
            item.state = statusBarElements.contains(element) ? .on : .off
            barMenu.addItem(item)
        }
        barMenu.addItem(.separator())
        let barActivityItems: [(String, StatusBarElements)] = [
            (isChinese ? "任务状态灯" : "Task Lights", .taskLights),
            (isChinese ? "实时 TPS" : "Live TPS", .modelTPS)
        ]
        for (title, element) in barActivityItems {
            let item = NSMenuItem(title: title, action: #selector(toggleStatusBarElementFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = element.rawValue
            item.state = statusBarElements.contains(element) ? .on : .off
            barMenu.addItem(item)
        }
        let barRoot = NSMenuItem(title: barTitle, action: nil, keyEquivalent: "")
        barRoot.submenu = barMenu
        menu.addItem(barRoot)

        let themeMenu = NSMenu(title: isChinese ? "外观" : "Theme")
        themeMenu.autoenablesItems = false
        for mode in [CardThemeMode.system, .light, .dark] {
            let item = NSMenuItem(title: mode.buttonTitle(), action: #selector(selectThemeFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == cardThemeMode) ? .on : .off
            themeMenu.addItem(item)
        }
        let themeRoot = NSMenuItem(title: isChinese ? "外观" : "Theme", action: nil, keyEquivalent: "")
        themeRoot.submenu = themeMenu
        menu.addItem(themeRoot)

        let langMenu = NSMenu(title: l.t("language"))
        langMenu.autoenablesItems = false
        for option in l.languageMenuOptions() {
            let item = NSMenuItem(title: l.displayLanguageTitle(option), action: #selector(selectLanguageFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.code
            item.state = (option.code == l.selectedOptionCode) ? .on : .off
            langMenu.addItem(item)
        }
        let langRoot = NSMenuItem(title: l.t("language"), action: nil, keyEquivalent: "")
        langRoot.submenu = langMenu
        menu.addItem(langRoot)

        let animMenu = NSMenu(title: isChinese ? "动画" : "Animation")
        animMenu.autoenablesItems = false
        let animEnabled = trainSegmentMask != 0
        let toggleAnim = NSMenuItem(
            title: isChinese ? "展示动画" : "Show animation",
            action: #selector(toggleAnimationFromMenu(_:)),
            keyEquivalent: ""
        )
        toggleAnim.target = self
        toggleAnim.state = animEnabled ? .on : .off
        animMenu.addItem(toggleAnim)
        animMenu.addItem(.separator())

        let styleNames = isChinese
            ? ["星际列车", "奇幻列车", "工具列车", "元素列车", "飞剑"]
            : ["Space Train", "RPG Train", "Tool Train", "Elemental Train", "Flying Sword"]
        for (index, name) in styleNames.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(selectAnimationStyleFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = (animEnabled && index == (trainStyleIndex % UsageCardView.styleCount)) ? .on : .off
            animMenu.addItem(item)
        }
        animMenu.addItem(.separator())

        for index in 0..<UsageCardView.maximumTrainSegmentCount {
            let item = NSMenuItem(
                title: isChinese ? "展示段 \(index + 1)" : "Segment \(index + 1)",
                action: #selector(toggleAnimationSegmentFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = index
            item.state = (trainSegmentMask & (1 << index)) != 0 ? .on : .off
            item.isEnabled = animEnabled
            animMenu.addItem(item)
        }
        let animRoot = NSMenuItem(title: isChinese ? "动画" : "Animation", action: nil, keyEquivalent: "")
        animRoot.submenu = animMenu
        menu.addItem(animRoot)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: l.t("quit"), action: #selector(quit), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc fileprivate func toggleStatusBarElementFromMenu(_ sender: NSMenuItem) {
        let bit = StatusBarElements(rawValue: sender.tag & StatusBarElements.all.rawValue)
        guard !bit.isEmpty else { return }
        let next = statusBarElements.symmetricDifference(bit)
        guard !next.isEmpty else {
            NSSound.beep()
            return
        }
        statusBarElements = next
        UserDefaults.standard.set(statusBarElements.rawValue, forKey: Self.statusBarElementsKey)
        refreshStatusItemTitle()
    }

    @objc private func toggleAnimationFromMenu(_ sender: NSMenuItem) {
        setAnimationEnabled(trainSegmentMask == 0)
    }

    @objc private func selectAnimationStyleFromMenu(_ sender: NSMenuItem) {
        if trainSegmentMask == 0 {
            setAnimationEnabled(true)
        }
        setAnimationStyle(sender.tag)
    }

    @objc private func toggleAnimationSegmentFromMenu(_ sender: NSMenuItem) {
        toggleAnimationSegment(sender.tag)
    }

    private func setAnimationEnabled(_ enabled: Bool) {
        if enabled {
            guard trainSegmentMask == 0 else { return }
            trainSegmentMask = lastNonzeroTrainSegmentMask == 0 ? Self.allTrainSegmentMask : lastNonzeroTrainSegmentMask
        } else {
            guard trainSegmentMask != 0 else { return }
            lastNonzeroTrainSegmentMask = trainSegmentMask
            UserDefaults.standard.set(lastNonzeroTrainSegmentMask, forKey: Self.lastTrainSegmentMaskKey)
            trainSegmentMask = 0
        }
        UserDefaults.standard.set(trainSegmentMask, forKey: Self.trainSegmentMaskKey)
        refreshVisibleTrainPresentation()
    }

    private func setAnimationStyle(_ index: Int) {
        guard index >= 0, index < UsageCardView.styleCount, index != trainStyleIndex else { return }
        trainStyleIndex = index
        UserDefaults.standard.set(trainStyleIndex, forKey: Self.trainStyleIndexKey)
        refreshVisibleTrainPresentation()
    }

    private func toggleAnimationSegment(_ index: Int) {
        guard trainSegmentMask != 0,
              index >= 0,
              index < UsageCardView.maximumTrainSegmentCount else { return }
        let nextMask = Self.normalizedTrainSegmentMask(trainSegmentMask ^ (1 << index))
        guard nextMask != 0 else {
            NSSound.beep()
            return
        }
        trainSegmentMask = nextMask
        lastNonzeroTrainSegmentMask = nextMask
        UserDefaults.standard.set(trainSegmentMask, forKey: Self.trainSegmentMaskKey)
        UserDefaults.standard.set(lastNonzeroTrainSegmentMask, forKey: Self.lastTrainSegmentMaskKey)
        refreshVisibleTrainPresentation()
    }

    private func refreshVisibleTrainPresentation() {
        (popover.contentViewController as? CodexPanelViewController)?.updateTrainPresentation(
            styleIndex: trainStyleIndex,
            segmentMask: trainSegmentMask
        )
    }

    private func closeResetCreditsPopover() {
        resetCreditsDetailVisible = false
    }

    private func cycleTrainStyle() {
        closeResetCreditsPopover()
        trainStyleIndex = (trainStyleIndex + 1) % UsageCardView.styleCount
        UserDefaults.standard.set(trainStyleIndex, forKey: Self.trainStyleIndexKey)
        updatePopoverContent()
    }

    @objc private func selectThemeFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = CardThemeMode(rawValue: raw) else { return }
        closeResetCreditsPopover()
        cardThemeMode = mode
        cardThemeMode.save()
        if popover.isShown {
            updatePopoverContent()
        }
    }

    @objc private func refreshFromPopover(_ sender: Any?) {
        closeResetCreditsPopover()
        refreshData(forceAntigravity: true)
    }

    @objc private func openUsagePageFromPopover(_ sender: Any?) {
        closeResetCreditsPopover()
        openUsagePage()
    }

    @objc private func showResetCreditsFromPopover(_ sender: Any?) {
        guard let summary = lastSummary,
              (summary.resetCreditsAvailable ?? 0) > 0 else { return }
        resetCreditsDetailVisible = true
        updatePopoverContent()
    }

    @objc private func selectLanguageFromMenu(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        closeResetCreditsPopover()
        L10n.shared.setSelectedCode(code)
        refreshStatusItemTitle()
        if popover.isShown {
            updatePopoverContent()
        }
    }

    private func updateStatusButton(title: String) {
        guard let button = statusItem.button else { return }
        button.image = nil
        button.attributedTitle = statusAttributedTitle(from: title)
        displayedTPSReadout = menuTPSReadout
    }

    private func updateStatusButton(summary: CodexUsageSummary) {
        guard let button = statusItem.button else { return }
        button.image = nil
        button.attributedTitle = summary.isAPIAccount ? apiStatusAttributedTitle(summary) : statusAttributedTitle(from: summary.title)
        displayedTPSReadout = menuTPSReadout
    }

    fileprivate func readmeSampleStatusButton(
        for summary: CodexUsageSummary,
        activity: ModelActivitySnapshot,
        antigravity: AntigravityQuotaSnapshot? = nil,
        elements: StatusBarElements = .all
    ) -> NSStatusBarButton? {
        statusBarElements = elements
        lastSummary = summary
        lastAntigravity = antigravity
        lastError = nil
        updateModelActivity(activity)
        taskLightState = TaskLightState(hasUnread: activity.hasUnread, hasRunning: activity.hasRunning)
        updateStatusButton(summary: summary)
        return statusItem.button
    }

    fileprivate func removeReadmeSampleStatusItem() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private var statusQuotaWarningColor: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(calibratedRed: 1.00, green: 0.45, blue: 0.36, alpha: 1)
                : NSColor(calibratedRed: 0.78, green: 0.16, blue: 0.12, alpha: 1)
        }
    }

    private func appendAntigravityStatusSegments(
        _ segments: [AntigravityStatusSegment],
        leadingSeparator: String,
        font: NSFont,
        to result: NSMutableAttributedString
    ) {
        guard !segments.isEmpty else { return }
        let normalAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let sepAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.secondaryLabelColor]
        let warnAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: statusQuotaWarningColor]
        if !leadingSeparator.isEmpty {
            result.append(NSAttributedString(string: leadingSeparator, attributes: sepAttrs))
        }
        for (idx, seg) in segments.enumerated() {
            if idx > 0 {
                result.append(NSAttributedString(string: "/", attributes: sepAttrs))
            }
            result.append(NSAttributedString(string: seg.text, attributes: seg.isExhausted ? warnAttrs : normalAttrs))
        }
    }

    private func visibleAntigravityStatusSegments() -> [AntigravityStatusSegment] {
        (lastAntigravity?.statusBarSegments ?? []).filter { seg in
            switch seg.kind {
            case .gemini: return statusBarElements.contains(.geminiQuota)
            case .claude, .other: return statusBarElements.contains(.claudeQuota)
            }
        }
    }

    private func statusAttributedTitle(from title: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let bodyFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let codexDepleted: Bool = {
            guard let s = lastSummary, !s.isAPIAccount else { return false }
            let fiveZero = !s.primaryUnlimited && s.primaryRemaining == 0
            let weekZero = s.secondaryRemaining == 0
            return !s.allowed || s.limitReached || fiveZero || weekZero
        }()
        let codexAttrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: codexDepleted ? statusQuotaWarningColor : NSColor.labelColor
        ]
        let showCodex = statusBarElements.contains(.codexQuota)
        let showAG = statusBarElements.contains(.geminiQuota) || statusBarElements.contains(.claudeQuota)
        let agSegments = visibleAntigravityStatusSegments()

        if showCodex {
            appendSymbol("week", to: result)
            let codexWeekly = weeklyStatusValue(from: title)
            if !agSegments.isEmpty, lastSummary == nil, codexWeekly == "?" {
                result.append(NSAttributedString(string: " ", attributes: [.font: bodyFont, .foregroundColor: NSColor.labelColor]))
                appendAntigravityStatusSegments(agSegments, leadingSeparator: "", font: bodyFont, to: result)
            } else {
                result.append(NSAttributedString(string: " \(codexWeekly)", attributes: codexAttrs))
                appendAntigravityStatusSegments(agSegments, leadingSeparator: " · ", font: bodyFont, to: result)
            }
        } else if showAG {
            appendSymbol("week", to: result)
            if !agSegments.isEmpty {
                result.append(NSAttributedString(string: " ", attributes: [.font: bodyFont, .foregroundColor: NSColor.labelColor]))
                appendAntigravityStatusSegments(agSegments, leadingSeparator: "", font: bodyFont, to: result)
            } else {
                let placeholder = (lastAntigravity == nil && antigravityRefreshInFlight) ? "…" : "—"
                result.append(NSAttributedString(string: " \(placeholder)", attributes: [.font: bodyFont, .foregroundColor: NSColor.secondaryLabelColor]))
            }
        }
        if statusBarElements.contains(.taskLights) {
            appendTaskLight(to: result)
        }
        if statusBarElements.contains(.modelTPS) {
            appendModelTPS(to: result)
        }
        return result
    }

    private func apiStatusAttributedTitle(_ summary: CodexUsageSummary) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let bodyFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: NSColor.labelColor]
        let showCodex = statusBarElements.contains(.codexQuota)
        let showAG = statusBarElements.contains(.geminiQuota) || statusBarElements.contains(.claudeQuota)
        let agSegments = visibleAntigravityStatusSegments()

        if showCodex {
            let api = summary.apiUsage
            appendSymbol("money", to: result)
            let base = " \(apiAmount(api?.displayRemaining, unit: api?.unit)) / T \(compactNumber(api?.todayTokens ?? api?.totalTokens))"
            result.append(NSAttributedString(string: base, attributes: attrs))
            appendAntigravityStatusSegments(agSegments, leadingSeparator: " · ", font: bodyFont, to: result)
        } else if showAG {
            appendSymbol("week", to: result)
            if !agSegments.isEmpty {
                result.append(NSAttributedString(string: " ", attributes: attrs))
                appendAntigravityStatusSegments(agSegments, leadingSeparator: "", font: bodyFont, to: result)
            } else {
                let placeholder = (lastAntigravity == nil && antigravityRefreshInFlight) ? "…" : "—"
                result.append(NSAttributedString(string: " \(placeholder)", attributes: [.font: bodyFont, .foregroundColor: NSColor.secondaryLabelColor]))
            }
        }
        if statusBarElements.contains(.taskLights) {
            appendTaskLight(to: result)
        }
        if statusBarElements.contains(.modelTPS) {
            appendModelTPS(to: result)
        }
        return result
    }

    private var menuTPSReadout: (text: String, live: Bool) {
        let value = modelActivity.overallTPS ?? heldTPS?.value
        return ((value.map { String(format: "%.0f", $0) } ?? "—") + " TPS", modelActivity.overallTPS != nil)
    }

    private func appendModelTPS(to result: NSMutableAttributedString) {
        let readout = menuTPSReadout.text
        let digits = readout.count - " TPS".count
        let numberFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .bold)
        let numberColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(calibratedRed: 0.82, green: 0.67, blue: 1.0, alpha: 1)
                : NSColor(calibratedRed: 0.50, green: 0.26, blue: 0.67, alpha: 1)
        }
        let prefix = result.length > 0 ? " " : ""
        result.append(NSAttributedString(string: prefix + readout, attributes: [
            .font: numberFont,
            .foregroundColor: modelActivity.overallTPS == nil ? NSColor.secondaryLabelColor : numberColor
        ]))
        result.addAttributes([
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor
        ], range: NSRange(location: result.length - 3, length: 3))
        // Reserve width after the readout, not between the task lights and the number.
        let padding = String(repeating: "\u{2007}", count: max(0, 3 - digits))
        result.append(NSAttributedString(string: padding, attributes: [.font: numberFont]))
    }

    private static func defaultTaskStatusFile() -> URL {
        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        let stateDir: URL
        if let value = environment["CODEX_BALANCE_STATE_DIR"], !value.isEmpty {
            stateDir = URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        } else {
            stateDir = home.appendingPathComponent("Library/Application Support/CodexBalance", isDirectory: true)
        }
        return stateDir.appendingPathComponent("task-status.json")
    }

    fileprivate static func defaultCodexHome() -> URL {
        let environment = ProcessInfo.processInfo.environment
        if let value = environment["CODEX_HOME"], !value.isEmpty {
            return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
    }

    fileprivate static func defaultAntigravityHome() -> URL? {
        let environment = ProcessInfo.processInfo.environment
        if let value = environment["ANTIGRAVITY_HOME"] {
            if value.isEmpty { return nil }
            return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
        }
        if let codexOverride = environment["CODEX_HOME"], !codexOverride.isEmpty {
            return nil
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/antigravity", isDirectory: true)
    }

    fileprivate func readTaskLightState() -> TaskLightState {
        if let manual = readManualTaskLightState(requireOverride: true) {
            return manual
        }
        return TaskLightState(hasUnread: modelActivity.hasUnread, hasRunning: modelActivity.hasRunning)
    }

    private func readManualTaskLightState(requireOverride: Bool) -> TaskLightState? {
        guard let data = try? Data(contentsOf: taskStatusFile) else {
            return nil
        }
        let manualMode = ProcessInfo.processInfo.environment["CODEX_BALANCE_TASK_LIGHT_MODE"] == "manual"
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let state = object["state"] as? String {
            let override = (object["override"] as? Bool) == true
            if requireOverride && !manualMode && !override {
                return nil
            }
            return TaskLightState.from(state)
        }
        if let text = String(data: data, encoding: .utf8) {
            if requireOverride && !manualMode {
                return nil
            }
            return TaskLightState.from(text)
        }
        return nil
    }

    fileprivate func loadActivityOnce() {
        guard readManualTaskLightState(requireOverride: true) == nil else { return }
        modelActivity = ModelActivityMonitor(
            home: Self.defaultCodexHome(),
            antigravityHome: Self.defaultAntigravityHome(),
            onUpdate: { _ in }
        ).collectOnce()
    }

    fileprivate func updateModelActivity(_ snapshot: ModelActivitySnapshot) {
        // Bridge only a display gap, never feed a held number back into a sample.
        let scopes = heldTPS?.scopes ?? modelActivity.measuredScopes
        if snapshot.overallTPS != nil || snapshot.availability != .ready || !scopes.isSubset(of: snapshot.openScopes) {
            heldTPS?.expiry.cancel()
            heldTPS = nil
        } else if heldTPS == nil, !scopes.isEmpty, let value = modelActivity.overallTPS {
            let expiry = DispatchWorkItem { [weak self] in
                self?.heldTPS = nil
                self?.refreshActivityStatus()
            }
            heldTPS = (value, scopes, expiry)
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: expiry)
        }
        modelActivity = snapshot
        refreshActivityStatus()
        if popover.isShown, let panel = popover.contentViewController as? CodexPanelViewController {
            let newHeight = panel.updateModelActivity(snapshot)
            let targetSize = NSSize(width: 410, height: newHeight)
            if popover.contentSize != targetSize {
                popover.contentSize = targetSize
            }
        }
    }

    private func refreshActivityStatus() {
        let nextState = readTaskLightState()
        let needsTitle = nextState != taskLightState || menuTPSReadout != displayedTPSReadout
        taskLightState = nextState
        if needsTitle {
            if let summary = lastSummary { updateStatusButton(summary: summary) }
            else { updateStatusButton(title: lastError == nil ? "5h … / 7d …" : "5h ? / 7d ?") }
        }
    }

    private func appendTaskLight(to result: NSMutableAttributedString) {
        if result.length > 0 {
            result.append(NSAttributedString(string: " "))
        }
        let attachment = NSTextAttachment()
        attachment.image = taskLightImage()
        attachment.bounds = NSRect(x: 0, y: -3, width: 40, height: 14)
        result.append(NSAttributedString(attachment: attachment))
    }

    private func taskLightImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 40, height: 14))
        image.lockFocus()
        let lights: [(NSColor, Int)] = [
            (NSColor(calibratedRed: 1.00, green: 0.25, blue: 0.22, alpha: 1), 0),
            (NSColor(calibratedRed: 1.00, green: 0.74, blue: 0.22, alpha: 1), 1),
            (NSColor(calibratedRed: 0.23, green: 0.88, blue: 0.38, alpha: 1), 2)
        ]
        NSColor.labelColor.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: NSRect(x: 0.5, y: 0.5, width: 39, height: 13), xRadius: 6.5, yRadius: 6.5).fill()
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        let shell = NSBezierPath(roundedRect: NSRect(x: 0.5, y: 0.5, width: 39, height: 13), xRadius: 6.5, yRadius: 6.5)
        shell.lineWidth = 0.6
        shell.stroke()
        for (color, index) in lights {
            let x = CGFloat(5 + index * 12)
            let isActive: Bool
            switch index {
            case 0: isActive = taskLightState.hasUnread
            case 1: isActive = taskLightState.hasRunning
            default: isActive = !taskLightState.hasUnread && !taskLightState.hasRunning
            }
            if isActive {
                color.withAlphaComponent(1.0).setFill()
            } else {
                NSColor.labelColor.withAlphaComponent(0.22).setFill()
            }
            NSBezierPath(ovalIn: NSRect(x: x, y: 2.75, width: 8.5, height: 8.5)).fill()
            if isActive {
                color.withAlphaComponent(0.30).setStroke()
                let glow = NSBezierPath(ovalIn: NSRect(x: x - 1.4, y: 1.35, width: 11.3, height: 11.3))
                glow.lineWidth = 1.0
                glow.stroke()
            }
        }
        image.unlockFocus()
        return image
    }

    private func apiAmount(_ value: Double?, unit: String?) -> String {
        guard let value else { return "—" }
        if value < 0 { return L10n.shared.t("unlimited") }
        let absValue = abs(value)
        let decimals = absValue >= 100 ? 1 : (absValue >= 1 ? 2 : 4)
        let number = String(format: "%.\(decimals)f", value)
        switch (unit ?? "").uppercased() {
        case "USD", "$":
            return "$" + number
        case "CNY", "RMB", "¥":
            return "¥" + number
        case "":
            return number
        default:
            return number + " " + (unit ?? "")
        }
    }

    private func compactNumber(_ value: Int64?) -> String {
        guard let value else { return "—" }
        let number = Double(value)
        if value >= 1_000_000_000 { return String(format: "%.1fB", number / 1_000_000_000) }
        if value >= 1_000_000 { return String(format: "%.1fM", number / 1_000_000) }
        if value >= 1_000 { return String(format: "%.1fK", number / 1_000) }
        return "\(value)"
    }

    private func weeklyStatusValue(from title: String) -> String {
        let parts = title.components(separatedBy: " / ")
        return parts.count >= 2 ? parts[1].replacingOccurrences(of: "7d ", with: "") : "?"
    }

    private func appendSymbol(_ name: String, to result: NSMutableAttributedString) {
        let image: NSImage?
        if name == "week" {
            image = statusWeekIcon()
        } else if name == "money", let symbol = NSImage(systemSymbolName: "dollarsign.circle", accessibilityDescription: nil) {
            symbol.isTemplate = true
            symbol.size = NSSize(width: 13, height: 13)
            image = symbol
        } else if let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil) {
            symbol.isTemplate = true
            symbol.size = NSSize(width: 13, height: 13)
            image = symbol
        } else {
            image = nil
        }

        if let image {
            let attachment = NSTextAttachment()
            attachment.image = image
            attachment.bounds = NSRect(x: 0, y: -2, width: 13, height: 13)
            result.append(NSAttributedString(attachment: attachment))
        } else {
            result.append(NSAttributedString(string: name == "timer" ? "⏱" : (name == "money" ? "$" : "7")))
        }
    }

    private func statusWeekIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 13, height: 13))
        image.lockFocus()
        let rect = NSRect(x: 0.5, y: 0.5, width: 12, height: 12)
        let color = NSColor.labelColor.withAlphaComponent(0.82)
        color.setStroke()
        let body = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 2, yRadius: 2)
        body.lineWidth = 1.1
        body.stroke()
        color.withAlphaComponent(0.28).setFill()
        NSBezierPath(roundedRect: NSRect(x: rect.minX + 1, y: rect.maxY - 4.2, width: rect.width - 2, height: 3), xRadius: 1.2, yRadius: 1.2).fill()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        ("7" as NSString).draw(in: NSRect(x: 0, y: 1.3, width: 13, height: 10), withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 8, weight: .bold),
            .foregroundColor: color,
            .paragraphStyle: style
        ])
        image.unlockFocus()
        return image
    }

    private func codexIcon() -> NSImage? {
        let candidates = [
            Bundle.main.url(forResource: "codexTemplate", withExtension: "png"),
            URL(fileURLWithPath: "/Applications/Codex.app/Contents/Resources/codexTemplate.png")
        ].compactMap { $0 }
        for url in candidates {
            if let image = NSImage(contentsOf: url) {
                image.size = NSSize(width: 16, height: 16)
                image.isTemplate = true
                return image
            }
        }
        return nil
    }

    @objc private func openUsagePage() {
        if let url = URL(string: "https://chatgpt.com/codex/settings/usage") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

func printJSON(_ object: [String: Any]) {
    if let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
}

private enum ReadmeSampleRenderError: LocalizedError {
    case invalidLanguage(String)
    case invalidDate(String)
    case windowCapture
    case pngEncoding

    var errorDescription: String? {
        switch self {
        case .invalidLanguage(let code):
            return "README sample rendering requires en or zh-Hans, got: \(code)"
        case .invalidDate(let value):
            return "Invalid fixed README sample date: \(value)"
        case .windowCapture:
            return "Could not capture the production README sample window"
        case .pngEncoding:
            return "Could not encode the README sample as PNG"
        }
    }
}

@MainActor
private final class ReadmeSampleActionTarget: NSObject {
    @objc func ignore(_ sender: Any?) {}
}

@MainActor
private func warmReadmeSampleGlyphs() {
    let l = L10n.shared
    let text = [
        l.t("title"), l.t("credits"), l.t("fiveHours"), l.t("weeklyQuota"),
        l.t("resetCredits"), l.t("available"), l.t("plan"), l.t("unlimited"),
        "PRO 5h 7d 85% ∞ 6d 16h 8/18 08:01 15:04:26"
    ].joined(separator: " ")
    let image = NSImage(size: NSSize(width: 900, height: 80))
    image.lockFocus()
    (text as NSString).draw(
        in: NSRect(x: 0, y: 0, width: 900, height: 80),
        withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]
    )
    image.unlockFocus()
}

@MainActor
private func readmeSampleSummary() throws -> CodexUsageSummary {
    let formatter = ISO8601DateFormatter()
    func fixedDate(_ value: String) throws -> Date {
        guard let date = formatter.date(from: value) else {
            throw ReadmeSampleRenderError.invalidDate(value)
        }
        return date
    }

    return CodexUsageSummary(
        title: "5h ∞ / 7d 85%",
        email: "user@example.com",
        alias: "demo",
        accountID: "sample-account",
        plan: "pro",
        allowed: true,
        limitReached: false,
        primaryUnlimited: true,
        primaryUsed: nil,
        primaryWindowSeconds: nil,
        primaryResetAfterSeconds: nil,
        primaryResetAt: nil,
        secondaryUsed: 15,
        secondaryWindowSeconds: 604_800,
        secondaryResetAfterSeconds: 576_000,
        secondaryResetAt: try fixedDate("2026-08-18T08:01:00Z").timeIntervalSince1970,
        creditsBalance: "0",
        creditsUnlimited: false,
        resetCreditsAvailable: 2,
        resetCredits: [
            ResetCredit(
                title: "Sample 1",
                status: "available",
                grantedAt: try fixedDate("2026-06-18T00:00:00Z"),
                expiresAt: try fixedDate("2026-07-18T09:30:00Z")
            ),
            ResetCredit(
                title: "Sample 2",
                status: "available",
                grantedAt: try fixedDate("2026-07-18T00:00:00Z"),
                expiresAt: try fixedDate("2026-08-18T18:45:00Z")
            )
        ],
        sparkPrimaryUnlimited: true,
        sparkPrimaryUsed: nil,
        sparkSecondaryUsed: 0,
        fetchedAt: try fixedDate("2026-08-11T15:04:26Z")
    )
}

@MainActor
private func writeReadmeSamplePNG(
    view: NSView,
    to outputURL: URL
) throws {
    let size = view.bounds.size
    let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: .borderless,
        backing: .buffered,
        defer: false
    )
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.level = .floating
    let appearance = view.appearance ?? NSAppearance(named: .darkAqua)
    window.appearance = appearance
    window.contentView = view
    if let screen = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.minX + 24, y: screen.visibleFrame.minY + 24))
    }
    view.frame = NSRect(origin: .zero, size: size)
    view.appearance = appearance
    window.orderFrontRegardless()
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    CATransaction.flush()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    window.displayIfNeeded()
    CATransaction.flush()

    guard let image = CGWindowListCreateImage(
        .null,
        .optionIncludingWindow,
        CGWindowID(window.windowNumber),
        [.boundsIgnoreFraming, .bestResolution]
    ) else {
        window.orderOut(nil)
        throw ReadmeSampleRenderError.windowCapture
    }
    window.orderOut(nil)
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw ReadmeSampleRenderError.pngEncoding
    }
    try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: outputURL, options: .atomic)
}

@MainActor
private func renderReadmeSample(popoverURL: URL, statusBarURL: URL?) throws {
    let code = L10n.shared.effectiveCode
    guard code == "en" || code == "zh-Hans" else {
        throw ReadmeSampleRenderError.invalidLanguage(code)
    }

    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    warmReadmeSampleGlyphs()
    let summary = try readmeSampleSummary()
    let target = ReadmeSampleActionTarget()
    let action = #selector(ReadmeSampleActionTarget.ignore(_:))
    let sampleActivity = ModelActivitySnapshot(availability: .ready, rows: [
        ModelActivityRow(model: "gpt-codex", tasks: 2, generating: 2, inputTokens: 24500, inputTasks: 2, outputTPS: 86.4, measuredTasks: 2, responseSamples: 8),
        ModelActivityRow(model: "gpt-codex-mini", tasks: 1, generating: 0, inputTokens: 8100, inputTasks: 1, outputTPS: nil, measuredTasks: 0)
    ], overallTPS: 86.4)
    let controller = CodexPanelViewController(
        summary: summary,
        errorText: nil,
        target: target,
        resetCreditsAction: action,
        trainStyleIndex: 0,
        trainStartTime: 0,
        themeMode: .system,
        trainSegmentMask: 0,
        showResetCreditsDetail: true,
        dismissResetCredits: {},
        trainClickAction: {},
        modelActivity: sampleActivity
    )
    let panel = controller.view
    panel.frame = NSRect(x: 0, y: 0, width: 410, height: CodexPanelViewController.preferredHeight(for: nil, modelActivity: sampleActivity))
    try writeReadmeSamplePNG(view: panel, to: popoverURL)

    if let statusBarURL {
        let delegate = AppDelegate()
        defer { delegate.removeReadmeSampleStatusItem() }
        guard let sampleButton = delegate.readmeSampleStatusButton(for: summary, activity: sampleActivity) else {
            throw NSError(domain: "CodexBalance.Readme", code: 1, userInfo: [NSLocalizedDescriptionKey: "Status button unavailable"])
        }
        let statusTitle = sampleButton.attributedTitle
        let statusWidth = ceil(statusTitle.size().width) + 14
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: statusWidth, height: 24))
        button.isBordered = false
        button.imagePosition = .noImage
        button.appearance = NSAppearance(named: .darkAqua)
        button.attributedTitle = statusTitle
        try writeReadmeSamplePNG(view: button, to: statusBarURL)
    }
}

if let renderIndex = CommandLine.arguments.firstIndex(of: "--render-readme-sample") {
    let popoverIndex = CommandLine.arguments.index(after: renderIndex)
    guard popoverIndex < CommandLine.arguments.endIndex else {
        fputs("Usage: CodexBalance --render-readme-sample <popover.png> [status-bar.png]\n", stderr)
        exit(2)
    }
    let statusIndex = CommandLine.arguments.index(after: popoverIndex)
    let statusURL = statusIndex < CommandLine.arguments.endIndex
        ? URL(fileURLWithPath: CommandLine.arguments[statusIndex])
        : nil
    do {
        try renderReadmeSample(
            popoverURL: URL(fileURLWithPath: CommandLine.arguments[popoverIndex]),
            statusBarURL: statusURL
        )
        exit(0)
    } catch {
        fputs("README sample rendering failed: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

if let liveIndex = CommandLine.arguments.firstIndex(of: "--render-live-popover") {
    let outIndex = CommandLine.arguments.index(after: liveIndex)
    guard outIndex < CommandLine.arguments.endIndex else {
        fputs("Usage: CodexBalance --render-live-popover <popover.png> [status-bar.png]\n", stderr)
        exit(2)
    }
    let statusIndex = CommandLine.arguments.index(after: outIndex)
    let statusURL = statusIndex < CommandLine.arguments.endIndex
        ? URL(fileURLWithPath: CommandLine.arguments[statusIndex])
        : nil
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    warmReadmeSampleGlyphs()
    let codexResult = CodexUsageFetcher().fetchSync()
    let summary: CodexUsageSummary?
    let errorText: String?
    switch codexResult {
    case .success(let s):
        summary = s
        errorText = nil
    case .failure(let e):
        summary = nil
        errorText = e.description
    }
    let agSnapshot = AntigravityUsageFetcher().runSync(cachedOnly: false, force: false)
        ?? AntigravityUsageFetcher().runSync(cachedOnly: true, force: false)
    let activity = ModelActivityMonitor(
        home: AppDelegate.defaultCodexHome(),
        antigravityHome: AppDelegate.defaultAntigravityHome(),
        onUpdate: { _ in }
    ).collectOnce()
    let target = ReadmeSampleActionTarget()
    let action = #selector(ReadmeSampleActionTarget.ignore(_:))
    let themeMode = CardThemeMode.stored
    let controller = CodexPanelViewController(
        summary: summary,
        errorText: errorText,
        target: target,
        resetCreditsAction: action,
        trainStyleIndex: 0,
        trainStartTime: 0,
        themeMode: themeMode,
        trainSegmentMask: 0,
        showResetCreditsDetail: false,
        dismissResetCredits: {},
        trainClickAction: {},
        modelActivity: activity,
        antigravity: agSnapshot
    )
    let panel = controller.view
    panel.frame = NSRect(x: 0, y: 0, width: 410, height: CodexPanelViewController.preferredHeight(for: agSnapshot, modelActivity: activity))
    do {
        try writeReadmeSamplePNG(view: panel, to: URL(fileURLWithPath: CommandLine.arguments[outIndex]))
        if let statusURL, let summary {
            let delegate = AppDelegate()
            defer { delegate.removeReadmeSampleStatusItem() }
            var renderedButton: NSStatusBarButton?
            NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
                renderedButton = delegate.readmeSampleStatusButton(
                    for: summary,
                    activity: activity,
                    antigravity: agSnapshot,
                    elements: AppDelegate.storedStatusBarElements()
                )
            }
            if let sampleButton = renderedButton {
                let statusTitle = sampleButton.attributedTitle
                let statusWidth = ceil(statusTitle.size().width) + 14
                let button = NSButton(frame: NSRect(x: 0, y: 0, width: statusWidth, height: 24))
                button.isBordered = false
                button.imagePosition = .noImage
                button.appearance = NSAppearance(named: .darkAqua)
                button.wantsLayer = true
                button.layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 1.0).cgColor
                button.attributedTitle = statusTitle
                try writeReadmeSamplePNG(view: button, to: statusURL)
            }
        }
        exit(0)
    } catch {
        fputs("Live popover rendering failed: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

if CommandLine.arguments.contains("--once") {
    let fetcher = CodexUsageFetcher()
    switch fetcher.fetchSync() {
    case .success(let summary):
        printJSON(summary.asDictionary())
        exit(0)
    case .failure(let error):
        printJSON(["ok": false, "error": error.description])
        exit(1)
    }
}

if CommandLine.arguments.contains("--model-activity-once") {
    let home = AppDelegate.defaultCodexHome()
    let agHome = AppDelegate.defaultAntigravityHome()
    let snapshot = ModelActivityMonitor(home: home, antigravityHome: agHome, onUpdate: { _ in }).collectOnce()
    printJSON(["status": snapshot.availability.rawValue, "averaging_window_seconds": ModelActivityMonitor.sampleSeconds,
        "method": "duration_weighted_response_average",
        "overall_tps": snapshot.overallTPS.map { $0 as Any } ?? NSNull(), "models": snapshot.rows.map { row -> [String: Any] in
        ["model": row.model, "tasks": row.tasks, "generating": row.generating,
         "quiet_tasks": row.quietTasks,
         "subagent_tasks": row.subagentTasks,
         "input_tokens": row.inputTokens.map { $0 as Any } ?? NSNull(),
         "input_tasks": row.inputTasks,
         "sampled_output_tps": row.outputTPS.map { $0 as Any } ?? NSNull(), "measured_tasks": row.measuredTasks,
         "response_samples": row.responseSamples]
    }])
    exit(0)
}

if CommandLine.arguments.contains("--task-light-once") {
    let delegate = AppDelegate()
    delegate.loadActivityOnce()
    let state = delegate.readTaskLightState()
    printJSON(["ok": true, "state": state.rawValue, "unread": state.hasUnread, "running": state.hasRunning])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
