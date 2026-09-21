import Foundation
import AppKit

// MARK: - Copy Flavor

/// Clipboard text shape. Markdown flavors stay Detailed-sized; JSON replaces markdown.
public enum CopyFlavor: String, CaseIterable, Identifiable {
    case agentMarkdown = "agentMarkdown"
    case swiftUIFixPrompt = "swiftUIFixPrompt"
    case xcuiTest = "xcuiTest"
    case json = "json"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .agentMarkdown: return "Agent markdown"
        case .swiftUIFixPrompt: return "SwiftUI fix prompt"
        case .xcuiTest: return "XCUITest / AX locators"
        case .json: return "JSON"
        }
    }

    public var description: String {
        switch self {
        case .agentMarkdown:
            return "Environment, location, search patterns, siblings"
        case .swiftUIFixPrompt:
            return "Short fix instructions wrapping agent markdown"
        case .xcuiTest:
            return "Detailed notes with XCUITest and AX locators"
        case .json:
            return "Pretty-printed sidecar JSON only"
        }
    }
}

// MARK: - Naming Style

/// Controls how element names are displayed in output
public enum NamingStyle: String, CaseIterable, Identifiable {
    case humanized = "humanized"
    case technical = "technical"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .humanized: return "Humanized"
        case .technical: return "Technical"
        }
    }

    public var description: String {
        switch self {
        case .humanized:
            return "button \"Save\", textField (email)"
        case .technical:
            return "AXButton[title=\"Save\"], AXTextField[identifier=\"email\"]"
        }
    }
}

// MARK: - Settings Model

/// Observable settings model with UserDefaults persistence
@Observable
public final class LoupeSettings {

    // MARK: - UserDefaults Keys

    private enum Keys {
        static let outputFormat = "loupe.outputFormat"
        static let copyFlavor = "loupe.copyFlavor"
        static let includeForensicSidecar = "loupe.includeForensicSidecar"
        static let namingStyle = "loupe.namingStyle"
        static let includeScreenshot = "loupe.includeScreenshot"
        static let dimNonAnnotatedRegions = "loupe.dimNonAnnotatedRegions"
        static let expandHotkeyKeyCode = "loupe.expandHotkeyKeyCode"
        static let expandHotkeyModifiers = "loupe.expandHotkeyModifiers"
    }

    private let defaults: UserDefaults

    // MARK: - Properties

    /// Clipboard payload flavor. Default is agent markdown.
    public var copyFlavor: CopyFlavor {
        didSet {
            defaults.set(copyFlavor.rawValue, forKey: Keys.copyFlavor)
        }
    }

    /// When true, non-JSON flavors append a fenced forensic JSON sidecar.
    public var includeForensicSidecar: Bool {
        didSet {
            defaults.set(includeForensicSidecar, forKey: Keys.includeForensicSidecar)
        }
    }

    /// How element names are displayed (humanized vs technical)
    public var namingStyle: NamingStyle {
        didSet {
            defaults.set(namingStyle.rawValue, forKey: Keys.namingStyle)
        }
    }

    /// When true, Copy attaches an annotated window PNG alongside markdown.
    public var includeScreenshot: Bool {
        didSet {
            defaults.set(includeScreenshot, forKey: Keys.includeScreenshot)
        }
    }

    /// When true, the Copy PNG dims everything except annotated element frames.
    public var dimNonAnnotatedRegions: Bool {
        didSet {
            defaults.set(dimNonAnnotatedRegions, forKey: Keys.dimNonAnnotatedRegions)
        }
    }

    /// Global shortcut that shows and expands the toolbar.
    public var expandHotkey: KeyboardShortcut {
        didSet {
            defaults.set(Int(expandHotkey.keyCode), forKey: Keys.expandHotkeyKeyCode)
            defaults.set(Int(bitPattern: expandHotkey.modifierRawValue), forKey: Keys.expandHotkeyModifiers)
        }
    }

    /// True while Settings is capturing a new shortcut. The monitor must not expand.
    public var isRecordingExpandHotkey = false

    // MARK: - Initialization

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let flavorString = defaults.string(forKey: Keys.copyFlavor),
           let flavor = CopyFlavor(rawValue: flavorString) {
            self.copyFlavor = flavor
            if defaults.object(forKey: Keys.includeForensicSidecar) != nil {
                self.includeForensicSidecar = defaults.bool(forKey: Keys.includeForensicSidecar)
            } else {
                self.includeForensicSidecar = false
            }
        } else if defaults.string(forKey: Keys.outputFormat) == "forensic" {
            self.copyFlavor = .agentMarkdown
            self.includeForensicSidecar = true
            defaults.set(CopyFlavor.agentMarkdown.rawValue, forKey: Keys.copyFlavor)
            defaults.set(true, forKey: Keys.includeForensicSidecar)
        } else {
            self.copyFlavor = .agentMarkdown
            self.includeForensicSidecar = false
        }

        if let styleString = defaults.string(forKey: Keys.namingStyle),
           let style = NamingStyle(rawValue: styleString) {
            self.namingStyle = style
        } else {
            self.namingStyle = .humanized
        }

        if defaults.object(forKey: Keys.includeScreenshot) != nil {
            self.includeScreenshot = defaults.bool(forKey: Keys.includeScreenshot)
        } else {
            self.includeScreenshot = true
        }

        if defaults.object(forKey: Keys.dimNonAnnotatedRegions) != nil {
            self.dimNonAnnotatedRegions = defaults.bool(forKey: Keys.dimNonAnnotatedRegions)
        } else {
            self.dimNonAnnotatedRegions = true
        }

        if defaults.object(forKey: Keys.expandHotkeyKeyCode) != nil {
            let code = UInt16(defaults.integer(forKey: Keys.expandHotkeyKeyCode))
            let raw = UInt(bitPattern: defaults.integer(forKey: Keys.expandHotkeyModifiers))
            self.expandHotkey = KeyboardShortcut(
                keyCode: code,
                modifiers: NSEvent.ModifierFlags(rawValue: raw)
            )
        } else {
            self.expandHotkey = .defaultExpand
        }
    }

    // MARK: - Reset

    /// Reset all settings to defaults
    public func resetToDefaults() {
        copyFlavor = .agentMarkdown
        includeForensicSidecar = false
        namingStyle = .humanized
        includeScreenshot = true
        dimNonAnnotatedRegions = true
        expandHotkey = .defaultExpand
    }
}
