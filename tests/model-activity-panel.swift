import SQLite3

// Synthetic, production-view acceptance. Requires a graphical macOS session.
_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
warmReadmeSampleGlyphs()
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
private let sampleTarget = ReadmeSampleActionTarget()
let sampleAction = #selector(ReadmeSampleActionTarget.ignore(_:))
var checks = 0
let chinese = L10n.shared.effectiveCode.hasPrefix("zh")
@MainActor func check(_ passed: @autoclosure () -> Bool, _ text: String) {
    guard passed() else {
        FileHandle.standardError.write(Data("FAIL: \(text)\n".utf8))
        preconditionFailure(text)
    }
    checks += 1
}
@MainActor func allViews(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(allViews) }

@MainActor func checkNativePopoverCorners(_ mode: CardThemeMode) throws {
    let anchorWindow = NSWindow(contentRect: NSRect(x: 80, y: 100, width: 40, height: 24),
        styleMask: .borderless, backing: .buffered, defer: false)
    anchorWindow.isReleasedWhenClosed = false
    anchorWindow.orderFrontRegardless()
    let controller = NSViewController()
    let surface = ThemePanelView(frame: NSRect(x: 0, y: 0, width: 410, height: 524), themeMode: mode)
    surface.appearance = NSAppearance(named: mode == .light ? .aqua : .darkAqua)
    controller.view = surface
    let popover = NSPopover()
    popover.animates = false
    popover.behavior = .applicationDefined
    popover.contentViewController = controller
    popover.show(relativeTo: anchorWindow.contentView!.bounds, of: anchorWindow.contentView!, preferredEdge: .maxY)
    defer { popover.close(); anchorWindow.close() }
    RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    surface.displayIfNeeded()
    CATransaction.flush()
    let window = surface.window!
    let image = CGWindowListCreateImage(.null, .optionIncludingWindow,
        CGWindowID(window.windowNumber), [.boundsIgnoreFraming, .bestResolution])!
    let bitmap = NSBitmapImageRep(cgImage: image)
    try bitmap.representation(using: .png, properties: [:])!.write(
        to: output.appendingPathComponent("native-corners-\(mode.rawValue).png"))
    let scale = CGFloat(image.width) / window.frame.width
    // Compare the captured pixels and the calibrated AppKit fill in the same color space.
    let fill = mode == .light ? NSColor(calibratedRed: 0.970, green: 0.950, blue: 0.910, alpha: 1)
                              : NSColor(calibratedWhite: 0.07, alpha: 1)
    let reference = fill.usingColorSpace(.sRGB)!
    let expected = [reference.redComponent, reference.greenComponent, reference.blueComponent]
    for point in [NSPoint(x: 8, y: 8), NSPoint(x: 402, y: 8),
                  NSPoint(x: 8, y: 516), NSPoint(x: 402, y: 516)] {
        let p = surface.convert(point, to: nil)
        let color = bitmap.colorAt(x: Int(p.x * scale), y: Int((window.frame.height - p.y) * scale))!
            .usingColorSpace(.sRGB)!
        let channels = [color.redComponent, color.greenComponent, color.blueComponent]
        check(zip(channels, expected).allSatisfy { abs($0 - $1) < 0.045 },
            "native popover corner is filled by the themed surface: \(point), \(channels)")
    }
}

