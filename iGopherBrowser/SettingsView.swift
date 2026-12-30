//
//  SettingsView.swift
//  iGopherBrowser
//
//  Created by Navan Chauhan on 12/22/23.
//

import SwiftUI
import TelemetryDeck
#if os(macOS)
import AppKit
#endif

#if !os(Linux)
extension Color: @retroactive RawRepresentable {

    public init?(rawValue: String) {

        guard let data = Data(base64Encoded: rawValue) else {
            self = .black
            return
        }

        do {
            #if os(macOS)
                let color =
                    (try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data))
                    ?? .black
            #else
                let color =
                    try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: data)
                    ?? .black
            #endif
            self = Color(color)
        } catch {
            self = .black
        }

    }

    public var rawValue: String {

        do {
            #if os(macOS)
                let data =
                    try NSKeyedArchiver.archivedData(
                        withRootObject: NSColor(self), requiringSecureCoding: false) as Data
            #else
                let data =
                    try NSKeyedArchiver.archivedData(
                        withRootObject: UIColor(self), requiringSecureCoding: false) as Data
            #endif
            return data.base64EncodedString()

        } catch {

            return ""

        }

    }

}
#endif

#if !os(Linux)
extension Color {
    /// White is the saved default for links, and nobody can see it on a light page.
    func readable(in scheme: ColorScheme) -> Color {
        guard scheme == .light else { return self }
        let color = resolve(in: EnvironmentValues())
        return min(color.red, color.green, color.blue) > 0.95 ? .blue : self
    }
}
#endif

struct SettingsView: View {
    @Environment(\.colorScheme) var colorScheme

    @AppStorage("accentColour", store: .standard) var accentColour: Color = .blue
    #if os(Linux)
    @AppStorage("linkColour", store: .standard) var linkColour: Color = .blue
    #else
    @AppStorage("linkColour", store: .standard) var linkColour: Color = .white
    #endif
    @AppStorage("shareThroughProxy", store: .standard) var shareThroughProxy: Bool = true
    @AppStorage("telemetryOptOut", store: .standard) var telemetryOptOut: Bool = false

    // CRT Mode settings
    @AppStorage("crtMode") var crtMode: Bool = false
    @AppStorage("crtScanlines") var crtScanlines: Bool = true
    @AppStorage("crtVignette") var crtVignette: Bool = true
    @AppStorage("crtPhosphorColor") var crtPhosphorColor: String = CRTPhosphorColor.green.rawValue

    #if os(macOS)
        @AppStorage("homeURL") var homeURL: URL = URL(string: "gopher://gopher.navan.dev:70/")!
        @State var homeURLString: String = ""
    #else
        @Binding var homeURL: URL
        @Binding var homeURLString: String
    #endif
    @State private var showAlert = false
    @State private var alertMessage: String = ""
    @Environment(\.dismiss) var dismiss

