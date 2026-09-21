import AppKit
import SwiftUI

/// Coordinates global app state and controllers
@MainActor
@Observable
public final class AppCoordinator {

    // MARK: - UserDefaults Keys

    private enum DefaultsKeys {
        static let lastSelectedAppBundleID = "lastSelectedAppBundleID"
        static let hasShownPermissionPanel = "hasShownPermissionPanel"
    }

    // MARK: - Controllers

    public let floatingToolbar = FloatingToolbarWindowController()
    private let onboardingWindow = OnboardingWindowController()
    private let toolbarTipController = ToolbarTipWindowController()

    // MARK: - Shared State

    /// The accessibility inspector shared across the app
    public let inspector = AccessibilityInspector()

    /// The currently selected target app
    public var selectedApp: TargetApp? {
        didSet {
            if let app = selectedApp {
                inspector.setTargetApp(app)
                if !LoupeLaunchEnvironment.isUITest {
                    UserDefaults.standard.set(app.bundleIdentifier, forKey: DefaultsKeys.lastSelectedAppBundleID)
                }
            } else {
                inspector.clearTargetApp()
                UserDefaults.standard.removeObject(forKey: DefaultsKeys.lastSelectedAppBundleID)
            }

            // If toolbar is expanded, restart inspection on the new app
            if floatingToolbar.isExpanded {
                stopInspection()
                if selectedApp != nil {
                    startInspection()
                }
            }

            // Update toolbar with new app selection
            floatingToolbar.updateSelectedApp(selectedApp)
        }
    }

    /// Whether inspection mode is active (derived from toolbar expanded state)
    public var isInspecting: Bool {
        floatingToolbar.isExpanded && overlayController != nil
    }

    /// The overlay controller (created when inspection starts)
    public private(set) var overlayController: OverlayWindowController?

    /// Persistent annotation store (survives across inspection sessions)
    public let annotationStore = AnnotationStore()

    // MARK: - Initialization

    /// Last regular app that was frontmost before Loupe became key.
    private var lastFrontmostOtherPID: pid_t?
    private var hasCompletedFirstExpand = false
    private var frontmostObserver: NSObjectProtocol?

    public init() {
        setupCallbacks()
        installFrontmostTracking()
    }

    // MARK: - Setup

    private func setupCallbacks() {
        // Floating toolbar expand/collapse callbacks
        floatingToolbar.onExpand = { [weak self] in
            self?.applyExpandSelection()
            if self?.overlayController == nil {
                self?.startInspection()
            }
        }

        floatingToolbar.onCollapse = { [weak self] in
            self?.stopInspectionAndReleaseFocus()
        }

        floatingToolbar.onCopyFeedback = { [weak self] in
            self?.copyFeedbackToClipboard()
        }

        floatingToolbar.onClearAnnotations = { [weak self] in
            self?.clearAnnotations()
        }

        floatingToolbar.onAppSelected = { [weak self] app in
            self?.selectedApp = app
        }

        floatingToolbar.onRefreshApps = { [weak self] in
            self?.refreshApps()
        }
    }

    // MARK: - Inspection Control

    private func startInspection() {
        guard let app = selectedApp else {
            // Stay expanded so the user can pick a target from the app picker.
            return
        }

        if overlayController != nil {
            stopInspection()
        }

        // Create overlay
        let controller = OverlayWindowController(
            inspector: inspector,
            targetApp: app,
            annotationStore: annotationStore,
            settings: floatingToolbar.settings
        )

        // Register the toolbar window as an exclusion zone so mouse events
        // over the toolbar are passed through instead of being consumed
        if let toolbarWindow = floatingToolbar.window {
            controller.addExclusionWindow(toolbarWindow)
        }

        // Wire up Escape key to collapse the toolbar
        controller.onRequestCollapse = { [weak self] in
            self?.floatingToolbar.isExpanded = false
        }

        controller.onCopyThis = { [weak self] element, note in
            self?.copyThisElement(element, note: note)
        }

        controller.isInspectionActive = true
        controller.showOverlay()
        overlayController = controller

        // Connect toolbar to annotation store for badge updates
        floatingToolbar.setAnnotationStore(annotationStore)

        // Force badge refresh after window is fully shown (fixes timing issue)
        DispatchQueue.main.async {
            controller.refreshAnnotationBadges()
        }
    }

    private func stopInspection() {
        overlayController?.isInspectionActive = false
        overlayController?.close()
        overlayController = nil
    }

    /// Stop inspection when user collapses the toolbar.
    /// Target keeps key; overlay is a nonactivating panel.
    private func stopInspectionAndReleaseFocus() {
        stopInspection()
    }

    // MARK: - Services