let samples = (0..<8).map { index in
    ModelActivityRow(model: index == 0 ? "a-very-long-model-name-that-needs-truncation" : "model-\(index)",
        tasks: 3, generating: index % 2 == 0 ? 2 : 0, inputTokens: 24000, inputTasks: 2, outputTPS: index % 2 == 0 ? 123.4 : nil, measuredTasks: index % 2 == 0 ? 2 : 0, responseSamples: index % 2 == 0 ? 8 : 0)
}
for mode in [CardThemeMode.dark, .light] {
    try checkNativePopoverCorners(mode)
    let menuProviderDelegate = AppDelegate()
    defer { menuProviderDelegate.removeReadmeSampleStatusItem() }
    let controller = CodexPanelViewController(summary: try readmeSampleSummary(), errorText: nil,
        target: sampleTarget, resetCreditsAction: sampleAction,
        trainStyleIndex: 0, trainStartTime: 0, themeMode: mode, trainSegmentMask: 0,
        showResetCreditsDetail: true, dismissResetCredits: {}, trainClickAction: {},
        contextMenuProvider: { menuProviderDelegate.buildContextMenu() },
        modelActivity: ModelActivitySnapshot(availability: .ready, rows: samples),
        maxVisibleRows: 12)
    let root = controller.view
    root.layoutSubtreeIfNeeded()
    check(root.bounds.height == 488, "panel expands automatically to display all eight active models without footer button rows")
    let activity = root.subviews.first { $0 is ModelActivityView }!
    let card = root.subviews.first { $0 is UsageCardView }!
    let bubble = root.subviews.first { $0 is ResetCreditsBubbleView }!
    let nonOverlayButtons = allViews(root).compactMap { $0 as? NSButton }.filter { !($0 is ResetCreditsDismissOverlayView) && !$0.isHidden }
    check(nonOverlayButtons.count == 1 && nonOverlayButtons[0].attributedTitle.string.contains("2"),
        "popover hides footer action/theme/language buttons and keeps only the inline reset-credits trigger")
    let ctxMenu = root.menu(for: NSEvent())!
    let ctxTitles = ctxMenu.items.filter { !$0.isSeparatorItem }.map(\.title)
    check(ctxTitles.contains(L10n.shared.t("refresh"))
        && ctxTitles.contains(L10n.shared.t("usagePage"))
        && ctxTitles.contains(chinese ? "状态栏展示" : "Menu Bar")
        && ctxTitles.contains(chinese ? "外观" : "Theme")
        && ctxTitles.contains(L10n.shared.t("language"))
        && ctxTitles.contains(chinese ? "动画" : "Animation")
        && ctxTitles.contains(L10n.shared.t("quit")),
        "right-click context menu provides refresh, usage page, menu-bar toggles, theme, language, animation, and quit")
    let barSub = ctxMenu.items.first { $0.title == (chinese ? "状态栏展示" : "Menu Bar") }?.submenu
    let themeSub = ctxMenu.items.first { $0.title == (chinese ? "外观" : "Theme") }?.submenu
    let langSub = ctxMenu.items.first { $0.title == L10n.shared.t("language") }?.submenu
    let animSub = ctxMenu.items.first { $0.title == (chinese ? "动画" : "Animation") }?.submenu
    check(barSub?.items.count == 6 && barSub!.items.filter { !$0.isSeparatorItem }.count == 5
        && themeSub?.items.count == 3 && langSub?.items.count == 41 && animSub != nil && animSub!.items.count >= 11,
        "right-click submenus expose 5 menu-bar visibility toggles, 3 theme modes, Automatic + 40 languages, and animation controls")
    let rowIdentities = allViews(activity).filter { $0 is NSTextField }.map(ObjectIdentifier.init)
    let scroll = allViews(activity).compactMap { $0 as? NSScrollView }.first!
    check(scroll.documentView!.isFlipped, "model list starts at the first model")
    check(!scroll.hasVerticalScroller && scroll.bounds.height == 272 && scroll.documentView!.frame.height == 272,
        "all eight models fit inside the expanded list with no scrollbar required")
    check(scroll.documentView!.subviews.count == 8, "eight rows retained")
    check(scroll.documentView!.subviews.allSatisfy { $0.frame.maxY <= scroll.bounds.height },
        "every active model row is fully visible without manual scrolling")
    check(bubble.frame.minY > activity.frame.maxY && bubble.frame.maxY <= root.bounds.height - 6 && activity.frame.maxY < card.frame.minY,
        "coupon bubble stays anchored inside panel bounds above expanded activity section")
    let labels = allViews(activity).compactMap { $0 as? NSTextField }
    let tps = labels.first { $0.stringValue == "≈ 123 TPS" }!
    check(abs(tps.convert(tps.bounds, to: activity).maxX - activity.bounds.width) < 1.0,
        "non-scrolling rows align flush right with the section header without dead scroller padding")
    let input = labels.first { $0.stringValue == (chinese ? "输入 24.0k tok [2/3]" : "Input 24.0k tok [2/3]") }!
    check(tps.font!.pointSize == 13 && tps.font!.pointSize > input.font!.pointSize, "TPS is the primary readout, not the input amount")
    check(tps.alignment == .right && input.alignment == .left, "primary and secondary values have stable alignment")
    check(labels.contains { $0.stringValue == "— TPS" }, "missing measurement keeps an explicit TPS unit, not fake zero")
    check(labels.contains { $0.stringValue == (chinese ? "近1分钟平均" : "1-minute average") }, "visible qualifier identifies the average window")
    check(tps.toolTip!.contains("8") && tps.toolTip!.contains("2"), "average tooltip reports sample and contributing-session counts")
    check(!labels.contains { $0.stringValue.contains("↑") || $0.stringValue.contains("↓") || $0.stringValue.contains("tok/s") }, "readout does not require decoding traffic arrows or a different rate unit")
    for field in [tps, input] {
        check(field.cell!.cellSize.width <= field.bounds.width && field.cell!.cellSize.height <= field.bounds.height, "\(field.stringValue) fits without clipping: \(field.cell!.cellSize) in \(field.bounds.size)")
    }
    try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("many-\(mode.rawValue).png"))
    controller.updateModelActivity(ModelActivitySnapshot(availability: .ready, rows: samples))
    check(rowIdentities == allViews(activity).filter { $0 is NSTextField }.map(ObjectIdentifier.init), "unchanged update reuses labels")
    var changed = samples
    changed[0] = ModelActivityRow(model: samples[0].model, tasks: 4, generating: 3, inputTokens: 48200, inputTasks: 4, outputTPS: 198.2, measuredTasks: 3, responseSamples: 12, subagentTasks: 2)
    controller.updateModelActivity(ModelActivitySnapshot(availability: .ready, rows: changed))
    let childStatus = allViews(activity).compactMap { $0 as? NSTextField }.first {
        $0.stringValue == (chinese ? "2 任务 + 2 子任务" : "2 chats + 2 agents")
    }
    check(childStatus != nil, "parent tasks and subagents have explicit separate counts")
    root.layoutSubtreeIfNeeded()
    check(childStatus!.cell!.cellSize.width <= childStatus!.bounds.width, "main/subagent counts fit the row")
    check(allViews(activity).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "≈ 198 TPS" }, "averages use whole TPS to avoid decimal jitter")
    check(rowIdentities == allViews(activity).filter { $0 is NSTextField }.map(ObjectIdentifier.init), "changed values do not recreate row labels")
    check(root.subviews.contains { $0 === card } && root.subviews.contains { $0 === bubble }, "updating TPS preserves card animation and open bubble")
    try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("subagents-\(mode.rawValue).png"))

    let cappedController = CodexPanelViewController(summary: try readmeSampleSummary(), errorText: nil,
        target: sampleTarget, resetCreditsAction: sampleAction,
        trainStyleIndex: 0, trainStartTime: 0, themeMode: mode, trainSegmentMask: 0,
        showResetCreditsDetail: false, dismissResetCredits: {}, trainClickAction: {},
        modelActivity: ModelActivitySnapshot(availability: .ready, rows: samples),
        maxVisibleRows: 4)
    let cappedRoot = cappedController.view
    cappedRoot.layoutSubtreeIfNeeded()
    let cappedScroll = allViews(cappedRoot).compactMap { $0 as? NSScrollView }.first!
    check(cappedRoot.bounds.height == 352 && cappedScroll.hasVerticalScroller && cappedScroll.bounds.height == 136 && cappedScroll.documentView!.frame.height == 272,
        "exceeding screen-safe row cap falls back to bounded vertical scrolling")
    cappedScroll.documentView!.scroll(NSPoint(x: 0, y: 136))
    try writeReadmeSamplePNG(view: cappedRoot, to: output.appendingPathComponent("scrolled-\(mode.rawValue).png"))

    for availability in [ModelActivitySnapshot.Availability.starting, .ready, .unavailable] {
        controller.updateModelActivity(ModelActivitySnapshot(availability: availability))
        root.layoutSubtreeIfNeeded()
        check(root.bounds.height == 284, "empty/loading/error collapses back to the compact two-row baseline height")
        check(allViews(activity).compactMap { $0 as? NSScrollView }.first!.isHidden, "empty/loading/error have no stale rows")
        check(root.subviews.contains { $0 === bubble } && bubble.frame.maxY <= root.bounds.height - 6, "height shrink preserves and repositions the open bubble")
        try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("\(availability.rawValue)-\(mode.rawValue).png"))
    }
    controller.updateModelActivity(ModelActivitySnapshot(availability: .ready, rows: [
        ModelActivityRow(model: "quiet-model", tasks: 3, generating: 0, inputTokens: nil, inputTasks: 0,
            outputTPS: nil, measuredTasks: 0, quietTasks: 3)
    ]))
    check(allViews(activity).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains(chinese ? "等待更新" : "quiet") }, "quiet tasks are not called generating or complete")
    try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("quiet-\(mode.rawValue).png"))
    controller.updateModelActivity(ModelActivitySnapshot(availability: .ready, rows: [
        ModelActivityRow(model: "waiting-model", tasks: 2, generating: 0, inputTokens: nil, inputTasks: 0,
            outputTPS: nil, measuredTasks: 0, toolWaitingTasks: 2)
    ]))
    let waitingLabels = allViews(activity).compactMap { $0 as? NSTextField }
    check(waitingLabels.contains { $0.stringValue == (chinese ? "2 任务 · 工具等待" : "2 tasks · tools") }, "waiting tasks keep their state visible")
    check(waitingLabels.contains { $0.stringValue == "— TPS" } && !waitingLabels.contains { $0.stringValue.contains("≈") }, "waiting tasks have no retained speed")
    try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("waiting-\(mode.rawValue).png"))
    controller.updateModelActivity(ModelActivitySnapshot(availability: .ready, rows: [
        ModelActivityRow(model: "between-requests", tasks: 1, generating: 0, inputTokens: nil,
            inputTasks: 0, outputTPS: nil, measuredTasks: 0)
    ]))
    check(allViews(activity).compactMap { $0 as? NSTextField }.contains {
        $0.stringValue.contains(chinese ? "等待输出" : "awaiting output")
    }, "an open turn without output is not called a tool wait")
}
let statusDelegate = AppDelegate()
defer { statusDelegate.removeReadmeSampleStatusItem() }
@MainActor func activity(_ value: Double?, modelValue: Double? = nil, tasks: Int = 1) -> ModelActivitySnapshot {
    ModelActivitySnapshot(availability: .ready, rows: [
        ModelActivityRow(model: "model-a", tasks: tasks, generating: tasks, inputTokens: nil, inputTasks: 0,
            outputTPS: modelValue ?? value, measuredTasks: value == nil ? 0 : 1, responseSamples: value == nil ? 0 : 8)
    ], overallTPS: value)
}
@MainActor func statusText(_ button: NSStatusBarButton) -> String {
    button.attributedTitle.string.trimmingCharacters(in: .whitespaces)
}
let statusSummary = try readmeSampleSummary()
let statusButton = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4))!
check(statusText(statusButton).hasSuffix("86 TPS"), "menu bar uses only a whole number and uppercase TPS")
check(!statusButton.attributedTitle.string.contains("≈") && !statusButton.attributedTitle.string.contains("model-a"), "no extra prefix, icon or model name in the numeric readout")
check(statusButton.toolTip == nil, "the menu bar button does not show a hover tooltip")