    var body: some View {
        Group {
        #if os(macOS)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Navigation section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Home URL")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        TextField("Enter home URL", text: $homeURLString)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled(true)
                            .accessibilityIdentifier("settings-home-url-field")
                            .onSubmit {
                                if let url = URL(string: homeURLString) {
                                    self.homeURL = url
                                }
                            }

                        HStack(spacing: 8) {
                            Button("Save") {
                                if let url = URL(string: homeURLString) {
                                    homeURL = url
                                    print("Saved \(self.homeURL)")
                                } else {
                                    self.alertMessage = "Unable to convert \(homeURLString) to a URL"
                                    self.showAlert = true
                                }
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("settings-save-button")

                            Button("Reset to Default") {
                                self.homeURL = URL(string: "gopher://gopher.navan.dev:70/")!
                                self.homeURLString = "gopher://gopher.navan.dev:70/"
                            }
                            .buttonStyle(.bordered)

                            Spacer()
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Navigation", systemImage: "house")
                }

                // Appearance section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            ColorPicker("Link Color", selection: $linkColour)
                                .labelsHidden()
                            Text("Link Color")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        HStack {
                            ColorPicker("Accent Color", selection: $accentColour)
                                .labelsHidden()
                            Text("Accent Color")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button("Reset Colors") {
                            self.linkColour = smartDefaultLinkColor
                            self.accentColour = .blue
                        }
                        .buttonStyle(.bordered)
                        .disabled(crtMode)

                        if crtMode {
                            Text("CRT Mode uses the phosphor colour for links and accents.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Appearance", systemImage: "paintbrush")
                }

                // Retro Display section
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("CRT Mode", isOn: $crtMode)

                        if crtMode {
                            HStack {
                                Text("Phosphor Color")
                                Spacer()
                                Picker("", selection: $crtPhosphorColor) {
                                    ForEach(CRTPhosphorColor.allCases) { color in
                                        HStack {
                                            Circle()
                                                .fill(color.color)
                                                .frame(width: 10, height: 10)
                                            Text(color.displayName)
                                        }
                                        .tag(color.rawValue)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(width: 130)
                            }
                            .padding(.leading, 20)

                            Toggle("Scanlines", isOn: $crtScanlines)
                                .padding(.leading, 20)
                            Toggle("Screen Vignette", isOn: $crtVignette)
                                .padding(.leading, 20)
                        }

                        Text("Enable CRT display mode with phosphor glow, scanlines, and vignette effects.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Retro Display", systemImage: "tv")
                }

                // Following section
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        PostNotificationsToggle()
                        Text(PostNotificationsToggle.explanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Following", systemImage: "dot.radiowaves.up.forward")
                }

                // Privacy section
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Opt out of anonymous telemetry", isOn: $telemetryOptOut)
                            .onChange(of: telemetryOptOut) { _, newValue in
                                TelemetryDeck.terminate()
                                let cfg = TelemetryDeck.Config(appID: "400187ED-ADA9-4AB4-91F8-8825AD8FC67C")
                                cfg.analyticsDisabled = newValue
                                TelemetryDeck.initialize(config: cfg)
                            }

                        Text(telemetryExplanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Link("Privacy Policy", destination: privacyPolicyURL)
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Privacy", systemImage: "hand.raised")
                }

                // Share Settings section
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Share links through HTTP(s) proxy", isOn: $shareThroughProxy)

                        Text("Enabling this option shares Gopher URLs through an HTTP proxy, allowing people to view the page without needing a Gopher client.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } label: {
                    Label("Sharing", systemImage: "square.and.arrow.up")
                }
            }
            .padding(20)
        }
        .frame(minWidth: 450, maxWidth: 500)
        .frame(minHeight: 480, maxHeight: 600)
        #else
        Form {
            Section(header: Text("Preferences")) {
                VStack {
                    TextField("Home URL", text: $homeURLString)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocorrectionDisabled(true)
                        .accessibilityIdentifier("settings-home-url-field")
                        .onSubmit { saveHomePage() }
                    HStack {
                        Button("Save", action: saveHomePage)
                        .accessibilityIdentifier("settings-save-button")
                        Button(
                            "Reset Preferences",
                            action: {
                                self.homeURL = URL(string: "gopher://gopher.navan.dev:70/")!
                                self.homeURLString = homeURL.absoluteString
                                #if os(iOS) || os(Linux)
                                    dismiss()
                                #endif
                            })
                    }
                    // Without an explicit style, a Form row triggers every button it contains.
                    .buttonStyle(.borderless)
                }
            }
            Section {
                Toggle("Opt out of anonymous telemetry", isOn: $telemetryOptOut)
                    .toggleStyle(.switch)
                    .onChange(of: telemetryOptOut) { _, newValue in
                        TelemetryDeck.terminate()
                        let cfg = TelemetryDeck.Config(appID: "400187ED-ADA9-4AB4-91F8-8825AD8FC67C")
                        cfg.analyticsDisabled = newValue
                        TelemetryDeck.initialize(config: cfg)
                    }
                Link("Privacy Policy", destination: privacyPolicyURL)
            } header: {
                Text("Privacy")
            } footer: {
                Text(telemetryExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #if !os(Linux)
            Section {
                PostNotificationsToggle()
                    .toggleStyle(.switch)
            } header: {
                Text("Following")
            } footer: {
                Text(PostNotificationsToggle.explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #endif
            Section(header: Text("UI Settings")) {
                ColorPicker("Link Colour", selection: $linkColour)
                    .disabled(crtMode)
                ColorPicker("Accent Colour", selection: $accentColour)
                    .disabled(crtMode)
                Button("Reset Colours") {
                    self.linkColour = smartDefaultLinkColor
                    self.accentColour = .blue
                }
                .disabled(crtMode)

                if crtMode {
                    Text("CRT Mode uses the phosphor colour for links and accents.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("CRT Mode", isOn: $crtMode)
                    .toggleStyle(.switch)

                if crtMode {
                    Picker("Phosphor Color", selection: $crtPhosphorColor) {
                        ForEach(CRTPhosphorColor.allCases) { color in
                            HStack {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 12, height: 12)
                                Text(color.displayName)
                            }
                            .tag(color.rawValue)
                        }
                    }

                    Toggle("Scanlines", isOn: $crtScanlines)
                        .toggleStyle(.switch)
                    Toggle("Screen Vignette", isOn: $crtVignette)
                        .toggleStyle(.switch)
                }
            } header: {
                HStack {
                    Image(systemName: "tv")
                    Text("Retro Display")
                }
            } footer: {
                Text("Enable CRT display mode with phosphor glow, scanlines, and vignette effects.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Share links through HTTP(s) proxy", isOn: $shareThroughProxy)
                    .toggleStyle(.switch)
            } header: {
                Text("Share Settings")
            } footer: {
                Text(
                    "Enabling this option shares Gopher URLs through an HTTP proxy, allowing people to view the page without needing a Gopher client"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        #endif
        }
        .onAppear {
            self.homeURLString = homeURL.absoluteString
        }
        .alert("Error Saving", isPresented: $showAlert) {
            Button("Got it") {}
        } message: {
            Text(alertMessage)
        }
    }

    private var privacyPolicyURL: URL { URL(string: "https://web.navan.dev/iGopherBrowser/privacy")! }

    private var telemetryExplanation: String {
        #if os(Linux)
        "The Linux version sends no telemetry."
        #else
        "Telemetry includes app launches, addresses you enter, pages that fail to load, and details about your device. Search words are left out."
        #endif
    }

    private func saveHomePage() {
        let address = homeURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = address.contains("://") ? address : "gopher://" + address
        guard let url = URL(string: value), url.scheme?.lowercased() == "gopher",
              let host = url.host, !host.isEmpty, (1...65535).contains(url.port ?? 70) else {
            alertMessage = "Enter a Gopher address such as gopher://gopher.navan.dev:70/."
            showAlert = true
            return
        }
        homeURL = url
        homeURLString = url.absoluteString
        dismiss()
    }

    private var smartDefaultLinkColor: Color {
        #if os(macOS)
            colorScheme == .dark ? Color.white : Color(nsColor: .controlAccentColor)
        #else
            colorScheme == .dark ? Color.white : Color.blue
        #endif
    }
}
