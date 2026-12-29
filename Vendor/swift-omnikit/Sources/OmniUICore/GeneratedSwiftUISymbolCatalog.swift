// Generated compile-surface SwiftUI symbol shims.
// These declarations intentionally prioritize exact-name overlap for parity tracking.
// Behavior is not implemented here; use the audit and focused implementations elsewhere for semantic support.

import Foundation

public enum CoordinateSpace: @unchecked Sendable {
    case local
    case global
    case named(AnyHashable)
}

public enum AccessibilityActionCategory {
}


public enum AccessibilityActionKind {
}


public enum AccessibilityAdjustmentDirection {
    case decrement
    case increment
}


public enum AccessibilityAttachmentModifier {
    public enum Body {
    }
}


public enum AccessibilityChildBehavior {
    case combine
    case contain
    case ignore
}


public enum AccessibilityDirectTouchOptions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum AccessibilityFocusState {
    public enum Binding {
    }
}


public enum AccessibilityLabeledPairRole {
    case content
    case label
}


public enum AccessibilityRotorContent {
}


public enum AccessibilityRotorContentBuilder {
}


public enum AccessibilityRotorEntry {
    public enum Body {
    }
}


public enum AccessibilitySystemRotor {
}


public enum AccessibilityTechnologies {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }
}


public enum AccessibilityZoomGestureAction {
    public enum Direction {
        case zoomIn
        case zoomOut
    }
}


public enum AccessoryBarActionButtonStyle {
    public enum Body {
    }
}


public enum AccessoryBarButtonStyle {
    public enum Body {
    }
}


public enum AccessoryCircularCapacityGaugeStyle {
    public enum Body {
    }
}


public enum AccessoryCircularGaugeStyle {
    public enum Body {
    }
}


public enum AccessoryLinearCapacityGaugeStyle {
    public enum Body {
    }
}


public enum AccessoryLinearGaugeStyle {
    public enum Body {
    }
}


public enum AdaptableTabBarPlacement {
}


public enum AlertScene {
    public enum Body {
    }
}


public enum AlternatingRowBackgroundBehavior {
}


public enum AnimatableModifier {
}


public enum AnyCompositorContent {
    public enum Body {
    }
}


public enum AnyScrollTargetBehavior {
}


public enum AnyTabContent {
    public enum Body {
    }

    public enum TabValue {
    }
}


public enum AssistiveAccess {
    public enum Body {
    }
}


public enum AttributedTextFormatting {
    public enum Transferable {
        public enum Representation {
        }
    }
}


public enum AttributedTextSelection {
    public enum Attributes {
        public enum Element {
        }

        public enum Iterator {
        }
    }

    public enum Indices {
    }
}


public enum AutomaticControlGroupStyle {
    public enum Body {
    }
}


public enum AutomaticDisclosureGroupStyle {
    public enum Body {
    }
}


public enum AutomaticImmersionStyle {
}


public enum AutomaticLabeledContentStyle {
    public enum Body {
    }
}


public enum AutomaticMenuBarExtraStyle {
}


public enum AutomaticNavigationSplitViewStyle {
    public enum Body {
    }
}


public enum AutomaticNavigationTransition {
}


public enum AutomaticPresentationSizing {
}


public enum AutomaticTableStyle {
    public enum Body {
    }
}


public enum AutomaticTextEditorStyle {
    public enum Body {
        public enum Body {
        }
    }
}


public enum BackgroundTask {
}


public enum BadgeProminence {
}


public enum BalancedNavigationSplitViewStyle {
    public enum Body {
    }
}


public enum BorderedButtonMenuStyle {
    public enum Body {
    }
}


public struct BorderedListStyle: ListStyle, Hashable, Sendable {
    public var alternatesRowBackgrounds: Bool
    public init(alternatesRowBackgrounds: Bool = false) {
        self.alternatesRowBackgrounds = alternatesRowBackgrounds
    }
}


public enum BorderedTableStyle {
    public enum Body {
    }
}


public enum BorderlessButtonMenuButtonStyle {
}


public struct BorderlessButtonMenuStyle: Hashable, Sendable {
    public init() {}
    public static var borderlessButton: BorderlessButtonMenuStyle { BorderlessButtonMenuStyle() }
}


public struct BorderlessButtonStyle: ButtonStyle, Hashable, Sendable {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label }
}


public enum BorderlessPullDownMenuButtonStyle {
}


public enum ButtonBorderShape {
    public enum AnimatableData {
    }

    public enum Body {
    }

    public enum InsetShape {
    }
}


public enum ButtonMenuStyle {
    public enum Body {
    }
}


public enum ButtonRepeatBehavior {
}


public enum ButtonToggleStyle {
    public enum Body {
    }
}


#if false
public enum CheckboxToggleStyle {
    public enum Body {
    }
}
#endif


public struct CircularProgressViewStyle: Hashable, Sendable {
    public init() {}
}


public enum ColumnsFormStyle {
    public enum Body {
    }
}


public enum CommandMenu {
    public enum Body {
    }
}


public enum CompactMenuControlGroupStyle {
    public enum Body {
    }
}


public enum CompositorContent {
}


public enum CompositorContentBuilder {
    public enum Content {
        public enum Body {
        }
    }
}


public enum ContainerBackgroundPlacement {
}


public enum ContentMarginPlacement {
    case scrollContent
}


public enum ContentToolbarPlacement {
}


public enum ContextMenu {
}


public enum ControlGroup {
    public enum Body {
    }
}


public enum ControlGroupStyle {
    public enum Configuration {
    }
}


public enum ControlGroupStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum ControlWidget {
}


public enum ControlWidgetConfiguration {
}


public enum ControlWidgetConfigurationBuilder {
}


public enum ControlWidgetTemplate {
}


public enum ControlWidgetTemplateBuilder {
}


public enum CustomPresentationDetent {
    public enum Context {
    }
}


public enum CustomizableToolbarContent {
}


