import AppKit
import ApplicationServices
import CoreGraphics
import Testing
@testable import LoupeFeature

@Test func badgeCenterMatchesOverlayTopRight() {
    let window = CGRect(x: 100, y: 50, width: 400, height: 300)
    let element = CGRect(x: 150, y: 80, width: 40, height: 20)

    let center = ScreenshotAnnotator.badgeCenterInWindow(
        elementFrame: element,
        windowFrame: window
    )

    #expect(center.x == 80)
    #expect(center.y == 40)
}

@Test func badgeCenterScalesToImagePixels() {
    let window = CGRect(x: 100, y: 50, width: 400, height: 300)
    let element = CGRect(x: 150, y: 80, width: 40, height: 20)
    let imageSize = CGSize(width: 800, height: 600)

    let center = ScreenshotAnnotator.badgeCenterInImage(
        elementFrame: element,
        windowFrame: window,
        imageSize: imageSize
    )

    #expect(center.x == 160)
    #expect(center.y == 80)
}

@Test func markdownHeadingsUseBadgeNumbers() {
    let annotation = Annotation(
        badgeNumber: 3,
        text: "too small",
        elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
        elementRole: "AXButton",
        elementIdentifier: "save",
        elementTitle: "Save"
    )
    let markdown = FeedbackOutputGenerator().generateMarkdown(
        annotations: [annotation],
        appName: "TestApp",
        bundleIdentifier: "com.test",
        windowTitle: "Window"
    )
    #expect(markdown.contains("### 3."))
}

@Test func windowMatchPrefersClosestFrame() {
    let ax = CGRect(x: 100, y: 100, width: 800, height: 600)
    let closer = CGRect(x: 110, y: 105, width: 800, height: 600)
    let farther = CGRect(x: 500, y: 400, width: 200, height: 200)
    #expect(
        WindowCaptureService.frameDistance(closer, ax)
            < WindowCaptureService.frameDistance(farther, ax)
    )
}

@Test func badgeMappingUsesSharedAXSpace() {
    // Overlay and annotator both treat elementFrame and windowFrame as AX top-left.
    let axWindow = CGRect(x: 200, y: 80, width: 640, height: 480)
    let element = CGRect(x: 260, y: 120, width: 80, height: 24)
    let overlayLocal = CGPoint(
        x: element.maxX - 10,
        y: element.minY + 10
    )
    let annotator = ScreenshotAnnotator.badgeCenterInWindow(
        elementFrame: element,
        windowFrame: axWindow
    )
    #expect(annotator.x == overlayLocal.x - axWindow.minX)
    #expect(annotator.y == overlayLocal.y - axWindow.minY)
}

@Test func swiftUIButtonIdentifierComesBeforeText() {
    let patterns = SearchPatternGenerator.patterns(
        identifier: "save",
        title: "Save",
        role: "AXButton"
    )
    let identifierIndex = patterns.firstIndex { $0 == ".accessibilityIdentifier(\"save\")" }
    let textIndex = patterns.firstIndex { $0 == "Text(\"Save\")" }
    let buttonIndex = patterns.firstIndex { $0 == "Button(\"Save\")" }
    #expect(identifierIndex != nil)
    #expect(textIndex != nil)
    #expect(buttonIndex != nil)
    #expect(identifierIndex! < buttonIndex!)
    #expect(buttonIndex! < textIndex!)
    #expect(patterns.contains(".accessibilityLabel(\"Save\")"))
}

@Test func appKitPatternsIncludeIdentifierTitleAndToolTip() {
    let patterns = SearchPatternGenerator.patterns(
        identifier: "okButton",
        title: "OK",
        role: "AXButton",
        subrole: nil,
        help: "Confirms the dialog",
        enabled: false,
        focused: true
    )
    #expect(patterns.contains(".identifier = \"okButton\""))
    #expect(patterns.contains("title = \"OK\""))
    #expect(patterns.contains("toolTip = \"Confirms the dialog\""))
    #expect(patterns.contains("enabled: false"))
    #expect(patterns.contains("focused: true"))
}

