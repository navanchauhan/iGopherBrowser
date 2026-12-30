import Foundation
import UniformTypeIdentifiers
#if canImport(AppKit) && !os(Linux)
import AppKit
#endif

public typealias LocalizedStringKey = String
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public extension String.StringInterpolation {
    mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) {
        switch style {
        case .date:
            appendLiteral(DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .none))
        case .time:
            appendLiteral(DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short))
        case .relative:
            let seconds = Int(Date().timeIntervalSince(date))
            switch abs(seconds) {
            case 0..<60:
                appendLiteral("now")
            case 60..<3600:
                appendLiteral("\(abs(seconds) / 60)m")
            case 3600..<86_400:
                appendLiteral("\(abs(seconds) / 3600)h")
            default:
                appendLiteral("\(abs(seconds) / 86_400)d")
            }
        }
    }
}

struct _LazyViewport {
    let axis: _Axis
    let offset: Int
    let extent: Int
}

enum _LazyPlaceholderMode {
    case compressed
    case individual
}

struct _LazyRealization {
    let range: Range<Int>
    let placeholderMode: _LazyPlaceholderMode
}

public struct Text: View, _PrimitiveView {
    public typealias Body = Never
    public let content: String
    var _segments: [_TextSegment]?

    public enum Case: Sendable {
        case uppercase
        case lowercase
    }

    public enum TruncationMode: Sendable {
        case head
        case tail
        case middle
    }

    public enum DateStyle: Sendable {
        case date
        case time
        case relative
    }

    public init(_ content: String) {
        self.content = content
        self._segments = nil
    }

    public init(_ date: Date, style: DateStyle) {
        switch style {
        case .date:
            self.content = DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .none)
        case .time:
            self.content = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
        case .relative:
            let seconds = Int(Date().timeIntervalSince(date))
            switch abs(seconds) {
            case 0..<60:
                self.content = "now"
            case 60..<3600:
                self.content = "\(abs(seconds) / 60)m"
            case 3600..<86_400:
                self.content = "\(abs(seconds) / 3600)h"
            default:
                self.content = "\(abs(seconds) / 86_400)d"
            }
        }
        self._segments = nil
    }

    init(_content: String, segments: [_TextSegment]) {
        self.content = _content
        self._segments = segments
    }

    public init(_ image: Image) {
        // SwiftUI supports `Text(Image(...))` for inline symbols. Use the same terminal
        // symbol mapping as standalone `Image(systemName:)` rendering so inline icons
        // don't leak raw SF Symbol names like "folder" or "doc.plaintext".
        self.content = _terminalSymbolString(image.name)
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let truncMode = env.truncationMode
        if let segments = _segments {
            // Concatenated text with per-segment styling (F14)
            let transformed = segments.map { seg -> _StyledTextSegment in
                var s = seg.content
                if let tc = env.textCase {
                    switch tc {
                    case .uppercase: s = s.uppercased()
                    case .lowercase: s = s.lowercased()
                    }
                }
                return _StyledTextSegment(s, fg: seg.fg?._resolvingTint(env), bold: seg.isBold, italic: seg.isItalic)
            }
            let node: _VNode = .styledText(transformed)
            if truncMode != .tail {
                return .truncatedText(transformed.map(\.content).joined(), mode: truncMode)
            }
            return node
        }
        var transformedContent = content
        if let tc = env.textCase {
            switch tc {
            case .uppercase: transformedContent = content.uppercased()
            case .lowercase: transformedContent = content.lowercased()
            }
        }
        let node = _applyTextEnvironment(content: transformedContent, env: env)
        if truncMode != .tail {
            return .truncatedText(transformedContent, mode: truncMode)
        }
        return node
    }

    private func applyingForeground(_ color: Color) -> Text {
        let segments = (_segments ?? [_TextSegment(content)]).map {
            _TextSegment($0.content, fg: color, bold: $0.isBold, italic: $0.isItalic)
        }
        return Text(_content: segments.map(\.content).joined(), segments: segments)
    }

    public func foregroundColor(_ color: Color) -> Text {
        applyingForeground(color)
    }

    public func foregroundColor(_ color: Color?) -> Text {
        guard let color else { return self }
        return applyingForeground(color)
    }

    public func foregroundStyle(_ color: Color) -> Text {
        applyingForeground(color)
    }

    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text {
        if let color = style as? Color {
            return applyingForeground(color)
        }
        return self
    }

    public func font(_ font: Font?) -> Text {
        _ = font
        return self
    }

    public func lineSpacing(_ spacing: CGFloat) -> Text {
        _ = spacing
        return self
    }
}

// Text segment for Text + Text concatenation
public struct _TextSegment {
    let content: String
    let fg: Color?
    let isBold: Bool
    let isItalic: Bool

    init(_ content: String, fg: Color? = nil, bold: Bool = false, italic: Bool = false) {
        self.content = content
        self.fg = fg
        self.isBold = bold
        self.isItalic = italic
    }
}

@MainActor
public func + (lhs: Text, rhs: Text) -> Text {
    let leftSegs = lhs._segments ?? [_TextSegment(lhs.content)]
    let rightSegs = rhs._segments ?? [_TextSegment(rhs.content)]
    let allSegs = leftSegs + rightSegs
    let joined = allSegs.map(\.content).joined()
    return Text(_content: joined, segments: allSegs)
}

public struct Image: View, _PrimitiveView {
    public typealias Body = Never

    let name: String

    public init(systemName: String) {
        self.name = systemName
    }

    public init(_ name: String) {
        self.name = name
    }

#if canImport(AppKit) && !os(Linux)
    public init(nsImage: NSImage) {
        if let data = nsImage._omniPNGRepresentation() {
            self.name = _OmniImageRegistry.store(data)
        } else {
            self.name = nsImage.name() ?? "photo"
        }
    }
#endif

    public func resizable(
        capInsets: EdgeInsets = EdgeInsets(),
        resizingMode: ImageResizingMode = .stretch
    ) -> Image {
        _ = capInsets
        _ = resizingMode
        return self
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        .image(name)
    }
}

public struct DropInfo: @unchecked Sendable {
    public let location: CGPoint
    public let itemProviders: [NSItemProvider]

    public init(location: CGPoint = .zero, itemProviders: [NSItemProvider] = []) {
        self.location = location
        self.itemProviders = itemProviders
    }

    public func hasItemsConforming(to types: [UTType]) -> Bool {
        guard !types.isEmpty else { return !itemProviders.isEmpty }
        return itemProviders.contains { provider in
            Self.provider(provider, conformsToAny: types)
        }
    }

    public func itemProviders(for types: [UTType]) -> [NSItemProvider] {
        guard !types.isEmpty else { return itemProviders }
        return itemProviders.filter { Self.provider($0, conformsToAny: types) }
    }

    private static func provider(_ provider: NSItemProvider, conformsToAny types: [UTType]) -> Bool {
        types.contains { provider.hasItemConformingToTypeIdentifier($0.identifier) }
    }
}

extension DropOperation: @unchecked Sendable {}

public struct DropProposal: Sendable {
    public let operation: DropOperation?
    public init(operation: DropOperation? = nil) {
        self.operation = operation
    }
}

public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
    func performDrop(info: DropInfo) -> Bool
}

public extension DropDelegate {
    func validateDrop(info: DropInfo) -> Bool { true }
    func dropEntered(info: DropInfo) {}
    func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    func dropExited(info: DropInfo) {}
}

public enum ImageResizingMode: Hashable, Sendable {
    case tile
    case stretch
}

public struct Spacer: View, _PrimitiveView {
    public typealias Body = Never
    public init() {}
    public init(minLength: CGFloat? = nil) { self.init() }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode { .spacer }
}

public struct Divider: View, _PrimitiveView {
    public typealias Body = Never
    public init() {}

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode { .divider }
}

public struct ScrollView<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let axes: Axis.Set
    let showsIndicators: Bool
    let content: Content
    let actionScopePath: [Int]

    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)

        // ScrollView is a container; it should not participate in tab focus order.
        // Wheel routing uses `scrollRegions` hit-testing and does not require focus.
        let id = runtime._registerAction({}, path: actionScopePath)

        let axis: _Axis = axes.contains(.horizontal) && !axes.contains(.vertical) ? .horizontal : .vertical
        // Use the appropriate offset for the scroll axis
        let offset = axis == .horizontal
            ? runtime._getScrollOffsetX(path: controlPath)
            : runtime._getScrollOffset(path: controlPath)

        let renderSize = _UIRuntime._currentRenderSize ?? _Size(width: 80, height: 24)
        let viewport = _LazyViewport(
            axis: axis,
            offset: offset,
            extent: axis == .horizontal ? renderSize.width : renderSize.height
        )
        let child = _UIRuntime.$_currentScrollViewport.withValue(viewport) {
            ctx.buildChild(content)
        }

        return .scrollView(
            id: id,
            path: controlPath,
            isFocused: isFocused,
            axis: axis,
            offset: offset,
            content: child
        )
    }
}

public struct ScrollViewProxy {
    let _scrollTo: (AnyHashable, Alignment?) -> Void

    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        _ = anchor
        _scrollTo(AnyHashable(id), nil)
    }
}

public struct ScrollViewReader<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let content: (ScrollViewProxy) -> Content

    public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) {
        self.content = content
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let scopePath = ctx.path
        let proxy = ScrollViewProxy(_scrollTo: { id, anchor in
            runtime._requestScrollTo(id: id, anchor: anchor, scopePath: scopePath)
        })
        return _UIRuntime.$_currentScrollReaderScopePath.withValue(scopePath) {
            ctx.buildChild(content(proxy))
        }
    }
}

public struct GeometryProxy: Sendable {
    public let size: CGSize

    public func frame(in coordinateSpace: CoordinateSpace) -> CGRect {
        _ = coordinateSpace
        return CGRect(origin: .zero, size: size)
    }
}

public struct Anchor<Value> {
    public let value: Value
}

public enum _AnchorSource {
    case bounds
}

extension Anchor where Value == CGRect {
    public static var bounds: _AnchorSource { .bounds }
}

public struct GeometryReader<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let content: (GeometryProxy) -> Content

    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) {
        self.content = content
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        // SwiftUI's GeometryReader provides the proposed size of its container.
        // We approximate this with the current render size (terminal grid).
        let rs = _UIRuntime._currentRenderSize ?? _Size(width: 0, height: 0)
        let proxy = GeometryProxy(size: CGSize(width: CGFloat(rs.width), height: CGFloat(rs.height)))
        return ctx.buildChild(content(proxy))
    }
}

public struct NavigationView<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let root = ctx.buildChild(NavigationStack { content })
        switch env.navigationViewStyleKind {
        case .automatic, .default:
            return root
        case .column, .doubleColumn:
            return .stack(axis: .horizontal, spacing: 1, children: [
                .style(fg: .secondary, bg: nil, child: .text("▏")),
                root,
            ])
        }
    }
}

public struct DatePicker<Label: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let selection: Binding<Date>
    let actionScopePath: [Int]

    public init(selection: Binding<Date>, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, selection: Binding<Date>) where Label == Text {
        self.label = Text(title)
        self.selection = selection
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let renderedLabel = _menuLabelText(from: ctx.buildChild(label))
        let title = renderedLabel.isEmpty ? "Date" : renderedLabel
        let calendar = Calendar.current
        let formatted = _formattedDatePickerDate(selection.wrappedValue, style: env.datePickerStyleKind)
        let setID = runtime._registerDateSetter({ timestamp in
            selection.wrappedValue = Date(timeIntervalSince1970: timestamp)
        }, path: actionScopePath)
        let controls = HStack(spacing: 1) {
            Button("-") {
                selection.wrappedValue = calendar.date(byAdding: .day, value: -1, to: selection.wrappedValue) ?? selection.wrappedValue
            }
            Text(formatted)
            Button("+") {
                selection.wrappedValue = calendar.date(byAdding: .day, value: 1, to: selection.wrappedValue) ?? selection.wrappedValue
            }
        }
        let fallback: _VNode
        switch env.datePickerStyleKind {
        case .graphical:
            fallback = ctx.buildChild(
                GroupBox {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 1) { Image(systemName: "calendar"); Text(title) }
                        controls
                    }
                }
            )
        case .compact, .field, .stepperField, .automatic:
            fallback = ctx.buildChild(
                HStack(spacing: 1) {
                    Text("\(title):")
                    controls
                }
            )
        }
        return .tagged(
            value: AnyHashable(_DatePickerRole(
                label: title,
                value: formatted,
                timestamp: selection.wrappedValue.timeIntervalSince1970,
                setActionID: setID.raw
            )),
            label: fallback
        )
    }
}

public struct Gauge<Label: View, CurrentValueLabel: View>: View, _PrimitiveView {
    public typealias Body = Never

    let value: Double
    let bounds: ClosedRange<Double>
    let label: Label
    let currentValueLabel: CurrentValueLabel

    public init(value: Double, in bounds: ClosedRange<Double> = 0...1, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        self.value = value
        self.bounds = bounds
        self.label = label()
        self.currentValueLabel = currentValueLabel()
    }

