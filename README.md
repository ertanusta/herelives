# herelives

Finds the git projects you abandoned and draws their graveyard in your terminal. Some of them come back. For macOS and Linux.

<img src="assets/graveyard.png" width="672" alt="Gravestones drawn in a terminal. Each carries a project's name, years, number of commits and last commit message">

The last words on each stone are the project's real last commit message. Nothing is made up. (The projects in this picture are.)

- **Every project you own.** It looks for git repositories in your home folder and, through your own [`gh`](https://cli.github.com) login, on GitHub.
- **Dead** means no commit for a year.
- **HERE LI<ins>V</ins>ES.** When a newer project carries an old one's name, such as lantern and lantern-app, the stone is corrected by hand.
- **Only reads.** It never changes, moves or deletes a project, and sends nothing anywhere except your own requests to GitHub.

## Use

| Command | Result |
|---|---|
| `herelives` | Your graveyard |
| `herelives ~/code /mnt/work` | Look only in these folders, and on GitHub |
| `herelives --after 6m` | Dead after 6 months instead of a year |
| `herelives --safe` | Hide the names and last words of private projects, for a screenshot you want to share |
| `herelives --list` | One line for each grave, also when the output goes to a file or another program |
| `herelives --no-github` | Do not contact GitHub |

A project counts as private unless GitHub says it is public. On a Mac, Desktop, Documents, Downloads and a few system folders are skipped, because macOS would ask for permission; name them to look there.

## Install

You need `git`. Download the file for your computer; it needs nothing else:

```sh
# macos-arm64 (Apple silicon), macos-x86_64 (Intel), linux-x86_64 or linux-arm64
curl -fL https://github.com/ertanusta/herelives/releases/latest/download/herelives-macos-arm64.tar.gz | tar -xz herelives
sudo mkdir -p /usr/local/bin && sudo mv herelives /usr/local/bin/
```

Or with [Rust](https://rustup.rs):

```sh
cargo install --git https://github.com/ertanusta/herelives
```

## Build

```sh
cargo test         # run the tests
scripts/build.sh   # on a Mac: build for macOS and Linux, Intel and ARM, into dist/
```

## License

[MIT](LICENSE)