@Test func markdownStartsWithEnvironmentBlock() {
    let annotation = Annotation(
        badgeNumber: 1,
        text: "too small",
        elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
        elementRole: "AXButton",
        elementIdentifier: "save",
        elementTitle: "Save"
    )
    let markdown = FeedbackOutputGenerator().generateMarkdown(
        annotations: [annotation],
        appName: "TestApp",
        bundleIdentifier: "com.test",
        windowTitle: "Window",
        windowFrame: CGRect(x: 0, y: 0, width: 800, height: 600)
    )
    #expect(markdown.hasPrefix("## Environment\n"))
    #expect(markdown.contains("**macOS:**"))
    #expect(markdown.contains("**Scale:**"))
    #expect(markdown.contains("**Locale:**"))
    #expect(markdown.contains("**Window size:** 800×600"))
    #expect(!markdown.contains("Instruments"))
    #expect(markdown.contains(".accessibilityIdentifier(\"save\")"))
    let identifierRange = markdown.range(of: ".accessibilityIdentifier(\"save\")")
    let textRange = markdown.range(of: "Text(\"Save\")")
    #expect(identifierRange != nil && textRange != nil)
    #expect(identifierRange!.lowerBound < textRange!.lowerBound)
}

@Test func copyMarkdownUsesAnnotationHelpEnabledFocused() {
    let annotation = Annotation(
        badgeNumber: 1,
        text: "note",
        elementFrame: .zero,
        elementRole: "AXButton",
        elementIdentifier: "okButton",
        elementTitle: "OK",
        elementHelp: "Confirms the dialog",
        elementEnabled: false,
        elementFocused: true
    )
    let markdown = FeedbackOutputGenerator().generateMarkdown(
        annotations: [annotation],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win"
    )
    #expect(markdown.contains("toolTip = \"Confirms the dialog\""))
    #expect(markdown.contains("enabled: false"))
    #expect(markdown.contains("focused: true"))
}