    public init(value: Double, in bounds: ClosedRange<Double> = 0...1, @ViewBuilder label: () -> Label) where CurrentValueLabel == EmptyView {
        self.value = value
        self.bounds = bounds
        self.label = label()
        self.currentValueLabel = EmptyView()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let styleKind = env.gaugeStyleKind
        let denom = bounds.upperBound - bounds.lowerBound
        let pct = denom == 0 ? 0 : Swift.max(0, Swift.min(1, (value - bounds.lowerBound) / denom))
        let renderedLabel = _menuLabelText(from: ctx.buildChild(label))
        let renderedCurrentValue = _menuLabelText(from: ctx.buildChild(currentValueLabel))
        let percentText = Int((pct * 100).rounded()).formatted(.number)
        let summary = renderedCurrentValue.isEmpty ? "\(percentText)%" : renderedCurrentValue
        let title = renderedLabel.isEmpty ? "Gauge" : renderedLabel

        switch styleKind {
        case .accessoryCircular:
            // Compact circular: value only
            return ctx.buildChild(Text("(\(summary))"))
        case .accessoryLinear:
            // Compact linear: progress bar only, no label
            return ctx.buildChild(
                VStack(alignment: .leading, spacing: 0) {
                    ProgressView(value: pct, total: 1)
                    Text(summary).foregroundStyle(.secondary)
                }
            )
        default:
            // .automatic, .default, .linearCapacity
            return ctx.buildChild(
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    ProgressView(value: pct, total: 1)
                    Text(summary).foregroundStyle(.secondary)
                }
            )
        }
    }
}

public enum AsyncImagePhase {
    case empty
    case success(Image)
    case failure(String)
}

public struct AsyncImage<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    @State private var didAttemptLoad = false
    @State private var didLoadSucceed = false
    @State private var failureDescription: String? = nil
    @State private var loadedFilename: String? = nil

    let url: URL?
    let content: (AsyncImagePhase) -> Content

    /// Maximum allowed response size: 10 MB.
    private static var _maxResponseBytes: Int { 10 * 1024 * 1024 }
    /// Request timeout: 10 seconds.
    private static var _timeoutInterval: TimeInterval { 10 }

    public init(url: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.content = content
    }

    public init(url: URL?) where Content == _AsyncImageDefaultContent {
        self.url = url
        self.content = { phase in
            _AsyncImageDefaultContent(phase: phase, url: url)
        }
    }

    /// Validate that the URL uses an allowed scheme (http or https only).
    private static func _validateURL(_ url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased() else {
            return "No URL scheme"
        }
        guard scheme == "http" || scheme == "https" else {
            return "Unsupported URL scheme '\(scheme)' (only http/https allowed)"
        }
        return nil
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        if let url, !didAttemptLoad, !didLoadSucceed, failureDescription == nil {
            let path = ctx.path
            ctx.runtime._registerTask(path: path) {
                didAttemptLoad = true

                // Security: reject non-http(s) URLs
                if let error = AsyncImage._validateURL(url) {
                    failureDescription = error
                    return
                }

                do {
                    var request = URLRequest(url: url)
                    request.timeoutInterval = AsyncImage._timeoutInterval

                    let (data, response) = try await URLSession.shared.data(for: request)

                    // Enforce 10 MB max response size
                    if data.count > AsyncImage._maxResponseBytes {
                        failureDescription = "Response too large (\(data.count) bytes, max \(AsyncImage._maxResponseBytes))"
                        return
                    }

                    // Check HTTP status code
                    if let httpResponse = response as? HTTPURLResponse,
                       !(200..<300).contains(httpResponse.statusCode) {
                        failureDescription = "HTTP \(httpResponse.statusCode)"
                        return
                    }

                    didLoadSucceed = true
                    loadedFilename = url.lastPathComponent
                    failureDescription = nil
                } catch {
                    failureDescription = error.localizedDescription
                }
            }
        }
        let phase: AsyncImagePhase
        if url == nil {
            phase = .empty
        } else if let failureDescription {
            phase = .failure(failureDescription)
        } else if didLoadSucceed {
            phase = .success(Image(systemName: "photo"))
        } else {
            phase = .empty
        }
        return ctx.buildChild(content(phase))
    }
}

/// Default content view for AsyncImage when no custom content closure is provided.
/// Shows contextual placeholder text for each loading phase in the terminal.
public struct _AsyncImageDefaultContent: View, _PrimitiveView {
    public typealias Body = Never

    let phase: AsyncImagePhase
    let url: URL?

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        switch phase {
        case .empty:
            if url == nil {
                return .text("[No image]")
            }
            return .text("[Loading...]")
        case .success:
            let filename = url?.lastPathComponent ?? "image"
            return .text("[img: \(filename)]")
        case .failure(let description):
            return .text("[Error: \(description)]")
        }
    }
}

public struct TimelineView<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    @State private var now: Date = Date()

    public struct Context: Sendable {
        public enum Cadence: Sendable {
            case live
            case seconds
            case minutes
        }

        public let date: Date
        public let cadence: Cadence
    }

    let content: (Context) -> Content
    let tickInterval: UInt64 // nanoseconds
    let cadence: Context.Cadence

    public init(content: @escaping (Context) -> Content) {
        self.content = content
        self.tickInterval = 1_000_000_000
        self.cadence = .seconds
    }

    public init(_ schedule: Any = (), content: @escaping (Context) -> Content) {
        self.content = content
        // Determine tick interval from schedule type
        let typeName = String(describing: type(of: schedule))
        if typeName.contains("AnimationTimeline") {
            self.tickInterval = 16_000_000 // ~60fps
            self.cadence = .live
        } else {
            // Try extracting timeInterval via Mirror for unknown schedule types
            let mirror = Mirror(reflecting: schedule)
            if let interval = mirror.children.first(where: { $0.label == "timeInterval" })?.value as? Double, interval > 0 {
                self.tickInterval = UInt64(interval * 1_000_000_000)
                self.cadence = interval < 1.0 ? .live : (interval < 60.0 ? .seconds : .minutes)
            } else {
                self.tickInterval = 1_000_000_000
                self.cadence = .seconds
            }
        }
    }

    public init<V: View>(_ schedule: PeriodicTimelineSchedule, @ViewBuilder content: @escaping (Context) -> V) where Content == AnyView {
        self.content = { AnyView(content($0)) }
        self.tickInterval = UInt64(max(0.001, schedule.interval) * 1_000_000_000)
        self.cadence = .seconds
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let path = ctx.path
        let interval = tickInterval
        ctx.runtime._registerTask(path: path) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard !Task.isCancelled else { break }
                now = Date()
            }
        }
        let renderDate = Swift.max(now, Date())
        return ctx.buildChild(content(Context(date: renderDate, cadence: cadence)))
    }
}

public struct PeriodicTimelineSchedule: Sendable {
    public let startDate: Date
    public let interval: TimeInterval

    public init(from startDate: Date, by interval: TimeInterval) {
        self.startDate = startDate
        self.interval = interval
    }

    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule {
        PeriodicTimelineSchedule(from: startDate, by: interval)
    }
}

public struct ProgressView: View, _PrimitiveView {
    public typealias Body = Never

    let label: String?
    let value: Double?
    let total: Double

    public init() {
        self.label = nil
        self.value = nil
        self.total = 1.0
    }

    public init(_ title: String) {
        self.label = title
        self.value = nil
        self.total = 1.0
    }

    public init(value: Double?, total: Double = 1.0) {
        self.label = nil
        self.value = value
        self.total = total
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        _ = ctx
        if let value {
            let denom = total == 0 ? 1 : total
            let pct = Swift.max(0, Swift.min(1, value / denom))
            let filled = Int((pct * 10).rounded())
            let bar = String(repeating: "#", count: filled) + String(repeating: "-", count: Swift.max(0, 10 - filled))
            let fallback = _VNode.text("[\(bar)] \(Int((pct * 100).rounded()))%")
            return .tagged(
                value: AnyHashable(_ProgressRole(label: label ?? "", fraction: pct)),
                label: fallback
            )
        }

        let glyphs = ["-", "\\", "|", "/"]
        let tick = Int(Date().timeIntervalSinceReferenceDate * 8)
        let spinner = glyphs[tick % glyphs.count]
        let title = label ?? "Loading"
        return .tagged(
            value: AnyHashable(_ProgressRole(label: title, fraction: nil)),
            label: .text("\(spinner) \(title)")
        )
    }
}

private struct _AnySelectionAdapter {
    let get: () -> AnyHashable?
    let set: (AnyHashable) -> Void
}

private func _listSelectionTag(from node: _VNode) -> (value: AnyHashable, label: _VNode)? {
    switch node {
    case .tagged(let value, let label):
        return (value, label)
    case .identified(let id, let readerScopePath, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .identified(id: id, readerScopePath: readerScopePath, child: tagged.label))
    case .style(let fg, let bg, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .style(fg: fg, bg: bg, child: tagged.label))
    case .textStyled(let style, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .textStyled(style: style, child: tagged.label))
    case .contentShapeRect(let kind, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .contentShapeRect(kind: kind, child: tagged.label))
    case .clip(let kind, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .clip(kind: kind, child: tagged.label))
    case .shadow(let child, let color, let radius, let x, let y):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .shadow(child: tagged.label, color: color, radius: radius, x: x, y: y))
    case .glass(let style, let shape, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .glass(style: style, shape: shape, child: tagged.label))
    case .crt(let style, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .crt(style: style, child: tagged.label))
    case .background(let child, let background):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .background(child: tagged.label, background: background))
    case .overlay(let child, let overlay):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .overlay(child: tagged.label, overlay: overlay))
    case .elevated(let zOffset, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .elevated(zOffset: zOffset, child: tagged.label))
    case .modalOverlay(let scrim, let maxWidth, let maxHeight, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .modalOverlay(scrim: scrim, maxWidth: maxWidth, maxHeight: maxHeight, child: tagged.label))
    case .frame(let width, let height, let minWidth, let maxWidth, let minHeight, let maxHeight, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .frame(width: width, height: height, minWidth: minWidth, maxWidth: maxWidth, minHeight: minHeight, maxHeight: maxHeight, child: tagged.label))
    case .edgePadding(let top, let leading, let bottom, let trailing, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .edgePadding(top: top, leading: leading, bottom: bottom, trailing: trailing, child: tagged.label))
    case .offset(let x, let y, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .offset(x: x, y: y, child: tagged.label))
    case .opacity(let opacity, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .opacity(opacity, child: tagged.label))
    case .hover(let id, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .hover(id: id, child: tagged.label))
    case .gestureTarget(let id, let dragID, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .gestureTarget(id: id, dragID: dragID, child: tagged.label))
    case .dragSource(let id, let dragID, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .dragSource(id: id, dragID: dragID, child: tagged.label))
    case .fixedSize(let horizontal, let vertical, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .fixedSize(horizontal: horizontal, vertical: vertical, child: tagged.label))
    case .layoutPriority(let priority, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .layoutPriority(priority, child: tagged.label))
    case .aspectRatio(let ratio, let contentMode, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .aspectRatio(ratio, contentMode: contentMode, child: tagged.label))
    case .alignmentGuide(let alignment, let offset, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .alignmentGuide(alignment: alignment, offset: offset, child: tagged.label))
    case .textCase(let textCase, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .textCase(textCase, child: tagged.label))
    case .blur(let radius, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .blur(radius: radius, child: tagged.label))
    case .badge(let text, let child):
        guard let tagged = _listSelectionTag(from: child) else { return nil }
        return (tagged.value, .badge(text: text, child: tagged.label))
    default:
        return nil
    }
}

