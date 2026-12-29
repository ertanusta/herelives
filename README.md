<p align="center"><img src="assets/icon.png" width="128" alt="Here Lives icon"></p>

<h1 align="center">Here Lives</h1>

<p align="center">Finds the git projects you abandoned and draws their graveyard. Some of them come back.</p>

<p align="center"><img src="assets/graveyard.png" width="520" alt="A moonlit graveyard. Each stone carries a project's name, years, number of commits and last commit message"></p>

The last words on each stone are the project's real last commit message. Nothing is made up.

- **Every project you own.** It looks for git repositories on your Mac and, through your own `gh` login, on GitHub.
- **Dead** means no commit for a year.
- **HERE LI<ins>V</ins>ES.** When a newer project carries an old one's name, such as lantern and lantern-app, the stone is corrected by hand.
- **Safe to share.** The picture hides the names and last words of private projects until you choose to show them.
- **Only reads.** It never changes, moves or deletes a project, and sends nothing anywhere except your own requests to GitHub.

*The projects in the picture are invented.*

## The app

Scroll through your graveyard, oldest graves on the left. Click a stone to see it closely, show the project in Finder or open it on GitHub. **Share Picture** shows exactly what you are about to share.

Projects are found anywhere in your home folder except Desktop, Documents, Downloads and a few system folders. Use **Folders → Add Folder** for those and for other disks.

## The terminal tool

It comes with the app: choose **Here Lives → Install Terminal Command**.

```
$ herelives
old-shop    2019 – 2020   210 commits   "."
recipe-box  2020 – 2021     7 commits   "almost done, just the login page left"
lantern     2018 – 2019    35 commits   "it works on my machine"
            here lives: lantern-app, 2026

3 graves. Picture saved: ~/herelives.png (1 private name hidden)
```

| Command | Result |
|---|---|
| `herelives ~/code` | Look only in this folder, and on GitHub |
| `herelives --only lantern` | A picture of this one stone |
| `herelives --after 6m` | Dead after 6 months instead of a year |
| `herelives --reveal old-shop` | Show this private project in the picture; `owner/old-shop` if two share the name |
| `herelives --out FILE` | Save the picture somewhere else |
| `herelives --no-github` | Do not contact GitHub |

## Build

You need macOS 13 or later and the Xcode Command Line Tools.

```sh
scripts/test.sh    # run the tests
scripts/build.sh   # build the app and the DMG in dist/
scripts/icon.sh    # redraw the icon
```

To publish a version, raise `version` in `Sources/CLI/main.swift`, commit, and run `scripts/release.sh "What changed"`. It tags the commit and uploads the DMG.

## License

[MIT](LICENSE)
