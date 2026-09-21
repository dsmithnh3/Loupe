import Foundation
import AppKit

/// Generates markdown output from annotations for AI agents
public struct FeedbackOutputGenerator {

    public init() {}

    // MARK: - Element Naming

    /// Generate a technical element name (e.g., AXButton[title="Save"])
    private func technicalName(role: String, title: String?, identifier: String?) -> String {
        var attrs: [String] = []
        if let identifier = identifier, !identifier.isEmpty {
            attrs.append("identifier=\"\(identifier)\"")
        }
        if let title = title, !title.isEmpty {
            attrs.append("title=\"\(title)\"")
        }

        if attrs.isEmpty {
            return role
        } else {
            return "\(role)[\(attrs.joined(separator: ", "))]"
        }
    }

    /// Generate element name for an annotation (always technical for agent output)
    private func elementName(for annotation: Annotation) -> String {
        technicalName(
            role: annotation.elementRole,
            title: annotation.elementTitle,
            identifier: annotation.elementIdentifier
        )
    }

    // MARK: - Search Patterns

    /// Generate search patterns prioritized for identifier-first lookup
    private func searchPatterns(for annotation: Annotation) -> [String] {
        SearchPatternGenerator.patterns(
            identifier: annotation.elementIdentifier,
            title: annotation.elementTitle,
            role: annotation.elementRole,
            subrole: annotation.elementSubrole,
            help: annotation.elementHelp ?? attribute(annotation, "AXHelp"),
            enabled: annotation.elementEnabled ?? boolAttribute(annotation, "AXEnabled"),
            focused: annotation.elementFocused ?? boolAttribute(annotation, "AXFocused")
        )
    }

    private func attribute(_ annotation: Annotation, _ key: String) -> String? {
        guard let value = annotation.allAttributes?[key], !value.isEmpty else { return nil }
        return value
    }

    private func boolAttribute(_ annotation: Annotation, _ key: String) -> Bool? {
        guard let value = attribute(annotation, key)?.lowercased() else { return nil }
        switch value {
        case "true", "1", "yes": return true
        case "false", "0", "no": return false
        default: return nil
        }
    }

    // MARK: - Disambiguation

    /// Generate a disambiguation hint using sibling context
    /// - Parameter annotation: The annotation to generate a hint for
    /// - Returns: A prose hint string, or nil if no useful context is available
    private func disambiguationHint(for annotation: Annotation) -> String? {
        guard !annotation.siblings.isEmpty else { return nil }

        // Find the most descriptive nearby sibling (prefer one with a title)
        let bestSibling = annotation.siblings.first { $0.title != nil && !($0.title?.isEmpty ?? true) }
            ?? annotation.siblings.first { $0.identifier != nil && !($0.identifier?.isEmpty ?? true) }

        guard let sibling = bestSibling else { return nil }

        let siblingDesc: String
        let cleanRole = sibling.role.hasPrefix("AX") ? String(sibling.role.dropFirst(2)).lowercased() : sibling.role.lowercased()
        if let title = sibling.title, !title.isEmpty {
            siblingDesc = "\(cleanRole) \"\(title)\""
        } else if let identifier = sibling.identifier, !identifier.isEmpty {
            siblingDesc = "\(cleanRole) (\(identifier))"
        } else {
            return nil
        }

        // Build the search term from the annotation's identifier or title
        let searchTerm: String
        if let id = annotation.elementIdentifier, !id.isEmpty {
            searchTerm = id
        } else if let title = annotation.elementTitle, !title.isEmpty {
            searchTerm = title
        } else {
            return nil
        }

        return "This element is near \(siblingDesc) — search for \"\(searchTerm)\" alongside \"\(sibling.title ?? sibling.identifier ?? "")\" in the same container"
    }

    // MARK: - Format Generation

    /// Generate detailed format output (location, search patterns, siblings, disambiguation)
    private func generateDetailed(
        annotations: [Annotation],
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowFrame: CGRect?,
        useLocators: Bool = false
    ) -> String {
        var output = environmentHeader(
            appName: appName,
            bundleIdentifier: bundleIdentifier,
            windowTitle: windowTitle,
            windowFrame: windowFrame
        )
        output += "\n## App Feedback: \(appName)\n\n"

        if annotations.isEmpty {
            output += "_No annotations recorded._\n"
            return output
        }

        for annotation in annotations {
            let name = elementName(for: annotation)
            output += "### \(annotation.badgeNumber). \(name)\n"
            output += "**Location:** \(annotation.aiLocationString)\n"

            if let identifier = annotation.elementIdentifier, !identifier.isEmpty {
                output += "**Identifier:** \(identifier)\n"
            }

            if let siblings = annotation.siblingContext, !siblings.isEmpty {
                output += "**Siblings:** \(siblings)\n"
            }

            if let window = annotation.windowTitle {
                output += "**Window:** \(window)\n"
            }

            let patterns = useLocators
                ? SearchPatternGenerator.locatorPatterns(
                    identifier: annotation.elementIdentifier,
                    title: annotation.elementTitle,
                    role: annotation.elementRole
                )
                : searchPatterns(for: annotation)
            if !patterns.isEmpty {
                output += useLocators ? "**Locators:**\n" : "**Search patterns:**\n"
                for pattern in patterns {
                    output += "- `\(pattern)`\n"
                }
            }

            if let hint = disambiguationHint(for: annotation) {
                output += "**Disambiguation:** \(hint)\n"
            }

            output += "**Feedback:** \(annotation.text)\n\n"
        }

        return output
    }