public enum DatePickerComponents {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum DatePickerStyleConfiguration {
    public enum Label {
        public enum Body {
        }
    }
}


public enum DefaultButtonLabel {
    public enum Body {
    }
}


public enum DefaultButtonStyle {
    public enum Body {
    }
}


public enum DefaultDateProgressLabel {
    public enum Body {
    }
}


public enum DefaultDocumentGroupLaunchActions {
    public enum Body {
    }
}


public enum DefaultFocusEvaluationPriority {
}


public enum DefaultGroupBoxStyle {
    public enum Body {
    }
}


public enum DefaultLabelStyle {
    public enum Body {
    }
}


public enum DefaultListStyle {
}


public enum DefaultMenuButtonStyle {
}


public enum DefaultMenuStyle {
    public enum Body {
    }
}


public enum DefaultPickerStyle {
}


public enum DefaultProgressViewStyle {
    public enum Body {
    }
}


public enum DefaultSettingsLinkLabel {
    public enum Body {
    }
}


public enum DefaultShareLinkLabel {
    public enum Body {
    }
}


public enum DefaultTabLabel {
    public enum Body {
    }
}


public enum DefaultTabViewStyle {
}


public enum DefaultTextFieldStyle {
}


public enum DefaultToggleStyle {
    public enum Body {
    }
}


public enum DefaultToolbarItem {
    public enum Body {
    }
}


public enum DefaultWindowStyle {
}


public enum DefaultWindowToolbarStyle {
}


public enum DefaultWindowVisibilityToggleLabel {
    public enum Body {
    }
}


public enum DialogSeverity {
}


// DisclosureGroup is now a real struct in Primitives.swift


public enum DisclosureGroupStyle {
    public enum Configuration {
    }
}


public enum DisclosureGroupStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum DisclosureTableRow {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum DismissBehavior {
}


public enum DismissImmersiveSpaceAction {
}


public enum DismissSearchAction {
}


public enum DismissWindowAction {
}


public enum DisplayProxy {
}


public enum DocumentBaseBox {
}


public enum DocumentConfiguration {
}


public enum DocumentGroup {
    public enum Body {
    }
}


public enum DragConfiguration {
    public enum OperationsOutsideApp {
    }

    public enum OperationsWithinApp {
    }
}


public enum DragDropPreviewsFormation {
}


public struct DragGesture: Sendable {
    public struct Value: Sendable {
        public var startLocation: CGPoint
        public var location: CGPoint
        public var translation: CGSize

        public init(startLocation: CGPoint, location: CGPoint, translation: CGSize) {
            self.startLocation = startLocation
            self.location = location
            self.translation = translation
        }
    }

    public var minimumDistance: CGFloat
    public var coordinateSpace: CoordinateSpace

    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) {
        self.minimumDistance = minimumDistance
        self.coordinateSpace = coordinateSpace
    }

    private var _onChanged: (@MainActor @Sendable (Value) -> Void)?
    private var _onEnded: (@MainActor @Sendable (Value) -> Void)?

    public func onChanged(_ action: @escaping @MainActor @Sendable (Value) -> Void) -> DragGesture {
        var copy = self
        copy._onChanged = action
        return copy
    }

    public func onEnded(_ action: @escaping @MainActor @Sendable (Value) -> Void) -> DragGesture {
        var copy = self
        copy._onEnded = action
        return copy
    }

    public func updating<State>(
        _ state: GestureState<State>,
        body: @escaping @MainActor @Sendable (Value, inout State, inout Transaction) -> Void
    ) -> DragGesture {
        _ = state
        _ = body
        return self
    }

    public func updating<State>(
        _ state: Binding<State>,
        body: @escaping @MainActor @Sendable (Value, inout State, inout Transaction) -> Void
    ) -> DragGesture {
        _ = state
        _ = body
        return self
    }

    @MainActor
    public func _fireChanged(_ value: Value) {
        _onChanged?(value)
    }

    @MainActor
    public func _fireEnded(_ value: Value) {
        _onEnded?(value)
    }
}


public enum DragSession {
    public enum ID {
    }

    public enum Phase {
        case active
        case dataTransferCompleted
        case initial
    }
}


public enum DropConfiguration {
}


#if false
public enum DropDelegate {
}
#endif


#if false
public enum DropInfo {
}
#endif


public enum DropOperation {
    case alias
    case cancel
    case copy
    case delete
    case forbidden
    case move

    public enum Set {
        public enum ArrayLiteralElement {
        }

        public enum Element {
        }

        public enum RawValue {
        }
    }
}


#if false
public enum DropProposal {
}
#endif


public enum DropSession {
    public enum ID {
    }

    public enum LocalSession {
    }

    public enum Phase {
        case active
        case dataTransferCompleted
        case entering
        case exiting
    }
}


public enum DynamicTableRowContent {
}


public enum EditActions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum EditableCollectionContent {
    public enum Body {
    }
}


public enum EmptyControlWidgetConfiguration {
    public enum Body {
    }
}


public enum EmptyControlWidgetTemplate {
    public enum Body {
    }
}


public enum EmptyMatchedTransitionSourceConfiguration {
}


public enum EmptyTableRowContent {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum EmptyWidgetConfiguration {
    public enum Body {
    }
}


public enum EquatableView {
    public enum Body {
    }
}


public enum ExpandedWindowToolbarStyle {
}


public enum FetchRequest {
    public enum Configuration {
    }
}


public enum FetchedResults {
    public enum Element {
    }

    public enum Index {
    }

    public enum Indices {
    }

    public enum Iterator {
    }

    public enum SubSequence {
    }
}


public enum FileDialogBrowserOptions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum FileDocument {
    public enum ReadConfiguration {
    }

    public enum WriteConfiguration {
    }
}


public enum FileDocumentConfiguration {
}


public enum FileDocumentReadConfiguration {
}


public enum FileDocumentWriteConfiguration {
}


public enum FillShapeStyle {
    public enum Resolved {
    }
}


public enum FindContext {
}


public enum FittedPresentationSizing {
}


public enum FocusInteractions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum FocusedBinding {
}


public enum FocusedObject {
    public enum Wrapper {
    }
}


@propertyWrapper
public struct FocusedValue<Value> {
    private let keyPath: KeyPath<FocusedValues, Value?>