check(statusText(statusButton).hasPrefix("\u{FFFC} 85% \u{FFFC}") && !statusText(statusButton).contains("∞") && !statusText(statusButton).contains("/"), "subscription status begins with weekly quota, not the 5-hour value or separator")
check(statusButton.attributedTitle.string.filter { $0 == "\u{FFFC}" }.count == 2, "only the weekly icon and task-light attachment remain")
for (rawTitle, weekly) in [("5h 12% / 7d 73%", "73%"), ("5h … / 7d …", "…"), ("5h ? / 7d ?", "?"), ("5h 37%", "?")] {
    var summary = statusSummary
    summary.title = rawTitle
    let button = statusDelegate.readmeSampleStatusButton(for: summary, activity: activity(86.4))!
    check(statusText(button).hasPrefix("\u{FFFC} \(weekly) \u{FFFC}") && !statusText(button).contains("/"), "weekly-only rendering handles finite/loading/error/missing-weekly titles: \(rawTitle)")
    check(button.toolTip == nil, "quota state does not create a menu bar tooltip")
}
_ = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4))

statusDelegate.updateModelActivity(activity(98.2))
check(statusText(statusButton).hasSuffix("98 TPS"), "TPS refreshes even when quotas and task lights stay unchanged")
statusDelegate.updateModelActivity(activity(98.4, modelValue: 99))
let unchangedTitle = statusButton.attributedTitle
statusDelegate.updateModelActivity(activity(98.49, modelValue: 101))
check(unchangedTitle.isEqual(to: statusButton.attributedTitle), "same rounded TPS does not rebuild the status title")
check(statusButton.toolTip == nil, "model activity updates do not create a menu bar tooltip")
var widths: [CGFloat] = []
var numberOffsets: [CGFloat] = []
for value in [8.0, 86, 186] {
    statusDelegate.updateModelActivity(activity(value))
    let title = statusButton.attributedTitle
    widths.append(title.size().width)
    let number = (title.string as NSString).range(of: "\(Int(value)) TPS", options: .backwards)
    numberOffsets.append(title.attributedSubstring(from: NSRange(location: 0, length: number.location)).size().width)
}
check(widths.max()! - widths.min()! < 0.01, "one to three digit TPS has stable menu bar width")
check(numberOffsets.max()! - numberOffsets.min()! < 0.01, "the first TPS digit stays close to the lights for every digit count")
statusDelegate.updateModelActivity(activity(nil))
check(statusText(statusButton).hasSuffix("— TPS"), "no sample is unknown, never a fabricated zero")
statusDelegate.updateModelActivity(activity(0))
check(statusText(statusButton).hasSuffix("0 TPS"), "a measured zero remains distinct from missing data")
statusDelegate.updateModelActivity(ModelActivitySnapshot(availability: .ready))
check(statusText(statusButton).hasSuffix("— TPS"), "idle menu bar has no retained speed")
statusDelegate.updateModelActivity(activity(86.4))
let styledTitle = statusButton.attributedTitle
let numberRange = (styledTitle.string as NSString).range(of: "86 TPS", options: .backwards)
let lightRange = (styledTitle.string as NSString).range(of: "\u{FFFC}", options: .backwards)
check((styledTitle.string as NSString).substring(with: NSRange(location: lightRange.location + 1, length: numberRange.location - lightRange.location - 1)) == " ", "only one space separates the task lights from the number")
let numberFont = styledTitle.attribute(.font, at: numberRange.location, effectiveRange: nil) as! NSFont
let unitFont = styledTitle.attribute(.font, at: numberRange.location + 3, effectiveRange: nil) as! NSFont
let numberColor = styledTitle.attribute(.foregroundColor, at: numberRange.location, effectiveRange: nil) as! NSColor
let unitColor = styledTitle.attribute(.foregroundColor, at: numberRange.location + 3, effectiveRange: nil) as! NSColor
check(numberFont.pointSize > unitFont.pointSize && NSFontManager.shared.weight(of: numberFont) > NSFontManager.shared.weight(of: unitFont), "the number is larger and bolder than its secondary unit")
check(unitColor.isEqual(NSColor.secondaryLabelColor), "TPS unit uses a quieter native secondary color")
for mode in [CardThemeMode.dark, .light] {
    let appearance = NSAppearance(named: mode == .dark ? .darkAqua : .aqua)!
    appearance.performAsCurrentDrawingAppearance {
        _ = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4))
        let rgb = numberColor.usingColorSpace(.sRGB)!
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        let contrast = mode == .dark ? (luminance + 0.05) / 0.05 : 1.05 / (luminance + 0.05)
        check(contrast >= 4.5 && rgb.alphaComponent == 1, "numeric accent has readable contrast in \(mode.rawValue) appearance")
        check(rgb.blueComponent > rgb.greenComponent && rgb.redComponent > rgb.greenComponent, "numeric accent matches the panel's purple TPS family")
    }
    let title = statusButton.attributedTitle
    let preview = NSButton(frame: NSRect(x: 0, y: 0, width: ceil(title.size().width) + 14, height: 24))
    preview.isBordered = false; preview.appearance = appearance
    preview.wantsLayer = true
    preview.layer?.backgroundColor = (mode == .dark ? NSColor.black : NSColor.white).cgColor
    preview.attributedTitle = title
    try writeReadmeSamplePNG(view: preview, to: output.appendingPathComponent("statusbar-\(mode.rawValue).png"))
}
var apiSummary = try readmeSampleSummary()
apiSummary.kind = "api"
apiSummary.apiUsage = APIUsageSummary(unit: "USD", remaining: 12, todayTokens: 3200)
let apiButton = statusDelegate.readmeSampleStatusButton(for: apiSummary, activity: activity(86.4))!
check(apiButton === statusButton && statusText(apiButton).hasSuffix("86 TPS"), "API status uses the same item and numeric TPS suffix")
check(apiButton.toolTip == nil, "API status has no menu bar tooltip")
statusDelegate.updateModelActivity(activity(99))
check(apiButton.attributedTitle.string.contains("T ") && statusText(apiButton).hasSuffix("99 TPS"), "API TPS updates independently without replacing its balance/token display")
statusDelegate.updateModelActivity(ModelActivitySnapshot(availability: .unavailable))
check(statusText(apiButton).hasSuffix("— TPS") && apiButton.toolTip == nil, "unavailable activity stays unknown without a menu bar tooltip")
// Drive the real status item through gaps; the collector snapshot remains unmodified.
let taskA = UUID(), taskB = UUID()
@MainActor func scoped(_ speed: Double?, _ open: Set<UUID>, _ measured: Set<UUID> = []) {
    var state = activity(speed)
    state.openScopes = open; state.measuredScopes = measured
    statusDelegate.updateModelActivity(state)
}
@MainActor func digitsColor(_ text: String) -> NSColor {
    let title = statusButton.attributedTitle
    let range = (title.string as NSString).range(of: text, options: .backwards)
    return title.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as! NSColor
}
scoped(68, [taskA, taskB], [taskA, taskB])
scoped(nil, [taskA, taskB])
check(statusText(statusButton).hasSuffix("68 TPS") && digitsColor("68 TPS") == .secondaryLabelColor,
    "a gap keeps the same digits in the secondary color")
