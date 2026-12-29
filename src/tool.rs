//! Runs git and gh.
use std::{
    env,
    ffi::OsStr,
    io::Read,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    sync::mpsc,
    thread,
    time::Duration,
};

/// Finds a program in the absolute folders of PATH.
pub fn find(name: &str) -> Option<PathBuf> {
    let path = env::var_os("PATH").unwrap_or_default();
    let more = ["/opt/homebrew/bin", "/usr/local/bin", "/Library/Developer/CommandLineTools/usr/bin", "/Applications/Xcode.app/Contents/Developer/usr/bin"];
    let more = more.iter().map(PathBuf::from).filter(|_| cfg!(target_os = "macos"));
    env::split_paths(&path).chain(more).filter(|folder| folder.is_absolute()).map(|folder| folder.join(name)).find(|file| {
        // Without developer tools, this one opens an install window on a Mac instead of running.
        !(cfg!(target_os = "macos") && file == Path::new("/usr/bin/git")) && is_program(file)
    })
}

fn is_program(file: &Path) -> bool {
    use std::os::unix::fs::PermissionsExt;
    file.metadata().is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
}

/// Git settings from the caller, such as GIT_DIR inside a hook, would point git at another repository.
fn is_kept(variable: &OsStr) -> bool {
    !variable.as_encoded_bytes().starts_with(b"GIT_") || variable == "GIT_CONFIG_GLOBAL" || variable == "GIT_CONFIG_SYSTEM"
}

/// A repository is not trusted: reading it must not make git fetch, which runs programs the repository names.
const ENVIRONMENT: [(&str, &str); 7] = [
    ("GIT_NO_LAZY_FETCH", "1"),
    ("GIT_ALLOW_PROTOCOL", "none"), // for git older than 2.45, which does not know the line above
    ("GIT_OPTIONAL_LOCKS", "0"),
    ("GIT_TERMINAL_PROMPT", "0"),
    ("GH_PROMPT_DISABLED", "1"),
    ("GH_NO_UPDATE_NOTIFIER", "1"),
    ("NO_COLOR", "1"),
];

/// The program's output, or None if it fails or takes too long.
pub fn run<S: AsRef<OsStr>>(program: &Path, arguments: impl IntoIterator<Item = S>, seconds: u64) -> Option<Vec<u8>> {
    let mut child = Command::new(program)
        .args(arguments)
        .env_clear()
        .envs(env::vars_os().filter(|(name, _)| is_kept(name)))
        .envs(ENVIRONMENT)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let mut output = child.stdout.take()?;
    let (sender, receiver) = mpsc::channel();
    thread::spawn(move || {
        let mut data = Vec::new();
        let result = output.read_to_end(&mut data).map(|_| data);
        let _ = sender.send(result);
    });
    let data = receiver.recv_timeout(Duration::from_secs(seconds));
    if data.is_err() {
        let _ = child.kill();
    }
    let status = child.wait().ok()?;
    data.ok()?.ok().filter(|_| status.success())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn git_is_not_redirected_by_the_environment() {
        assert!(!is_kept(OsStr::new("GIT_DIR")) && !is_kept(OsStr::new("GIT_SSH_COMMAND")));
        assert!(is_kept(OsStr::new("GIT_CONFIG_GLOBAL")) && is_kept(OsStr::new("HOME")));
    }

    #[test]
    fn slow_and_failing_programs_give_nothing() {
        let sh = Path::new("/bin/sh");
        assert_eq!(run(sh, ["-c", "echo hi"], 5).as_deref(), Some(&b"hi\n"[..]));
        assert_eq!(run(sh, ["-c", "echo hi; exit 1"], 5), None);
        assert_eq!(run(sh, ["-c", "exec sleep 20"], 1), None);
        assert_eq!(run(Path::new("/missing"), ["x"], 1), None);
    }
}