@Test func detailedOmitsForensicFields() {
    let annotation = Annotation(
        badgeNumber: 1,
        text: "note",
        elementFrame: CGRect(x: 5, y: 5, width: 20, height: 10),
        elementRole: "AXButton",
        elementIdentifier: "a",
        allAttributes: ["AXRole": "AXButton"]
    )
    let detailed = FeedbackOutputGenerator().generateMarkdown(
        annotations: [annotation],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win"
    )
    #expect(detailed.hasPrefix("## Environment\n"))
    #expect(!detailed.contains("**Frame:**"))
    #expect(!detailed.contains("**All Attributes:**"))

    let settings = isolatedSettings()
    settings.includeForensicSidecar = true
    let payload = FeedbackOutputGenerator().generatePayload(
        annotations: [annotation],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(payload.clipboardText.hasPrefix("## Environment\n"))
    #expect(!payload.clipboardText.contains("**Frame:**"))
    #expect(!payload.clipboardText.contains("**All Attributes:**"))
    #expect(payload.clipboardText.contains("```json"))
    let json = payload.sidecarJSON ?? ""
    #expect(json.contains("\"x\" : 5") || json.contains("\"x\": 5"))
    #expect(json.contains("AXRole"))
}

@Test func copyThisPayloadIsSingleElementWithEnvironment() {
    let one = Annotation(
        badgeNumber: 1,
        text: "too small",
        elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
        elementRole: "AXButton",
        elementIdentifier: "onlyThis",
        elementTitle: "Only"
    )
    let markdown = FeedbackOutputGenerator().generateMarkdown(
        annotations: [one],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win"
    )
    #expect(markdown.hasPrefix("## Environment\n"))
    #expect(markdown.contains("### 1."))
    #expect(markdown.contains(".accessibilityIdentifier(\"onlyThis\")"))
    #expect(!markdown.contains(".accessibilityIdentifier(\"otherOne\")"))
}

@Test func expandHotkeyDefaultMatchesControlOptionL() {
    let shortcut = KeyboardShortcut.defaultExpand
    #expect(shortcut.displayString == "⌃⌥L")
    #expect(shortcut.matches(keyCode: 37, modifiers: [.control, .option]))
    #expect(shortcut.matches(keyCode: 37, modifiers: [.control, .option, .capsLock]))
    #expect(!shortcut.matches(keyCode: 37, modifiers: [.control]))
    #expect(!shortcut.matches(keyCode: 0, modifiers: [.control, .option]))
}

@Test func firstExpandPrefersFrontmostOverPersistedSelection() {
    let safari = TargetApp(id: 101, name: "Safari", bundleIdentifier: "com.apple.Safari")
    let xcode = TargetApp(id: 202, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")
    let chosen = FrontmostAppSelector.appToInspect(
        current: xcode,
        running: [safari, xcode],
        frontmostPID: safari.id,
        loupePID: 1,
        persistedBundleID: xcode.bundleIdentifier,
        preferFrontmostOverCurrent: true
    )
    #expect(chosen == safari)
}

@Test func laterExpandKeepsPickerSelection() {
    let safari = TargetApp(id: 101, name: "Safari", bundleIdentifier: "com.apple.Safari")
    let xcode = TargetApp(id: 202, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")
    let chosen = FrontmostAppSelector.appToInspect(
        current: xcode,
        running: [safari, xcode],
        frontmostPID: safari.id,
        loupePID: 1,
        persistedBundleID: xcode.bundleIdentifier,
        preferFrontmostOverCurrent: false
    )
    #expect(chosen == xcode)
}

@Test func nilSelectionFallsBackToFrontmostThenPersisted() {
    let safari = TargetApp(id: 101, name: "Safari", bundleIdentifier: "com.apple.Safari")
    let xcode = TargetApp(id: 202, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")
    let loupePID: pid_t = 1

    let fromFrontmost = FrontmostAppSelector.appToInspect(
        current: nil,
        running: [safari, xcode],
        frontmostPID: safari.id,
        loupePID: loupePID,
        persistedBundleID: xcode.bundleIdentifier,
        preferFrontmostOverCurrent: true
    )
    #expect(fromFrontmost == safari)

    let fromPersisted = FrontmostAppSelector.appToInspect(
        current: nil,
        running: [safari, xcode],
        frontmostPID: loupePID,
        loupePID: loupePID,
        persistedBundleID: xcode.bundleIdentifier,
        preferFrontmostOverCurrent: true
    )
    #expect(fromPersisted == xcode)

    let gone = FrontmostAppSelector.appToInspect(
        current: nil,
        running: [xcode],
        frontmostPID: safari.id,
        loupePID: loupePID,
        persistedBundleID: xcode.bundleIdentifier,
        preferFrontmostOverCurrent: true
    )
    #expect(gone == xcode)
}

@Test func laterExpandKeepsBundleOrClearsWhenSelectionQuits() {
    let safari = TargetApp(id: 101, name: "Safari", bundleIdentifier: "com.apple.Safari")
    let xcodeOld = TargetApp(id: 202, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")
    let xcodeNew = TargetApp(id: 303, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")

    let relaunched = FrontmostAppSelector.appToInspect(
        current: xcodeOld,
        running: [safari, xcodeNew],
        frontmostPID: safari.id,
        loupePID: 1,
        persistedBundleID: xcodeOld.bundleIdentifier,
        preferFrontmostOverCurrent: false
    )
    #expect(relaunched == xcodeNew)

    let quit = FrontmostAppSelector.appToInspect(
        current: xcodeOld,
        running: [safari],
        frontmostPID: safari.id,
        loupePID: 1,
        persistedBundleID: xcodeOld.bundleIdentifier,
        preferFrontmostOverCurrent: false
    )
    #expect(quit == nil)
}

@MainActor
@Test func inspectionWindowsAreNonactivatingPanels() {
    let toolbar = FloatingToolbarWindowController()
    defer { toolbar.close() }
    let toolbarPanel = toolbar.window as? NSPanel
    #expect(toolbarPanel != nil)
    #expect(toolbarPanel?.styleMask.contains(.nonactivatingPanel) == true)
    #expect(toolbarPanel?.canBecomeKey == true)

    let overlay = OverlayWindowController(
        inspector: AccessibilityInspector(),
        targetApp: TargetApp(id: 1, name: "Test", bundleIdentifier: "com.test"),
        annotationStore: AnnotationStore(),
        settings: LoupeSettings()
    )
    defer { overlay.close() }
    let overlayPanel = overlay.window as? NSPanel
    #expect(overlayPanel != nil)
    #expect(overlayPanel?.styleMask.contains(.nonactivatingPanel) == true)
    #expect(overlayPanel?.canBecomeKey == false)
    #expect(overlayPanel?.collectionBehavior.contains(.transient) == false)
}

@Test func annotationNoteChipsFillEmptyField() {
    #expect(AnnotationNoteChips.applying(chip: "too small", to: "") == "too small")
    #expect(AnnotationNoteChips.applying(chip: "too small", to: "   \n") == "too small")
}

@Test func annotationNoteChipsAppendWithSemicolon() {
    #expect(
        AnnotationNoteChips.applying(chip: "hit target", to: "too small")
            == "too small; hit target"
    )
    #expect(
        AnnotationNoteChips.applying(chip: "spacing", to: "too small; hit target")
            == "too small; hit target; spacing"
    )
}

@Test func annotationNoteChipsHasFivePresetLabels() {
    #expect(AnnotationNoteChips.labels == [
        "too small",
        "wrong contrast",
        "hit target",
        "spacing",
        "missing identifier",
    ])
}

@Test func dimNonAnnotatedRegionsResetsOn() {
    let settings = LoupeSettings()
    settings.dimNonAnnotatedRegions = false
    settings.resetToDefaults()
    #expect(settings.dimNonAnnotatedRegions == true)
}

@Test func elementRectInImageMapsAXFrame() {
    let window = CGRect(x: 100, y: 50, width: 400, height: 300)
    let element = CGRect(x: 150, y: 80, width: 40, height: 20)
    let imageSize = CGSize(width: 800, height: 600)
    let rect = ScreenshotAnnotator.elementRectInImage(
        elementFrame: element,
        windowFrame: window,
        imageSize: imageSize
    )
    #expect(rect.origin.x == 100)
    #expect(rect.origin.y == 60)
    #expect(rect.width == 80)
    #expect(rect.height == 40)
}

@Test func dimLeavesAnnotatedPixelsBright() {
    let image = solidCGImage(width: 200, height: 200, white: 1)
    let window = CGRect(x: 0, y: 0, width: 200, height: 200)
    let annotation = Annotation(
        badgeNumber: 1,
        text: "too small",
        elementFrame: CGRect(x: 20, y: 20, width: 40, height: 40),
        elementRole: "AXButton",
        elementIdentifier: "save"
    )

    let dimmed = ScreenshotAnnotator.annotate(
        image: image,
        windowFrame: window,
        annotations: [annotation],
        dimNonAnnotated: true
    )!
    let undimmed = ScreenshotAnnotator.annotate(
        image: image,
        windowFrame: window,
        annotations: [annotation],
        dimNonAnnotated: false
    )!

    let insideDimmed = rgbAtTopLeft(dimmed, x: 30, y: 40)
    let outsideDimmed = rgbAtTopLeft(dimmed, x: 150, y: 150)
    let outsideUndimmed = rgbAtTopLeft(undimmed, x: 150, y: 150)

    #expect(insideDimmed.r > 200)
    #expect(outsideDimmed.r < 180)
    #expect(outsideDimmed.r < insideDimmed.r)
    #expect(outsideUndimmed.r > 200)
}

@Test func dimKeepsOverlappingAnnotatedRectsBright() {
    let image = solidCGImage(width: 200, height: 200, white: 1)
    let window = CGRect(x: 0, y: 0, width: 200, height: 200)
    let parent = Annotation(
        badgeNumber: 1,
        text: "spacing",
        elementFrame: CGRect(x: 20, y: 20, width: 80, height: 80),
        elementRole: "AXGroup",
        elementIdentifier: "group"
    )
    let child = Annotation(
        badgeNumber: 2,
        text: "too small",
        elementFrame: CGRect(x: 40, y: 40, width: 30, height: 30),
        elementRole: "AXButton",
        elementIdentifier: "inner"
    )
    let dimmed = ScreenshotAnnotator.annotate(
        image: image,
        windowFrame: window,
        annotations: [parent, child],
        dimNonAnnotated: true
    )!
    let inner = rgbAtTopLeft(dimmed, x: 45, y: 45)
    let parentOnly = rgbAtTopLeft(dimmed, x: 25, y: 25)
    let outside = rgbAtTopLeft(dimmed, x: 160, y: 160)
    #expect(inner.r > 200)
    #expect(parentOnly.r > 200)
    #expect(outside.r < 180)
}

@Test func emptyNoteHoverCopyStillHasEnvironmentAndIdentifier() {
    let one = Annotation(
        badgeNumber: 1,
        text: "",
        elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
        elementRole: "AXButton",
        elementIdentifier: "hoverTarget",
        elementTitle: "Hover"
    )
    let markdown = FeedbackOutputGenerator().generateMarkdown(
        annotations: [one],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win"
    )
    #expect(markdown.hasPrefix("## Environment\n"))
    #expect(markdown.contains("### 1."))
    #expect(markdown.contains(".accessibilityIdentifier(\"hoverTarget\")"))
}

@Test func copySelectionPrefersStoreOverHover() {
    let stored = Annotation(
        badgeNumber: 2,
        text: "too small",
        elementFrame: CGRect(x: 1, y: 1, width: 10, height: 10),
        elementRole: "AXButton",
        elementIdentifier: "stored"
    )
    let hover = sampleHoverElement(identifier: "hovered")
    let fromStore = CopyAnnotationSelection.annotations(stored: [stored], lastHovered: hover)
    #expect(fromStore.count == 1)
    #expect(fromStore[0].elementIdentifier == "stored")
    #expect(fromStore[0].badgeNumber == 2)

    let fromHover = CopyAnnotationSelection.annotations(stored: [], lastHovered: hover)
    #expect(fromHover.count == 1)
    #expect(fromHover[0].elementIdentifier == "hovered")
    #expect(fromHover[0].badgeNumber == 1)
    #expect(fromHover[0].text.isEmpty)

    let empty = CopyAnnotationSelection.annotations(stored: [], lastHovered: nil)
    #expect(empty.isEmpty)
}

private func sampleHoverElement(identifier: String) -> AXElementInfo {
    AXElementInfo(
        role: "AXButton",
        identifier: identifier,
        title: "Hover",
        value: nil,
        frame: CGRect(x: 10, y: 10, width: 40, height: 20),
        hierarchyPath: [],
        element: AXUIElementCreateApplication(0)
    )
}

private func solidCGImage(width: Int, height: Int, white: CGFloat) -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setFillColor(CGColor(gray: white, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}

private func rgbAtTopLeft(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
    let rep = NSBitmapImageRep(cgImage: image)
    let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)
    let r = Int(((color?.redComponent ?? 0) * 255).rounded())
    let g = Int(((color?.greenComponent ?? 0) * 255).rounded())
    let b = Int(((color?.blueComponent ?? 0) * 255).rounded())
    return (r, g, b)
}

private func isolatedSettings() -> LoupeSettings {
    let suite = "LoupeTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return LoupeSettings(defaults: defaults)
}

private func sampleCopyAnnotation() -> Annotation {
    Annotation(
        badgeNumber: 1,
        text: "too small",
        elementFrame: CGRect(x: 5, y: 5, width: 20, height: 10),
        elementRole: "AXButton",
        elementIdentifier: "save",
        elementTitle: "Save",
        allAttributes: ["AXRole": "AXButton"]
    )
}

@Test func copyFlavorDefaultsToAgentMarkdown() {
    let settings = isolatedSettings()
    #expect(settings.copyFlavor == .agentMarkdown)
    #expect(settings.includeForensicSidecar == false)
    let text = FeedbackOutputGenerator().generateMarkdown(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(text.hasPrefix("## Environment\n"))
    #expect(text.contains("**Search patterns:**"))
    #expect(!text.contains("```json"))
}

@Test func swiftUIFixPromptWrapsDetailedMarkdown() {
    let settings = isolatedSettings()
    settings.copyFlavor = .swiftUIFixPrompt
    let text = FeedbackOutputGenerator().generateMarkdown(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(text.hasPrefix(FeedbackOutputGenerator.swiftUIFixPrefix))
    #expect(text.contains("## Environment\n"))
    #expect(text.contains("### 1."))
}

@Test func locatorPatternsUseXCTestQueryNames() {
    let search = SearchPatternGenerator.locatorPatterns(
        identifier: "q",
        title: nil,
        role: "AXSearchField"
    )
    #expect(search.contains("app.searchFields[\"q\"]"))
    let area = SearchPatternGenerator.locatorPatterns(
        identifier: "body",
        title: nil,
        role: "AXTextArea"
    )
    #expect(area.contains("app.textViews[\"body\"]"))
    let combo = SearchPatternGenerator.locatorPatterns(
        identifier: "choice",
        title: nil,
        role: "AXComboBox"
    )
    #expect(combo.contains("app.comboBoxes[\"choice\"]"))
}

@Test func xcuiTestFlavorUsesLocatorsNotAttributeDump() {
    let settings = isolatedSettings()
    settings.copyFlavor = .xcuiTest
    let text = FeedbackOutputGenerator().generateMarkdown(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(text.contains("**Locators:**"))
    #expect(text.contains("app.buttons[\"save\"]"))
    #expect(!text.contains("**All Attributes:**"))
    #expect(!text.contains("**Frame:**"))
}

@Test func jsonFlavorHasNoMarkdownHeadings() {
    let settings = isolatedSettings()
    settings.copyFlavor = .json
    let payload = FeedbackOutputGenerator().generatePayload(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(!payload.clipboardText.contains("## Environment"))
    #expect(!payload.clipboardText.contains("## App Feedback"))
    #expect(!payload.clipboardText.contains("```json"))
    #expect(payload.clipboardText.contains("\"badge\""))
    #expect(payload.sidecarJSON == payload.clipboardText)
}

@Test func forensicSidecarFenceOnlyWhenEnabled() {
    let settings = isolatedSettings()
    let generator = FeedbackOutputGenerator()
    let off = generator.generatePayload(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(off.sidecarJSON == nil)
    #expect(!off.clipboardText.contains("## Forensic sidecar"))

    settings.includeForensicSidecar = true
    let on = generator.generatePayload(
        annotations: [sampleCopyAnnotation()],
        appName: "App",
        bundleIdentifier: "com.app",
        windowTitle: "Win",
        settings: settings
    )
    #expect(on.sidecarJSON != nil)
    #expect(on.clipboardText.contains("## Forensic sidecar"))
    #expect(on.clipboardText.contains("```json"))
}

@Test func forensicUserDefaultsMigratesToSidecar() {
    let suite = "LoupeTests.migration.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    defaults.set("forensic", forKey: "loupe.outputFormat")
    let settings = LoupeSettings(defaults: defaults)
    #expect(settings.copyFlavor == .agentMarkdown)
    #expect(settings.includeForensicSidecar == true)
}

@Test func lastPayloadStoreRoundTripAndDeletesStaleJSON() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LoupePayload-\(UUID().uuidString)", isDirectory: true)
    let store = LastPayloadStore(directory: directory)
    store.write(text: "hello", json: "{\"a\":1}")
    #expect(try store.readText() == "hello")
    #expect(try store.readJSON() == "{\"a\":1}")
    store.write(text: "only-text", json: nil)
    #expect(try store.readText() == "only-text")
    #expect((try? store.readJSON()) == nil)
}

@Test func loupeCopyCLIReadsLastPayload() {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LoupeCLI-\(UUID().uuidString)", isDirectory: true)
    let store = LastPayloadStore(directory: directory)
    let missing = LoupeCLIRunner.run(arguments: ["copy"], store: store)
    #expect(missing.status == 1)
    #expect(missing.stderr.contains("no last payload"))

    store.write(text: "agent md", json: "{\n  \"ok\": true\n}")
    let text = LoupeCLIRunner.run(arguments: ["copy"], store: store)
    #expect(text.status == 0)
    #expect(text.stdout == "agent md\n")
    let json = LoupeCLIRunner.run(arguments: ["copy", "--json"], store: store)
    #expect(json.status == 0)
    #expect(json.stdout.contains("\"ok\""))
}

@Test func hoverAXThrottleAllowsFirstQueryThenEnforcesInterval() {
    var throttle = HoverAXThrottle()
    let first = throttle.shouldQuery(now: 100, overToolbar: false)
    let tooSoon = throttle.shouldQuery(now: 100.01, overToolbar: false)
    let afterInterval = throttle.shouldQuery(now: 100 + HoverAXThrottle.minInterval + 0.001, overToolbar: false)
    #expect(first)
    #expect(!tooSoon)
    #expect(afterInterval)
}

@Test func hoverAXThrottleSkipsToolbarWithoutConsumingInterval() {
    var throttle = HoverAXThrottle()
    let overToolbar = throttle.shouldQuery(now: 0, overToolbar: true)
    let firstOnTarget = throttle.shouldQuery(now: 0, overToolbar: false)
    #expect(!overToolbar)
    #expect(firstOnTarget)
}

@MainActor
@Test func annotationStoreSeedAdvancesBadgeCounter() {
    let store = AnnotationStore()
    store.seed(
        Annotation(
            badgeNumber: 1,
            text: "uitest",
            elementFrame: CGRect(x: 10, y: 10, width: 40, height: 20),
            elementRole: "AXButton",
            elementIdentifier: "uitest-save"
        )
    )
    #expect(store.annotations.count == 1)
    #expect(store.annotations[0].elementIdentifier == "uitest-save")
}