public struct List<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    private let content: Content
    private let selection: _AnySelectionAdapter?
    private let actionScopePath: [Int]
    private let customRowBuilder: ((inout _BuildContext) -> [_VNode])?

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.customRowBuilder = nil
    }

    @_disfavoredOverload
    public init<SelectionValue: Hashable>(
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.selection = _AnySelectionAdapter(
            get: { AnyHashable(selection.wrappedValue) },
            set: { any in
                if let typed = any.base as? SelectionValue {
                    selection.wrappedValue = typed
                }
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.customRowBuilder = nil
    }

    public init<SelectionValue: Hashable>(
        selection: Binding<SelectionValue?>,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.selection = _AnySelectionAdapter(
            get: {
                guard let value = selection.wrappedValue else { return nil }
                return AnyHashable(value)
            },
            set: { any in
                selection.wrappedValue = any.base as? SelectionValue
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.customRowBuilder = nil
    }

    public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Content == ForEach<Data, ID, RowContent> {
        self.content = ForEach(data, id: id, content: rowContent)
        self.selection = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.customRowBuilder = nil
    }

    public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, RowContent> {
        self.content = ForEach(data, content: rowContent)
        self.selection = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.customRowBuilder = nil
    }

    public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data,
        children: KeyPath<Data.Element, Data?>,
        @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, RowContent> {
        self.content = ForEach(data, content: rowContent)
        self.selection = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
        var flattenedRows: [(Data.Element, Int)] = []

        func collectRows(_ nodes: Data, depth: Int) {
            for element in nodes {
                flattenedRows.append((element, depth))
                if let childrenNodes = element[keyPath: children], !childrenNodes.isEmpty {
                    collectRows(childrenNodes, depth: depth + 1)
                }
            }
        }

        collectRows(data, depth: 0)
        self.customRowBuilder = { ctx in
            var rows: [_VNode] = []
            rows.reserveCapacity(flattenedRows.count)
            for (element, depth) in flattenedRows {
                var rowNode = ctx.buildChild(rowContent(element))
                if depth > 0 {
                    let padding = String(repeating: "  ", count: depth)
                    rowNode = .stack(axis: .horizontal, spacing: 0, children: [.text(padding), rowNode])
                }
                rows.append(rowNode)
            }
            return rows
        }
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)
        let id = runtime._registerAction({}, path: actionScopePath)
        let offset = runtime._getScrollOffset(path: controlPath)

        let rows = customRowBuilder?(&ctx) ?? _flatten(ctx.buildChild(content))
        let selected = selection?.get()
        var rowIndex = 0
        var renderedRows: [_VNode] = []
        renderedRows.reserveCapacity(rows.count * 2)

        for (index, row) in rows.enumerated() {
            var rowNode: _VNode
            if let selection, let tagged = _listSelectionTag(from: row) {
                let value = tagged.value
                let path = controlPath + [10_000 + rowIndex]
                rowIndex += 1
                let actionID = runtime._registerAction({
                    runtime._setFocus(path: path)
                    selection.set(value)
                }, path: actionScopePath)
                runtime._registerFocusable(path: path, activate: actionID)

                var rowLabel = tagged.label
                if selected == value {
                    let tint = env.tint ?? .accentColor
                    if env.listStyleKind == .sidebar {
                        rowLabel = .style(fg: Color.white, bg: tint, child: .edgePadding(top: 0, leading: 1, bottom: 0, trailing: 1, child: rowLabel))
                    } else {
                        rowLabel = .style(fg: tint, bg: nil, child: rowLabel)
                    }
                }
                rowNode = .button(id: actionID, isFocused: runtime._isFocused(path: path), label: rowLabel)
            } else {
                rowNode = row
            }

            if let listRowBackground = env.listRowBackground {
                rowNode = .background(child: rowNode, background: ctx.buildChild(listRowBackground.view))
            }
            if env.listStyleKind == .sidebar {
                rowNode = .edgePadding(top: 0, leading: 1, bottom: 0, trailing: 1, child: rowNode)
            }
            renderedRows.append(rowNode)
            if env.listRowSeparatorVisibility != .hidden, index != rows.count - 1 {
                renderedRows.append(.divider)
            }
        }

        var contentNode: _VNode = .stack(axis: .vertical, spacing: 0, children: renderedRows)
        if env.scrollContentBackgroundVisibility != .hidden, env.listStyleKind == .sidebar {
            // Only apply a visible background for sidebar-style lists; default/plain/inset
            // lists should have no background — matching iOS behavior where list rows
            // inherit the system background and have no visible fill.
            contentNode = .style(fg: nil, bg: Color.gray.opacity(0.12), child: contentNode)
        }

        return .tagged(value: AnyHashable(_SemanticRole.list), label: .scrollView(
            id: id,
            path: controlPath,
            isFocused: isFocused,
            axis: .vertical,
            offset: offset,
            content: contentNode
        ))
    }
}

public struct Form<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _UIRuntime._currentEnvironment ?? ctx.runtime._baseEnvironment
        let isGrouped = env.formStyleKind == .grouped
        let shouldShowBackground = env.scrollContentBackgroundVisibility != .hidden

        if isGrouped {
            let node = ctx.buildChild(
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) { content }
                        .padding(1)
                        .background(shouldShowBackground ? Color.gray.opacity(0.08) : .clear)
                }
            )
            return .tagged(value: AnyHashable(_SemanticRole.form), label: node)
        }

        let node = ctx.buildChild(
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(1)
                    .background(shouldShowBackground ? Color.gray.opacity(0.04) : .clear)
            }
        )
        return .tagged(value: AnyHashable(_SemanticRole.form), label: node)
    }
}

public struct GridItem: Hashable, Sendable {
    public enum Size: Hashable, Sendable {
        case fixed(CGFloat)
        case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity)
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }

    public var size: Size
    public var spacing: CGFloat?
    public var alignment: Alignment?

    public init(_ size: Size, spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}

public struct LazyVGrid<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let columns: [GridItem]
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let content: Content

    public init(
        columns: [GridItem],
        alignment: HorizontalAlignment = .center,
        spacing: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let gap = Swift.max(0, Int((spacing ?? 1).rounded()))
        let availableWidth = (_UIRuntime._currentRenderSize ?? _Size(width: 80, height: 0)).width
        let columnsCount = _gridColumnCount(columns, availableWidth: availableWidth, spacing: gap)
        let realization = _lazyRealizationForGrid(columns: columnsCount)
        let built = _UIRuntime.$_currentLazyRealization.withValue(realization) {
            ctx.buildChild(content)
        }
        let items = _flatten(built)
        guard !items.isEmpty else { return .empty }

        guard columnsCount > 1 else {
            return .stack(axis: .vertical, spacing: gap, children: items)
        }

        var rows: [_VNode] = []
        rows.reserveCapacity((items.count + columnsCount - 1) / columnsCount)

        var index = 0
        while index < items.count {
            let end = Swift.min(index + columnsCount, items.count)
            var row = Array(items[index..<end])
            // Pad incomplete rows based on alignment
            let missing = columnsCount - row.count
            if missing > 0 {
                let spacers = Array(repeating: _VNode.spacer, count: missing)
                switch alignment {
                case .trailing:
                    row = spacers + row
                case .center:
                    let left = missing / 2
                    let right = missing - left
                    row = Array(repeating: _VNode.spacer, count: left) + row + Array(repeating: _VNode.spacer, count: right)
                default: // .leading
                    row = row + spacers
                }
            }
            rows.append(.stack(axis: .horizontal, spacing: gap, children: row))
            index = end
        }

        return .stack(axis: .vertical, spacing: gap, children: rows)
    }
}

private func _gridColumnCount(_ columns: [GridItem], availableWidth: Int, spacing: Int) -> Int {
    guard let first = columns.first else { return 1 }

    switch first.size {
    case .adaptive(let minimum, _):
        let minCell = Swift.max(1, Int((minimum / 8).rounded()))
        let stride = Swift.max(1, minCell + spacing)
        return Swift.max(1, availableWidth / stride)
    default:
        return Swift.max(1, columns.count)
    }
}

private func _lazyRealizationForGrid(columns: Int) -> _LazyRealization? {
    guard let viewport = _UIRuntime._currentScrollViewport, viewport.axis == .vertical else {
        return nil
    }
    let cellHeight = 10
    let rowBuffer = 2
    let firstRow = Swift.max(0, viewport.offset / cellHeight - rowBuffer)
    let visibleRows = Swift.max(3, viewport.extent / cellHeight + rowBuffer * 2)
    let lower = firstRow * Swift.max(1, columns)
    let upper = (firstRow + visibleRows) * Swift.max(1, columns)
    return _LazyRealization(range: lower..<upper, placeholderMode: .individual)
}

private func _lazyRealizationForStack() -> _LazyRealization? {
    guard let viewport = _UIRuntime._currentScrollViewport, viewport.axis == .vertical else {
        return nil
    }
    let rowHeight = 3
    let buffer = 8
    let lower = Swift.max(0, viewport.offset / rowHeight - buffer)
    let visible = Swift.max(16, viewport.extent / rowHeight + buffer * 2)
    return _LazyRealization(range: lower..<(lower + visible), placeholderMode: .compressed)
}

private func _withLazyRealizationCleared<T>(_ body: () -> T) -> T {
    _UIRuntime.$_currentLazyRealization.withValue(nil, operation: body)
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let data: Data
    let id: KeyPath<Data.Element, ID>
    let content: (Data.Element) -> Content
    let moveAction: ((IndexSet, Int) -> Void)?
    let deleteAction: ((IndexSet) -> Void)?

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.id = id
        self.content = content
        self.moveAction = nil
        self.deleteAction = nil
    }

    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID {
        self.data = data
        self.id = \.id
        self.content = content
        self.moveAction = nil
        self.deleteAction = nil
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        if let realization = _UIRuntime._currentLazyRealization,
           data.count > realization.range.lowerBound {
            return _makeLazyNode(&ctx, realization: realization)
        }

        var nodes: [_VNode] = []
        nodes.reserveCapacity(data.count)
        var offset = 0
        for element in data {
            let elementID = element[keyPath: id]
            let child = ctx.buildIdentifiedChild(content(element), id: elementID)
            let row = editableRowNode(child, offset: offset, count: data.count, ctx: &ctx)
            nodes.append(.identified(id: AnyHashable(elementID), readerScopePath: nil, child: row))
            offset += 1
        }
        return .group(nodes)
    }

    private func _makeLazyNode(_ ctx: inout _BuildContext, realization: _LazyRealization) -> _VNode {
        let count = data.count
        let lower = Swift.min(Swift.max(0, realization.range.lowerBound), count)
        let upper = Swift.min(Swift.max(lower, realization.range.upperBound), count)

        switch realization.placeholderMode {
        case .compressed:
            var nodes: [_VNode] = []
            nodes.reserveCapacity((upper - lower) + 2)
            if lower > 0 {
                nodes.append(.frame(width: nil, height: lower, minWidth: nil, maxWidth: nil, minHeight: lower, maxHeight: lower, child: .empty))
            }

            var index = data.index(data.startIndex, offsetBy: lower)
            var offset = lower
            while offset < upper {
                let element = data[index]
                let elementID = element[keyPath: id]
                let child = _withLazyRealizationCleared {
                    ctx.buildIdentifiedChild(content(element), id: elementID)
                }
                nodes.append(.identified(id: AnyHashable(elementID), readerScopePath: nil, child: child))
                data.formIndex(after: &index)
                offset += 1
            }

            if upper < count {
                let remaining = count - upper
                nodes.append(.frame(width: nil, height: remaining, minWidth: nil, maxWidth: nil, minHeight: remaining, maxHeight: remaining, child: .empty))
            }
            return .group(nodes)

        case .individual:
            var nodes: [_VNode] = []
            nodes.reserveCapacity(count)
            var index = data.startIndex
            var offset = 0
            while offset < count {
                if offset >= lower && offset < upper {
                    let element = data[index]
                    let elementID = element[keyPath: id]
                    let child = _withLazyRealizationCleared {
                        ctx.buildIdentifiedChild(content(element), id: elementID)
                    }
                    let row = editableRowNode(child, offset: offset, count: count, ctx: &ctx)
                    nodes.append(.identified(id: AnyHashable(elementID), readerScopePath: nil, child: row))
                } else {
                    nodes.append(.frame(width: nil, height: 1, minWidth: nil, maxWidth: nil, minHeight: 1, maxHeight: 1, child: .empty))
                }
                data.formIndex(after: &index)
                offset += 1
            }
            return .group(nodes)
        }
    }

    private func editableRowNode(_ child: _VNode, offset: Int, count: Int, ctx: inout _BuildContext) -> _VNode {
        guard moveAction != nil || deleteAction != nil else { return child }

        let env = _UIRuntime._currentEnvironment ?? ctx.runtime._baseEnvironment
        let isEditing = env.editMode?.wrappedValue.isEditing == true
        var controls: [_VNode] = []
        if let moveAction {
            if offset > 0 {
                let path = ctx.path + [71_000 + offset * 3]
                let id = ctx.runtime._registerAction({
                    moveAction(IndexSet(integer: offset), max(0, offset - 1))
                }, path: ctx.path)
                ctx.runtime._registerFocusable(path: path, activate: id)
                controls.append(.button(id: id, isFocused: ctx.runtime._isFocused(path: path), label: .text("Up")))
            }
            if offset < count - 1 {
                let path = ctx.path + [71_001 + offset * 3]
                let id = ctx.runtime._registerAction({
                    moveAction(IndexSet(integer: offset), min(count, offset + 2))
                }, path: ctx.path)
                ctx.runtime._registerFocusable(path: path, activate: id)
                controls.append(.button(id: id, isFocused: ctx.runtime._isFocused(path: path), label: .text("Down")))
            }
        }
        if let deleteAction {
            let path = ctx.path + [71_002 + offset * 3]
            let id = ctx.runtime._registerAction({
                deleteAction(IndexSet(integer: offset))
            }, path: ctx.path)
            ctx.runtime._registerFocusable(path: path, activate: id)
            controls.append(.button(id: id, isFocused: ctx.runtime._isFocused(path: path), label: .text(isEditing ? "Del" : "Delete")))
        }

        guard !controls.isEmpty else { return child }
        return .stack(axis: .horizontal, spacing: 1, children: [
            child,
            .spacer,
            .stack(axis: .horizontal, spacing: 1, children: controls)
        ])
    }
}

public extension ForEach {
    init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int {
        self.init(data, id: \.self, content: content)
    }

    func onMove(perform action: ((IndexSet, Int) -> Void)?) -> ForEach {
        ForEach(data, id: id, content: content, moveAction: action, deleteAction: deleteAction)
    }

    func onDelete(perform action: ((IndexSet) -> Void)?) -> ForEach {
        ForEach(data, id: id, content: content, moveAction: moveAction, deleteAction: action)
    }

    private init(
        _ data: Data,
        id: KeyPath<Data.Element, ID>,
        content: @escaping (Data.Element) -> Content,
        moveAction: ((IndexSet, Int) -> Void)?,
        deleteAction: ((IndexSet) -> Void)?
    ) {
        self.data = data
        self.id = id
        self.content = content
        self.moveAction = moveAction
        self.deleteAction = deleteAction
    }
}

