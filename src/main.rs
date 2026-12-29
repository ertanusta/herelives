mod draw;
mod github;
mod local;
mod options;
mod project;
mod time;
mod tool;

use options::{Command, Options};
use project::{Epitaph, Project};
use std::{
    collections::HashSet,
    env,
    io::{IsTerminal, Write, stderr, stdout},
    path::{Path, PathBuf},
    process::ExitCode,
    sync::{Mutex, atomic::{AtomicBool, AtomicUsize, Ordering}},
    thread,
    time::Duration,
};

enum GitHub { NotAsked, Included, NoTool, NoAnswer }

fn main() -> ExitCode {
    let options = match options::parse(env::args_os().skip(1)) {
        Ok(Command::Say(text)) => return say(&text),
        Ok(Command::Run(options)) => options,
        Err(mistake) => {
            eprintln!("{mistake}");
            return ExitCode::from(2);
        }
    };
    let Some(git) = tool::find("git") else {
        eprintln!("git is missing. {}", if cfg!(target_os = "macos") { "Install it with: xcode-select --install" } else { "Install it with your package manager." });
        return ExitCode::FAILURE;
    };

    let (projects, github) = walking(|| scan(&git, &options));
    match github {
        GitHub::NoTool => eprintln!("Only projects on this computer: to include GitHub, install gh (https://cli.github.com) and run gh auth login."),
        GitHub::NoAnswer => eprintln!("Only projects on this computer: GitHub did not answer. Check gh auth status."),
        GitHub::NotAsked | GitHub::Included => {}
    }

    let graves = project::graves(&projects, time::now(), options.after);
    if graves.is_empty() {
        return say(&format!("{}\n", project::no_graves(&projects)));
    }
    let epitaphs: Vec<Epitaph> = graves.iter().map(|g| Epitaph::new(g, options.safe)).collect();
    let is_terminal = stdout().is_terminal();
    if options.list || !is_terminal || !has_colors() {
        return say(&draw::list(&epitaphs, if is_terminal { columns() } else { usize::MAX }));
    }
    say(&draw::graveyard(&epitaphs, columns()))
}

/// Unlike print!, stays quiet when the reader closes early, as in `herelives | head`.
fn say(text: &str) -> ExitCode {
    let _ = stdout().write_all(text.as_bytes());
    ExitCode::SUCCESS
}

fn has_colors() -> bool {
    env::var_os("NO_COLOR").is_none_or(|v| v.is_empty()) && env::var_os("TERM").is_some_and(|t| t != "dumb")
}

fn columns() -> usize {
    terminal_size::terminal_size().map_or(80, |(width, _)| usize::from(width.0).max(1))
}

/// Shows someone walking with a lantern while the work is being done.
fn walking<T>(work: impl FnOnce() -> T) -> T {
    if !stderr().is_terminal() || !has_colors() {
        return work();
    }
    let done = AtomicBool::new(false);
    thread::scope(|scope| {
        let walker = scope.spawn(|| {
            for frame in 0.. {
                if done.load(Ordering::Relaxed) {
                    break;
                }
                let _ = write!(stderr(), "{}", draw::walk(frame, columns()));
                thread::park_timeout(Duration::from_millis(90));
            }
            let _ = write!(stderr(), "\r\x1b[K");
        });
        let result = work();
        done.store(true, Ordering::Relaxed);
        walker.thread().unpark();
        result
    })
}

fn scan(git: &Path, options: &Options) -> (Vec<Project>, GitHub) {
    let emails = local::global_emails(git);
    thread::scope(|scope| {
        let hub = scope.spawn(|| {
            if !options.github {
                return (Vec::new(), GitHub::NotAsked);
            }
            let Some(gh) = tool::find("gh") else { return (Vec::new(), GitHub::NoTool) };
            github::projects(&gh, &emails).map_or((Vec::new(), GitHub::NoAnswer), |projects| (projects, GitHub::Included))
        });
        let mut projects = read_local(git, &options.folders, &emails);
        let (more, github) = hub.join().unwrap_or((Vec::new(), GitHub::NoAnswer));
        projects.extend(more);
        (project::merge(projects), github)
    })
}

/// Looks in the named folders, or in the home folder.
fn read_local(git: &Path, folders: &[PathBuf], emails: &HashSet<String>) -> Vec<Project> {
    let home = env::home_dir().filter(|h| h.is_absolute());
    let roots = if folders.is_empty() { home.clone().into_iter().collect() } else { folders.to_vec() };
    let mut paths: Vec<PathBuf> = roots.iter().flat_map(|root| local::find(root, cfg!(target_os = "macos") && home.as_ref() == Some(root))).collect();
    paths.sort();
    paths.dedup();
    let (next, found) = (AtomicUsize::new(0), Mutex::new(Vec::new()));
    thread::scope(|scope| {
        for _ in 0..thread::available_parallelism().map_or(4, |n| n.get()).min(8) {
            scope.spawn(|| {
                while let Some(path) = paths.get(next.fetch_add(1, Ordering::Relaxed)) {
                    if let Some(project) = local::read(git, path, emails) {
                        found.lock().unwrap().push(project);
                    }
                }
            });
        }
    });
    let mut found = found.into_inner().unwrap();
    found.sort_by(|a, b| a.path.cmp(&b.path));
    found
}