    /// Leading environment block for every copy payload, including a future Copy-this path.
    public func environmentHeader(
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowFrame: CGRect? = nil
    ) -> String {
        onMain {
            var lines: [String] = ["## Environment"]
            let os = ProcessInfo.processInfo.operatingSystemVersion
            lines.append("**macOS:** \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")

            let screen = screenForWindow(windowFrame)
            let scale = screen?.backingScaleFactor ?? NSScreen.primaryScreen?.backingScaleFactor ?? 1
            lines.append("**Scale:** \(formatScale(scale))×")

            if let screen {
                let size = screen.frame.size
                lines.append("**Screen:** \(Int(size.width))×\(Int(size.height))")
            }

            if let windowFrame, windowFrame.width > 0, windowFrame.height > 0 {
                lines.append("**Window size:** \(Int(windowFrame.width))×\(Int(windowFrame.height))")
            }

            if let windowTitle, !windowTitle.isEmpty {
                lines.append("**Window:** \(windowTitle)")
            }

            lines.append("**Bundle ID:** \(bundleIdentifier ?? "unknown")")
            lines.append("**App:** \(appName)")
            lines.append("**Color scheme:** \(colorSchemeName())")
            lines.append("**Accent color:** \(accentColorName())")

            let workspace = NSWorkspace.shared
            lines.append("**Reduce Transparency:** \(workspace.accessibilityDisplayShouldReduceTransparency ? "on" : "off")")
            lines.append("**Reduce Motion:** \(workspace.accessibilityDisplayShouldReduceMotion ? "on" : "off")")
            lines.append("**Increase Contrast:** \(workspace.accessibilityDisplayShouldIncreaseContrast ? "on" : "off")")
            lines.append("**Locale:** \(Locale.current.identifier)")

            return lines.joined(separator: "\n") + "\n"
        }
    }

    private func onMain<T>(_ body: () -> T) -> T {
        if Thread.isMainThread { return body() }
        return DispatchQueue.main.sync(execute: body)
    }

    private func screenForWindow(_ windowFrame: CGRect?) -> NSScreen? {
        guard let windowFrame else { return NSScreen.primaryScreen ?? NSScreen.main }
        let primaryHeight = NSScreen.primaryScreenHeight
        guard primaryHeight > 0 else { return NSScreen.primaryScreen ?? NSScreen.main }
        let appKitRect = CGRect(
            x: windowFrame.origin.x,
            y: primaryHeight - windowFrame.origin.y - windowFrame.height,
            width: windowFrame.width,
            height: windowFrame.height
        )
        return NSScreen.screen(containing: appKitRect) ?? NSScreen.primaryScreen ?? NSScreen.main
    }

    private func formatScale(_ scale: CGFloat) -> String {
        if scale == scale.rounded() {
            return String(Int(scale))
        }
        return String(format: "%.2f", scale)
    }