scoped(68, [taskB], [taskB])
check(statusText(statusButton).hasSuffix("68 TPS") && digitsColor("68 TPS") != .secondaryLabelColor,
    "fresh output immediately restores the accent even at the same rounded rate")
scoped(nil, [taskB])
scoped(nil, [taskA])
check(statusText(statusButton).hasSuffix("— TPS"), "an unrelated open task cannot keep the readout alive")
scoped(100, [taskA, taskB], [taskA, taskB])
scoped(nil, [taskA])
check(statusText(statusButton).hasSuffix("— TPS"), "never keep a mixed rate when even one contributor has finished")
scoped(0, [taskA], [taskA])
scoped(nil, [taskA])
check(statusText(statusButton).hasSuffix("0 TPS") && digitsColor("0 TPS") == .secondaryLabelColor, "a measured zero also survives a brief gap")
RunLoop.current.run(until: Date().addingTimeInterval(3))
scoped(nil, [taskA, taskB])
check(statusText(statusButton).hasSuffix("0 TPS"), "a short gap does not blank the menu")
RunLoop.current.run(until: Date().addingTimeInterval(2.3))
check(statusText(statusButton).hasSuffix("— TPS"), "five seconds expire without new events; repeated updates do not extend the hold")
scoped(nil, [taskA])
check(statusText(statusButton).hasSuffix("— TPS"), "no late update resurrects expired digits")
scoped(52, [taskA], [taskA])
scoped(nil, [taskA])
statusDelegate.updateModelActivity(ModelActivitySnapshot(availability: .unavailable))
check(statusText(statusButton).hasSuffix("— TPS"), "losing monitoring clears a held number")
// Exercise a warm collector through a large tool return and a native stream start.
@MainActor func checkStreamingMenu() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: home) }
    func sql(_ file: String, _ statement: String) {
        var db: OpaquePointer?
        check(sqlite3_open(home.appendingPathComponent(file).path, &db) == SQLITE_OK, "open synthetic activity fixture")
        defer { sqlite3_close(db) }
        check(sqlite3_exec(db, statement, nil, nil, nil) == SQLITE_OK, "write synthetic activity fixture")
    }
    let path = home.appendingPathComponent("task.jsonl").resolvingSymlinksInPath().path
    let base = Int(Date().timeIntervalSince1970) - 12
    func event(_ sec: Int, _ type: String, _ payload: [String: Any]) throws -> Data {
        let stamp = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(base + sec)))
        return try JSONSerialization.data(withJSONObject: ["timestamp":stamp, "type":type, "payload":payload]) + Data([10])
    }
    let rollout = try event(0, "turn_context", ["turn_id":"turn", "model":"demo"])
        + event(4, "event_msg", ["type":"item_completed", "item":["type":"Reasoning"],
            "started_at_ms":base * 1000, "completed_at_ms":(base+4) * 1000])
        + event(5, "token_usage_record", ["response_id":"previous", "usage":["output_tokens":400, "reasoning_output_tokens":400]])
        + event(7, "response_item", ["type":"custom_tool_call", "call_id":"large"])
    try rollout.write(to: URL(fileURLWithPath: path))
    sql("state_5.sqlite", "CREATE TABLE threads(id,updated_at,rollout_path,model); INSERT INTO threads VALUES('chat',\(base),'\(path.replacingOccurrences(of: "'", with: "''"))','demo')")
    sql("logs_2.sqlite", "CREATE TABLE logs(id INTEGER PRIMARY KEY, ts, ts_nanos, target, thread_id, feedback_log_body); CREATE INDEX idx_logs_thread_id_ts ON logs(thread_id,ts DESC,ts_nanos DESC,id DESC)")
    let collector = ModelActivityMonitor(home: home, openRollouts: { [path] }) { statusDelegate.updateModelActivity($0) }
    statusDelegate.updateModelActivity(collector.collectOnce())
    check(statusText(statusButton).hasSuffix("— TPS"), "before an output start the measured task is not displayed")
    collector.start()
    defer { collector.stop() }
    let stamp = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: Double(base + 8)))
    let header = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"large","output":""#
    let returned = Data(header.utf8) + Data(repeating: 120, count: 1247 * 1024) + Data("\"}}\n".utf8)
    let writer = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    try writer.seekToEnd(); try writer.write(contentsOf: returned); try writer.close()
    sql("logs_2.sqlite", "INSERT INTO logs VALUES(1,\(base+10),0,'codex_core::stream_events_utils','chat','run:try_run_sampling_request{turn_id=turn model=demo}: Output item item_type=\"reasoning\" item_id=\"one\"')")
    let timeout = Date().addingTimeInterval(8)
    while !statusText(statusButton).hasSuffix("100 TPS") && Date() < timeout {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    check(statusText(statusButton).hasSuffix("100 TPS") && digitsColor("100 TPS") != .secondaryLabelColor,
        "an actual menu button lights up during the next generation after a multi-batch tool return")
    let unchanged = try Data(contentsOf: URL(fileURLWithPath: path))
    check(unchanged == rollout + returned, "no new rollout output or settlement was needed to restore the number")
}
try checkStreamingMenu()

