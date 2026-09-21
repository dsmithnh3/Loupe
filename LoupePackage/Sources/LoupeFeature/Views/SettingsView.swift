import SwiftUI
import AppKit

/// Settings popover for configuring output format and naming style
public struct SettingsView: View {
    @Bindable var settings: LoupeSettings

    public init(settings: LoupeSettings) {
        self.settings = settings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            Text("Output Settings")
                .font(.headline)
                .foregroundStyle(.primary)

            Divider()

            // Copy flavor
            VStack(alignment: .leading, spacing: 6) {
                Text("Copy flavor")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Flavor", selection: $settings.copyFlavor) {
                    ForEach(CopyFlavor.allCases) { flavor in
                        Text(flavor.displayName).tag(flavor)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Text(settings.copyFlavor.description)
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Toggle(isOn: $settings.includeForensicSidecar) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Include forensic JSON sidecar")
                            .font(.subheadline)
                        Text("Appends a fenced JSON block. Chat markdown stays Detailed-sized.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .disabled(settings.copyFlavor == .json)
            }

            // Naming Style (UI display only)
            VStack(alignment: .leading, spacing: 6) {
                Text("Display Style")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Style", selection: $settings.namingStyle) {
                    ForEach(NamingStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(settings.namingStyle.description)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fontDesign(.monospaced)

                Text("Affects hover labels and popovers only.\nClipboard output is always technical.")
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }

            Divider()

            Toggle(isOn: $settings.includeScreenshot) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Include screenshot")
                        .font(.subheadline)
                    Text("Annotated window PNG on Copy. Requires Screen Recording.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)

            Toggle(isOn: $settings.dimNonAnnotatedRegions) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dim non-annotated regions")
                        .font(.subheadline)
                    Text("Keep annotated controls full-opacity on the Copy PNG.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .disabled(!settings.includeScreenshot)

            Divider()

            ExpandHotkeyRecorder(settings: settings)

        }
        .padding(16)
        .frame(width: 280)
    }
}

private struct ExpandHotkeyRecorder: View {
    @Bindable var settings: LoupeSettings
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Expand shortcut")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? "Press keys…" : settings.expandHotkey.displayString)
                    .font(.body.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isRecording ? Color.loupeAccent : Color(nsColor: .separatorColor), lineWidth: isRecording ? 2 : 1)
                    )
            }
            .buttonStyle(.plain)

            Text("Default ⌃⌥L. Works while another app is frontmost after Accessibility is granted.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        settings.isRecordingExpandHotkey = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                DispatchQueue.main.async { stopRecording() }
                return nil
            }
            let modifiers = KeyboardShortcut.normalized(event.modifierFlags)
            guard KeyboardShortcut.isUsable(modifiers) else { return event }
            let captured = KeyboardShortcut(keyCode: event.keyCode, modifiers: modifiers)
            DispatchQueue.main.async {
                settings.expandHotkey = captured
                stopRecording()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
        settings.isRecordingExpandHotkey = false
    }
}

// MARK: - Preview

#if DEBUG
#Preview {
    SettingsView(settings: LoupeSettings())
        .background(.regularMaterial)
}
#endif
