import Foundation
import ApplicationServices
import AppKit

// MARK: - Relative Position

/// Describes the spatial relationship of a sibling element
public enum RelativePosition: String, Equatable {
    case before  // Appears before in reading order (typically left/above)
    case after   // Appears after in reading order (typically right/below)
    case above   // Spatially above
    case below   // Spatially below
}

// MARK: - Sibling Info

/// Information about a sibling element for disambiguation context
public struct SiblingInfo: Equatable {
    public let role: String
    public let identifier: String?
    public let title: String?
    public let relativePosition: RelativePosition

    public init(
        role: String,
        identifier: String?,
        title: String?,
        relativePosition: RelativePosition
    ) {
        self.role = role
        self.identifier = identifier
        self.title = title
        self.relativePosition = relativePosition
    }

    /// Human-readable description of the sibling
    public var displayString: String {
        let cleanRole = role.hasPrefix("AX") ? String(role.dropFirst(2)).lowercased() : role.lowercased()
        let name: String
        if let title = title, !title.isEmpty {
            name = "\(cleanRole) \"\(title)\""
        } else if let identifier = identifier, !identifier.isEmpty {
            name = "\(cleanRole) (\(identifier))"
        } else {
            name = cleanRole
        }
        return "\(name) (\(relativePosition.rawValue))"
    }
}

// MARK: - Hierarchy Node

/// Represents a single node in the accessibility hierarchy with identifying attributes
public struct HierarchyNode: Equatable {
    public let role: String
    public let subrole: String?
    public let identifier: String?
    public let title: String?

    public init(role: String, subrole: String? = nil, identifier: String? = nil, title: String? = nil) {
        self.role = role
        self.subrole = subrole
        self.identifier = identifier
        self.title = title
    }

    /// Annotated string with identifying attributes: AXGroup[identifier="toolbar"]
    public var annotatedString: String {
        var attrs: [String] = []
        if let id = identifier, !id.isEmpty {
            attrs.append("identifier=\"\(id)\"")
        }
        if let t = title, !t.isEmpty {
            attrs.append("title=\"\(t)\"")
        }
        if attrs.isEmpty {
            return role
        }
        return "\(role)[\(attrs.joined(separator: ", "))]"
    }

    /// Just the role name for compact display
    public var roleString: String { role }
}

// MARK: - HierarchyNode Array Extension

extension Array where Element == HierarchyNode {
    /// AI-friendly location string: AXWindow[title="App"] > AXGroup[identifier="toolbar"] > AXButton
    public var aiLocationString: String {
        map { $0.annotatedString }.joined(separator: " > ")
    }
}

// MARK: - Search Pattern Generator

/// Generates search patterns for AI agents to locate elements in source.
///
/// Order is SwiftUI modifiers, then control constructors, then AppKit,
/// then generic `Text("…")`. That way a button with an identifier is not
/// mistaken for a `Text` view.
public struct SearchPatternGenerator {

    public static func patterns(identifier: String?, title: String?, role: String) -> [String] {
        patterns(
            identifier: identifier,
            title: title,
            role: role,
            subrole: nil,
            help: nil,
            enabled: nil,
            focused: nil
        )
    }

    public static func patterns(
        identifier: String?,
        title: String?,
        role: String,
        subrole: String?,
        help: String?,
        enabled: Bool?,
        focused: Bool?
    ) -> [String] {
        var patterns: [String] = []
        let id = nonempty(identifier)
        let label = nonempty(title)
        let tooltip = nonempty(help)
        let swiftID = id.map(Self.swiftStringLiteral)
        let swiftLabel = label.map(Self.swiftStringLiteral)

        if let swiftID {
            patterns.append(".accessibilityIdentifier(\"\(swiftID)\")")
        }
        if let swiftLabel {
            patterns.append(".accessibilityLabel(\"\(swiftLabel)\")")
        }

        if let swiftID, looksLikeSFSymbol(id ?? "") {
            patterns.append("Image(systemName: \"\(swiftID)\")")
            if let swiftLabel {
                patterns.append("Label(\"\(swiftLabel)\", systemImage: \"\(swiftID)\")")
            } else {
                patterns.append("Label(title: , systemImage: \"\(swiftID)\")")
            }
        }

        if let swiftLabel {
            patterns.append(contentsOf: swiftUIConstructors(role: role, subrole: subrole, title: swiftLabel))
        }

        if let swiftID {
            patterns.append(".identifier = \"\(swiftID)\"")
        }
        if let swiftLabel {
            patterns.append("title = \"\(swiftLabel)\"")
        }
        if let tooltip {
            patterns.append("toolTip = \"\(Self.swiftStringLiteral(tooltip))\"")
        }

        if let swiftLabel {
            patterns.append("Text(\"\(swiftLabel)\")")
        }

        if let subrole, !subrole.isEmpty {
            patterns.append("subrole: \(subrole)")
        }
        if let enabled {
            patterns.append("enabled: \(enabled)")
        }
        if let focused, focused {
            patterns.append("focused: true")
        }

        return uniquePreservingOrder(patterns)
    }