let agJSON = """
{
  "active": "main",
  "pending": null,
  "accounts": [
    {
      "alias": "main",
      "active": true,
      "stale": false,
      "email": "alpha@example.com",
      "plan": "Google AI Ultra",
      "credits": 0,
      "updated_at": 1796030400,
      "groups": [
        {
          "name": "Gemini",
          "buckets": [
            {"window": "5h", "remaining_fraction": 0.882, "reset_time": "2026-11-30T16:37:59+00:00", "disabled": false},
            {"window": "weekly", "remaining_fraction": 0.866, "reset_time": "2026-12-03T15:00:52+00:00", "disabled": false}
          ]
        },
        {
          "name": "Claude/GPT",
          "buckets": [
            {"window": "5h", "remaining_fraction": 1.0, "reset_time": null, "disabled": false},
            {"window": "weekly", "remaining_fraction": 1.0, "reset_time": null, "disabled": false}
          ]
        }
      ]
    },
    {
      "alias": "backup",
      "active": false,
      "stale": false,
      "email": "beta@example.com",
      "plan": "Google AI Ultra",
      "credits": 250,
      "updated_at": 1796030400,
      "groups": [
        {
          "name": "Gemini",
          "buckets": [
            {"window": "5h", "remaining_fraction": 1.0, "reset_time": "2026-11-30T17:44:59+00:00", "disabled": false},
            {"window": "weekly", "remaining_fraction": 0.254, "reset_time": "2026-12-03T09:47:14+00:00", "disabled": false}
          ]
        },
        {
          "name": "Claude/GPT",
          "buckets": [
            {"window": "5h", "remaining_fraction": 0.0, "reset_time": "2026-11-30T18:00:00+00:00", "disabled": false},
            {"window": "weekly", "remaining_fraction": 0.998, "reset_time": null, "disabled": false}
          ]
        }
      ]
    }
  ]
}
""".data(using: .utf8)!

