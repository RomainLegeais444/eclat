<p align="center">
  <img src="docs/icone.png" width="128" alt="Éclat icon">
</p>

<h1 align="center">Éclat</h1>

<p align="center">
  Clean, sort and protect your Mac. Free, open source, with an AI assistant that runs on your machine.
</p>

<p align="center">
  <img src="docs/demo-eclat.gif" width="800" alt="Éclat demo">
</p>

<p align="center"><a href="docs/demo-eclat.mp4">Product video (22 s, MP4)</a> · <a href="README.fr.md">Version française</a></p>

> The app interface is in French for now.

## Why

Mac cleaners are often paid, sold by subscription, and sometimes delete more than you would like. Éclat does the same groundwork with no account and no subscription. It shows you everything it found, then waits for your decision. The AI assistant uses Apple's on-device model, which runs on your Mac: no file, no path, no data is sent online.

## Features

| Screen | What it does |
|---|---|
| **Dashboard** | One-click full scan: space, security, large files, startup items. AI diagnosis ranked by gain. |
| **AI assistant** | Answers questions about your Mac from the scan results. A ✨ button on every file explains what it is and whether it can go. |
| **Cleanup** | App and browser caches, logs, Xcode, npm, Homebrew, pip, Yarn, Gradle and Cargo caches, installers, iPhone backups, Mail attachments, Trash. |
| **Large files** | The heaviest files in your home folder, with an adjustable threshold. |
| **Space explorer** | Folder-by-folder drill-down, sorted by size. |
| **Duplicates** | Identical files compared by SHA-256 fingerprint. One copy is always kept. |
| **Dev projects** | `node_modules`, `.build`, `target`, `Pods` and Python environments of projects untouched for 30 days. |
| **Applications** | Uninstall with every leftover in the Library, and find leftovers of apps already deleted. |
| **Startup** | Agents and services launched automatically, with their publisher checked by code signature. |
| **Security** | FileVault, firewall, Gatekeeper, SIP, screen lock, automatic login, guest account, open sharing services, updates, XProtect, signature of installed apps. Score out of 100 and a link to the right setting. |
| **Monitor** | Live CPU, memory, disk, battery and the hungriest processes. Also in the menu bar. |
| **Maintenance** | DNS cache, inactive memory, Spotlight index, "Open With" menu, Finder previews, Finder and Dock restart. |
| **Log** | Every deletion recorded with its date, path and size. |

## Éclat's safety rules

1. Nothing is deleted without a visible list and your confirmation.
2. Only what regenerates (caches, logs, build products) is deleted for good. Everything else goes to the Trash, so it can be recovered.
3. Risky categories (installers, iPhone backups, Trash, orphan leftovers) are never ticked by default.
4. A single guard refuses any deletion outside your home folder, too close to its root, or outside an app in `/Applications`.
5. No `sudo`: administrator tasks go through the macOS password prompt.
6. The AI advises, it never deletes anything.

## Requirements

1. macOS 26 or later, Mac with Apple silicon.
2. Apple Intelligence turned on for the AI assistant. Everything else works without it.
3. Full Disk Access recommended (System Settings, Privacy & Security). Without it, the Trash, Safari, Mail and iPhone backups stay hidden. The app tells you and opens the right setting.

## Install

### Download

Get `Eclat.app.zip` from the [Releases](../../releases) page, unzip it and drag `Eclat.app` to Applications.

The app is not notarized by Apple, so macOS blocks it on first launch. To allow it, right-click the app and choose "Open", or run:

```bash
xattr -dr com.apple.quarantine /Applications/Eclat.app
```

### Build from source

You need Xcode 26 or its command line tools.

```bash
git clone https://github.com/RomainLegeais444/eclat.git
cd eclat
./build.sh
open Eclat.app
```

Tests:

```bash
swift test
```

## Code layout

| File | Role |
|---|---|
| `Core.swift` | System commands, size measurement, log, deletion guard |
| `CleanEngine.swift`, `Scanners.swift` | Cleanup, large files, explorer, duplicates, dev projects |
| `AppsEngine.swift`, `SecurityEngine.swift`, `SystemStats.swift` | Applications, security and startup, monitor |
| `AIService.swift` | On-device AI assistant (FoundationModels framework) |
| `ViewModels.swift` and the `*Views.swift` files | SwiftUI interface |

No external dependency: Apple frameworks only.

## Contributing

Bug reports and ideas are welcome in Issues. One rule for any contribution: every deletion goes through `Remover.remove`, never through a direct call.

## Disclaimer

Éclat is provided as is, without warranty (see the licence). Keep a Time Machine backup up to date, as with any cleaning tool. Éclat is an independent project, not affiliated with MacPaw or CleanMyMac.

## Licence

[MIT](LICENSE), © 2026 Liberum Studio.
