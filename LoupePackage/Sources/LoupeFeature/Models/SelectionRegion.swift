import Foundation
import CoreGraphics

// TODO: [Region selection — unfinished feature] Marquee/rubber-band multi-select:
// Shift+Drag a rectangle over the target app to capture every AX element inside it
// as one annotation unit (optionally with a screenshot). Currently scaffolding only —
// no gesture handler, marquee rendering, or annotation wiring exists yet. Before
// shipping this, also replace AccessibilityInspector.elementsInRegion's blocking
// grid-sampling with an async AX child-tree walk (see note there). Either finish or
// remove this scaffold; do not ship it half-built.

/// Represents a region selected by the user containing multiple elements
public struct SelectionRegion: Identifiable {
    public let id: UUID
    public let boundingBox: CGRect
    public let elements: [AXElementInfo]
    public let screenshotData: Data?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        boundingBox: CGRect,
        elements: [AXElementInfo],
        screenshotData: Data? = nil
    ) {
        self.id = id
        self.boundingBox = boundingBox
        self.elements = elements
        self.screenshotData = screenshotData
        self.createdAt = Date()
    }

    /// The number of elements in this region
    public var elementCount: Int {
        elements.count
    }

    /// Human-readable summary of the region
    public var summary: String {
        if elements.isEmpty {
            return "Empty region"
        } else if elements.count == 1 {
            return "1 element: \(elements[0].displayLabel(style: .humanized))"
        } else {
            let roles = Dictionary(grouping: elements, by: \.role)
                .map { "\($0.value.count) \($0.key.hasPrefix("AX") ? String($0.key.dropFirst(2)).lowercased() : $0.key.lowercased())\($0.value.count > 1 ? "s" : "")" }
                .joined(separator: ", ")
            return "\(elements.count) elements: \(roles)"
        }
    }
}