public extension ForEach {
    init<BoundData>(
        _ data: Binding<BoundData>,
        @ViewBuilder content: @escaping (Binding<BoundData.Element>) -> Content
    ) where Data == [Binding<BoundData.Element>],
            ID == BoundData.Element.ID,
            BoundData: MutableCollection & RandomAccessCollection,
            BoundData.Index == Int,
            BoundData.Element: Identifiable {
        let bindings = data.wrappedValue.indices.map { index in
            Binding<BoundData.Element>(
                get: { data.wrappedValue[index] },
                set: { data.wrappedValue[index] = $0 }
            )
        }
        self.data = bindings
        self.id = \Binding<BoundData.Element>.wrappedValue.id
        self.content = content
        self.moveAction = nil
        self.deleteAction = nil
    }
}

public struct NavigationPath: Hashable, @unchecked Sendable {
    public struct CodableRepresentation: Codable, Hashable, Sendable {
        public init() {}
    }

    var elements: [AnyHashable]

    public init() {
        self.elements = []
    }

    public init<S: Sequence>(_ elements: S) where S.Element: Hashable {
        self.elements = elements.map { AnyHashable($0) }
    }

    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }

    public mutating func append<V: Hashable>(_ value: V) {
        elements.append(AnyHashable(value))
    }

    public mutating func removeLast(_ count: Int = 1) {
        guard count > 0 else { return }
        elements.removeLast(Swift.min(count, elements.count))
    }
}

public struct NavigationStack<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let path: Binding<NavigationPath>?
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.path = nil
        self.content = content()
    }

    public init(path: Binding<NavigationPath>, @ViewBuilder content: () -> Content) {
        self.path = path
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let stackPath = ctx.path
        runtime._registerNavStackRoot(path: stackPath)

        let rootNode = ctx.buildChild(content)

        if let path {
            let desiredElements = path.wrappedValue.elements
            while runtime._navDepth(stackPath: stackPath) > desiredElements.count {
                runtime._navPop(stackPath: stackPath)
            }
            if runtime._navDepth(stackPath: stackPath) < desiredElements.count {
                for value in desiredElements.dropFirst(runtime._navDepth(stackPath: stackPath)) {
                    guard let resolved = runtime._resolveNavDestination(stackPath: stackPath, value: value) else { break }
                    runtime._navPush(stackPath: stackPath, view: resolved)
                }
            }
            if runtime._navDepth(stackPath: stackPath) < desiredElements.count {
                var next = path.wrappedValue
                while next.count > runtime._navDepth(stackPath: stackPath) {
                    next.removeLast()
                }
                path.wrappedValue = next
            }
        }

        let depth = runtime._navDepth(stackPath: stackPath)
        let top: AnyView? = runtime._navTop(stackPath: stackPath)

        if depth == 0 {
            return .tagged(value: AnyHashable(_SemanticRole.navigationStack), label: rootNode)
        }

        let current = _UIRuntime._currentEnvironment ?? runtime._baseEnvironment
        var next = current
        next.dismiss = DismissAction {
            runtime._navPop(stackPath: stackPath)
            if let path, runtime._navDepth(stackPath: stackPath) < path.wrappedValue.count {
                var updated = path.wrappedValue
                while updated.count > runtime._navDepth(stackPath: stackPath) {
                    updated.removeLast()
                }
                path.wrappedValue = updated
            }
        }
        let mode = PresentationMode(dismiss: {
            runtime._navPop(stackPath: stackPath)
            if let path, runtime._navDepth(stackPath: stackPath) < path.wrappedValue.count {
                var updated = path.wrappedValue
                while updated.count > runtime._navDepth(stackPath: stackPath) {
                    updated.removeLast()
                }
                path.wrappedValue = updated
            }
        })
        next.presentationMode = Binding(get: { mode }, set: { _ in })

        let node = _VNode.stack(axis: .vertical, spacing: 1, children: _flatten(.group([
            ctx.buildChild(
                HStack(spacing: 1) {
                    Button("Back") {
                        runtime._navPop(stackPath: stackPath)
                        if let path, runtime._navDepth(stackPath: stackPath) < path.wrappedValue.count {
                            var updated = path.wrappedValue
                            while updated.count > runtime._navDepth(stackPath: stackPath) {
                                updated.removeLast()
                            }
                            path.wrappedValue = updated
                        }
                    }
                    Spacer()
                }
            ),
            _UIRuntime.$_currentEnvironment.withValue(next) {
                top.map { ctx.buildChild($0) } ?? rootNode
            },
        ])))
        return .tagged(value: AnyHashable(_SemanticRole.navigationStack), label: node)
    }
}

public struct NavigationLink<Label: View, Destination: View>: View, _PrimitiveView {
    public typealias Body = Never

    let makeDestination: (() -> AnyView)?
    let navValue: AnyHashable?
    let label: Label
    let actionScopePath: [Int]

    public init(destination: @escaping () -> Destination, @ViewBuilder label: () -> Label) {
        self.makeDestination = { AnyView(destination()) }
        self.navValue = nil
        self.label = label()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(destination: Destination, @ViewBuilder label: () -> Label) {
        self.makeDestination = { AnyView(destination) }
        self.navValue = nil
        self.label = label()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, destination: @escaping () -> Destination) where Label == Text {
        self.makeDestination = { AnyView(destination()) }
        self.navValue = nil
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, destination: Destination) where Label == Text {
        self.makeDestination = { AnyView(destination) }
        self.navValue = nil
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<V: Hashable>(value: V, @ViewBuilder label: () -> Label) where Destination == EmptyView {
        self.makeDestination = nil
        self.navValue = AnyHashable(value)
        self.label = label()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<V: Hashable>(_ title: String, value: V) where Label == Text, Destination == EmptyView {
        self.makeDestination = nil
        self.navValue = AnyHashable(value)
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let labelNode = ctx.buildChild(label)
        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _disabledButtonNode(label: labelNode)
        }
        guard let stackPath = ctx.runtime._nearestNavStackRoot(from: ctx.path) else {
            let runtime = ctx.runtime
            let controlPath = ctx.path
            let isFocused = runtime._isFocused(path: controlPath)
            let id = runtime._registerAction({ runtime._setFocus(path: controlPath) }, path: actionScopePath)
            runtime._registerFocusable(path: controlPath, activate: id)
            return _applyControlPadding(.button(id: id, isFocused: isFocused, label: labelNode), env: env)
        }
        let runtime = ctx.runtime
        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)
        let id = runtime._registerAction({
            runtime._setFocus(path: controlPath)
            if let makeDestination {
                runtime._navPush(stackPath: stackPath, view: makeDestination())
            } else if let navValue, let resolved = runtime._resolveNavDestination(stackPath: stackPath, value: navValue) {
                runtime._navPush(stackPath: stackPath, view: resolved)
            }
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)
        return _applyControlPadding(.button(id: id, isFocused: isFocused, label: labelNode), env: env)
    }
}

public enum NavigationSplitViewVisibility: Hashable, Sendable {
    case automatic
    case all
    case doubleColumn
    case detailOnly
}

public struct NavigationSplitView<Sidebar: View, Detail: View>: View, _PrimitiveView {
    public typealias Body = Never

    let columnVisibility: Binding<NavigationSplitViewVisibility>
    let sidebar: AnyView
    let detail: AnyView

    public init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = Binding(get: { .automatic }, set: { _ in }),
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) {
        self.columnVisibility = columnVisibility
        self.sidebar = AnyView(sidebar())
        self.detail = AnyView(detail())
    }

    public init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = Binding(get: { .automatic }, set: { _ in }),
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder detail: () -> Detail
    ) {
        _ = preferredCompactColumn
        self.columnVisibility = columnVisibility
        self.sidebar = AnyView(sidebar())
        self.detail = AnyView(detail())
    }

    public init<Content: View>(
        columnVisibility: Binding<NavigationSplitViewVisibility> = Binding(get: { .automatic }, set: { _ in }),
        preferredCompactColumn: Binding<NavigationSplitViewColumn>,
        @ViewBuilder sidebar: () -> Sidebar,
        @ViewBuilder content: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) {
        _ = preferredCompactColumn
        self.columnVisibility = columnVisibility
        self.sidebar = AnyView(sidebar())
        self.detail = AnyView(
            HStack(spacing: 0) {
                content()
                detail()
            }
        )
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let renderSize = _UIRuntime._currentRenderSize ?? _Size(width: 80, height: 0)
        let resolved = _resolvedVisibility(
            requested: columnVisibility.wrappedValue,
            size: renderSize
        )

        switch resolved {
        case .detailOnly:
            return .tagged(value: AnyHashable(_SemanticRole.navigationSplitView), label: ctx.buildChild(detail))
        case .all, .doubleColumn, .automatic:
            // Cap sidebar at ~28% of terminal width (min 15, max 40 cols)
            let sidebarWidth = max(15, min(40, renderSize.width * 28 / 100))
            let node = ctx.buildChild(
                HStack(spacing: 0) {
                    sidebar
                        .frame(width: CGFloat(sidebarWidth))
                    Text("│")  // visible separator
                    detail
                }
            )
            return .tagged(value: AnyHashable(_SemanticRole.navigationSplitView), label: node)
        }
    }

    private func _resolvedVisibility(
        requested: NavigationSplitViewVisibility,
        size: _Size
    ) -> NavigationSplitViewVisibility {
        guard requested == .automatic else { return requested }

        // Mirror platform behavior: on narrow terminals (< 80 cols), default
        // to detail-only (sidebar hidden). Show sidebar only on wider terminals.
        return size.width >= 80 ? .doubleColumn : .detailOnly
    }
}

private struct _TabItemLabelTag: Hashable {
    let text: String
}

private struct _TabEntry {
    let value: AnyHashable?
    let label: String
    let content: _VNode
}

public struct TabView<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    private let content: Content
    private let selection: _AnySelectionAdapter?
    private let actionScopePath: [Int]
    @State private var localSelectionIndex: Int = 0

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<SelectionValue: Hashable>(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = _AnySelectionAdapter(
            get: { AnyHashable(selection.wrappedValue) },
            set: { any in
                if let typed = any.base as? SelectionValue {
                    selection.wrappedValue = typed
                }
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<SelectionValue: Hashable>(selection: Binding<SelectionValue?>, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = _AnySelectionAdapter(
            get: {
                guard let value = selection.wrappedValue else { return nil }
                return AnyHashable(value)
            },
            set: { any in
                selection.wrappedValue = any.base as? SelectionValue
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let source = ctx.buildChild(content)
        let tabs = _collectTabEntries(from: source)
        guard !tabs.isEmpty else { return source }

        let selectedValue = selection?.get()
        let resolvedIndex: Int = {
            if let selectedValue, let idx = tabs.firstIndex(where: { $0.value == selectedValue }) {
                return idx
            }
            return Swift.min(Swift.max(0, localSelectionIndex), tabs.count - 1)
        }()

        guard tabs.indices.contains(resolvedIndex) else { return source }
        let resolvedTab = tabs[resolvedIndex]
        if let selectedValue = resolvedTab.value, selection?.get() != selectedValue {
            selection?.set(selectedValue)
        }

        var tabButtons: [_VNode] = []
        tabButtons.reserveCapacity(tabs.count)
        let tint = (_UIRuntime._currentEnvironment ?? runtime._baseEnvironment).tint ?? .accentColor

        for (idx, tab) in tabs.enumerated() {
            let path = ctx.path + [20_000 + idx]
            let actionID = runtime._registerAction({
                runtime._setFocus(path: path)
                if let value = tab.value {
                    selection?.set(value)
                } else {
                    localSelectionIndex = idx
                }
            }, path: actionScopePath)
            runtime._registerFocusable(path: path, activate: actionID)

            let title = idx == resolvedIndex ? "[\(tab.label)]" : tab.label
            let labelNode: _VNode = idx == resolvedIndex
                ? .style(fg: tint, bg: nil, child: .text(title))
                : .text(title)
            tabButtons.append(.button(id: actionID, isFocused: runtime._isFocused(path: path), label: labelNode))
        }

        return .stack(axis: .vertical, spacing: 1, children: [
            .stack(axis: .horizontal, spacing: 1, children: tabButtons),
            resolvedTab.content,
        ])
    }
}

private func _collectTabEntries(from node: _VNode) -> [_TabEntry] {
    let topLevel = _flatten(node)
    var entries: [_TabEntry] = []
    entries.reserveCapacity(topLevel.count)

    for child in topLevel {
        if case .tagged(let value, let labelNode) = child {
            let extracted = _stripTabItemLabel(from: labelNode)
            entries.append(_TabEntry(
                value: value,
                label: extracted.label ?? String(describing: value),
                content: extracted.content
            ))
            continue
        }

        let extracted = _stripTabItemLabel(from: child)
        if let label = extracted.label {
            entries.append(_TabEntry(value: nil, label: label, content: extracted.content))
        } else {
            entries.append(_TabEntry(value: nil, label: "Tab", content: child))
        }
    }

    return entries
}

private func _stripTabItemLabel(from node: _VNode) -> (content: _VNode, label: String?) {
    switch node {
    case .overlay(let child, let overlay):
        if case .tagged(let v, _) = overlay, let tag = v.base as? _TabItemLabelTag {
            return (child, tag.text)
        }
        return (node, nil)
    default:
        return (node, nil)
    }
}

@MainActor
public extension View {
    func tabItem<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        _TabItem(content: AnyView(self), label: AnyView(label()))
    }
}

private struct _TabItem: View, _PrimitiveView {
    typealias Body = Never

    let content: AnyView
    let label: AnyView

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let childNode = ctx.buildChild(content)
        let labelText = _menuLabelText(from: ctx.buildChild(label))
        return .overlay(
            child: childNode,
            overlay: .tagged(value: AnyHashable(_TabItemLabelTag(text: labelText)), label: .empty)
        )
    }
}

public struct ZStack<Content: View>: View, _PrimitiveView {
    public typealias Body = Never
    public let alignment: Alignment
    public let content: Content

    public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        // Keep ZStack as a single node so parent stacks don't flatten it into siblings.
        let child = ctx.buildChild(content)
        return .zstack(alignment: alignment, children: _flatten(child))
    }
}

public struct Group<Content: View>: View, _PrimitiveView {
    public typealias Body = Never
    public let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        ctx.buildChild(content)
    }
}

