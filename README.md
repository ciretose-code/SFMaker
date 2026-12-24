# SF Image Maker

[![Tests](https://github.com/ciretose-code/SFMaker/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/ciretose-code/SFMaker/actions/workflows/test.yml)
[![Release](https://img.shields.io/github/v/release/ciretose-code/SFMaker)](https://github.com/ciretose-code/SFMaker/releases/latest)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-blue)
[![License](https://img.shields.io/github/license/ciretose-code/SFMaker)](LICENSE)

Export any SF Symbol as a pixel-perfect image at any size.

## What it does

SF Image Maker lets you browse the full SF Symbols library, configure every visual property, and export a finished image — all without writing a line of code.

**Browse** — Search across all 4,600+ SF Symbols. The list is loaded directly from your installed SF Symbols app and stays current automatically.

**Configure** — Adjust weight (Ultra Light → Black), scale (Small / Medium / Large), and rendering mode (Monochrome, Hierarchical, Palette, Multicolor) with full color control for each layer.

**Background** — Pick any background color and opacity. Set opacity to zero for a transparent PNG.

**Export** — Choose from standard icon sizes for iOS, macOS, and watchOS, or enter a custom pixel dimension. Export as PNG, JPEG, TIFF, or PDF. Exports are pixel-exact — no Retina 2× scaling surprises. SF Symbols export to PDF as vector artwork. Emoji PDFs contain a bitmap, because Apple's emoji font is bitmap-based, so choose a large enough size.

## Requirements

- macOS 26 Tahoe or later
- [SF Symbols app](https://developer.apple.com/sf-symbols/) installed (for the full symbol list; a built-in fallback list is used if not present)

## Installation

Download the latest DMG from the [Releases](../../releases) page, open it, and drag **SF Image Maker** to your Applications folder.

## Usage

1. **Select a symbol** — browse the grid on the left or type to search (2+ characters)
2. **Configure appearance** — use the right panel to set weight, scale, rendering mode, colors, and background
3. **Set export options** — choose a size preset and format
4. **Export** — press **⌘E** or click the Export button, pick a save location, done

Use **SF Image Maker -> Check for Updates…** to compare your installed build against the latest GitHub release.

## Building from source

Requires Xcode 26+.

```bash
git clone https://github.com/ciretose-code/SFMaker.git
cd SFMaker
open SFMaker.xcodeproj
```

## Tests

```bash
xcodebuild test -project SFMaker.xcodeproj -scheme SFMaker -destination 'platform=macOS'
```

GitHub Actions runs the same tests on macOS 26 and 27 for every pull request and every push to `main`. The badge above shows the macOS 26 run.

## Releasing

Releases use the shared osxr toolkit (a Claude Code plugin), configured by `osxr.json`. In Claude Code, run `/osxr:release`, or call the toolkit's script from the project root:

```bash
release.sh          # dry run: builds and signs a DMG, publishes nothing
release.sh --apply  # notarizes, signs checksums, and publishes a GitHub release
```

Run it from a clean `main` that is in sync with GitHub. For one-time certificate, notarization, and minisign setup, run `/osxr:setup`.

## License

MIT. See [LICENSE](LICENSE).
