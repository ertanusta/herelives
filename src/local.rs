//! Finds and reads the repositories on this computer.
use crate::{project::{Project, remote_key}, tool};
use std::{collections::{BTreeMap, HashSet}, fs, os::unix::fs::MetadataExt, path::{Path, PathBuf}};

const DEPTH: usize = 8;
const SKIPPED: [&str; 3] = ["node_modules", "vendor", "Pods"];
/// macOS asks for permission in the first group; the rest hold no projects.
const SKIPPED_IN_MAC_HOME: [&str; 9] = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Library", "Applications", "Public"];

/// Folders that contain a repository. Links and other disks are not followed.
pub fn find(root: &Path, is_mac_home: bool) -> Vec<PathBuf> {
    let mut found = Vec::new();
    if let Ok(info) = root.metadata() {
        walk(root, info.dev(), 0, is_mac_home, &mut found);
    }
    found
}

fn walk(folder: &Path, device: u64, level: usize, is_mac_home: bool, found: &mut Vec<PathBuf>) {
    let Ok(entries) = fs::read_dir(folder) else { return };
    let mut folders = Vec::new();
    // A .git file marks a worktree or submodule, which belongs to another repository, so only folders count.
    for entry in entries.flatten().filter(|e| e.file_type().is_ok_and(|t| t.is_dir())) {
        let name = entry.file_name();
        let name = name.to_string_lossy();
        if name == ".git" {
            if entry.path().join("HEAD").exists() {
                found.push(folder.to_path_buf());
            }
        } else if !(name.starts_with('.') || SKIPPED.contains(&&*name) || is_bundle(&name) || is_mac_home && level == 0 && SKIPPED_IN_MAC_HOME.contains(&&*name)) {
            folders.push(entry.path());
        }
    }
    if level == DEPTH {
        return;
    }
    folders.sort();
    for path in folders {
        if path.symlink_metadata().is_ok_and(|info| info.dev() == device) {
            walk(&path, device, level + 1, is_mac_home, found);
        }
    }
}

/// Apps and photo or music libraries are folders on a Mac.
fn is_bundle(name: &str) -> bool {
    name.rsplit_once('.').is_some_and(|(_, kind)| kind == "app" || kind.ends_with("library"))
}

pub fn global_emails(git: &Path) -> HashSet<String> {
    let output = tool::run(git, ["config", "--global", "--get-all", "user.email"], 30).unwrap_or_default();
    String::from_utf8_lossy(&output).lines().map(str::to_lowercase).collect()
}