    public init(_ keyPath: KeyPath<FocusedValues, Value?>) {
        self.keyPath = keyPath
    }

    public var wrappedValue: Value? {
        FocusedValues._current[keyPath: keyPath]
    }
}


public protocol FocusedValueKey {
    associatedtype Value
}


public struct FocusedValues {
    private var storage: [ObjectIdentifier: Any] = [:]

    public init() {}

    public subscript<Key: FocusedValueKey>(key: Key.Type) -> Key.Value? {
        get { storage[ObjectIdentifier(key)] as? Key.Value }
        set { storage[ObjectIdentifier(key)] = newValue }
    }

    nonisolated(unsafe) static var _current = FocusedValues()
}


public enum FormPresentationSizing {
}


public enum FormStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }
}


public enum FrameResizeDirection {
    case inward
    case outward

    public enum AllCases {
    }

    public enum RawValue {
    }

    public enum Set {
        public enum ArrayLiteralElement {
        }

        public enum Element {
        }

        public enum RawValue {
        }
    }
}


public enum FrameResizePosition {
    case bottom
    case bottomLeading
    case bottomTrailing
    case leading
    case top
    case topLeading
    case topTrailing
    case trailing

    public enum AllCases {
    }

    public enum RawValue {
    }
}


public enum FullImmersionStyle {
}


public enum GaugeStyleConfiguration {
    public enum CurrentValueLabel {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }

    public enum MarkedValueLabel {
        public enum Body {
        }
    }

    public enum MaximumValueLabel {
        public enum Body {
        }
    }

    public enum MinimumValueLabel {
        public enum Body {
        }
    }
}


@propertyWrapper
public struct GestureState<Value> {
    private var value: Value

    public init(wrappedValue: Value) {
        self.value = wrappedValue
    }

    public init(initialValue: Value) {
        self.value = initialValue
    }

    public var wrappedValue: Value {
        get { value }
        nonmutating set { _ = newValue }
    }

    public var projectedValue: Binding<Value> {
        Binding(get: { value }, set: { _ in })
    }
}


public enum GestureStateGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum GlassButtonStyle {
    public enum Body {
    }
}


public enum GlassProminentButtonStyle {
    public enum Body {
    }
}


public enum GridLayout {
    public enum AnimatableData {
    }

    public enum Body {
    }

    public enum Cache {
    }
}


public enum GroupBoxStyle {
    public enum Configuration {
    }
}


public enum GroupBoxStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum GroupedTabViewStyle {
}


public enum HSplitView {
    public enum Body {
    }
}


public enum HandGestureShortcut {
}


public enum HelpLink {
    public enum Body {
    }
}


public enum HiddenTitleBarWindowStyle {
}


public enum HoverPhase {
    case ended
}


public enum ImmersionChangeContext {
}


public enum ImmersionStyle {
}


public enum ImmersiveSpaceContent {
}


public enum ImmersiveSpaceContentBuilder {
}


public enum ImportFromDevicesCommands {
    public enum Body {
    }
}


public enum IndexedIdentifierCollection {
    public enum Element {
    }

    public enum Index {
    }

    public enum Indices {
    }

    public enum Iterator {
    }

    public enum SubSequence {
    }
}


public enum InlinePickerStyle {
}


public enum InsetListStyle {
}


public enum InsetTableStyle {
    public enum Body {
    }
}


public enum InspectorCommands {
    public enum Body {
    }
}


public enum InterfaceOrientation {
    public enum AllCases {
    }

    public enum ID {
    }
}


public enum ItemProviderTableRowModifier {
    public enum Body {
    }
}


public enum LabeledContentStyle {
    public enum Configuration {
    }
}


public enum LabeledContentStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum LabeledControlGroupContent {
    public enum Body {
    }
}


public enum LabeledToolbarItemGroupContent {
    public enum Body {
    }
}


public enum LimitedAvailabilityConfiguration {
    public enum Body {
    }
}


public enum LinearCapacityGaugeStyle {
    public enum Body {
    }
}


public struct LinearProgressViewStyle: Hashable, Sendable {
    public init() {}
    public static var linear: LinearProgressViewStyle { LinearProgressViewStyle() }
}


public struct LinkButtonStyle: ButtonStyle, Hashable, Sendable {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label }
}


public enum LinkShapeStyle {
    public enum Resolved {
    }
}


public enum ListItemTint {
}


public struct LongPressGesture: Sendable {
    public var minimumDuration: Double
    public var maximumDistance: CGFloat

    public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) {
        self.minimumDuration = minimumDuration
        self.maximumDistance = maximumDistance
    }

    private var _onEnded: (@Sendable (Bool) -> Void)?

    public func onEnded(_ action: @escaping @Sendable (Bool) -> Void) -> LongPressGesture {
        var copy = self
        copy._onEnded = action
        return copy
    }

    public func _fireEnded(_ value: Bool) {
        _onEnded?(value)
    }
}


public enum MagnificationGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum MagnifyGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum MatchedTransitionSourceConfiguration {
}


public enum MenuActionDismissBehavior {
}


public enum MenuBarExtraStyle {
}


public enum MenuButton {
    public enum Body {
    }
}


public enum MenuButtonStyle {
}


public enum MenuControlGroupStyle {
    public enum Body {
    }
}


public enum MenuOrder {
}


public enum MenuStyle {
    public enum Configuration {
    }
}


public enum MenuStyleConfiguration {
    public enum Content {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum ModifiedContent {
    public enum Data {
    }

    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum MoveCommandDirection {
    case down
    case left
    case right
    case up
}


#if !os(Linux)
public enum NSApplicationDelegateAdaptor {
}
#endif


public enum NSGestureRecognizerRepresentable {
    public enum Context {
    }

