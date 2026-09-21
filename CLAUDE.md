# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Cross-tool agent instructions: [`AGENTS.md`](AGENTS.md). Product roadmap: [`TODO.md`](TODO.md). Progress: `python3 scripts/todo-status.py`.

Required loop for product work: **loupe-advisor** (plan) → implement → **loupe-reviewer** (defect review). Prefer Opus 5 (`claude-opus-5[effort=high]` / Task `claude-opus-5-thinking-high`); if that model is unavailable, Auto (`inherit`). See `.cursor/agents/` and `.cursor/rules/subagents.mdc`.

## Build Commands

```bash
# Build the app (from project root)
xcodebuild -workspace Loupe.xcworkspace -scheme Loupe -configuration Debug build

# Run all tests (unit + UI)
xcodebuild -workspace Loupe.xcworkspace -scheme Loupe -configuration Debug test

# Run only SPM package unit tests
xcodebuild -workspace Loupe.xcworkspace -scheme LoupeFeature test

# Run only UI tests
xcodebuild -workspace Loupe.xcworkspace -scheme Loupe -only-testing:LoupeUITests test

# Clean build
xcodebuild -workspace Loupe.xcworkspace -scheme Loupe clean
```

Open `Loupe.xcworkspace` in Xcode (not the `.xcodeproj`).

## Architecture

macOS accessibility inspector. **Workspace + SPM package.** Shipping UI is a floating toolbar and overlay — there is no main `WindowGroup` document.

```
Loupe.xcworkspace
├── Loupe.xcodeproj              # App shell
│   └── Loupe/LoupeApp.swift     # @main; Settings { EmptyView() }; AppDelegate adaptor
└── LoupePackage                 # All feature code
    └── Sources/
        ├── LoupeCLI/            # `loupe copy` reprints last payload
        └── LoupeFeature/
            ├── Services/AppDelegate.swift
            ├── Services/AppCoordinator.swift
            ├── Services/AccessibilityInspector.swift
            ├── Services/FeedbackOutputGenerator.swift
            ├── Services/ScreenshotAnnotator.swift
            ├── Services/LastPayloadStore.swift
            ├── Services/HoverAXThrottle.swift
            ├── Services/RichClipboard.swift
            ├── Views/FloatingToolbarWindow.swift
            ├── Views/OverlayWindowController.swift
            └── Models/                # Annotation, AXElementInfo, LoupeSettings
```

**Locked (TODO-013 / 014 / 030–052 / 040–051):** No document/`ContentView` window — `AnnotationListView` is the toolbar Notes (count) review popover. No marquee / `SelectionRegion` / Shift-drag. Copy flavor is Settings-only; forensic is a JSON sidecar; `loupe copy` reprints last payload. Overlay AX is ~12 Hz (skip over the toolbar); do not add Instruments. Copy UITest uses `LOUPE_UITEST=1`. See `TODO.md` Locked decisions.

### Core components

**AppCoordinator** (`@Observable`, `@MainActor`): toolbar expand/collapse, overlay lifetime, annotation store, Copy / Clear, last-selected-app restore. Empty-store Copy uses last hover on the target. Writes last payload for the CLI.

**AccessibilityInspector**: wraps `AXUIElement*` APIs. Permission check, running-app list, element-at-position, hierarchy path, siblings, window frame/title. Wakes Chromium/Electron trees via `AXManualAccessibility` / `AXEnhancedUserInterface`. Fills `allAttributes` at click/Copy time (not on hover).

**OverlayWindowController**: transparent nonactivating overlay over the target window. `CADisplayLink` tracking, hover highlight (~12 Hz AX hit-test; skip over the toolbar) + floating label, click-to-annotate popover, numbered badges. Overlay ignores mouse over the toolbar so Notes/Settings stay clickable. `lastHoveredOnTarget` survives toolbar exclusion for hover-copy.

**FloatingToolbarWindowController**: always-on-top collapsed/expanded nonactivating toolbar. First-mouse hosting so SwiftUI `Button`s receive the first click. Notes (count) opens `AnnotationListView` for edit/delete before copy-all.

**FeedbackOutputGenerator**: copy flavors from Settings (`CopyFlavor`). Chat markdown is always Detailed-sized (`## Environment`, location, search patterns or XCUITest locators). Forensic is an optional JSON sidecar, not a longer markdown body. JSON flavor replaces markdown on the pasteboard.

**ScreenshotAnnotator**: burns badge numbers onto the window PNG; optional dim of non-annotated regions (union of frames, badges on top).

**LastPayloadStore** / **LoupeCLI**: every Copy writes `~/Library/Application Support/Loupe/last-copy.txt` (and `.json` when a sidecar exists). `swift run --package-path LoupePackage loupe copy` reprints it. No live AX from the CLI.

**RichClipboard**: puts text + PNG + optional RTFD on the pasteboard via `copyFeedback`. Text is markdown or JSON depending on flavor.

**AXElementInfo** / **SearchPatternGenerator**: element metadata plus SwiftUI-first search hints (`.accessibilityIdentifier` / `.accessibilityLabel` / role constructors before generic `Text(`), then AppKit `identifier` / `title` / `toolTip`. Locator flavor uses XCUITest query names (`app.buttons`, `app.searchFields`, …).

### Coordinate systems

- **Accessibility API**: origin at top-left of the screen
- **AppKit / NSWindow**: origin at bottom-left

Convert in `OverlayWindowController` when mapping AX frames onto the overlay.

## Key patterns

**Public API requirement**: types used by the app target must be `public` with `public init()`:

```swift
public struct MyView: View {
    public init() {}
    public var body: some View { ... }
}
```

**SPM dependencies**: add to `LoupePackage/Package.swift`, not the Xcode project.

**Build configuration**: `Config/` (Shared, Debug, Release, Tests). `DEVELOPMENT_TEAM` belongs in untracked `Config/Local.xcconfig`.

**App Sandbox**: disabled in `Config/Loupe.entitlements` so AX inspection of other apps works. Not Mac App Store–eligible.

## Roadmap

Follow `TODO.md`. Default to the lowest open **`order:`** in the P0 band. Advisor → implement → reviewer (Opus 5, else Auto). Check boxes in the same change. Do not start P2 while P0 is open unless asked. Insert items with `--next-id` / `--next-order --after`; never renumber ids.

## Platform

- macOS 14.0+ (Sonoma)
- Swift 6.1
- Swift Testing for unit tests
- XCUITest for UI tests (`LOUPE_UITEST=1` seeds Copy; asserts identifier + badge on the pasteboard)
