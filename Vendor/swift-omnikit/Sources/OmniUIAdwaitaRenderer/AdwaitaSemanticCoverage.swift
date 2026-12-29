public enum AdwaitaSemanticCoverage {
    public static let supported: [String] = [
        "App", "Scene", "WindowGroup", "Settings", "commands",
        "@State", "@Binding", "@Environment", "@AppStorage", "@FocusState", "@Namespace", "@Bindable",
        "SwiftData @Query", "modelContainer", "modelContext",
        "NavigationStack", "NavigationSplitView", "VStack", "HStack", "ZStack",
        "Form", "List", "ScrollView", "ScrollViewReader", "LazyVStack", "GeometryReader",
        "Text", "Image", "Button", "Toggle", "TextField", "SecureField", "TextEditor", "ProgressView", "Slider", "Stepper", "DatePicker", "Picker", "Menu",
        "Toolbar", "Sheet", "Alert", "layout/style/input/accessibility modifiers",
        "Canvas", "Path", "Shape", "Gradient drawing islands",
        "Liquid Glass and CRT native-style approximations",
    ]

    public static let approximations: [String] = [
        "Canvas/Path/shapes/gradients lower to GTK drawing islands when no native widget exists.",
        "Liquid Glass maps to libadwaita card/header styling; CRT scanlines, vignette gradients, and glow shadows lower to pass-through drawing/CSS overlays.",
        "Arbitrary SwiftUI animation curves are reconciled by rebuilding native widgets after state actions.",
    ]
}