    public enum CoordinateSpaceConverter {
    }
}


public enum NSGestureRecognizerRepresentableContext {
}


public enum NSGestureRecognizerRepresentableCoordinateSpaceConverter {
}


public enum NSGestureRecognizerType {
}


#if !os(Linux)
public enum NSHostingController {
}
#endif


public enum NSHostingMenu {
}


public enum NSHostingSceneBridgingOptions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum NSHostingSceneRepresentation {
}


public struct NSHostingSizingOptions: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let minSize = NSHostingSizingOptions(rawValue: 1 << 0)
    public static let intrinsicContentSize = NSHostingSizingOptions(rawValue: 1 << 1)
    public static let preferredContentSize = NSHostingSizingOptions(rawValue: 1 << 2)
}


open class NSHostingView<Content: View>: NSView {
    public var rootView: Content
    public var sizingOptions: NSHostingSizingOptions = []

    @MainActor
    public init(rootView: Content) {
        self.rootView = rootView
        super.init(frame: .zero)
    }

    public required init?(coder: NSCoder) {
        return nil
    }
}


public enum NSUserActivity {
    public enum TypedPayloadError {
        case encodingError
        case invalidContent
    }
}


public enum NSViewControllerRepresentable {
    public enum Context {
    }

    public enum LayoutOptions {
    }
}


public enum NSViewControllerRepresentableContext {
}


public enum NSViewControllerType {
}


#if os(Linux)
open class NSWindow: _OmniNSWindow, @unchecked Sendable {
    public enum HostingSheetRepresentation {
    }
}
#else
public enum NSWindow {
    public enum HostingSheetRepresentation {
    }
}
#endif


public enum NavigationControlGroupStyle {
    public enum Body {
    }
}


public enum NavigationSplitViewColumn: Hashable, Sendable {
    case sidebar
    case content
    case detail
}


public enum NavigationSplitViewStyle {
    public enum Configuration {
    }
}


public enum NavigationSplitViewStyleConfiguration {
}


public enum NewDocumentAction {
}


public enum NewDocumentButton {
    public enum Body {
    }
}


public enum OnInsertTableRowModifier {
    public enum Body {
    }
}


public enum OpenDocumentAction {
}


public enum OpenImmersiveSpaceAction {
    public enum Result {
        case error
        case opened
        case userCancelled
    }
}


#if false
public enum OpenSettingsAction {
}
#endif


public struct OpenWindowAction: Sendable {
    public enum SharingBehavior {
    }

    private let open: @Sendable (String) -> Void

    public init(_ open: @escaping @Sendable (String) -> Void = { _ in }) {
        self.open = open
    }

    public func callAsFunction(id: String) {
        open(id)
    }
}


public enum OutlineGroup {
    public enum Body {
    }

    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum OutlineSubgroupChildren {
    public enum Body {
    }
}


public enum PagePresentationSizing {
}


public enum PagingScrollTargetBehavior {
}


public enum PaletteControlGroupStyle {
    public enum Body {
    }
}


public enum PalettePickerStyle {
}


public enum PaletteSelectionEffect {
}


public enum PasteButton {
    public enum Body {
    }
}


public enum PencilDoubleTapGestureValue {
}


public enum PencilHoverPose {
}


public enum PencilPreferredAction {
}


public enum PencilSqueezeGesturePhase {
    case failed
}


public enum PencilSqueezeGestureValue {
}


public enum PlaceholderTextShapeStyle {
    public enum Resolved {
    }
}


public enum PlainTextEditorStyle {
    public enum Body {
    }
}


public enum PlainWindowStyle {
}


public enum PointerStyle {
}


public enum PopUpButtonPickerStyle {
}


public enum PopoverAttachmentAnchor {
    case rect(_AnchorSource)
}


public enum PresentationAdaptation {
}


public enum PresentationBackgroundInteraction {
}


public enum PresentationContentInteraction {
}


public enum PresentationSizing {
}


public enum PresentationSizingContext {
}


public enum PresentationSizingRoot {
}


public enum PresentedWindowContent {
    public enum Body {
    }
}


public enum PreviewContext {
}


public enum PreviewContextKey {
}


public enum PreviewDevice {
    public enum ExtendedGraphemeClusterLiteralType {
    }

    public enum RawValue {
    }

    public enum StringLiteralType {
    }

    public enum UnicodeScalarLiteralType {
    }
}


public enum PreviewModifier {
    public enum Content {
    }
}


public enum PreviewModifierContent {
    public enum Body {
    }
}


public enum PreviewPlatform {
    case iOS
    case macOS
    case tvOS
    case watchOS
}


public enum PrimitiveButtonStyle {
    public enum Configuration {
    }
}


public enum PrimitiveButtonStyleConfiguration {
    public enum Label {
        public enum Body {
        }
    }
}


public enum ProgressViewStyle {
    public enum Configuration {
    }
}


public enum ProgressViewStyleConfiguration {
    public enum CurrentValueLabel {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum ProgressiveImmersionAspectRatio {
}


public enum ProgressiveImmersionStyle {
}


public enum ProminentDetailNavigationSplitViewStyle {
    public enum Body {
    }
}


public enum PullDownButton {
}


public enum PullDownMenuBarExtraStyle {
}


public enum PullDownMenuButtonStyle {
}


public enum RadioGroupPickerStyle {
}


public enum ReferenceFileDocument {
    public enum ReadConfiguration {
    }

    public enum WriteConfiguration {
    }
}


public enum ReferenceFileDocumentConfiguration {
}


public enum RefreshAction {
}


public enum RemoteDeviceIdentifier {
}


public enum RemoteImmersiveSpace {
    public enum Body {
    }
}


public enum RenameAction {
}


public enum RenameButton {
    public enum Body {
    }
}


public enum ResetFocusAction {
}


public enum RotateGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum RotationGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum SceneLaunchBehavior {
}


public enum ScenePadding {
}


public enum ScenePhase: Sendable, Equatable {
    case active
    case background
    case inactive
}


public enum SceneRestorationBehavior {
}


public enum SceneStorage {
}


public enum ScrollAnchorRole {
}


public enum ScrollBounceBehavior {
}


public enum ScrollDismissesKeyboardMode {
}


public enum ScrollEdgeEffectStyle {
}


public struct ScrollIndicatorVisibility: Hashable, Sendable {
    public init() {}