let parsedAG = AntigravityUsageFetcher.parse(agJSON)
check(parsedAG != nil && parsedAG?.accounts.count == 2, "parses Antigravity JSON")
check(parsedAG?.activeAccount?.alias == "main", "selects only the active Antigravity account for widget display")
check(parsedAG?.activeAccount?.badgePlanText == "ULTRA", "formats Google AI Ultra badge matching Codex plan style")
check(parsedAG?.statusBarSegments == [
    AntigravityStatusSegment(kind: .gemini, text: "87%", isExhausted: false),
    AntigravityStatusSegment(kind: .claude, text: "100%", isExhausted: false)
], "preserves both Gemini and Claude/GPT weekly pools in fixed order for menu bar readout")
check(parsedAG?.accounts[1].groups[1].weekly?.shortPercentText == "99%", "near-full fraction does not round up to 100%")

let dualStatusButton = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4), antigravity: parsedAG)!
check(statusText(dualStatusButton).hasPrefix("\u{FFFC} 85% · 87%/100% \u{FFFC}") && statusText(dualStatusButton).hasSuffix("86 TPS"),
    "menu bar shows Codex and both Antigravity weekly pools in fixed Gemini/Claude order alongside unified TPS")

let codexOnlyButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: parsedAG,
    elements: [.codexQuota, .taskLights, .modelTPS])!