    /// XCUITest / AX locator queries for the locators copy flavor.
    public static func locatorPatterns(identifier: String?, title: String?, role: String) -> [String] {
        var patterns: [String] = []
        let id = nonempty(identifier)
        let label = nonempty(title)
        let query = xcuiQuery(role: role)

        if let id {
            let literal = swiftStringLiteral(id)
            patterns.append("app.\(query)[\"\(literal)\"]")
            patterns.append("app.descendants(matching: .any).matching(identifier: \"\(literal)\")")
        }
        if let label {
            patterns.append("app.\(query)[\"\(swiftStringLiteral(label))\"]")
        }

        var ax = role
        if let id {
            ax += "[identifier=\"\(id)\"]"
        } else if let label {
            ax += "[title=\"\(label)\"]"
        }
        patterns.append(ax)

        return uniquePreservingOrder(patterns)
    }

    private static func xcuiQuery(role: String) -> String {
        let normalized = role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
        switch normalized {
        case "Button": return "buttons"
        case "TextField": return "textFields"
        case "TextArea": return "textViews"
        case "SearchField": return "searchFields"
        case "StaticText": return "staticTexts"
        case "CheckBox": return "checkBoxes"
        case "RadioButton": return "radioButtons"
        case "PopUpButton": return "popUpButtons"
        case "ComboBox": return "comboBoxes"
        case "MenuButton": return "menuButtons"
        case "Link": return "links"
        case "Image": return "images"
        case "Slider": return "sliders"
        case "Tab": return "tabs"
        case "Table": return "tables"
        case "Outline": return "outlines"
        default: return "otherElements"
        }
    }