    public static let automatic = ScrollIndicatorVisibility()
    public static let visible = ScrollIndicatorVisibility()
    public static let hidden = ScrollIndicatorVisibility()
    public static let never = ScrollIndicatorVisibility()
}


public enum ScrollInputBehavior {
}


public enum ScrollInputKind {
}


public enum ScrollTargetBehavior {
    public enum Properties {
    }

    public enum PropertiesContext {
    }

    public enum TargetContext {
    }
}


public enum ScrollTargetBehaviorContext {
}


public enum ScrollTargetBehaviorProperties {
}


public enum ScrollTargetBehaviorPropertiesContext {
}


public enum ScrollTransitionConfiguration {
    public enum Threshold {
    }
}


public enum ScrollTransitionPhase {
    case bottomTrailing
    case identity
    case topLeading
}


public enum SearchFieldPlacement {
}


public enum SearchPresentationToolbarBehavior {
}


public enum SearchScopeActivation {
}


public enum SearchSuggestionsPlacement {
    public enum Set {
        public enum ArrayLiteralElement {
        }

        public enum Element {
        }

        public enum RawValue {
        }
    }
}


public enum SearchToolbarBehavior {
}


public enum SearchUnavailableContent {
    public enum Actions {
        public enum Body {
        }
    }

    public enum Description {
        public enum Body {
        }
    }

    public enum Label {
        public enum Body {
        }
    }
}


public enum SectionConfiguration {
    public enum Actions {
        public enum Body {
        }
    }
}


public enum SectionedFetchRequest {
    public enum Configuration {
    }
}


public enum SectionedFetchResults {
    public enum Element {
    }

    public enum Index {
    }

    public enum Indices {
    }

    public enum Iterator {
    }

    public enum Section {
        public enum Element {
        }

        public enum ID {
        }

        public enum Index {
        }

        public enum Indices {
        }

        public enum Iterator {
        }

        public enum SubSequence {
        }
    }

    public enum SubSequence {
    }
}


public enum SelectionShapeStyle {
    public enum Resolved {
    }
}


public enum SensoryFeedback {
    public enum Flexibility {
    }

    public enum PressFeedback {
    }

    public enum ReleaseFeedback {
    }

    public enum SelectionFeedback {
    }

    public enum Weight {
    }
}


public enum SequenceGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum SettingsLink {
    public enum Body {
    }
}


public enum SharePreview {
}


public enum SidebarAdaptableTabViewStyle {
}


public enum SidebarRowSize {
    case large
    case medium
    case small
}


// Slider is now a real struct in Primitives.swift


public enum SliderTick {
    public enum Body {
    }

    public enum ID {
    }

    public enum Value {
    }
}


public enum SliderTickBuilder {
}


public enum SliderTickContent {
}


public enum SliderTickContentForEach {
    public enum Body {
    }

    public enum Value {
    }
}


public enum Snapshot {
}


public enum SpacerSizing {
}


public enum SpatialEventCollection {
    public enum Element {
    }

    public enum Event {
        public enum ID {
        }

        public enum InputDevicePose {
        }

        public enum Kind {
            case indirectPinch
            case pointer
            case touch
        }

        public enum Phase {
            case active
            case cancelled
            case ended
        }
    }

    public enum Index {
    }

    public enum Indices {
    }

    public enum Iterator {
        public enum Element {
        }
    }

    public enum SubSequence {
    }
}


public enum SpatialEventGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum SpatialTapGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum SpringLoadingBehavior {
}


public enum SquareBorderTextFieldStyle {
}


// Stepper is now a real struct in Primitives.swift


public enum SubmitTriggers {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum SubscriptionView {
    public enum Body {
    }
}


public enum Subview {
    public enum ContainerSizingOptions {
        case variable
    }
}


public enum SurroundingsEffect {
}


public enum SymbolEffectTransition {
    public enum Body {
    }
}


public enum Tab {
    public enum Body {
    }

    public enum TabValue {
    }
}


public enum TabBarMinimizeBehavior {
}


public enum TabBarOnlyTabViewStyle {
}


public enum TabBarPlacement {
}


public enum TabContent {
}


public enum TabContentBuilder {
    public enum Content {
        public enum Body {
        }
    }
}


public enum TabCustomizationBehavior {
}


public enum TabPlacement {
}


public enum TabRole {
}


public enum TabSearchActivation {
}


public enum TabSection {
    public enum Body {
    }

    public enum TabValue {
    }
}


public enum TabValue {
}


public enum TabViewBottomAccessoryPlacement {
    case expanded
    case inline
}


public enum TabViewCustomization {
    public enum SectionCustomization {
    }

    public enum TabCustomization {
    }
}


public enum TabViewStyle {
}


public enum TableColumn {
    public enum TableColumnBody {
    }

    public enum TableColumnSortComparator {
    }

    public enum TableRowValue {
    }
}


public enum TableColumnAlignment {
}


public enum TableColumnBody {
}


public enum TableColumnBuilder {
}


public enum TableColumnContent {
}


public enum TableColumnCustomization {
}


public enum TableColumnCustomizationBehavior {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }
}


public enum TableColumnForEach {
    public enum TableColumnBody {
    }

    public enum TableColumnSortComparator {
    }

    public enum TableRowValue {
    }
}


public enum TableColumnSortComparator {
}


public enum TableForEachContent {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum TableHeaderRowContent {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum TableOutlineGroupContent {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum TableRow {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum TableRowBody {
}


public enum TableRowBuilder {
}


public enum TableRowContent {
}


public enum TableRowValue {
}


public enum TableStyle {
    public enum Configuration {
    }
}


public enum TableStyleConfiguration {
}


public enum TextEditingCommands {
    public enum Body {
    }
}


// TextEditor is now a real view in Primitives.swift


public enum TextEditorStyle {
    public enum Configuration {
    }
}


public enum TextEditorStyleConfiguration {
}


public enum TextFormattingCommands {
    public enum Body {
    }
}


public enum TextInputFormattingControlPlacement {
    public enum Set {
        public enum ArrayLiteralElement {
        }