public struct GroupBox<Label: View, Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let content: Content

    public init(@ViewBuilder content: () -> Content) where Label == EmptyView {
        self.label = EmptyView()
        self.content = content()
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let labelNode = ctx.buildChild(label)
        let contentNode = ctx.buildChild(content)
        let fallback = _VNode.edgePadding(
            top: 1,
            leading: 1,
            bottom: 1,
            trailing: 1,
            child: .stack(axis: .vertical, spacing: 1, children: [labelNode, contentNode])
        )
        return .tagged(
            value: AnyHashable(_GroupBoxRole(label: _menuLabelText(from: labelNode))),
            label: fallback
        )
    }
}

public struct LabeledContent<Label: View, Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let content: Content

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    public init(_ title: String, value: String) where Label == Text, Content == Text {
        self.label = Text(title)
        self.content = Text(value)
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let labelNode = ctx.buildChild(label)
        let contentNode = ctx.buildChild(content)
        return .tagged(
            value: AnyHashable(_LabeledContentRole(label: _menuLabelText(from: labelNode), value: _menuLabelText(from: contentNode))),
            label: .stack(axis: .horizontal, spacing: 1, children: [
                labelNode,
                .spacer,
                contentNode,
            ])
        )
    }
}

public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let description: Description
    let actions: Actions

    public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description, @ViewBuilder actions: () -> Actions) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let labelNode = ctx.buildChild(label)
        let descriptionNode = ctx.buildChild(description)
        let actionsNode = ctx.buildChild(actions)
        return .tagged(
            value: AnyHashable(_ContentUnavailableRole(title: _menuLabelText(from: labelNode), description: _menuLabelText(from: descriptionNode))),
            label: .edgePadding(
                top: 1,
                leading: 1,
                bottom: 1,
                trailing: 1,
                child: .stack(axis: .vertical, spacing: 1, children: [
                    labelNode,
                    descriptionNode,
                    actionsNode,
                ])
            )
        )
    }
}

extension ContentUnavailableView where Label == AnyView, Description == AnyView, Actions == EmptyView {
    public init(_ title: String, systemImage: String, description: Text) {
        self.label = AnyView(VStack(spacing: 0) {
            Image(systemName: systemImage)
            Text(title)
        })
        self.description = AnyView(description)
        self.actions = EmptyView()
    }

    public init(_ title: String, systemImage: String) {
        self.label = AnyView(VStack(spacing: 0) {
            Image(systemName: systemImage)
            Text(title)
        })
        self.description = AnyView(EmptyView())
        self.actions = EmptyView()
    }

    public static var search: ContentUnavailableView {
        ContentUnavailableView(
            "No Results",
            systemImage: "magnifyingglass",
            description: Text("Check the spelling or try a new search.")
        )
    }
}

public struct Section<Parent: View, Content: View, Footer: View>: View, _PrimitiveView {
    public typealias Body = Never

    let header: Parent
    let content: Content
    let footer: Footer

    public init(@ViewBuilder content: () -> Content) where Parent == EmptyView, Footer == EmptyView {
        self.header = EmptyView()
        self.content = content()
        self.footer = EmptyView()
    }

    public init(_ title: String, @ViewBuilder content: () -> Content) where Parent == Text, Footer == EmptyView {
        self.header = Text(title)
        self.content = content()
        self.footer = EmptyView()
    }

    public init(header: Parent, @ViewBuilder content: () -> Content) where Footer == EmptyView {
        self.header = header
        self.content = content()
        self.footer = EmptyView()
    }

    public init(header: Parent, footer: Footer, @ViewBuilder content: () -> Content) {
        self.header = header
        self.content = content()
        self.footer = footer
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) where Footer == EmptyView {
        self.header = header()
        self.content = content()
        self.footer = EmptyView()
    }

    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.content = content()
        self.footer = footer()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        if env.listStyleKind == .plain {
            // Plain list style: skip header/footer, emit content only
            return ctx.buildChild(
                VStack(spacing: 0) {
                    content
                }
            )
        }
        let headerNode = ctx.buildChild(header)
        let contentNode = ctx.buildChild(content)
        let footerNode = ctx.buildChild(footer)
        return .tagged(
            value: AnyHashable(_SectionRole(header: _menuLabelText(from: headerNode), footer: _menuLabelText(from: footerNode))),
            label: .stack(axis: .vertical, spacing: 0, children: [
                headerNode,
                contentNode,
                footerNode,
            ])
        )
    }
}

public struct Table<Data: RandomAccessCollection, ID: Hashable, RowContent: View>: View, _PrimitiveView {
    public typealias Body = Never

    let data: Data
    let id: KeyPath<Data.Element, ID>
    let rowContent: (Data.Element) -> RowContent

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) {
        self.data = data
        self.id = id
        self.rowContent = rowContent
    }

    public init(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Data.Element: Identifiable, ID == Data.Element.ID {
        self.data = data
        self.id = \.id
        self.rowContent = rowContent
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        ctx.buildChild(
            List(data, id: id, rowContent: rowContent)
                .listStyle(.plain)
        )
    }
}

public struct VStack<Content: View>: View, _PrimitiveView {
    public typealias Body = Never
    public let spacing: Int
    public let content: Content

    public init(spacing: Int = 0, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        let s = Int(spacing ?? 0)
        self.spacing = s
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let child = ctx.buildChild(content)
        return .stack(axis: .vertical, spacing: spacing, children: _flatten(child))
    }
}

public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let sectionHeaders = PinnedScrollableViews(rawValue: 1 << 0)
    public static let sectionFooters = PinnedScrollableViews(rawValue: 1 << 1)
}

public struct LazyVStack<Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let pinnedViews: PinnedScrollableViews
    let content: Content

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = [], @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let sp = Int(spacing ?? 0)
        let realization = _lazyRealizationForStack()
        let child = _UIRuntime.$_currentLazyRealization.withValue(realization) {
            ctx.buildChild(content)
        }
        let allChildren = _flatten(child)
        return .tagged(value: AnyHashable(_SemanticRole.lazyVStack), label: .stack(axis: .vertical, spacing: sp, children: allChildren))
    }
}

public struct HStack<Content: View>: View, _PrimitiveView {
    public typealias Body = Never
    public let spacing: Int
    public let content: Content

    public init(spacing: Int = 1, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        let s = Int(spacing ?? 1)
        self.spacing = s
        self.content = content()
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let child = ctx.buildChild(content)
        return .stack(axis: .horizontal, spacing: spacing, children: _flatten(child))
    }
}

public enum ButtonRole: Hashable, Sendable {
    case destructive
    case cancel
}

public struct Button<Label: View>: View, _PrimitiveView {
    public typealias Body = Never

    let action: () -> Void
    let actionScopePath: [Int]
    let role: ButtonRole?
    let label: Label

    public init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.role = nil
        self.label = label()
    }

    public init(role: ButtonRole?, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.role = role
        self.label = label()
    }

    public init(_ title: String, action: @escaping () -> Void) where Label == Text {
        self.action = action
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.role = nil
        self.label = Text(title)
    }

    public init(_ title: String, role: ButtonRole?, action: @escaping () -> Void) where Label == Text {
        self.action = action
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.role = role
        self.label = Text(title)
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime

        if let captureID = _UIRuntime._currentMenuCaptureID {
            let labelNode = ctx.buildChild(label)
            let text = _menuLabelText(from: labelNode)
            let env = _UIRuntime._currentEnvironment ?? runtime._baseEnvironment
            runtime._registerMenuCaptureItem(
                _UIRuntime._MenuCaptureItem(
                    label: text,
                    role: role,
                    actionScopePath: actionScopePath,
                    env: env,
                    action: action
                ),
                captureID: captureID
            )
            return .empty
        }

        let env = _currentEnvironmentValues(for: ctx)
        var labelNode = ctx.buildChild(label)
        if role == .destructive {
            labelNode = .style(fg: .red, bg: nil, child: labelNode)
        }

        guard env.isEnabled else {
            return _applyControlPadding(_disabledButtonNode(label: labelNode), env: env)
        }

        guard _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(labelNode, env: env)
        }

        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)
        let id = runtime._registerAction({
            runtime._setFocus(path: controlPath)
            action()
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)

        let node: _VNode = {
            // Custom ButtonStyle: type-erased body rendering
            if let customStyle = env._customButtonStyle {
                let config = ButtonStyleConfiguration(
                    label: AnyView(_VNodeView(node: labelNode)),
                    isPressed: false,
                    role: role
                )
                let bodyView = customStyle._makeBody(config)
                let bodyNode = ctx.buildChild(bodyView)
                return .button(id: id, isFocused: isFocused, label: bodyNode)
            }

            switch env.buttonStyleKind {
            case .plain:
                let plainLabel: _VNode = isFocused && !runtime._buildingSemanticSnapshot
                    ? .stack(axis: .horizontal, spacing: 0, children: [.text("> "), labelNode])
                    : labelNode
                return .tapTarget(id: id, count: 1, child: plainLabel)
            case .borderedProminent, .primaryFill:
                let tint = env.tint ?? (role == .destructive ? .red : .accentColor)
                let prominentLabel: _VNode = .style(fg: Color.white, bg: tint, child: labelNode)
                return .button(id: id, isFocused: isFocused, label: prominentLabel)
            case .automatic, .bordered:
                return .button(id: id, isFocused: isFocused, label: labelNode)
            }
        }()
        return _applyControlPadding(node, env: env)
    }
}

/// Internal view that wraps a pre-built _VNode for use in custom ButtonStyle bodies.
struct _VNodeView: View, _PrimitiveView {
    typealias Body = Never
    let node: _VNode
    func _makeNode(_ ctx: inout _BuildContext) -> _VNode { node }
}

public struct Label<Title: View, Icon: View>: View, _PrimitiveView {
    public typealias Body = Never

    let title: Title
    let icon: Icon

    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }

    public init(_ title: String, systemImage: String) where Title == Text, Icon == Image {
        self.title = Text(title)
        self.icon = Image(systemName: systemImage)
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let iconNode = ctx.buildChild(icon)
        let titleNode = ctx.buildChild(title)
        if env.labelStyleKind == .iconOnly {
            if let title = title as? Text, !title.content.isEmpty {
                return .tagged(value: AnyHashable(_AccessibilityLabel(value: title.content)), label: iconNode)
            }
            return iconNode
        }
        return .stack(axis: .horizontal, spacing: 1, children: [iconNode, titleNode])
    }
}

public struct Toggle<Label: View>: View, _PrimitiveView {
    public typealias Body = Never

    let isOn: Binding<Bool>
    let label: Label
    let actionScopePath: [Int]

    public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self.isOn = isOn
        self.label = label()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, isOn: Binding<Bool>) where Label == Text {
        self.isOn = isOn
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let labelNode = ctx.buildChild(label)

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(_disabledToggleNode(label: labelNode, isOn: isOn.wrappedValue), env: env)
        }

        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)
        let id = runtime._registerAction({
            runtime._setFocus(path: controlPath)
            isOn.wrappedValue.toggle()
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)

        let node: _VNode = {
            if env.toggleStyleKind == .switch {
                let stateNode = _VNode.style(
                    fg: isOn.wrappedValue ? .white : .secondary,
                    bg: isOn.wrappedValue ? (env.tint ?? .accentColor) : Color.gray.opacity(0.3),
                    child: .text(isOn.wrappedValue ? "[━━●]" : "[○━━]")
                )
                let body = _VNode.stack(axis: .horizontal, spacing: 1, children: [labelNode, stateNode])
                if isFocused && !runtime._buildingSemanticSnapshot {
                    return .tapTarget(id: id, count: 1, child: .stack(axis: .horizontal, spacing: 0, children: [.text("> "), body]))
                }
                return .tapTarget(id: id, count: 1, child: body)
            }
            return .toggle(id: id, isFocused: isFocused, isOn: isOn.wrappedValue, label: labelNode)
        }()
        return _applyControlPadding(node, env: env)
    }
}

public struct NumberFormatStyle<Value>: Sendable {
    public init() {}
}

public extension NumberFormatStyle where Value: LosslessStringConvertible {
    static var number: NumberFormatStyle<Value> { NumberFormatStyle() }
}

public struct TextField: View, _PrimitiveView {
    public typealias Body = Never

    let placeholder: String
    let text: Binding<String>
    let actionScopePath: [Int]

    public init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self.text = text
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public enum Axis: Sendable {
        case horizontal
        case vertical
    }

