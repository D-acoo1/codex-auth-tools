import AppKit

@MainActor
final class ModelActivityView: NSView {
    static let rowStride: CGFloat = 34
    static let chromeHeight: CGFloat = 40
    static let defaultMaxVisibleRows = 12

    static func preferredHeight(forRowCount count: Int, maxVisibleRows: Int = defaultMaxVisibleRows) -> CGFloat {
        let slots = max(2, min(count, max(2, maxVisibleRows)))
        return chromeHeight + CGFloat(slots) * rowStride
    }

    private let scroll = NSScrollView()
    private final class Document: NSView { override var isFlipped: Bool { true } }
    private let content = Document()
    private let empty = NSTextField(labelWithString: "")
    private var titleLabel: NSTextField?
    private var samplingHint: NSTextField?
    private var footerLabel: NSTextField?
    private var rowViews: [String: Row] = [:]
    private var orderedModels: [String] = []
    private var lastSnapshot: ModelActivitySnapshot?
    private var maxVisibleRows: Int
    private let chinese = L10n.shared.effectiveCode.hasPrefix("zh")
    private let primary: NSColor
    private let secondary: NSColor
    private let light: Bool

    init(frame: NSRect, primary: NSColor, secondary: NSColor, light: Bool, maxVisibleRows: Int = defaultMaxVisibleRows) {
        self.primary = primary; self.secondary = secondary; self.light = light
        self.maxVisibleRows = max(2, maxVisibleRows)
        super.init(frame: frame)
        let title = field(chinese ? "本机模型 TPS" : "Local model TPS", frame: .zero, weight: .semibold)
        addSubview(title)
        titleLabel = title
        let hint = field(chinese ? "近1分钟平均" : "1-minute average", frame: .zero, color: secondary, alignment: .right)
        addSubview(hint)
        samplingHint = hint
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = content
        addSubview(scroll)
        empty.font = .systemFont(ofSize: 11)
        empty.textColor = secondary
        empty.alignment = .center
        addSubview(empty)
        let footer = field(chinese ? "TPS = 每秒输出 token 数" : "TPS = output tokens per second", frame: .zero, size: 9, color: secondary)
        addSubview(footer)
        footerLabel = footer
        needsLayout = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let listHeight = max(Self.rowStride * 2, bounds.height - Self.chromeHeight)
        titleLabel?.frame = NSRect(x: 0, y: bounds.height - 19, width: 170, height: 16)
        samplingHint?.frame = NSRect(x: 180, y: bounds.height - 19, width: max(0, bounds.width - 180), height: 16)
        scroll.frame = NSRect(x: 0, y: 19, width: bounds.width, height: listHeight)
        empty.frame = NSRect(x: 0, y: 19 + floor((listHeight - 24) / 2), width: bounds.width, height: 24)
        footerLabel?.frame = NSRect(x: 0, y: 2, width: bounds.width, height: 14)

        let needsScroll = orderedModels.count > maxVisibleRows
        if scroll.hasVerticalScroller != needsScroll {
            scroll.hasVerticalScroller = needsScroll
        }
        content.frame = NSRect(x: 0, y: 0, width: scroll.bounds.width, height: max(listHeight, CGFloat(orderedModels.count) * Self.rowStride))
        for (index, model) in orderedModels.enumerated() {
            guard let row = rowViews[model] else { continue }
            row.reservesScrollerInset = needsScroll
            row.frame = NSRect(x: 0, y: CGFloat(index) * Self.rowStride, width: content.bounds.width, height: 32)
        }
        if !needsScroll && scroll.contentView.bounds.origin != .zero {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    func update(_ snapshot: ModelActivitySnapshot, maxVisibleRows: Int? = nil) {
        var limitChanged = false
        if let maxVisibleRows {
            let clamped = max(2, maxVisibleRows)
            if clamped != self.maxVisibleRows {
                self.maxVisibleRows = clamped
                limitChanged = true
            }
        }
        if snapshot == lastSnapshot {
            if limitChanged {
                needsLayout = true
                layoutSubtreeIfNeeded()
            }
            return
        }
        lastSnapshot = snapshot
        samplingHint?.stringValue = snapshot.availability == .unavailable
            ? (chinese ? "发现受限" : "Discovery unavailable") : (chinese ? "近1分钟平均" : "1-minute average")
        orderedModels = snapshot.rows.map(\.model)
        let models = Set(orderedModels)
        for model in Array(rowViews.keys) where !models.contains(model) { rowViews.removeValue(forKey: model)?.removeFromSuperview() }
        for data in snapshot.rows {
            let row = rowViews[data.model] ?? Row(primary: primary, secondary: secondary, light: light)
            if row.superview == nil { content.addSubview(row); rowViews[data.model] = row }
            row.update(data, chinese: chinese)
        }
        empty.isHidden = !snapshot.rows.isEmpty
        scroll.isHidden = snapshot.rows.isEmpty
        switch snapshot.availability {
        case .starting: empty.stringValue = chinese ? "正在读取本机活动…" : "Reading local activity…"
        case .unavailable: empty.stringValue = chinese ? "暂时无法读取本机活动" : "Local activity is unavailable"
        case .ready: empty.stringValue = chinese ? "当前没有活动模型" : "No active models"
        }
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func field(_ text: String, frame: NSRect, size: CGFloat = 11, weight: NSFont.Weight = .regular, color: NSColor? = nil, alignment: NSTextAlignment = .left) -> NSTextField {
        let value = NSTextField(labelWithString: text)
        value.frame = frame; value.font = .systemFont(ofSize: size, weight: weight)
        value.textColor = color ?? primary; value.alignment = alignment
        return value
    }

    private final class Row: NSView {
        let name = NSTextField(labelWithString: "")
        let status = NSTextField(labelWithString: "")
        let input = NSTextField(labelWithString: "")
        let output = NSTextField(labelWithString: "")
        let secondary: NSColor
        let outputTint: NSColor
        var reservesScrollerInset = false {
            didSet { if oldValue != reservesScrollerInset { needsLayout = true } }
        }

        init(primary: NSColor, secondary: NSColor, light: Bool) {
            self.secondary = secondary
            outputTint = light ? NSColor(calibratedRed: 0.50, green: 0.26, blue: 0.67, alpha: 1) : .systemPurple
            super.init(frame: .zero)
            for field in [name, status, input, output] { addSubview(field) }
            name.font = .systemFont(ofSize: 11, weight: .medium)
            name.textColor = primary; name.lineBreakMode = .byTruncatingMiddle
            status.font = .systemFont(ofSize: 9); status.textColor = secondary; status.alignment = .right
            input.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
            input.textColor = secondary; input.alignment = .left
            output.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
            output.alignment = .right
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func layout() {
            super.layout()
            let width = max(0, bounds.width - (reservesScrollerInset ? 14 : 0))
            name.frame = NSRect(x: 0, y: 17, width: width * 0.55, height: 14)
            status.frame = NSRect(x: width * 0.55, y: 17, width: width * 0.45, height: 14)
            input.frame = NSRect(x: 0, y: 0, width: width * 0.42, height: 16)
            output.frame = NSRect(x: width * 0.42, y: 0, width: width * 0.58, height: 16)
        }

        func update(_ row: ModelActivityRow, chinese: Bool) {
            name.stringValue = row.model
            name.toolTip = row.model
            status.stringValue = chinese
                ? "\(row.tasks) 任务 · " + (row.generating == 0 ? (row.toolWaitingTasks == row.tasks ? "工具等待" : "等待输出") : "\(row.generating) 生成中")
                : "\(row.tasks) task\(row.tasks == 1 ? "" : "s") · " + (row.generating == 0 ? (row.toolWaitingTasks == row.tasks ? "tools" : "awaiting output") : "\(row.generating) generating")
            if row.subagentTasks > 0 {
                let main = row.tasks - row.subagentTasks
                status.stringValue = chinese
                    ? "\(main) 任务 + \(row.subagentTasks) 子任务"
                    : "\(main) chats + \(row.subagentTasks) agents"
            }
            if row.quietTasks == row.tasks {
                status.stringValue = chinese ? "\(row.tasks) 任务 · 等待更新" : "\(row.tasks) tasks · quiet"
            } else if row.quietTasks > 0 {
                status.stringValue += chinese ? " · \(row.quietTasks) 待确认" : " · \(row.quietTasks) quiet"
            }
            status.toolTip = status.stringValue
            let inputCoverage = row.inputTasks > 0 && row.inputTasks < row.tasks ? " [\(row.inputTasks)/\(row.tasks)]" : ""
            input.stringValue = (chinese ? "输入 " : "Input ") + (row.inputTokens.map(Self.compact) ?? "—") + " tok" + inputCoverage
            input.toolTip = row.inputTokens.map { chinese ? "\($0) 个输入 token（非 TPS）" : "\($0) input tokens (not TPS)" }
            output.stringValue = (row.outputTPS.map { "≈ " + String(format: "%.0f", $0) } ?? "—") + " TPS"
            output.toolTip = chinese
                ? "\(row.responseSamples) 次有效响应 · \(row.measuredTasks) 个生成中任务"
                : "\(row.responseSamples) valid responses · \(row.measuredTasks) generating tasks"
            output.textColor = row.outputTPS == nil || row.generating == 0 ? secondary : outputTint
            needsLayout = true
        }

        private static func compact(_ number: Int) -> String {
            if number >= 1_000_000 { return String(format: "%.1fM", Double(number) / 1_000_000) }
            if number >= 1_000 { return String(format: "%.1fk", Double(number) / 1_000) }
            return String(number)
        }
    }
}