        public enum Element {
        }

        public enum RawValue {
        }
    }
}


public enum TextSelectionAffinity {
    case automatic
    case downstream
    case upstream
}


public enum TimelineViewDefaultContext {
}


public struct TitleAndIconLabelStyle: LabelStyle, Hashable, Sendable {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            configuration.title
        }
    }
}

public extension LabelStyle where Self == TitleAndIconLabelStyle {
    static var titleAndIcon: TitleAndIconLabelStyle { TitleAndIconLabelStyle() }
}


public enum TitleBarWindowStyle {
}


public enum TitleOnlyLabelStyle {
    public enum Body {
    }
}


public enum ToggleStyleConfiguration {
    public enum Label {
        public enum Body {
        }
    }
}


public enum ToolbarCommands {
    public enum Body {
    }
}


public enum ToolbarCustomizationBehavior {
}


public enum ToolbarCustomizationOptions {
    public enum ArrayLiteralElement {
    }

    public enum Element {
    }

    public enum RawValue {
    }
}


public enum ToolbarDefaultItemKind {
}


public enum ToolbarLabelStyle {
}


public struct ToolbarRole: Hashable, Sendable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let automatic = ToolbarRole("automatic")
    public static let editor = ToolbarRole("editor")
}


public enum ToolbarSpacer {
    public enum Body {
    }
}


public enum ToolbarTitleDisplayMode {
}


public enum ToolbarTitleMenu {
    public enum Body {
    }
}


public enum TouchBar {
}


public enum TouchBarItemPresence {
}


public enum TupleSliderTickContent {
    public enum Body {
    }

    public enum TicksCollection {
    }

    public enum Value {
    }
}


public enum TupleTableColumnContent {
    public enum TableColumnBody {
    }

    public enum TableColumnSortComparator {
    }

    public enum TableRowValue {
    }
}


public enum TupleTableRowContent {
    public enum TableRowBody {
    }

    public enum TableRowValue {
    }
}


public enum UnifiedCompactWindowToolbarStyle {
}


public enum UnifiedWindowToolbarStyle {
}


public enum UtilityWindow {
    public enum Body {
    }
}


public enum VSplitView {
    public enum Body {
    }
}


public enum ViewAlignedScrollTargetBehavior {
    public enum LimitBehavior {
    }
}


// ViewThatFits is now a real view in Primitives.swift


public enum Widget {
}


public enum WidgetBundle {
}


public enum WidgetBundleBuilder {
}


public enum WidgetConfiguration {
}


public enum Window {
    public enum Body {
    }
}


public enum WindowBackgroundShapeStyle {
    public enum Resolved {
    }
}


public enum WindowDragGesture {
    public enum Body {
    }

