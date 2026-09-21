# Loupe

**Target elements, not screenshots.**

Loupe is a macOS accessibility inspector that generates AI-agent-ready output. I built this for myself to speed up Mac app development with Claude Code. Hopefully you find it useful too.

https://smughead.github.io/Loupe/

## What it does

- Inspect any UI element in any Mac app via the Accessibility API
- Annotate what you want changed
- Copy structured, agent-readable markdown (roles, hierarchy, search patterns)
- Paste into Claude Code, Cursor, Codex — they know which element to change

An annotated window screenshot is included on Copy when Screen Recording is granted ([TODO-001](TODO.md)). The point of Loupe is still **which element**, not a raw screenshot dump.

## How it works

Loupe is a **floating toolbar** (bottom-right) plus a menu bar item — not a document window. Grant Accessibility on first launch.

**Hover** — Point at any element in the selected app and see accessibility info in real time.

**Annotate** — Click an element, describe the change you want in plain English.

**Copy** — Copy structured output with element roles, hierarchy paths, and search patterns.

**Build** — Paste into your AI assistant. It knows which element to target.

## Install

**Download the latest release:**

[Download Loupe](https://github.com/smughead/Loupe/releases/latest) (.dmg)

**Or build from source:**

```bash
git clone https://github.com/smughead/Loupe.git
cd Loupe
open Loupe.xcworkspace
```

Build and run with Xcode (Cmd+R). Use the workspace, not `Loupe.xcodeproj`.

Reprint the last Copy payload without the clipboard:

```bash
swift run --package-path LoupePackage loupe copy
swift run --package-path LoupePackage loupe copy --json
```

## Requirements

- macOS 14.0+ (Sonoma)
- Accessibility permissions — Loupe prompts on first launch
- Screen Recording — prompted on Copy so an annotated window screenshot can be attached

## Roadmap

See [`TODO.md`](TODO.md) (`order:` is the sort key; ids never change). Open-ended product questions use the **Locked decisions** section there (no document window / toolbar Notes list; no marquee; throttle AX, no Instruments). Agent instructions: [`AGENTS.md`](AGENTS.md). Product work uses the **loupe-advisor** and **loupe-reviewer** subagents (Opus 5, Auto fallback).

```bash
python3 scripts/todo-status.py
python3 scripts/todo-status.py --next-id
python3 scripts/todo-status.py --next-order --after TODO-001
```

## Inspired by

[agentation.dev](https://agentation.dev) — same concept for the web. Loupe does it for macOS.

## License

MIT — do what you want with it. See [LICENSE](LICENSE).