    public init(_ placeholder: String, text: Binding<String>, axis: Axis) {
        _ = axis
        self.placeholder = placeholder
        self.text = text
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ placeholder: String, text: Binding<String>, prompt: Text?) {
        self.placeholder = prompt?.content ?? placeholder
        self.text = text
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<Value: LosslessStringConvertible>(
        _ placeholder: String,
        value: Binding<Value>,
        format: NumberFormatStyle<Value>
    ) {
        _ = format
        self.placeholder = placeholder
        self.text = Binding<String>(
            get: { String(value.wrappedValue) },
            set: { newValue in
                if let parsed = Value(newValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    value.wrappedValue = parsed
                }
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<Value: LosslessStringConvertible>(
        _ placeholder: String,
        value: Binding<Value>,
        formatter: NumberFormatter
    ) {
        _ = formatter
        self.placeholder = placeholder
        self.text = Binding<String>(
            get: { String(value.wrappedValue) },
            set: { newValue in
                if let parsed = Value(newValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    value.wrappedValue = parsed
                }
            }
        )
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let controlPath = ctx.path
        let isFocused = runtime._isFocused(path: controlPath)
        var cursor = runtime._getTextCursor(path: controlPath)
        let keyboardType = env.textInputKeyboardType
        let capitalization = env.textInputAutocapitalization
        let contentType = env.textContentType
        let autocorrectionDisabled = env.autocorrectionDisabled ?? true

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(_disabledTextFieldNode(placeholder: placeholder, text: text.wrappedValue), env: env)
        }

        let id = runtime._registerAction({
            runtime._ensureTextCursorAtEndIfUnset(path: controlPath, text: text.wrappedValue)
            runtime._setFocus(path: controlPath)
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)

        func isURLField() -> Bool {
            keyboardType == .URL || contentType == .URL
        }

        func shouldUppercase(_ scalar: UnicodeScalar, in scalars: [UnicodeScalar], at cursor: Int) -> Bool {
            guard !isURLField() else { return false }
            guard let capitalization else { return false }
            guard CharacterSet.lowercaseLetters.contains(scalar) || CharacterSet.uppercaseLetters.contains(scalar) else { return false }
            switch capitalization {
            case .never:
                return false
            case .characters:
                return true
            case .words:
                guard cursor > 0 else { return true }
                return CharacterSet.whitespacesAndNewlines.contains(scalars[cursor - 1])
            case .sentences:
                guard cursor > 0 else { return true }
                let previous = scalars[cursor - 1]
                if CharacterSet.whitespacesAndNewlines.contains(previous) {
                    if cursor == 1 { return true }
                    let prior = scalars[cursor - 2]
                    return prior == UnicodeScalar(".") || prior == UnicodeScalar("!") || prior == UnicodeScalar("?")
                }
                return previous == UnicodeScalar(".") || previous == UnicodeScalar("!") || previous == UnicodeScalar("?")
            }
        }

        func appendNormalizedScalar(_ rawScalar: UnicodeScalar, to scalars: inout [UnicodeScalar], cursor: inout Int) {
            var scalar = rawScalar
            let v = scalar.value
            guard v >= 32 && v != 127 else { return }
            if isURLField() {
                if CharacterSet.whitespacesAndNewlines.contains(scalar) { return }
                if let lower = UnicodeScalar(String(scalar).lowercased()) { scalar = lower }
            }
            if shouldUppercase(scalar, in: scalars, at: cursor), let upper = UnicodeScalar(String(scalar).uppercased()) {
                scalar = upper
            }
            scalars.insert(scalar, at: cursor)
            cursor += 1
            if !autocorrectionDisabled, scalar == UnicodeScalar(" "), cursor >= 4 {
                let window = String(String.UnicodeScalarView(Array(scalars[(cursor - 4)..<(cursor - 1)])))
                if window == "teh" {
                    scalars.replaceSubrange((cursor - 4)..<(cursor - 1), with: [UnicodeScalar("t"), UnicodeScalar("h"), UnicodeScalar("e")].compactMap { $0 })
                }
            }
        }

        runtime._registerTextEditor(path: controlPath, _TextEditor(handle: { ev in
            var scalars = Array(text.wrappedValue.unicodeScalars)
            cursor = min(max(0, cursor), scalars.count)

            func save() {
                text.wrappedValue = String(String.UnicodeScalarView(scalars))
                runtime._setTextCursor(path: controlPath, cursor)
            }

            switch ev {
            case .left:
                cursor = max(0, cursor - 1)
                runtime._setTextCursor(path: controlPath, cursor)
            case .right:
                cursor = min(scalars.count, cursor + 1)
                runtime._setTextCursor(path: controlPath, cursor)
            case .home:
                cursor = 0
                runtime._setTextCursor(path: controlPath, cursor)
            case .end:
                cursor = scalars.count
                runtime._setTextCursor(path: controlPath, cursor)
            case .killToEnd:
                guard cursor < scalars.count else { return }
                scalars.removeSubrange(cursor..<scalars.count)
                save()
            case .backspace:
                guard cursor > 0, !scalars.isEmpty else { return }
                scalars.remove(at: cursor - 1)
                cursor -= 1
                save()
            case .delete:
                guard cursor < scalars.count else { return }
                scalars.remove(at: cursor)
                save()
            case .char(let codepoint):
                guard let scalar = UnicodeScalar(codepoint) else { return }
                let previousCount = scalars.count
                appendNormalizedScalar(scalar, to: &scalars, cursor: &cursor)
                if scalars.count != previousCount {
                    save()
                }
            }
        }, replace: { next in
            var scalars: [UnicodeScalar] = []
            scalars.reserveCapacity(next.unicodeScalars.count)
            var nextCursor = 0
            for scalar in next.unicodeScalars {
                appendNormalizedScalar(scalar, to: &scalars, cursor: &nextCursor)
            }
            cursor = nextCursor
            text.wrappedValue = String(String.UnicodeScalarView(scalars))
            runtime._setTextCursor(path: controlPath, nextCursor)
        }))

        return _applyControlPadding(
            .textField(
                id: id,
                placeholder: placeholder,
                text: text.wrappedValue,
                cursor: runtime._getTextCursor(path: controlPath),
                isFocused: isFocused,
                isSecure: false,
                style: env.textFieldStyleKind
            ),
            env: env
        )
    }
}

public struct SecureField: View, _PrimitiveView {
    public typealias Body = Never

    let placeholder: String
    let text: Binding<String>

    public init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self.text = text
    }

    public init(_ placeholder: String, text: Binding<String>, prompt: Text?) {
        self.placeholder = prompt?.content ?? placeholder
        self.text = text
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(_disabledTextFieldNode(placeholder: placeholder, text: text.wrappedValue, isSecure: true), env: env)
        }

        let node = ctx.buildChild(TextField(placeholder, text: text))
        if case .textField(let id, let placeholder, _, let cursor, let isFocused, _, let style) = node {
            return .textField(id: id, placeholder: placeholder, text: text.wrappedValue, cursor: cursor, isFocused: isFocused, isSecure: true, style: style)
        }
        return node
    }
}

public struct Picker<SelectionValue: Hashable>: View, _PrimitiveView {
    public typealias Body = Never

    let selection: Binding<SelectionValue>
    let title: String
    let options: [(SelectionValue, String)]?
    let content: AnyView?
    let actionScopePath: [Int]

    public init(_ title: String, selection: Binding<SelectionValue>, options: [(SelectionValue, String)]) {
        self.title = title
        self.selection = selection
        self.options = options
        self.content = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<Content: View>(_ title: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.title = title
        self.selection = selection
        self.options = nil
        self.content = AnyView(content())
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<Content: View, Label: View>(
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content,
        @ViewBuilder label: () -> Label
    ) {
        _ = label
        self.title = ""
        self.selection = selection
        self.options = nil
        self.content = AnyView(content())
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let controlPath = ctx.path

        let values: [SelectionValue]
        let labelsText: [String]
        if let options = options {
            values = options.map { $0.0 }
            labelsText = options.map { $0.1 }
        } else if let content {
            let node = ctx.buildChild(content)
            let collected = _collectTaggedPickerOptions(node: node, valueType: SelectionValue.self)
            values = collected.values
            labelsText = collected.labels
        } else {
            values = []
            labelsText = []
        }

        let safeValues = values.isEmpty ? [selection.wrappedValue] : values
        let safeLabels = labelsText.isEmpty ? [String(describing: selection.wrappedValue)] : labelsText
        let selectedIndex = safeValues.firstIndex(of: selection.wrappedValue) ?? 0
        let isExpanded = env.isEnabled && runtime._isPickerExpanded(path: controlPath)

        // Paths for focusability inside the picker: header is 0, options are 1...N.
        let headerPath = controlPath + [0]

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            let valueText = (selectedIndex < safeLabels.count) ? safeLabels[selectedIndex] : String(describing: selection.wrappedValue)
            return _applyControlPadding(_disabledMenuNode(title: title, value: valueText), env: env)
        }

        if env.pickerStyleKind == .segmented {
            var segmentNodes: [_VNode] = []
            segmentNodes.reserveCapacity(safeValues.count * 2 + 2)
            segmentNodes.append(.text("["))
            for (idx, value) in safeValues.enumerated() {
                if idx > 0 {
                    segmentNodes.append(.text("│"))
                }
                let optionPath = controlPath + [1 + idx]
                let optionID = runtime._registerAction({
                    runtime._setFocus(path: optionPath)
                    selection.wrappedValue = value
                }, path: actionScopePath)
                runtime._registerFocusable(path: optionPath, activate: optionID)
                let optionLabel = (idx < safeLabels.count) ? safeLabels[idx] : String(describing: value)
                let labelNode: _VNode = value == selection.wrappedValue
                    ? .style(fg: Color.white, bg: env.tint ?? .accentColor, child: .text(" \(optionLabel) "))
                    : .text(" \(optionLabel) ")
                segmentNodes.append(.button(id: optionID, isFocused: runtime._isFocused(path: optionPath), label: labelNode))
            }
            segmentNodes.append(.text("]"))
            return _applyControlPadding(
                .tagged(
                    value: AnyHashable(_SegmentedPickerRole(title: title, selectedIndex: selectedIndex)),
                    label: .stack(axis: .horizontal, spacing: 0, children: segmentNodes)
                ),
                env: env
            )
        }

        // Header button.
        let valueText = (selectedIndex < safeLabels.count) ? safeLabels[selectedIndex] : String(describing: selection.wrappedValue)
        let headerIsFocused = runtime._isFocused(path: headerPath)
        let toggleExpandedID = runtime._registerAction({
            runtime._setFocus(path: headerPath)
            if runtime._isPickerExpanded(path: controlPath) {
                runtime._closePicker(path: controlPath)
            } else {
                runtime._openPicker(path: controlPath)
                let preferred = min(max(0, selectedIndex), max(0, safeValues.count - 1))
                runtime._setFocus(path: controlPath + [1 + preferred])
            }
        }, path: actionScopePath)
        runtime._registerFocusable(path: headerPath, activate: toggleExpandedID)

        // Dropdown options as buttons beneath.
        var items: [(id: _ActionID, isSelected: Bool, isFocused: Bool, label: String)] = []
        items.reserveCapacity(safeValues.count)
        for (idx, value) in safeValues.enumerated() {
            let optionPath = controlPath + [1 + idx]
            let optionIsFocused = runtime._isFocused(path: optionPath)
            let optionID = runtime._registerAction({
                runtime._setFocus(path: optionPath)
                selection.wrappedValue = value
                runtime._closePicker(path: controlPath)
                runtime._setFocus(path: headerPath)
            }, path: actionScopePath)
            runtime._registerFocusable(path: optionPath, activate: optionID)
            let label = (idx < safeLabels.count) ? safeLabels[idx] : String(describing: value)
            items.append((id: optionID, isSelected: value == selection.wrappedValue, isFocused: optionIsFocused, label: label))
        }

        return _applyControlPadding(
            .menu(
                id: toggleExpandedID,
                isFocused: headerIsFocused,
                isExpanded: isExpanded,
                title: title,
                value: valueText,
                items: items
            ),
            env: env
        )
    }
}

public struct Menu<Content: View, Label: View>: View, _PrimitiveView {
    public typealias Body = Never

    let content: Content
    let label: Label
    let actionScopePath: [Int]

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.content = content()
        self.label = label()
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, @ViewBuilder content: () -> Content) where Label == Text {
        self.content = content()
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        guard env.isEnabled else {
            return _applyControlPadding(_disabledButtonNode(label: ctx.buildChild(label)), env: env)
        }
        guard _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(ctx.buildChild(label), env: env)
        }

        let runtime = ctx.runtime
        let controlPath = ctx.path
        let isExpanded = runtime._isPickerExpanded(path: controlPath)

        // Paths for focusability: header is 0, items are 1...N.
        let headerPath = controlPath + [0]
        let headerIsFocused = runtime._isFocused(path: headerPath)

        let labelText: String = {
            var childCtx = _BuildContext(runtime: runtime, path: headerPath, nextChildIndex: 0)
            let node = _BuildContext.withRuntime(runtime, path: childCtx.path) {
                OmniUICore._makeNode(label, &childCtx)
            }
            let t = _menuLabelText(from: node)
            return t.isEmpty ? "Menu" : t
        }()

        let toggleExpandedID = runtime._registerAction({
            runtime._setFocus(path: headerPath)
            if runtime._isPickerExpanded(path: controlPath) {
                runtime._closePicker(path: controlPath)
            } else {
                runtime._openPicker(path: controlPath)
                runtime._setFocus(path: controlPath + [1])
            }
        }, path: actionScopePath)
        runtime._registerFocusable(path: headerPath, activate: toggleExpandedID)

        var items: [(id: _ActionID, isSelected: Bool, isFocused: Bool, label: String)] = []
        if isExpanded {
            // Collect nested Buttons into a list of menu items.
            let captureID = runtime._beginMenuCapture()
            _UIRuntime.$_currentMenuCaptureID.withValue(captureID) {
                var contentCtx = _BuildContext(runtime: runtime, path: controlPath + [1], nextChildIndex: 0)
                _ = _BuildContext.withRuntime(runtime, path: contentCtx.path) {
                    OmniUICore._makeNode(content, &contentCtx)
                }
            }
            let captured = runtime._endMenuCapture(captureID)

            items.reserveCapacity(captured.count)
            for (idx, entry) in captured.enumerated() {
                let optionPath = controlPath + [1 + idx]
                let optionIsFocused = runtime._isFocused(path: optionPath)
                let optionID = runtime._registerAction({
                    runtime._setFocus(path: optionPath)
                    runtime._closePicker(path: controlPath)
                    runtime._setFocus(path: headerPath)
                    runtime._invokeCapturedMenuItem(entry)
                }, path: entry.actionScopePath)
                runtime._registerFocusable(path: optionPath, activate: optionID)
                items.append((id: optionID, isSelected: false, isFocused: optionIsFocused, label: entry.label))
            }
        }

        return _applyControlPadding(
            .menu(
                id: toggleExpandedID,
                isFocused: headerIsFocused,
                isExpanded: isExpanded,
                title: "",
                value: labelText,
                items: items
            ),
            env: env
        )
    }
}

private func _collectTaggedPickerOptions<T: Hashable>(node: _VNode, valueType: T.Type) -> (values: [T], labels: [String]) {
    var values: [T] = []
    var labels: [String] = []

    func labelText(_ n: _VNode) -> String? {
        switch n {
        case .text(let s):
            return s
        case .textStyled(_, let child):
            return labelText(child)
        case .style(_, _, let child):
            return labelText(child)
        case .contentShapeRect(_, let child):
            return labelText(child)
        case .clip(_, let child):
            return labelText(child)
        case .identified(_, _, let child):
            return labelText(child)
        case .frame(_, _, _, _, _, _, let child):
            return labelText(child)
        case .edgePadding(_, _, _, _, let child):
            return labelText(child)
        case .offset(_, _, let child):
            return labelText(child)
        case .opacity(_, let child):
            return labelText(child)
        case .shadow(let child, _, _, _, _):
            return labelText(child)
        case .group(let nodes):
            // Prefer first text we find.
            for c in nodes {
                if let t = labelText(c) { return t }
            }
            return nil
        case .stack(_, _, let children):
            for c in children {
                if let t = labelText(c) { return t }
            }
            return nil
        case .zstack(_, let children):
            for c in children {
                if let t = labelText(c) { return t }
            }
            return nil
        default:
            return nil
        }
    }

    func walk(_ n: _VNode) {
        switch n {
        case .tagged(let v, let label):
            if let tv = v.base as? T {
                values.append(tv)
                labels.append(labelText(label) ?? String(describing: tv))
            }
        case .contentShapeRect(_, let child):
            walk(child)
        case .clip(_, let child):
            walk(child)
        case .shadow(let child, _, _, _, _):
            walk(child)
        case .group(let nodes):
            for c in nodes { walk(c) }
        case .stack(_, _, let children):
            for c in children { walk(c) }
        case .zstack(_, let children):
            for c in children { walk(c) }
        case .background(let child, let bg):
            // Picker content doesn't use this typically; but walk both to be safe.
            walk(bg)
            walk(child)
        case .overlay(let child, let ov):
            walk(child)
            walk(ov)
        case .modalOverlay(_, _, _, let child):
            walk(child)
        case .textStyled(_, let child):
            walk(child)
        case .identified(_, _, let child):
            walk(child)
        case .frame(_, _, _, _, _, _, let child):
            walk(child)
        case .edgePadding(_, _, _, _, let child):
            walk(child)
        case .style(_, _, let child):
            walk(child)
        case .hover(_, let child):
            walk(child)
        case .offset(_, _, let child):
            walk(child)
        case .opacity(_, let child):
            walk(child)
        case .gradient:
            break
        default:
            break
        }
    }

    walk(node)
    return (values, labels)
}

@MainActor
public extension View {
    func padding(_ amount: Int = 1) -> some View {
        _EdgePadding(content: AnyView(self), top: amount, leading: amount, bottom: amount, trailing: amount)
    }
}


private func _formattedDatePickerDate(_ date: Date, style: _DatePickerStyleKind) -> String {
    switch style {
    case .graphical:
        return date.formatted(date: .complete, time: .omitted)
    case .compact:
        return date.formatted(date: .numeric, time: .omitted)
    case .field, .stepperField:
        return date.formatted(date: .abbreviated, time: .omitted)
    case .automatic:
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}


private func _currentEnvironmentValues(for ctx: _BuildContext) -> EnvironmentValues {
    _UIRuntime._currentEnvironment ?? ctx.runtime._baseEnvironment
}

private func _applyTextEnvironment(content: String, env: EnvironmentValues) -> _VNode {
    let rawLines = _wrapTextContent(content, lineLimit: env.lineLimit)
    let aligned = _alignTextLines(rawLines, alignment: env.multilineTextAlignment)
    let baseNode: _VNode
    if aligned.count <= 1 {
        baseNode = .text(aligned.first ?? "")
    } else {
        baseNode = .stack(axis: .vertical, spacing: 0, children: aligned.map(_VNode.text))
    }

    var node = baseNode
    if env.textSelectionEnabled {
        node = .textStyled(style: .underline, child: node)
    }
    guard let font = env.font else { return node }
    let descriptor = font._semanticDescriptor
    let lowercased = font.name.lowercased()
    if lowercased.contains("large") || lowercased.contains("title") || lowercased.contains("headline") || lowercased.contains("bold") || lowercased.contains("heavy") || lowercased.contains("black") || lowercased.contains("semibold") {
        node = .textStyled(style: .bold, child: node)
    }
    if lowercased.contains("caption") || lowercased.contains("subheadline") {
        node = .style(fg: .secondary, bg: nil, child: node)
    }
    if descriptor.size != nil || descriptor.weight != nil || descriptor.design != nil || descriptor.italic {
        node = .tagged(
            value: AnyHashable(_FontRole(
                size: descriptor.size,
                weight: descriptor.weight,
                design: descriptor.design,
                italic: descriptor.italic
            )),
            label: node
        )
    }
    return node
}

private func _wrapTextContent(_ content: String, lineLimit: Int?) -> [String] {
    let raw = content.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let limit = lineLimit ?? Int.max
    if raw.isEmpty { return [""] }
    return Array(raw.prefix(limit))
}

private func _alignTextLines(_ lines: [String], alignment: TextAlignment) -> [String] {
    guard lines.count > 1 else { return lines }
    let width = lines.map { $0.count }.max() ?? 0
    guard width > 0 else { return lines }
    return lines.map { line in
        let pad = max(0, width - line.count)
        switch alignment {
        case .leading:
            return line
        case .center:
            return String(repeating: " ", count: pad / 2) + line
        case .trailing:
            return String(repeating: " ", count: pad) + line
        }
    }
}

private func _controlPaddingAmount(for size: ControlSize) -> Int {
    switch size {
    case .mini, .small, .regular:
        return 0
    case .large:
        return 1
    }
}

private func _applyControlPadding(_ node: _VNode, env: EnvironmentValues) -> _VNode {
    let pad = _controlPaddingAmount(for: env.controlSize)
    var result = node
    if env.controlSize == .large {
        result = .textStyled(style: .bold, child: result)
    }
    guard pad > 0 else { return result }
    return .edgePadding(top: 0, leading: pad, bottom: 0, trailing: pad, child: result)
}

private func _disabledButtonNode(label: _VNode) -> _VNode {
    .tagged(value: AnyHashable(_DisabledControlRole.button), label: .style(
        fg: .secondary,
        bg: nil,
        child: label
    ))
}

private func _disabledToggleNode(label: _VNode, isOn: Bool) -> _VNode {
    .tagged(value: AnyHashable(_DisabledControlRole.toggle(isOn: isOn)), label: .style(
        fg: .secondary,
        bg: nil,
        child: .stack(axis: .horizontal, spacing: 1, children: [.text(isOn ? "[x]" : "[ ]"), label])
    ))
}

private func _disabledTextFieldNode(placeholder: String, text: String, isSecure: Bool = false) -> _VNode {
    let display: String
    if text.isEmpty {
        display = placeholder
    } else if isSecure {
        display = String(repeating: "•", count: text.count)
    } else {
        display = text
    }
    return .tagged(
        value: AnyHashable(_DisabledControlRole.textField(placeholder: placeholder, text: text, isSecure: isSecure)),
        label: .style(fg: .secondary, bg: nil, child: .text("[\(display)]"))
    )
}

private func _disabledMenuNode(title: String, value: String) -> _VNode {
    let display = title.isEmpty ? value : "\(title): \(value)"
    return .tagged(
        value: AnyHashable(_DisabledControlRole.menu(title: title, value: value)),
        label: .style(fg: .secondary, bg: nil, child: .text("[ \(display) v ]"))
    )
}

// Int-based padding lives here for convenience; edge-based padding is implemented in `Modifiers.swift`.
private struct _EdgePadding: View, _PrimitiveView {
    typealias Body = Never
    let content: AnyView
    let top: Int
    let leading: Int
    let bottom: Int
    let trailing: Int

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        .edgePadding(top: top, leading: leading, bottom: bottom, trailing: trailing, child: ctx.buildChild(content))
    }
}

func _flatten(_ node: _VNode) -> [_VNode] {
    switch node {
    case .empty:
        return []
    case .group(let nodes):
        return nodes.flatMap(_flatten)
    case .onDelete(_, _, let child):
        return _flatten(child)
    case .identified:
        // Preserve identity wrappers so `ScrollViewReader.scrollTo(...)` can resolve targets.
        return [node]
    // Recurse through layout-transparent modifiers to find nested groups
    case .style(let fg, let bg, let child):
        let flat = _flatten(child)
        return flat.count > 1 ? flat.map { .style(fg: fg, bg: bg, child: $0) } : [node]
    case .edgePadding(let top, let leading, let bottom, let trailing, let child):
        let flat = _flatten(child)
        return flat.count > 1 ? flat.map { .edgePadding(top: top, leading: leading, bottom: bottom, trailing: trailing, child: $0) } : [node]
    case .opacity(let o, let child):
        let flat = _flatten(child)
        return flat.count > 1 ? flat.map { .opacity(o, child: $0) } : [node]
    default:
        return [node]
    }
}

private func _menuLabelText(from node: _VNode) -> String {
    var parts: [String] = []

    func walk(_ n: _VNode) {
        switch n {
        case .text(let s):
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { parts.append(t) }
        case .image:
            // Ignore icon-only nodes; the renderers already handle images.
            break
        case .textStyled(_, let child):
            walk(child)
        case .style(_, _, let child):
            walk(child)
        case .hover(_, let child):
            walk(child)
        case .contentShapeRect(_, let child):
            walk(child)
        case .clip(_, let child):
            walk(child)
        case .shadow(let child, _, _, _, _):
            walk(child)
        case .background(let child, _):
            walk(child)
        case .overlay(let child, _):
            walk(child)
        case .modalOverlay(_, _, _, let child):
            walk(child)
        case .frame(_, _, _, _, _, _, let child):
            walk(child)
        case .edgePadding(_, _, _, _, let child):
            walk(child)
        case .identified(_, _, let child):
            walk(child)
        case .tagged(_, let label):
            walk(label)
        case .group(let nodes):
            for c in nodes { walk(c) }
        case .stack(_, _, let children):
            for c in children { walk(c) }
        case .zstack(_, let children):
            for c in children { walk(c) }
        default:
            break
        }
    }

    walk(node)
    return parts.joined(separator: " ")
}

private func _trailingNumber(in text: String) -> Double? {
    let reversedDigits = text.reversed().prefix { char in
        char.isNumber || char == "." || char == "-"
    }
    guard !reversedDigits.isEmpty else { return nil }
    return Double(String(reversedDigits.reversed()))
}

// MARK: - DisclosureGroup (Composition-only, no new _VNode case)

public struct DisclosureGroup<Label: View, Content: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let content: Content
    let isExpanded: Binding<Bool>?
    let actionScopePath: [Int]

    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
        self.isExpanded = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
        self.isExpanded = isExpanded
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, @ViewBuilder content: @escaping () -> Content) where Label == Text {
        self.label = Text(title)
        self.content = content()
        self.isExpanded = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) where Label == Text {
        self.label = Text(title)
        self.content = content()
        self.isExpanded = isExpanded
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let controlPath = ctx.path

        // Use external binding or internal state via runtime state storage
        let expanded: Bool
        if let binding = isExpanded {
            expanded = binding.wrappedValue
        } else {
            let seed = _StateSeed(fileID: "DisclosureGroup", line: UInt(controlPath.hashValue & 0x7FFF))
            expanded = runtime._getState(seed: seed, path: controlPath, initial: { false })
        }

        let labelNode = ctx.buildChild(label)
        let labelText = _menuLabelText(from: labelNode)

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            let chevron = expanded ? "v" : ">"
            let header = _VNode.style(fg: .secondary, bg: nil, child: .stack(axis: .horizontal, spacing: 1, children: [.text(chevron), labelNode]))
            if expanded {
                let contentNode = ctx.buildChild(content)
                return .tagged(
                    value: AnyHashable(_DisclosureGroupRole(label: labelText, isExpanded: expanded, toggleActionID: nil)),
                    label: .stack(axis: .vertical, spacing: 0, children: [header, .edgePadding(top: 0, leading: 2, bottom: 0, trailing: 0, child: contentNode)])
                )
            }
            return .tagged(
                value: AnyHashable(_DisclosureGroupRole(label: labelText, isExpanded: expanded, toggleActionID: nil)),
                label: header
            )
        }

        let isFocused = runtime._isFocused(path: controlPath)
        let id = runtime._registerAction({
            runtime._setFocus(path: controlPath)
            if let binding = self.isExpanded {
                binding.wrappedValue.toggle()
            } else {
                let seed = _StateSeed(fileID: "DisclosureGroup", line: UInt(controlPath.hashValue & 0x7FFF))
                runtime._setState(seed: seed, path: controlPath, value: !expanded)
            }
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)

        let chevron = expanded ? "v" : ">"
        let focusPrefix: _VNode = isFocused ? .text("> ") : .text("  ")
        let header: _VNode = .tapTarget(id: id, count: 1, child: .stack(axis: .horizontal, spacing: 0, children: [focusPrefix, .text(chevron), .text(" "), labelNode]))

        if expanded {
            let contentNode = ctx.buildChild(content)
            return .tagged(
                value: AnyHashable(_DisclosureGroupRole(label: labelText, isExpanded: expanded, toggleActionID: id.raw)),
                label: .stack(axis: .vertical, spacing: 0, children: [header, .edgePadding(top: 0, leading: 2, bottom: 0, trailing: 0, child: contentNode)])
            )
        }
        return .tagged(
            value: AnyHashable(_DisclosureGroupRole(label: labelText, isExpanded: expanded, toggleActionID: id.raw)),
            label: header
        )
    }
}