    public enum Value {
    }
}


public enum WindowIdealSize {
}


public enum WindowInteractionBehavior {
}


public enum WindowLayoutRoot {
}


public enum WindowLevel {
}


public enum WindowManagerRole {
}


public enum WindowMenuBarExtraStyle {
}


public enum WindowPlacement {
}


public enum WindowPlacementContext {
}


public enum WindowResizability {
}


public struct WindowStyle: Hashable, Sendable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let automatic = WindowStyle("automatic")
    public static let hiddenTitleBar = WindowStyle("hiddenTitleBar")
}


public enum WindowToolbarFullScreenVisibility {
}


public struct WindowToolbarStyle: Hashable, Sendable {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let automatic = WindowToolbarStyle("automatic")
    public static let unified = WindowToolbarStyle("unified")
}


public enum WindowVisibilityToggle {
    public enum Body {
    }
}


public enum WorldTrackingLimitation {
}


public enum WritingToolsBehavior {
}


public enum acceptedItemCount {
}


public enum acceptsFirstResponder {
}


public enum accessibilityAssistiveAccessEnabled {
}


public enum accessibilityFocusedUIElement {
}


public enum accessibilityLargeContentViewerEnabled {
}


public enum accessibilityQuickActionsEnabled {
}


public enum accessibilitySwitchControlEnabled {
}


public enum accessibilityVoiceOverEnabled {
}


public enum accessoryBar {
}


public enum accessoryBarAction {
}


public enum accessoryCircular {
}


public enum accessoryCircularCapacity {
}


public enum accessoryLinear {
}


public enum accessoryLinearCapacity {
}


public enum action {
}


public enum actions {
}


public enum activate {
}


public enum affinity {
}


public enum alias {
}


public enum allCases {
}


public enum allowAlias {
}


public enum altitude {
}


public enum always {
}


public enum alwaysAvailable {
}


public enum alwaysByFew {
}


public enum alwaysByOne {
}


public enum amount {
}


public enum anchor {
}


public enum animatableData {
}


public enum animated {
}


public enum animation {
}


public enum appInfo {
}


public enum appSettings {
}


public enum appTermination {
}


public enum appVisibility {
}


public enum aspectRatio {
}


public enum associated {
}


public enum autocorrectionDisabled {
}


public enum avoidHidingContent {
}


public enum axes {
}


public enum azimuth {
}


public enum badgeProminence {
}


public enum balanced {
}


public enum base {
}


public enum basedOnSize {
}


public enum boldText {
}


public enum borderedButton {
}


public enum borderless {
}


public enum borderlessButton {
}


public enum bottomBar {
}


public enum bounds {
}


public enum button {
}


public enum buttonBorder {
}


public enum buttonIconOnly {
}


public enum buttonRepeatBehavior {
}


public enum cancel {
}


public enum cancellationAction {
}


public enum centered {
}


public enum character {
}


public enum characters {
}


public enum checkbox {
}


public enum chirality {
}


public enum circle {
}


public enum circular {
}


public enum clipsToBounds {
}


public enum close {
}


public enum codable {
}


public enum columnResize {
}


public enum columns {
}


public enum combine {
}


public enum compactMenu {
}


public enum complete {
}


public enum confirm {
}


public enum confirmationAction {
}


public enum contain {
}


public enum containerSize {
}


public enum containerValues {
}


public enum contentMinSize {
}


public enum contentSize {
}


public enum contentType {
}


public enum contextMenu {
}


public enum `continue` {
}


public enum converter {
}


public enum coordinateSpace {
}


public enum copy {
}


public enum critical {
}


public enum currentValueLabel {
}


public enum custom {
}


public enum dark {
}


public enum data {
}


public enum debugDescription {
}


public enum decrease {
}


public enum decreased {
}


public enum defaultDisplay {
}


public enum defaultMinListHeaderHeight {
}


public enum defaultMinListRowHeight {
}


public enum delete {
}


public enum deleteForward {
}


public enum desktop {
}


public enum destructive {
}


public enum destructiveAction {
}


public enum detail {
}


public enum detailOnly {
}


public enum direction {
}


public enum disableAutocorrection {
}


public enum disabled {
}


public enum dismissBehavior {
}


public enum dismissImmersiveSpace {
}


public enum dismissSearch {
}


public enum dismissWindow {
}


public enum displayFileExtensions {
}


public enum displayedComponents {
}


public enum document {
}


public enum documentConfiguration {
}


public enum done {
}


public enum doubleColumn {
}


public enum down {
}


public enum downArrow {
}


public enum draggedItemIndex {
}


public enum edit {
}


public enum editor {
}


public enum enabled {
}


public enum end {
}


public enum endIndex {
}


public enum enumeratePackages {
}


public enum environment {
}


public enum error {
}


public enum existingFile {
}


public enum expanded {
}


public enum field {
}


public enum file {
}


public enum fileURL {
}


public enum fill {
}


public enum findContext {
}


public enum firstBaselineOffsetFromTop {
}


public enum firstTextLineCenter {
}


public enum fitToContent {
}


public enum fitted {
}


public enum fixed {
}


public enum flexible {
}


public enum floating {
}


public enum fontPanel {
}


public enum forbidden {
}


public enum form {
}


public enum fractionCompleted {
}


public enum full {
}


public enum fullScreenCover {
}


public enum geometry {
}


public enum glass {
}


public enum glassProminent {
}


public enum go {
}


public enum grabActive {
}


public enum grabIdle {
}


public enum hard {
}


public enum headings {
}


public enum heavy {
}


public enum help {
}


public enum hidden {
}


public enum hiddenTitleBar {
}


public enum home {
}


public enum horizontalScrollBounceBehavior {
}


public enum horizontalScrollIndicatorVisibility {
}


public enum horizontalSpacing {
}


public enum horizontalText {
}


public enum hourAndMinute {
}


public enum hoverPose {
}


public enum id {
}


public enum identifier {
}


public enum identity {
}


public enum ignore {
}


public enum image {
}


public enum images {
}


public enum immediately {
}


public enum impact {
}


public enum importExport {
}


public enum includeHiddenFiles {
}


public enum increase {
}


public enum increased {
}


public enum indices {
}


public enum initialImmersionAmount {
}


public enum initialOffset {
}


public enum inline {
}


public enum inlineLarge {
}


public enum inputDevicePose {
}


public enum inset {
}


public enum interactive {
}


public enum interactively {
}


public enum intrinsicContentSize {
}


public enum inward {
}


public enum isEditable {
}


public enum isExpanded {
}


public enum isFlipped {
}


public enum isFocusEffectEnabled {
}


public enum isFocused {
}


public enum isIdentity {
}


public enum isInsertion {
}


public enum isMixed {
}


public enum isOn {
}


public enum isPresented {
}


public enum isScrollEnabled {
}


public enum isSearching {
}


public enum isTabBarShowingSections {
}


public enum isUserAuthenticationEnabled {
}


public enum italicText {
}


public enum itemsCount {
}


public enum join {
}


public enum keyboard {
}


public enum keyboardShortcut {
}


public enum labelIconToTitleSpacing {
}


public enum labelReservedIconWidth {
}


public enum labelsVisibility {
}


public enum landmarks {
}


public enum landscape {
}


public enum landscapeLeft {
}


public enum landscapeRight {
}


public enum lastBaselineOffsetFromBottom {
}


public enum layerContentsRedrawPolicy {
}


public enum layoutDirectionBehavior {
}


public enum layoutProperties {
}


public enum leftArrow {
}


public enum levelChange {
}


public enum light {
}


public enum limited {
}


public enum linear {
}


public enum linearCapacity {
}


public enum link {
}


public enum links {
}


public enum list {
}


public enum lists {
}


public enum localLocation {
}


public enum localSession {
}


public enum localTranslation {
}


public enum localVelocity {
}


public enum localization {
}


public enum localizedDescription {
}


public enum location {
}


public enum magnification {
}


public enum managedObjectContext {
}


public enum maxDetentValue {
}


public enum maxSize {
}


public enum maximum {
}


public enum maximumDate {
}


public enum maximumDistance {
}


public enum maximumImmersionAmount {
}


public enum maximumValueLabel {
}


public enum menuIndicatorVisibility {
}


public enum menuOrder {
}


public enum minSize {
}


public enum minimum {
}


public enum minimumAngleDelta {
}


public enum minimumDate {
}


public enum minimumDistance {
}


public enum minimumDuration {
}


public enum minimumImmersionAmount {
}


public enum minimumScaleDelta {
}


public enum minimumValueLabel {
}


public enum misspelledWords {
}


public enum modifierKeys {
}


public enum monochrome {
}


public enum move {
}


public enum navigation {
}


public enum navigationLinkIndicatorVisibility {
}


public enum needsPanelToBecomeKey {
}


public enum never {
}


public enum newDocument {
}


public enum newItem {
}


public enum next {
}


public enum normal {
}


public enum nsImage {
}


public enum nsPredicate {
}


public enum nsSortDescriptors {
}


public enum numeric {
}


public enum off {
}


public enum on {
}


public enum onHover {
}


public enum onSearchPresentation {
}


public enum onTextEntry {
}


public enum openDocument {
}


public enum openImmersiveSpace {
}


public enum openSettings {
}


public enum openWindow {
}


public enum operation {
}


public enum operationOutsideApplication {
}


public enum operationsOutsideApp {
}


public enum operationsWithinApp {
}


public enum orientation {
}


public enum originalTarget {
}


public enum ornament {
}


public enum outward {
}


public enum page {
}


public enum pageDown {
}


public enum pageIndicator {
}


public enum pageUp {
}


public enum paging {
}


public enum palette {
}


public enum pasteboard {
}


public enum pathComplete {
}


public enum phase {
}


public enum pile {
}


public enum pinned {
}


public enum placeholder {
}


public enum platform {
}


public enum point {
}


public enum popover {
}


public enum portrait {
}


public enum portraitUpsideDown {
}


public enum pose3D {
}


public enum predictedEndLocation {
}


public enum predictedEndTranslation {
}


public enum preferredContentSize {
}


public enum preferredPencilDoubleTapAction {
}


public enum preferredPencilSqueezeAction {
}


public enum presented {
}


public enum primaryAction {
}


public enum principal {
}


public enum printItem {
}


public enum progressive {
}


public enum prominentDetail {
}


public enum properties {
}


public enum quaternary {
}


public enum quinary {
}


public enum radioGroup {
}


public enum readableContentTypes {
}


public enum rectSelection {
}


public enum refresh {
}


public enum remoteDeviceIdentifier {
}


public enum rename {
}


public enum reorder {
}


public enum reorderable {
}


public enum `repeat` {
}


public enum requested {
}


public enum required {
}


public enum requiresActivation {
}


public enum requiresConstraintBasedLayout {
}


public enum resetFocus {
}


public enum resize {
}


public enum resizes {
}


public enum rightArrow {
}


public enum rigid {
}


public enum role {
}


public enum roll {
}


public enum rootView {
}


public enum rotation {
}


public enum roundedRectangle {
}


public enum route {
}


public enum rowResize {
}


public enum runSystemShortcut {
}


public enum safeAreaInsets {
}


public enum safeAreaRegions {
}


public enum saveItem {
}


public enum sceneBridgingOptions {
}


public enum scenePhase {
}


public enum scrollContent {
}


public enum scrollDismissesKeyboardMode {
}


public enum scrollIndicators {
}


public enum scrolls {
}


public enum search {
}


public enum searchSuggestionsPlacement {
}


public enum searchTabSelection {
}


public enum second {
}


public enum secondaryAction {
}


public enum sectionIdentifier {
}


public enum selection {
}


public enum selectionRay {
}


public enum semiDark {
}


public enum send {
}


public enum sheet {
}


public enum showColorPalette {
}


public enum showContextualPalette {
}


public enum showInkAttributes {
}


public enum showMenu {
}


public enum showsIndicators {
}


public enum sidebarAdaptable {
}


public enum sidebarOnly {
}


public enum sidebarRowSize {
}


public enum sidebarToggle {
}


public enum sidebarVisibility {
}


public enum silentOnTouch {
}


public enum singleWindowList {
}


public enum sizeChanges {
}


public enum sizingOptions {
}


public enum slider {
}


public enum soft {
}


public enum solid {
}


public enum sortDescriptors {
}


public enum space {
}


public enum springLoadingBehavior {
}


public enum squareBorder {
}


public enum stack {
}


public enum standard {
}


public enum standardBounds {
}


public enum start {
}


public enum startAnchor {
}


public enum startIndex {
}


public enum startLocation {
}


public enum state {
}


public enum status {
}


public enum stepperField {
}


public enum stop {
}


public enum success {
}


public enum suggestedFilename {
}


public enum suggestedOperations {
}


public enum supportsMultipleWindows {
}


public enum supportsRemoteScenes {
}


public enum supportsReplace {
}


public enum suppressed {
}


public enum switchControl {
}


public enum switchEraser {
}


public enum switchPrevious {
}


public enum symbolEffect {
}


public enum systemServices {
}


public enum tab {
}


public enum tabBar {
}


public enum tabBarOnly {
}


public enum tabBarPlacement {
}


public enum tabOrder {
}


public enum tabViewBottomAccessoryPlacement {
}


public enum tableColumnBody {
}


public enum tableRowBody {
}


public enum tables {
}


public enum textEditing {
}


public enum textFields {
}


public enum textFormatting {
}


public enum textSelectionAffinity {
}


public enum time {
}


public enum timestamp {
}


public enum titleAndIcon {
}


public enum titleBar {
}


public enum titleOnly {
}


public enum toggle {
}


public enum toolbar {
}


public enum toolbarLabelStyle {
}


public enum toolbarPrincipal {
}


public enum toolbars {
}


public enum topBar {
}


public enum transaction {
}


public enum transferRepresentation {
}


public enum translation {
}


public enum ultraDark {
}


public enum underlineText {
}


public enum undoManager {
}


public enum undoRedo {
}


public enum unified {
}


public enum unifiedCompact {
}


public enum up {
}


public enum upArrow {
}


public enum urlSession {
}


public enum userInitiated {
}


public enum userInterfaceLayoutDirection {
}


public enum value {
}


public enum velocity {
}


public enum verticalScrollBounceBehavior {
}


public enum verticalScrollIndicatorVisibility {
}


public enum verticalSpacing {
}


public enum verticalText {
}


public enum viewAligned {
}


public enum visibility {
}


public enum visible {
}


public enum visibleRect {
}


public enum voiceOver {
}


public enum warning {
}


public enum window {
}


public enum windowArrangement {
}


public enum windowBackground {
}


public enum windowList {
}


public enum windowSize {
}


public enum windowToolbar {
}


public enum withoutMirroring {
}


public enum worldTrackingLimitations {
}


public enum writableContentTypes {
}


public enum writingToolsBehavior {
}


public enum zDistance {
}


public enum zoomIn {
}


public enum zoomOut {
}
