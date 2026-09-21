import AppKit
import Observation
import SwiftUI

/// Controller for the floating toolbar window
///
/// Architecture: This controller manages a floating toolbar that can expand/collapse.
/// The key challenge is coordinating NSWindow frame changes with SwiftUI content sizing.
///
/// Solution: We observe window frame changes (caused by SwiftUI's intrinsic sizing)
/// and adjust the window origin to keep the RIGHT edge anchored. This creates the
/// effect of the toolbar growing leftward when expanding.
@MainActor
@Observable
public final class FloatingToolbarWindowController: NSWindowController {

    // MARK: - Observable State

    public var isExpanded = false {
        didSet {
            guard isExpanded != oldValue else { return }
            // Capture the current right edge BEFORE SwiftUI resizes the window,
            // so handleWindowResize can keep the right edge anchored.
            anchoredRightEdge = window?.frame.maxX
            handleExpandedChange(isExpanded)
        }
    }
    public var showCopySuccess = false

    // MARK: - App Selection State

    public var selectedApp: TargetApp?
    public var availableApps: [TargetApp] = []

    // MARK: - Callbacks

    /// Called when toolbar expands (starts inspection)
    public var onExpand: (() -> Void)?
    /// Called when toolbar collapses (stops inspection, releases focus)
    public var onCollapse: (() -> Void)?
    public var onCopyFeedback: (() -> Void)?
    public var onClearAnnotations: (() -> Void)?
    public var onAppSelected: ((TargetApp?) -> Void)?
    public var onRefreshApps: (() -> Void)?

    // MARK: - Private State

    var annotationStore: AnnotationStore?
    @ObservationIgnored private var hostingView: NSHostingView<AnyView>?
    @ObservationIgnored private var frameObserver: NSObjectProtocol?
    @ObservationIgnored private var moveObserver: NSObjectProtocol?

    /// Tracks the right edge position to anchor during resize
    @ObservationIgnored private var anchoredRightEdge: CGFloat?

    /// Reactive annotation count, derived from the (observable) annotation store.
    var annotationCount: Int { annotationStore?.annotations.count ?? 0 }

    /// Settings for output format and naming style
    public let settings = LoupeSettings()

    /// Whether the toolbar window is currently visible
    public var isVisible: Bool {
        window?.isVisible ?? false
    }

    // MARK: - Initialization