    private let feedbackGenerator = FeedbackOutputGenerator()
    private let richClipboard = RichClipboard()
    private let windowCapture = WindowCaptureService()
    private let lastPayloadStore = LastPayloadStore.applicationSupport
    private var copyTask: Task<Void, Never>?
    private let expandHotkeyMonitor = HotkeyMonitor()

    // MARK: - Actions

    /// Copy all annotations as markdown (and an annotated window PNG when allowed).
    /// Empty store uses the last hovered target element (not added to the store).
    public func copyFeedbackToClipboard() {
        let stored = annotationStore.annotations
        if stored.isEmpty, let hover = overlayController?.lastHoveredOnTarget {
            copyThisElement(hover, note: "")
            return
        }
        copyFeedbackToClipboard(annotations: stored)
    }

    /// Copy one hovered/popover element without adding it to the store.
    public func copyThisElement(_ element: AXElementInfo, note: String) {
        let annotation = Annotation.ephemeral(
            from: inspector.withAllAttributes(element),
            note: note,
            windowTitle: inspector.getTargetWindowTitle(),
            appName: selectedApp?.name ?? element.windowTitle ?? "",
            bundleIdentifier: selectedApp?.bundleIdentifier
        )
        copyFeedbackToClipboard(annotations: [annotation])
    }