    private func colorSchemeName() -> String {
        if UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" {
            return "dark"
        }
        let matched = MainActor.assumeIsolated {
            NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        }
        return matched == .darkAqua ? "dark" : "light"
    }

    private func accentColorName() -> String {
        let rgb = MainActor.assumeIsolated {
            NSColor.controlAccentColor.usingColorSpace(.sRGB)
        }
        guard let rgb else {
            return "system"
        }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    // MARK: - Public API

    public static let swiftUIFixPrefix = """
        Fix this SwiftUI/AppKit UI. Prefer `.accessibilityIdentifier` over visible text. Badge numbers on the screenshot match the notes below.

        """

    /// Generate markdown feedback document from annotations
    public func generateMarkdown(
        annotations: [Annotation],
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        settings: LoupeSettings,
        windowFrame: CGRect? = nil
    ) -> String {
        generatePayload(
            annotations: annotations,
            appName: appName,
            bundleIdentifier: bundleIdentifier,
            windowTitle: windowTitle,
            settings: settings,
            windowFrame: windowFrame
        ).clipboardText
    }

    public func generatePayload(
        annotations: [Annotation],
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        settings: LoupeSettings,
        windowFrame: CGRect? = nil
    ) -> CopyPayload {
        let sidecar = encodeSidecarJSON(
            annotations: annotations,
            appName: appName,
            bundleIdentifier: bundleIdentifier,
            windowTitle: windowTitle,
            windowFrame: windowFrame
        )

        switch settings.copyFlavor {
        case .json:
            return CopyPayload(clipboardText: sidecar, sidecarJSON: sidecar)
        case .agentMarkdown, .swiftUIFixPrompt, .xcuiTest:
            var text = generateDetailed(
                annotations: annotations,
                appName: appName,
                bundleIdentifier: bundleIdentifier,
                windowTitle: windowTitle,
                windowFrame: windowFrame,
                useLocators: settings.copyFlavor == .xcuiTest
            )
            if settings.copyFlavor == .swiftUIFixPrompt {
                text = Self.swiftUIFixPrefix + text
            }
            if settings.includeForensicSidecar {
                text += "\n## Forensic sidecar\n\n```json\n\(sidecar)\n```\n"
                return CopyPayload(clipboardText: text, sidecarJSON: sidecar)
            }
            return CopyPayload(clipboardText: text, sidecarJSON: nil)
        }
    }

    /// Generate markdown with default detailed format
    public func generateMarkdown(
        annotations: [Annotation],
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowFrame: CGRect? = nil
    ) -> String {
        generateDetailed(
            annotations: annotations,
            appName: appName,
            bundleIdentifier: bundleIdentifier,
            windowTitle: windowTitle,
            windowFrame: windowFrame
        )
    }

    private func encodeSidecarJSON(
        annotations: [Annotation],
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowFrame: CGRect?
    ) -> String {
        let document = SidecarDocument(
            environment: sidecarEnvironment(
                appName: appName,
                bundleIdentifier: bundleIdentifier,
                windowTitle: windowTitle,
                windowFrame: windowFrame
            ),
            annotations: annotations.map { annotation in
                let frame = annotation.elementFrame
                return SidecarAnnotation(
                    badge: annotation.badgeNumber,
                    role: annotation.elementRole,
                    identifier: annotation.elementIdentifier,
                    title: annotation.elementTitle,
                    frame: SidecarFrame(
                        x: Int(frame.origin.x),
                        y: Int(frame.origin.y),
                        width: Int(frame.width),
                        height: Int(frame.height)
                    ),
                    location: annotation.aiLocationString,
                    windowLevel: annotation.windowLevel,
                    siblings: annotation.siblings.map(\.displayString),
                    allAttributes: annotation.allAttributes,
                    feedback: annotation.text
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = (try? encoder.encode(document)) ?? Data("{}".utf8)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func sidecarEnvironment(
        appName: String,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowFrame: CGRect?
    ) -> SidecarEnvironment {
        onMain {
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let screen = screenForWindow(windowFrame)
            let scale = screen?.backingScaleFactor ?? NSScreen.primaryScreen?.backingScaleFactor ?? 1
            var screenSize: String?
            if let screen {
                let size = screen.frame.size
                screenSize = "\(Int(size.width))×\(Int(size.height))"
            }
            var windowSize: String?
            if let windowFrame, windowFrame.width > 0, windowFrame.height > 0 {
                windowSize = "\(Int(windowFrame.width))×\(Int(windowFrame.height))"
            }
            return SidecarEnvironment(
                macos: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
                scale: formatScale(scale),
                screen: screenSize,
                windowSize: windowSize,
                window: windowTitle,
                bundleID: bundleIdentifier ?? "unknown",
                app: appName,
                colorScheme: colorSchemeName()
            )
        }
    }
}

/// Clipboard text plus optional forensic JSON for LastPayloadStore.
public struct CopyPayload: Equatable {
    public let clipboardText: String
    public let sidecarJSON: String?
}

private struct SidecarDocument: Codable {
    let environment: SidecarEnvironment
    let annotations: [SidecarAnnotation]
}

private struct SidecarEnvironment: Codable {
    let macos: String
    let scale: String
    let screen: String?
    let windowSize: String?
    let window: String?
    let bundleID: String
    let app: String
    let colorScheme: String
}

private struct SidecarAnnotation: Codable {
    let badge: Int
    let role: String
    let identifier: String?
    let title: String?
    let frame: SidecarFrame
    let location: String
    let windowLevel: Int?
    let siblings: [String]
    let allAttributes: [String: String]?
    let feedback: String
}

private struct SidecarFrame: Codable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int
}