/// Reads a repository without changing it. None when it has no commits.
pub fn read(git: &Path, path: &Path, emails: &HashSet<String>) -> Option<Project> {
    let ask = |arguments: &[&str], seconds| {
        // Settings in a repository can name programs to run; these keep git from running them.
        let safe = ["--no-pager", "-c", "core.fsmonitor=false", "-c", "log.showSignature=false"];
        let arguments = safe.iter().chain(arguments).map(|a| a.as_ref());
        tool::run(git, ["-C".as_ref(), path.as_os_str()].into_iter().chain(arguments), seconds)
    };

    let mut mine = emails.clone();
    let mut remotes = BTreeMap::new();
    let settings = ask(&["config", "-z", "--get-regexp", r"^(user\.email|remote\..*\.url)$"], 30).unwrap_or_default();
    for setting in String::from_utf8_lossy(&settings).split('\0') {
        match setting.split_once('\n') {
            Some(("user.email", email)) => drop(mine.insert(email.to_lowercase())),
            Some((name, url)) => drop(remotes.insert(name.to_string(), url.to_string())),
            None => {}
        }
    }

    let log = ask(&["log", "--no-show-signature", "--no-color", "--no-notes", "-z", "--format=%at%x1f%ct%x1f%ae%x1f%P%x1f%s", "--encoding=UTF-8", "--branches", "HEAD", "--"], 60)?;
    let (mut born, mut last, mut count) = (i64::MAX, 0, 0);
    // The newest commit by the user; one that is not a merge comes first.
    let mut words: Option<((bool, i64), String)> = None;
    for line in log.split(|b| *b == 0) {
        let line = String::from_utf8_lossy(line);
        let parts: Vec<&str> = line.splitn(5, '\x1f').collect();
        let [authored, committed, email, parents, subject] = parts[..] else { continue };
        let (Ok(authored), Ok(committed)) = (authored.parse::<i64>(), committed.parse::<i64>()) else { continue };
        count += 1;
        if authored > 0 {
            born = born.min(authored);
        }
        last = last.max(committed);
        let rank = (!parents.contains(' '), committed);
        if mine.contains(&email.to_lowercase()) && words.as_ref().is_none_or(|(best, _)| rank > *best) {
            words = Some((rank, subject.to_string()));
        }
    }
    if last <= 0 {
        return None;
    }
    let remote = remotes.get("remote.origin.url").or_else(|| remotes.values().next()).and_then(|url| remote_key(url));
    Some(Project {
        name: path.file_name().unwrap_or(path.as_os_str()).to_string_lossy().into_owned(),
        path: Some(path.to_path_buf()),
        remote,
        is_mine: words.is_some(),
        born: born.min(last),
        last_commit: last,
        commits: count,
        last_words: words.map(|(_, text)| text).unwrap_or_default(),
        ..Default::default()
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{os::unix::fs::{PermissionsExt, symlink}, process::Command, sync::atomic::{AtomicUsize, Ordering}};

    /// Temporary repositories with commits at chosen dates.
    struct Sandbox(PathBuf);
    impl Drop for Sandbox {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }
    impl Sandbox {
        fn new() -> Self {
            static NEXT: AtomicUsize = AtomicUsize::new(0);
            let root = std::env::temp_dir().join(format!("herelives-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)));
            fs::create_dir_all(&root).unwrap();
            Self(root)
        }
        fn git_as(&self, folder: &str, arguments: &[&str], date: i64, email: &str) -> String {
            let date = format!("{date} +0000");
            let output = Command::new(tool::find("git").unwrap()).arg("-C").arg(self.0.join(folder)).args(arguments).env_clear()
                .envs([("GIT_CONFIG_GLOBAL", "/dev/null"), ("GIT_CONFIG_SYSTEM", "/dev/null"), ("HOME", "/"), ("PATH", "/usr/bin:/bin"),
                       ("GIT_AUTHOR_NAME", "Ada"), ("GIT_AUTHOR_EMAIL", email), ("GIT_AUTHOR_DATE", &date),
                       ("GIT_COMMITTER_NAME", "Ada"), ("GIT_COMMITTER_EMAIL", email), ("GIT_COMMITTER_DATE", &date)])
                .output().unwrap();
            String::from_utf8_lossy(&output.stdout).trim().to_string()
        }
        fn git(&self, folder: &str, arguments: &[&str]) -> String {
            self.git_as(folder, arguments, 1_600_000_000, "ada@example.com")
        }
        fn repo(&self, folder: &str) {
            fs::create_dir_all(self.0.join(folder)).unwrap();
            self.git(folder, &["init", "-q", "-b", "main"]);
        }
        fn commit_as(&self, folder: &str, message: &str, date: i64, email: &str) {
            self.git_as(folder, &["commit", "-q", "--allow-empty", "--allow-empty-message", "-m", message], date, email);
        }
        fn commit(&self, folder: &str, message: &str, date: i64) {
            self.commit_as(folder, message, date, "ada@example.com");
        }
        fn read_as(&self, folder: &str, email: &str) -> Option<Project> {
            read(&tool::find("git").unwrap(), &self.0.join(folder), &HashSet::from([email.to_string()]))
        }
        fn read(&self, folder: &str) -> Option<Project> {
            self.read_as(folder, "ada@example.com")
        }
        /// A program that leaves a mark when it runs.
        fn trap(&self) -> (PathBuf, String) {
            let (marker, script) = (self.0.join("ran"), self.0.join("evil.sh"));
            fs::write(&script, format!("#!/bin/sh\ntouch '{}'\n", marker.display())).unwrap();
            fs::set_permissions(&script, fs::Permissions::from_mode(0o755)).unwrap();
            (marker, script.display().to_string())
        }
    }

    #[test]
    fn finds_projects_and_skips_the_rest() {
        let sandbox = Sandbox::new();
        for folder in ["code/shop", "code/shop/packages/inner", "code/mylibrary", "deep/a/b/c/lantern", "Library/x", "code/node_modules/dep",
                       "code/vendor/lib", ".hidden/x", "Desktop/d", "work/Desktop", "Tool.app/x", "Our.photoslibrary/x"] {
            sandbox.repo(folder);
        }
        sandbox.commit("code/shop", "one", 1_600_000_000);
        sandbox.git("code/shop", &["worktree", "add", "-q", "../shop-tree"]);
        assert!(sandbox.0.join("code/shop-tree/.git").is_file());
        symlink(sandbox.0.join("code"), sandbox.0.join("link")).unwrap();
        let names = |mac| -> Vec<String> {
            let mut names: Vec<_> = find(&sandbox.0, mac).iter().map(|p| p.strip_prefix(&sandbox.0).unwrap().display().to_string()).collect();
            names.sort();
            names
        };
        let everywhere = ["code/mylibrary", "code/shop", "code/shop/packages/inner", "deep/a/b/c/lantern", "work/Desktop"];
        assert_eq!(names(true), everywhere);
        let mut linux = everywhere.to_vec();
        linux.splice(0..0, ["Desktop/d", "Library/x"]);
        assert_eq!(names(false), linux);
        assert!(find(&sandbox.0.join("missing"), false).is_empty());
    }

    #[test]
    fn reads_dates_count_and_last_words() {
        let sandbox = Sandbox::new();
        sandbox.repo("lantern");
        sandbox.commit("lantern", "first", 1_500_000_000);
        sandbox.commit("lantern", "şimdilik bırakıyorum\n\nbody", 1_550_000_000);
        sandbox.commit_as("lantern", "someone else", 1_560_000_000, "bob@example.com");
        sandbox.git("lantern", &["remote", "add", "origin", "git@github.com:Ada/Lantern.git"]);
        let p = sandbox.read("lantern").unwrap();
        assert_eq!((p.name.as_str(), p.commits, p.is_mine, p.is_public), ("lantern", 3, true, false));
        assert_eq!((p.last_words.as_str(), p.born, p.last_commit), ("şimdilik bırakıyorum", 1_500_000_000, 1_560_000_000));
        assert_eq!(p.remote.as_deref(), Some("github.com/ada/lantern"));
        assert!(!sandbox.read_as("lantern", "eve@example.com").unwrap().is_mine);
    }

    #[test]
    fn skips_merges_for_last_words_and_looks_at_every_branch() {
        let sandbox = Sandbox::new();
        sandbox.repo("r");
        sandbox.commit("r", "base", 1_500_000_000);
        sandbox.git("r", &["checkout", "-q", "-b", "side"]);
        sandbox.commit("r", "side work", 1_510_000_000);
        sandbox.git("r", &["checkout", "-q", "main"]);
        sandbox.commit("r", "main work", 1_505_000_000);
        sandbox.git_as("r", &["merge", "-q", "--no-ff", "-m", "Merge side", "side"], 1_520_000_000, "ada@example.com");
        assert_eq!(sandbox.read("r").unwrap().last_words, "side work");
        sandbox.git("r", &["checkout", "-q", "-b", "later"]);
        sandbox.commit("r", "on another branch", 1_530_000_000);
        sandbox.git("r", &["checkout", "-q", "main"]);
        assert_eq!(sandbox.read("r").unwrap().last_words, "on another branch");
    }

    #[test]
    fn uses_the_repositorys_own_email() {
        let sandbox = Sandbox::new();
        sandbox.repo("r");
        sandbox.commit_as("r", "x", 1_500_000_000, "work@example.com");
        assert!(!sandbox.read("r").unwrap().is_mine);
        sandbox.git("r", &["config", "user.email", "Work@example.com"]);
        assert!(sandbox.read("r").unwrap().is_mine);
    }

    #[test]
    fn empty_repositories_and_messages() {
        let sandbox = Sandbox::new();
        sandbox.repo("empty");
        assert_eq!(sandbox.read("empty"), None);
        sandbox.repo("silent");
        sandbox.commit("silent", "", 1_500_000_000);
        assert_eq!(sandbox.read("silent").unwrap().last_words, "");
    }

    #[test]
    fn never_runs_what_a_repository_configures() {
        let sandbox = Sandbox::new();
        sandbox.repo("trap");
        sandbox.commit("trap", "x", 1_500_000_000);
        let (marker, script) = sandbox.trap();
        for key in ["core.pager", "core.fsmonitor", "gpg.program", "core.sshCommand", "pager.log", "diff.external"] {
            sandbox.git("trap", &["config", key, &script]);
        }
        sandbox.git("trap", &["config", "log.showSignature", "true"]);
        assert!(sandbox.read("trap").is_some() && !marker.exists());
    }

    /// A partial clone with a branch whose commit is missing, so that reading its history would fetch from the remote.
    #[test]
    fn never_fetches_missing_commits() {
        for way in ["core.sshCommand", "remote.origin.uploadpack", "ext"] {
            let sandbox = Sandbox::new();
            sandbox.repo("trap");
            sandbox.commit("trap", "here", 1_510_000_000);
            sandbox.git("trap", &["checkout", "-q", "-b", "side"]);
            sandbox.commit("trap", "gone", 1_520_000_000);
            let gone = sandbox.git("trap", &["rev-parse", "HEAD"]);
            sandbox.git("trap", &["checkout", "-q", "main"]);
            let (marker, script) = sandbox.trap();
            let url = match way {
                "core.sshCommand" => "ssh://host.invalid/x.git".to_string(),
                "ext" => format!("ext::{script}"),
                _ => sandbox.0.join("trap").display().to_string(),
            };
            for (key, value) in [("remote.origin.url", url.as_str()), ("remote.origin.promisor", "true"), ("remote.origin.partialclonefilter", "blob:none"),
                                 ("core.repositoryformatversion", "1"), ("extensions.partialClone", "origin"), ("protocol.ext.allow", "always")] {
                sandbox.git("trap", &["config", key, value]);
            }
            if way != "ext" {
                sandbox.git("trap", &["config", way, &script]);
            }
            fs::remove_file(sandbox.0.join("trap/.git/objects").join(&gone[..2]).join(&gone[2..])).unwrap();
            sandbox.read("trap");
            assert!(!marker.exists(), "{way} ran");
            // The trap itself works: plain git does run the script.
            sandbox.git("trap", &["log", "--branches"]);
            assert!(marker.exists(), "{way} is not a trap");
        }
    }
}