    public init() {
        // Create window - size will be determined by SwiftUI content
        let window = ToolbarWindow(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 64, height: 64)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = true

        super.init(window: window)

        setupContent()
        setupObservers()
        positionWindow()

        // Creating an NSWindow orders it on-screen by default. Keep it hidden
        // until startApp() / show() so it cannot steal key status from onboarding.
        window.orderOut(nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    nonisolated deinit {
        // NotificationCenter observers are automatically removed when the object is deallocated
        // with block-based addObserver, so no manual cleanup needed
    }

    // MARK: - Configuration

    /// Set the annotation store. `annotationCount` derives from it reactively
    /// via Observation — no manual subscription needed.
    public func setAnnotationStore(_ store: AnnotationStore) {
        self.annotationStore = store
    }

    /// Flash the Copy button checkmark after the pasteboard write finishes.
    public func flashCopySuccess() {
        showCopySuccess = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            showCopySuccess = false
        }
    }

    // MARK: - Setup

    private func setupContent() {
        let toolbarView = FloatingToolbarHostView(controller: self)

        let hosting = FirstMouseHostingView(rootView: AnyView(toolbarView))
        hosting.frame = window?.contentView?.bounds ?? .zero
        hosting.autoresizingMask = [.width, .height]

        // Let SwiftUI size the window naturally
        window?.contentView = hosting
        hostingView = hosting
    }

    private func setupObservers() {
        // isExpanded changes are handled by its didSet (capture anchor + fire
        // expand/collapse callbacks) — no Combine subscription required.

        // Observe window frame changes to adjust origin (keep right edge anchored)
        frameObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleWindowResize()
            }
        }
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rememberRightEdge()
            }
        }
    }

    private func handleExpandedChange(_ expanded: Bool) {
        if expanded {
            onExpand?()
        } else {
            onCollapse?()
        }
    }

    /// Called when window resizes (triggered by SwiftUI content change).
    /// Adjusts the window origin to keep the right edge anchored.
    private func handleWindowResize() {
        guard let window = window,
              let anchoredRightEdge = anchoredRightEdge else { return }

        let currentFrame = window.frame

        // Calculate where origin should be to keep right edge anchored
        let targetOriginX = anchoredRightEdge - currentFrame.width

        // Only adjust if there's a meaningful difference
        if abs(currentFrame.origin.x - targetOriginX) > 1 {
            var newFrame = currentFrame
            newFrame.origin.x = targetOriginX

            // Ensure window stays on screen
            if let screen = window.screen ?? NSScreen.main {
                let screenFrame = screen.visibleFrame
                let padding: CGFloat = 20

                // Don't let left edge go off screen
                if newFrame.origin.x < screenFrame.minX + padding {
                    newFrame.origin.x = screenFrame.minX + padding
                }

                // Don't let right edge go off screen
                if newFrame.maxX > screenFrame.maxX - padding {
                    newFrame.origin.x = screenFrame.maxX - newFrame.width - padding
                }
            }

            window.setFrame(newFrame, display: false)
        }
    }

    private func rememberRightEdge() {
        anchoredRightEdge = window?.frame.maxX
    }

    private func positionWindow() {
        guard window != nil, let screen = NSScreen.main else { return }

        // Wait briefly for SwiftUI to lay out content and determine size
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let window = self.window else { return }

            let screenFrame = screen.visibleFrame
            let size = window.frame.size  // Use actual size from SwiftUI content

            // Position at bottom-right with padding
            let origin = NSPoint(
                x: screenFrame.maxX - size.width - 20,
                y: screenFrame.minY + 20
            )

            window.setFrame(NSRect(origin: origin, size: size), display: window.isVisible)
            self.anchoredRightEdge = window.frame.maxX
        }
    }

    // MARK: - Public Methods

    /// Refresh the toolbar content (call when annotation count changes)
    /// Note: With reactive SwiftUI binding, this is now a no-op but kept for API compatibility
    public func refreshContent() {
        // No longer needed - SwiftUI observes changes automatically
    }

    /// Update the list of available apps
    public func updateAvailableApps(_ apps: [TargetApp]) {
        availableApps = apps
    }

    /// Update the currently selected app
    public func updateSelectedApp(_ app: TargetApp?) {
        selectedApp = app
    }

    /// Show the toolbar without stealing key from the inspected app.
    public func show() {
        window?.orderFront(nil)
    }

    /// Hide the toolbar window
    public func hide() {
        window?.orderOut(nil)
    }

    /// Toggle visibility
    public func toggleVisibility() {
        if window?.isVisible == true {
            hide()
        } else {
            show()
        }
    }
}

// MARK: - Nonactivating toolbar panel

/// Borderless windows refuse key by default, which swallows SwiftUI clicks.
/// A nonactivating panel can still become key for Settings / text, but
/// `orderFront` does not yank key from the inspected app.
private final class ToolbarWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Lets the first click on an inactive toolbar both activate it and hit the control.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - SwiftUI Host View

/// A SwiftUI wrapper that observes the controller and renders the toolbar.
/// Reads of the controller's @Observable properties in `body` drive reactive updates.
private struct FloatingToolbarHostView: View {
    let controller: FloatingToolbarWindowController

    var body: some View {
        FloatingToolbarView(
            isExpanded: Binding(
                get: { controller.isExpanded },
                set: { controller.isExpanded = $0 }
            ),
            selectedApp: Binding(
                get: { controller.selectedApp },
                set: {
                    controller.selectedApp = $0
                    controller.onAppSelected?($0)
                }
            ),
            availableApps: controller.availableApps,
            showCopySuccess: controller.showCopySuccess,
            annotationCount: controller.annotationCount,
            annotationStore: controller.annotationStore,
            settings: controller.settings,
            onCopyFeedback: {
                controller.onCopyFeedback?()
            },
            onClearAnnotations: {
                controller.onClearAnnotations?()
            },
            onRefreshApps: {
                controller.onRefreshApps?()
            }
        )
    }
}