check(statusText(codexOnlyButton).hasPrefix("\u{FFFC} 85% \u{FFFC}") && !statusText(codexOnlyButton).contains("87%") && !statusText(codexOnlyButton).contains("100%") && statusText(codexOnlyButton).hasSuffix("86 TPS"),
    "unchecking Antigravity pools hides them from the menu bar while keeping Codex quota, lights, and TPS")

let codexGeminiButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: parsedAG,
    elements: [.codexQuota, .geminiQuota, .taskLights, .modelTPS])!
check(statusText(codexGeminiButton).hasPrefix("\u{FFFC} 85% · 87% \u{FFFC}") && !statusText(codexGeminiButton).contains("/"),
    "selecting Codex + Gemini omits Claude/GPT and the slash separator")

let geminiOnlyButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: parsedAG,
    elements: [.geminiQuota])!
check(statusText(geminiOnlyButton) == "\u{FFFC} 87%",
    "selecting only Gemini quota renders a compact single-pool readout with no lights or TPS")

let geminiEmptyButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: nil,
    elements: [.geminiQuota])!
check(statusText(geminiEmptyButton) == "\u{FFFC} —",
    "an Antigravity-only selection falls back to a visible dash placeholder when no Antigravity account is active")

let lightsOnlyButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: parsedAG,
    elements: [.taskLights])!
check(lightsOnlyButton.attributedTitle.string == "\u{FFFC}",
    "lights-only mode renders without a leading space or blank title")

let tpsOnlyButton = statusDelegate.readmeSampleStatusButton(
    for: statusSummary, activity: activity(86.4), antigravity: parsedAG,
    elements: [.modelTPS])!
check(!tpsOnlyButton.attributedTitle.string.hasPrefix(" ") && statusText(tpsOnlyButton) == "86 TPS",
    "TPS-only mode renders without a leading space")

let previousStoredElements = UserDefaults.standard.object(forKey: AppDelegate.statusBarElementsKey)
defer {
    if let previousStoredElements {
        UserDefaults.standard.set(previousStoredElements, forKey: AppDelegate.statusBarElementsKey)
    } else {
        UserDefaults.standard.removeObject(forKey: AppDelegate.statusBarElementsKey)
    }
}
_ = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4), antigravity: parsedAG, elements: .all)
let toggleSub = statusDelegate.buildContextMenu().items.first { $0.title == (chinese ? "状态栏展示" : "Menu Bar") }!.submenu!
let toggleItems = toggleSub.items.filter { !$0.isSeparatorItem }
check(toggleItems.count == 5 && toggleItems.allSatisfy { $0.state == .on }, "all five menu-bar elements are checked in .all mode")
for item in toggleItems.dropFirst() {
    statusDelegate.toggleStatusBarElementFromMenu(item)
}
check(statusText(dualStatusButton) == "\u{FFFC} 85%" && AppDelegate.storedStatusBarElements() == [.codexQuota],
    "toggling four items off via the right-click menu leaves only Codex quota visible and persists to UserDefaults")
statusDelegate.toggleStatusBarElementFromMenu(toggleItems[0])
check(statusText(dualStatusButton) == "\u{FFFC} 85%" && AppDelegate.storedStatusBarElements() == [.codexQuota],
    "refuses to uncheck the last remaining status-bar element so the menu bar item never turns invisible")

let reversedExhaustedAGJSON = """
{
  "active": "second",
  "pending": null,
  "accounts": [
    {
      "alias": "second",
      "active": true,
      "cached": false,
      "stale": false,
      "email": "beta@example.com",
      "plan": "Google AI Ultra",
      "credits": 0,
      "updated_at": 1796030400,
      "groups": [
        {
          "name": "Claude/GPT",
          "buckets": [
            {"window": "5h", "remaining_fraction": 0.0, "reset_time": "2026-11-30T18:00:00+00:00", "disabled": false},
            {"window": "weekly", "remaining_fraction": 0.93, "reset_time": "2026-12-08T22:03:00+00:00", "disabled": false}
          ]
        },
        {
          "name": "Gemini",
          "buckets": [
            {"window": "5h", "remaining_fraction": 0.84, "reset_time": "2026-11-30T19:03:00+00:00", "disabled": false},
            {"window": "weekly", "remaining_fraction": 0.96, "reset_time": "2026-12-08T15:01:00+00:00", "disabled": false}
          ]
        }
      ]
    }
  ]
}
""".data(using: .utf8)!
let parsedReversedAG = AntigravityUsageFetcher.parse(reversedExhaustedAGJSON)!
check(parsedReversedAG.statusBarSegments == [
    AntigravityStatusSegment(kind: .gemini, text: "96%", isExhausted: false),
    AntigravityStatusSegment(kind: .claude, text: "93%", isExhausted: true)
], "canonicalizes Gemini before Claude/GPT and flags 5h exhaustion even when weekly remains high")
let exhaustedButton = statusDelegate.readmeSampleStatusButton(for: statusSummary, activity: activity(86.4), antigravity: parsedReversedAG)!
let exhaustedAttr = exhaustedButton.attributedTitle
check(statusText(exhaustedButton).hasPrefix("\u{FFFC} 85% · 96%/93% \u{FFFC}"),
    "menu bar keeps fixed Gemini/Claude order regardless of upstream JSON group order")