// MARK: - Stepper (Composition-only, no new _VNode case)

public struct Stepper<Label: View>: View, _PrimitiveView {
    public typealias Body = Never

    let label: Label
    let onIncrement: (() -> Void)?
    let onDecrement: (() -> Void)?
    let actionScopePath: [Int]

    public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?) {
        self.label = label()
        self.onIncrement = onIncrement
        self.onDecrement = onDecrement
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(_ title: String, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?) where Label == Text {
        self.label = Text(title)
        self.onIncrement = onIncrement
        self.onDecrement = onDecrement
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init<V: Strideable>(_ title: String, value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1) where Label == Text, V.Stride: BinaryInteger {
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.onIncrement = {
            let next = value.wrappedValue.advanced(by: step)
            if next <= bounds.upperBound { value.wrappedValue = next }
        }
        self.onDecrement = {
            let prev = value.wrappedValue.advanced(by: -step)
            if prev >= bounds.lowerBound { value.wrappedValue = prev }
        }
    }

    public init<V: Strideable>(_ title: String, value: Binding<V>, step: V.Stride = 1) where Label == Text, V.Stride: BinaryInteger {
        self.label = Text(title)
        self.actionScopePath = _UIRuntime._currentPath ?? []
        self.onIncrement = { value.wrappedValue = value.wrappedValue.advanced(by: step) }
        self.onDecrement = { value.wrappedValue = value.wrappedValue.advanced(by: -step) }
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)
        let labelNode = ctx.buildChild(label)

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(
                .style(fg: .secondary, bg: nil, child: .stack(axis: .horizontal, spacing: 1, children: [.text("[-]"), labelNode, .text("[+]")])),
                env: env
            )
        }

        let decPath = ctx.path + [0]
        let incPath = ctx.path + [1]

        let decFocused = runtime._isFocused(path: decPath)
        let incFocused = runtime._isFocused(path: incPath)

        let decID = runtime._registerAction({
            runtime._setFocus(path: decPath)
            self.onDecrement?()
        }, path: actionScopePath)
        runtime._registerFocusable(path: decPath, activate: decID)

        let incID = runtime._registerAction({
            runtime._setFocus(path: incPath)
            self.onIncrement?()
        }, path: actionScopePath)
        runtime._registerFocusable(path: incPath, activate: incID)

        let decButton: _VNode = .tapTarget(id: decID, count: 1, child: .text(decFocused ? ">[-]" : " [-]"))
        let incButton: _VNode = .tapTarget(id: incID, count: 1, child: .text(incFocused ? ">[+]" : " [+]"))

        let node: _VNode = .stack(axis: .horizontal, spacing: 1, children: [decButton, labelNode, incButton])
        let labelText = _menuLabelText(from: labelNode)
        return _applyControlPadding(
            .tagged(
                value: AnyHashable(_StepperRole(label: labelText, value: _trailingNumber(in: labelText))),
                label: node
            ),
            env: env
        )
    }
}

