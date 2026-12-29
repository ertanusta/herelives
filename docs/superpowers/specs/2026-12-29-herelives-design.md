# herelives design

Approved 2026-12-29.

## Intent

A terminal tool and a Mac app that find your abandoned git projects and draw them as a graveyard you want to share. The name turns "here lies" into "here lives": some projects come back.

The joke has to come from real data. The last words on a stone are the project's real last commit message, never invented.

## Goals

- From nothing to a picture with one command, or by opening the app.
- Private repositories count too, without any data going to a server of ours.
- A picture good enough to post, readable on a phone.
- Safe to post without checking it first.

## Not goals

- No website, no account, no background process, no menu bar icon, no notifications.
- No AI-written epitaphs and no made-up causes of death.
- It never moves, archives, deletes or changes a project.
- Projects without git are left out.

## What you see

In the terminal, everything, with real names:

    old-shop      2019 – 2020   210 commits   "."
    recipe-box    2025 – 2025     7 commits   "almost done, just the login page left"
    lantern       2019 – 2019    35 commits   "it works on my machine"
                  here lives: lantern-app, 2026

    18 graves. Picture saved: ~/herelives.png (11 private names hidden)

In the picture: a night scene with one stone for each project. A stone shows the name, the years, the number of commits and the last words. A returned project's stone has light behind it, and "HERE LIES" is corrected to "HERE LIVES" by hand.

## The Mac app

One window: the same night scene, wide enough to scroll through, oldest graves on the left.

- It scans when it opens. Stones rise as projects are found.
- Clicking a stone brings it forward with its full details and buttons to show it in Finder or open it on GitHub.
- Real names are visible in the window. "Share Picture" shows exactly what will be shared first, with private names hidden and a switch on each stone to reveal it.
- "Add Folder…" covers projects in places the scan skips. The app remembers these folders; the terminal tool uses them too.
- Without `gh`, a quiet line explains how to add GitHub projects.

## Commands

| Command | Result |
|---|---|
| `herelives` | Scan home and GitHub, list, save the picture |
| `herelives ~/code` | Scan only this folder, and GitHub |
| `herelives --only lantern` | A picture of one large stone |
| `herelives --after 6m` | Dead after 6 months instead of 1 year |
| `herelives --reveal old-shop` | Show this private project's name and last words in the picture |
| `herelives --no-github` | Do not contact GitHub |

## Rules

- **Finding projects:** any folder containing `.git`. A scan of home skips `Library`, `node_modules`, `vendor`, hidden folders, and Desktop, Documents and Downloads, because macOS asks for permission there. Naming a folder scans it wherever it is.
- **GitHub:** through the user's own `gh` login. Without `gh`, it says so in one line and shows local projects only.
- **Same project in both places:** matched by remote address, shown once, with the newer last commit.
- **Yours:** at least one commit by you, matched by your git emails or GitHub account. Forks are left out.
- **Dead:** no commit for 1 year.
- **Last words:** the first line of your last commit that is not a merge, exactly as written. "." stays ".".
- **Returned:** a living project of yours was started after the death, and its name contains the dead project's name as a whole word: lantern, then lantern-app. Names shorter than 4 letters do not count.
- **Private by default:** in the picture, a private project, or a local one not known to be public, shows "Unnamed", its years and its number of commits. Its last words are hidden too, because a commit message can give away as much as a name. A returned project's new name follows the same rule, and also stays hidden when the dead project is hidden, because it contains the old name. A public project's stone shows only a message that is on GitHub, never one from an unpushed commit.
- **Crowded graveyards:** the picture holds 20 stones: returned projects first, then public ones, then those with the most commits. The rest are counted on the gate: "and 6 more".

## Approaches considered

- **Terminal tool and Mac app on one core (chosen):** the terminal tool is quick to try and share; the app is where walking through the graveyard is fun. More work than either alone, but scanning, rules and drawing are written once.
- **Terminal tool only:** the least work, but the scene is only ever a still picture.
- **Website:** easiest to spread, but public projects only, and `github-graveyard` already does this.

## How it is made

- Swift, no dependencies, macOS 13 or later, built with `swiftc` like Mooring. No Linux version.
- Three parts: the core (scan, GitHub, rules), the scene (draws stones with Core Graphics, for both the PNG and the window) and the two front ends.
- The terminal tool is inside the app. The Homebrew cask installs both; people who download the DMG can link the command from the app's menu.
- Order: core and terminal tool, then the picture, then the app. The first release has all three.
- English interface, MIT license, GitHub Releases and a Homebrew tap.

## Left to the builder

Fonts, exact colors, stone shapes, internal structure. The picture's look is shown to the user before release.