let gemRange = (exhaustedAttr.string as NSString).range(of: "96%")
let cldRange = (exhaustedAttr.string as NSString).range(of: "93%")
let gemColor = exhaustedAttr.attribute(.foregroundColor, at: gemRange.location, effectiveRange: nil) as! NSColor
let cldColor = exhaustedAttr.attribute(.foregroundColor, at: cldRange.location, effectiveRange: nil) as! NSColor
check(gemColor.isEqual(NSColor.labelColor) && !cldColor.isEqual(NSColor.labelColor),
    "only the pool with an exhausted 5h or weekly window receives the warning tint")
for mode in [CardThemeMode.dark, .light] {
    let appearance = NSAppearance(named: mode == .dark ? .darkAqua : .aqua)!
    appearance.performAsCurrentDrawingAppearance {
        let rgb = cldColor.usingColorSpace(.sRGB)!
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let lum = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        let contrast = mode == .dark ? (lum + 0.05) / 0.05 : 1.05 / (lum + 0.05)
        check(contrast >= 4.5 && rgb.redComponent > rgb.blueComponent && rgb.redComponent > rgb.greenComponent,
            "exhausted pool warning tint has readable red/coral contrast in \(mode.rawValue) appearance")
    }
}

let mixedVendorRows = [
    ModelActivityRow(model: "claude-sonnet-4-6", tasks: 1, generating: 0, inputTokens: 14000, inputTasks: 1, outputTPS: nil, measuredTasks: 0, toolWaitingTasks: 1),
    ModelActivityRow(model: "gemini-4-carbon-high", tasks: 2, generating: 2, inputTokens: 94300, inputTasks: 2, outputTPS: 31.4, measuredTasks: 2, responseSamples: 4),
    ModelActivityRow(model: "gpt-6.2-sol", tasks: 2, generating: 1, inputTokens: 534100, inputTasks: 2, outputTPS: 49.2, measuredTasks: 1, responseSamples: 3, subagentTasks: 1)
]

for mode in [CardThemeMode.dark, .light] {
    let agController = CodexPanelViewController(
        summary: try readmeSampleSummary(),
        errorText: nil,
        target: sampleTarget,
        resetCreditsAction: sampleAction,
        trainStyleIndex: 0,
        trainStartTime: 0,
        themeMode: mode,
        trainSegmentMask: 0,
        showResetCreditsDetail: true,
        dismissResetCredits: {},
        trainClickAction: {},
        modelActivity: ModelActivitySnapshot(availability: .ready, rows: mixedVendorRows, overallTPS: 38.6),
        antigravity: parsedAG
    )
    let root = agController.view
    root.layoutSubtreeIfNeeded()
    check(root.bounds.height == 446, "dual-provider panel expands to show all three cross-vendor models without footer buttons")
    let card = root.subviews.first { $0 is UsageCardView } as! UsageCardView
    let activity = root.subviews.first { $0 is ModelActivityView }!
    let agScroll = allViews(activity).compactMap { $0 as? NSScrollView }.first!
    check(!agScroll.hasVerticalScroller && agScroll.documentView!.subviews.allSatisfy { $0.frame.maxY <= agScroll.bounds.height },
        "all three cross-vendor model rows are completely visible with no scrollbar")
    let bubble = root.subviews.first { $0 is ResetCreditsBubbleView }!
    check(activity.frame.maxY < card.frame.minY, "ModelActivityView sits cleanly below unified UsageCardView")
    check(bubble.frame.minY > activity.frame.maxY && bubble.frame.maxY < root.bounds.height, "reset-credits bubble opens cleanly without colliding with ModelActivityView")
    let allStrings = allViews(root).compactMap { ($0 as? NSTextField)?.stringValue }
    check(!allStrings.contains { $0.contains("backup") || $0.contains("beta@example.com") }, "parked Antigravity accounts are never rendered in the widget")
    check(allStrings.contains("claude-sonnet-4-6") && allStrings.contains("gemini-4-carbon-high") && allStrings.contains("gpt-6.2-sol"),
        "local model TPS lists models across all vendors together without vendor segregation")
    try writeReadmeSamplePNG(view: root, to: output.appendingPathComponent("antigravity-\(mode.rawValue).png"))
}

print("model-activity-panel (\(L10n.shared.effectiveCode)): \(checks) assertions passed")