// MARK: - Slider v1 (Composition-only, no new _VNode case)

public struct Slider<Label: View, ValueLabel: View>: View, _PrimitiveView {
    public typealias Body = Never

    let value: Binding<Double>
    let bounds: ClosedRange<Double>
    let step: Double?
    let label: Label
    let minimumValueLabel: ValueLabel?
    let maximumValueLabel: ValueLabel?
    let actionScopePath: [Int]

    public init(value: Binding<Double>, in bounds: ClosedRange<Double> = 0...1, step: Double? = nil, @ViewBuilder label: () -> Label) where ValueLabel == EmptyView {
        self.value = value
        self.bounds = bounds
        self.step = step
        self.label = label()
        self.minimumValueLabel = nil
        self.maximumValueLabel = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(value: Binding<Double>, in bounds: ClosedRange<Double> = 0...1, step: Double? = nil) where Label == EmptyView, ValueLabel == EmptyView {
        self.value = value
        self.bounds = bounds
        self.step = step
        self.label = EmptyView()
        self.minimumValueLabel = nil
        self.maximumValueLabel = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    public init(value: Binding<Float>, in bounds: ClosedRange<Float> = 0...1, step: Float? = nil) where Label == EmptyView, ValueLabel == EmptyView {
        let dbl = Binding<Double>(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Float($0) })
        self.value = dbl
        self.bounds = Double(bounds.lowerBound)...Double(bounds.upperBound)
        self.step = step.map(Double.init)
        self.label = EmptyView()
        self.minimumValueLabel = nil
        self.maximumValueLabel = nil
        self.actionScopePath = _UIRuntime._currentPath ?? []
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let runtime = ctx.runtime
        let env = _currentEnvironmentValues(for: ctx)

        let trackWidth = 10
        let fraction = bounds.upperBound > bounds.lowerBound
            ? (value.wrappedValue - bounds.lowerBound) / (bounds.upperBound - bounds.lowerBound)
            : 0.0
        let clampedFraction = max(0, min(1, fraction))
        let filledCount = Int((clampedFraction * Double(trackWidth)).rounded())
        let emptyCount = trackWidth - filledCount
        let track = "[" + String(repeating: "=", count: filledCount) + "O" + String(repeating: "-", count: emptyCount) + "]"

        guard env.isEnabled, _UIRuntime._hitTestingEnabled else {
            return _applyControlPadding(.style(fg: .secondary, bg: nil, child: .text(track)), env: env)
        }

        let stepAmount = step ?? ((bounds.upperBound - bounds.lowerBound) / Double(trackWidth))
        let decPath = ctx.path + [0]
        let incPath = ctx.path + [1]

        let decFocused = runtime._isFocused(path: decPath)
        let incFocused = runtime._isFocused(path: incPath)

        let setID = runtime._registerDoubleSetter({ next in
            self.value.wrappedValue = min(self.bounds.upperBound, max(self.bounds.lowerBound, next))
        }, path: actionScopePath)

        let decID = runtime._registerAction({
            runtime._setFocus(path: decPath)
            self.value.wrappedValue = max(self.bounds.lowerBound, self.value.wrappedValue - stepAmount)
        }, path: actionScopePath)
        runtime._registerFocusable(path: decPath, activate: decID)

        let incID = runtime._registerAction({
            runtime._setFocus(path: incPath)
            self.value.wrappedValue = min(self.bounds.upperBound, self.value.wrappedValue + stepAmount)
        }, path: actionScopePath)
        runtime._registerFocusable(path: incPath, activate: incID)

        let decButton: _VNode = .tapTarget(id: decID, count: 1, child: .text(decFocused ? ">-" : " -"))
        let incButton: _VNode = .tapTarget(id: incID, count: 1, child: .text(incFocused ? ">+" : " +"))

        let node: _VNode = .stack(axis: .horizontal, spacing: 1, children: [decButton, .text(track), incButton])
        let labelText = _menuLabelText(from: ctx.buildChild(label))
        return _applyControlPadding(
            .tagged(
                value: AnyHashable(_SliderRole(
                    label: labelText,
                    value: value.wrappedValue,
                    lowerBound: bounds.lowerBound,
                    upperBound: bounds.upperBound,
                    step: step,
                    setActionID: setID.raw
                )),
                label: node
            ),
            env: env
        )
    }
}

// MARK: - Parity Additions

public struct ViewThatFits: View, _PrimitiveView {
    public typealias Body = Never

    let axes: Axis.Set
    let content: AnyView

    public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> some View) {
        self.axes = axes
        self.content = AnyView(content())
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let builtContent = ctx.buildChild(content)
        let children = _flatten(builtContent)
        guard !children.isEmpty else { return .empty }
        return .viewThatFits(axes: axes, children: children)
    }
}

public struct TextEditor: View, _PrimitiveView {
    public typealias Body = Never

    let text: Binding<String>

    public init(text: Binding<String>) {
        self.text = text
    }

    func _makeNode(_ ctx: inout _BuildContext) -> _VNode {
        let env = _currentEnvironmentValues(for: ctx)
        let runtime = ctx.runtime
        let path = ctx.path
        let actionScopePath = _UIRuntime._currentPath ?? path

        let controlPath = path + [ctx.nextChildIndex]
        ctx.nextChildIndex += 1

        let currentText = text.wrappedValue
        let editor = runtime._getTextEditor(path: controlPath, initial: currentText)
        let isFocused = runtime._isFocused(path: controlPath)

        let id = runtime._registerAction({
            runtime._setFocus(path: controlPath)
        }, path: actionScopePath)
        runtime._registerFocusable(path: controlPath, activate: id)
        runtime._registerTextEditor(path: controlPath, _TextEditor(handle: { ev in
            var scalars = Array(text.wrappedValue.unicodeScalars)
            var cursor = min(max(0, runtime._getTextCursor(path: controlPath)), scalars.count)

            func save() {
                text.wrappedValue = String(String.UnicodeScalarView(scalars))
                runtime._setTextCursor(path: controlPath, cursor)
            }

            switch ev {
            case .left:
                cursor = max(0, cursor - 1)
                runtime._setTextCursor(path: controlPath, cursor)
            case .right:
                cursor = min(scalars.count, cursor + 1)
                runtime._setTextCursor(path: controlPath, cursor)
            case .home:
                cursor = 0
                runtime._setTextCursor(path: controlPath, cursor)
            case .end:
                cursor = scalars.count
                runtime._setTextCursor(path: controlPath, cursor)
            case .killToEnd:
                guard cursor < scalars.count else { return }
                scalars.removeSubrange(cursor..<scalars.count)
                save()
            case .backspace:
                guard cursor > 0, !scalars.isEmpty else { return }
                scalars.remove(at: cursor - 1)
                cursor -= 1
                save()
            case .delete:
                guard cursor < scalars.count else { return }
                scalars.remove(at: cursor)
                save()
            case .char(let codepoint):
                guard let scalar = UnicodeScalar(codepoint) else { return }
                let value = scalar.value
                guard value == 10 || value == 13 || (value >= 32 && value != 127) else { return }
                scalars.insert(value == 13 ? UnicodeScalar(10)! : scalar, at: cursor)
                cursor += 1
                save()
            }
        }, replace: { next in
            var scalars: [UnicodeScalar] = []
            scalars.reserveCapacity(next.unicodeScalars.count)
            for scalar in next.unicodeScalars {
                let value = scalar.value
                guard value == 10 || value == 13 || (value >= 32 && value != 127) else { continue }
                scalars.append(value == 13 ? UnicodeScalar(10)! : scalar)
            }
            text.wrappedValue = String(String.UnicodeScalarView(scalars))
            runtime._setTextCursor(path: controlPath, scalars.count)
        }))

        // Sync binding → runtime
        if editor.text != currentText {
            runtime._updateTextEditor(path: controlPath, text: currentText)
        }

        // Build multiline text as a stack of lines
        let style: _TextFieldStyleKind = env.textFieldStyleKind
        return .tagged(
            value: AnyHashable(_TextInputRole.textEditor),
            label: .textField(id: id, placeholder: "", text: currentText, cursor: editor.cursor, isFocused: isFocused, isSecure: false, style: style)
        )
    }
}

public struct AttributedString {
    var segments: [_StyledTextSegment]

    public init(_ string: String) {
        self.segments = [_StyledTextSegment(string)]
    }

    public init(_ string: String, foregroundColor: Color) {
        self.segments = [_StyledTextSegment(string, fg: foregroundColor)]
    }
}

extension Text {
    public init(_ attributedString: AttributedString) {
        let joined = attributedString.segments.map(\.content).joined()
        self.content = joined
        self._segments = attributedString.segments.map {
            _TextSegment($0.content, fg: $0.fg, bold: $0.bold, italic: $0.italic)
        }
    }
}