    public func copyFeedbackToClipboard(annotations: [Annotation]) {
        guard let app = selectedApp else { return }

        let settings = floatingToolbar.settings
        let payload = feedbackGenerator.generatePayload(
            annotations: annotations,
            appName: app.name,
            bundleIdentifier: app.bundleIdentifier,
            windowTitle: inspector.getTargetWindowTitle(),
            settings: settings,
            windowFrame: inspector.getTargetWindowFrame()
        )
        lastPayloadStore.write(text: payload.clipboardText, json: payload.sidecarJSON)

        let wantsImage = settings.includeScreenshot && !annotations.isEmpty && !LoupeLaunchEnvironment.isUITest
        guard wantsImage else {
            richClipboard.copyFeedback(markdown: payload.clipboardText, screenshot: nil, includeImage: false)
            floatingToolbar.flashCopySuccess()
            return
        }

        copyTask?.cancel()
        let pid = app.id
        let axFrame = inspector.getTargetWindowFrame()
        copyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await self.windowCapture.captureTargetWindow(pid: pid, axWindowFrame: axFrame)
            guard !Task.isCancelled else { return }

            switch outcome {
            case .captured(let image, let windowFrame):
                let annotated = ScreenshotAnnotator.annotate(
                    image: image,
                    windowFrame: windowFrame,
                    annotations: annotations,
                    dimNonAnnotated: settings.dimNonAnnotatedRegions
                ) ?? image
                let png = ScreenshotAnnotator.pngData(from: annotated)
                self.richClipboard.copyFeedback(
                    markdown: payload.clipboardText,
                    screenshot: png,
                    includeImage: png != nil
                )
            case .permissionDenied(let shouldPrompt):
                self.richClipboard.copyFeedback(markdown: payload.clipboardText, screenshot: nil, includeImage: false)
                if shouldPrompt {
                    self.promptScreenRecordingDenied()
                }
            case .failed:
                self.richClipboard.copyFeedback(markdown: payload.clipboardText, screenshot: nil, includeImage: false)
            }

            self.floatingToolbar.flashCopySuccess()
        }
    }

    private func promptScreenRecordingDenied() {
        let alert = NSAlert()
        alert.messageText = "Screen Recording is off"
        alert.informativeText = "Copied markdown only. Grant Screen Recording in System Settings to include an annotated screenshot on Copy."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "OK")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            WindowCaptureService.openScreenRecordingSettings()
        }
    }

    /// Clear all annotations
    public func clearAnnotations() {
        annotationStore.clear()
        floatingToolbar.refreshContent()
    }

    // MARK: - Lifecycle

    /// Show the floating toolbar
    public func showToolbar() {
        floatingToolbar.show()
    }

    /// Refresh running apps list
    public func refreshApps() {
        inspector.refreshRunningApps()
        // Update toolbar with the new app list
        floatingToolbar.updateAvailableApps(inspector.runningApps)
    }

    // MARK: - App Lifecycle (called from AppDelegate)

    /// Whether the permission onboarding window is currently the active UI.
    private var isOnboardingVisible = false

    /// Show the onboarding window for first-time permission setup
    public func showOnboarding() {
        isOnboardingVisible = true
        onboardingWindow.show { [weak self] in
            guard let self else { return }
            self.isOnboardingVisible = false
            self.startApp()
        }
    }

    /// Start the app after permission is granted
    public func startApp() {
        refreshApps()
        rememberFrontmostIfOther(NSWorkspace.shared.frontmostApplication)
        floatingToolbar.setAnnotationStore(annotationStore)

        // Show the floating toolbar with a fade-in
        if let toolbarWindow = floatingToolbar.window {
            toolbarWindow.alphaValue = 0
        }
        showToolbar()
        if let toolbarWindow = floatingToolbar.window {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.4
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                toolbarWindow.animator().alphaValue = 1
            }
        }

        if !LoupeLaunchEnvironment.isUITest {
            // Show toolbar tooltip after fade-in completes (0.4s animation + 0.4s extra delay)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.8))
                guard let self, let toolbarWindow = self.floatingToolbar.window else { return }
                self.toolbarTipController.showIfNeeded(relativeTo: toolbarWindow)
            }
        }

        // Update toolbar with initial state
        floatingToolbar.updateAvailableApps(inspector.runningApps)
        floatingToolbar.updateSelectedApp(selectedApp)

        installExpandHotkey()
        applyUITestLaunchIfNeeded()
    }

    /// Seed Copy so UITests can click the toolbar without overlay AX or a fixture app.
    private func applyUITestLaunchIfNeeded() {
        guard LoupeLaunchEnvironment.isUITest else { return }
        annotationStore.seed(
            Annotation(
                badgeNumber: 1,
                text: "uitest",
                elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
                elementRole: "AXButton",
                elementIdentifier: "uitest-save",
                elementTitle: "Save"
            )
        )
        floatingToolbar.setAnnotationStore(annotationStore)
        floatingToolbar.isExpanded = true
        selectedApp = TargetApp(id: 0, name: "UITestTarget", bundleIdentifier: "com.loupe.uitest")
    }

    private func installExpandHotkey() {
        expandHotkeyMonitor.shortcut = { [weak self] in
            self?.floatingToolbar.settings.expandHotkey ?? .defaultExpand
        }
        expandHotkeyMonitor.isPaused = { [weak self] in
            self?.floatingToolbar.settings.isRecordingExpandHotkey == true
        }
        expandHotkeyMonitor.onFire = { [weak self] in
            self?.expandFromHotkey()
        }
        expandHotkeyMonitor.start()
    }

    private func expandFromHotkey() {
        // Snapshot before Loupe becomes key.
        rememberFrontmostIfOther(NSWorkspace.shared.frontmostApplication)
        applyExpandSelection()
        showToolbar()
        floatingToolbar.isExpanded = true
    }

    private func installFrontmostTracking() {
        rememberFrontmostIfOther(NSWorkspace.shared.frontmostApplication)
        frontmostObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                self?.rememberFrontmostIfOther(app)
            }
        }
    }

    private func rememberFrontmostIfOther(_ app: NSRunningApplication?) {
        guard let app else { return }
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return }
        if app.bundleIdentifier == Bundle.main.bundleIdentifier { return }
        guard app.activationPolicy == .regular else { return }
        lastFrontmostOtherPID = app.processIdentifier
    }

    /// Choose a target on expand: first expand prefers the previously frontmost app.
    private func applyExpandSelection() {
        refreshApps()
        let persisted = UserDefaults.standard.string(forKey: DefaultsKeys.lastSelectedAppBundleID)
        let chosen = FrontmostAppSelector.appToInspect(
            current: selectedApp,
            running: inspector.runningApps,
            frontmostPID: lastFrontmostOtherPID,
            loupePID: ProcessInfo.processInfo.processIdentifier,
            persistedBundleID: persisted,
            preferFrontmostOverCurrent: !hasCompletedFirstExpand || selectedApp == nil
        )
        hasCompletedFirstExpand = true
        if chosen?.id != selectedApp?.id {
            selectedApp = chosen
        }
    }

    /// Re-present the correct UI when the app is activated from the Dock or menu bar.
    public func handleAppBecameActive() {
        if LoupeLaunchEnvironment.isUITest {
            ensureToolbarVisible()
            return
        }

        inspector.checkAccessibilityPermission()

        if !inspector.isAccessibilityEnabled {
            showOnboarding()
            return
        }

        if isOnboardingVisible {
            return
        }

        ensureToolbarVisible()
    }

    /// Ensure toolbar is visible (called when app becomes active)
    public func ensureToolbarVisible() {
        if !floatingToolbar.isVisible {
            floatingToolbar.show()
        }
    }

    /// Cleanup before app terminates
    public func cleanup() {
        copyTask?.cancel()
        copyTask = nil
        if let frontmostObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(frontmostObserver)
            self.frontmostObserver = nil
        }
        stopInspection()
        onboardingWindow.dismiss()
        toolbarTipController.dismiss()
    }
}

/// Chooses copy-all vs last-hover vs empty. Hover is never inserted into the store.
enum CopyAnnotationSelection {
    static func annotations(stored: [Annotation], lastHovered: AXElementInfo?) -> [Annotation] {
        if !stored.isEmpty { return stored }
        guard let lastHovered else { return [] }
        return [Annotation.ephemeral(from: lastHovered, note: "")]
    }
}