    private static func swiftUIConstructors(role: String, subrole: String?, title: String) -> [String] {
        let normalized = role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
        let sub = subrole.map { $0.hasPrefix("AX") ? String($0.dropFirst(2)) : $0 } ?? ""

        switch normalized {
        case "Button":
            if sub == "Toggle" || sub == "Switch" {
                return ["Toggle(\"\(title)\", isOn:)", "Button(\"\(title)\")"]
            }
            return ["Button(\"\(title)\")"]
        case "CheckBox":
            return ["Toggle(\"\(title)\", isOn:)"]
        case "RadioButton":
            return ["Picker", "Button(\"\(title)\")"]
        case "PopUpButton", "ComboBox", "MenuButton":
            return ["Picker(\"\(title)\", selection:)"]
        case "TextField", "TextArea", "SearchField":
            return ["TextField(\"\(title)\", text:)"]
        case "Link":
            return ["NavigationLink(\"\(title)\", destination:)", "Link(\"\(title)\", destination:)"]
        case "StaticText":
            return []
        case "Image":
            return []
        case "Slider":
            return ["Slider(value: , label: { Text(\"\(title)\") })"]
        default:
            if sub == "Toggle" || sub == "Switch" {
                return ["Toggle(\"\(title)\", isOn:)"]
            }
            return []
        }
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private static func swiftStringLiteral(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func looksLikeSFSymbol(_ name: String) -> Bool {
        name.contains(".") && !name.contains(" ")
    }

    private static func uniquePreservingOrder(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }
}

// MARK: - AX Element Info

/// Represents metadata extracted from an AXUIElement
public struct AXElementInfo: Identifiable, Equatable {
    public let id = UUID()
    public let role: String
    public let subrole: String?
    public let identifier: String?
    public let title: String?
    public let value: String?
    public let frame: CGRect
    public let hierarchyPath: [HierarchyNode]

    /// The raw AXUIElement reference (for further queries if needed)
    public let element: AXUIElement

    // MARK: - Extended Properties (for detailed/forensic output)

    /// Sibling elements for disambiguation context
    public let siblings: [SiblingInfo]

    /// AXDescription attribute
    public let axDescription: String?

    /// AXHelp attribute
    public let help: String?

    /// AXRoleDescription attribute
    public let roleDescription: String?

    /// Whether the element is enabled
    public let enabled: Bool?

    /// Whether the element is focused
    public let focused: Bool?

    // MARK: - Window Context

    /// Frame of the containing window
    public let windowFrame: CGRect?

    /// Title of the containing window
    public let windowTitle: String?

    /// Window level (z-order)
    public let windowLevel: Int?

    // MARK: - Forensic Data

    /// All accessibility attributes (for forensic output mode)
    public let allAttributes: [String: String]?

    // MARK: - Initialization

    public init(
        role: String,
        subrole: String? = nil,
        identifier: String?,
        title: String?,
        value: String?,
        frame: CGRect,
        hierarchyPath: [HierarchyNode],
        element: AXUIElement,
        siblings: [SiblingInfo] = [],
        axDescription: String? = nil,
        help: String? = nil,
        roleDescription: String? = nil,
        enabled: Bool? = nil,
        focused: Bool? = nil,
        windowFrame: CGRect? = nil,
        windowTitle: String? = nil,
        windowLevel: Int? = nil,
        allAttributes: [String: String]? = nil
    ) {
        self.role = role
        self.subrole = subrole
        self.identifier = identifier
        self.title = title
        self.value = value
        self.frame = frame
        self.hierarchyPath = hierarchyPath
        self.element = element
        self.siblings = siblings
        self.axDescription = axDescription
        self.help = help
        self.roleDescription = roleDescription
        self.enabled = enabled
        self.focused = focused
        self.windowFrame = windowFrame
        self.windowTitle = windowTitle
        self.windowLevel = windowLevel
        self.allAttributes = allAttributes
    }

    // MARK: - Computed Properties

    /// Formatted hierarchy path for display (role names only)
    public var formattedPath: String {
        hierarchyPath.map { $0.roleString }.joined(separator: " → ")
    }

    /// AI-friendly location string for identifying this element in code
    /// Format: AXWindow[title="App"] > AXGroup[identifier="toolbar"] > AXButton[identifier="submit", title="Submit"]
    public var aiLocationString: String {
        hierarchyPath.aiLocationString
    }

    /// Display label formatted according to the naming style
    /// - Parameter style: The naming style to use
    /// - Returns: Formatted element name
    public func displayLabel(style: NamingStyle) -> String {
        switch style {
        case .humanized:
            let cleanRole = role.hasPrefix("AX") ? String(role.dropFirst(2)).lowercased() : role.lowercased()
            if let t = title, !t.isEmpty {
                return "\(cleanRole) \"\(t)\""
            } else if let id = identifier, !id.isEmpty {
                return "\(cleanRole) (\(id))"
            } else {
                return cleanRole
            }
        case .technical:
            var attrs: [String] = []
            if let id = identifier, !id.isEmpty {
                attrs.append("identifier=\"\(id)\"")
            }
            if let t = title, !t.isEmpty {
                attrs.append("title=\"\(t)\"")
            }
            if attrs.isEmpty {
                return role
            } else {
                return "\(role)[\(attrs.joined(separator: ", "))]"
            }
        }
    }

    /// Short display label for the element (defaults to humanized)
    public var displayLabel: String {
        displayLabel(style: .humanized)
    }

    /// Sibling context as a string for output
    public var siblingContextString: String? {
        guard !siblings.isEmpty else { return nil }
        return siblings.map { $0.displayString }.joined(separator: ", ")
    }

    /// Search patterns that AI agents can use to find this element in code
    public var searchPatterns: [String] {
        SearchPatternGenerator.patterns(
            identifier: identifier,
            title: title,
            role: role,
            subrole: subrole,
            help: help,
            enabled: enabled,
            focused: focused
        )
    }

    public static func == (lhs: AXElementInfo, rhs: AXElementInfo) -> Bool {
        // Compare by frame and role since AXUIElement isn't Equatable
        lhs.frame == rhs.frame && lhs.role == rhs.role && lhs.identifier == rhs.identifier
    }
}

// MARK: - Target App

/// Represents a running application that can be inspected
public struct TargetApp: Identifiable, Hashable {
    public let id: pid_t
    public let name: String
    public let bundleIdentifier: String?
    public let icon: NSImage?

    public init(id: pid_t, name: String, bundleIdentifier: String?, icon: NSImage? = nil) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.icon = icon
    }

    public init(from app: NSRunningApplication) {
        self.init(
            id: app.processIdentifier,
            name: app.localizedName ?? "Unknown",
            bundleIdentifier: app.bundleIdentifier,
            icon: app.icon
        )
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: TargetApp, rhs: TargetApp) -> Bool {
        lhs.id == rhs.id
    }
}
