# herelives Implementation Plan

**Goal:** Build the terminal tool and Mac app in the design doc.

**Architecture:** `Sources/Core` (find repositories, read git and GitHub, decide what is dead; no AppKit), `Sources/Scene` (draws stones and the picture with Core Graphics), `Sources/CLI` and `Sources/App` (the two front ends). Built with plain `swiftc`.

**Spec:** `docs/superpowers/specs/2026-12-29-herelives-design.md`

## Review Focus

- A private name or commit message reaching the picture, directly or through a returned project's new name.
- Repository configuration running programs, or a scan changing a repository.
- The same project counted twice: cloned twice, worktrees, submodules, SSH and HTTPS addresses.
- `gh` missing, signed out, offline or slow: local projects still appear.
- Odd last words: empty, ".", very long, right-to-left, emoji.

## Tasks

- [x] 1. Core rules: `Project`, `Graveyard.graves(from:now:deadAfter:)`, `Remote.key(_:)`, `Graveyard.merge(_:)`, `Epitaph` (what the picture may show)
- [x] 2. Core reading: `RepoFinder`, `GitReader`, `GitHub`
- [x] 3. Terminal tool: options, table
- [x] 4. Scene: `StoneArt`, `Picture.png(...)`
- [x] 5. App: scrolling graveyard, stone details, share preview, folders
- [x] 6. Icon, build with DMG, release script, README
