use crate::time::DeadAfter;
use std::{ffi::OsString, fs, path::PathBuf};

const HELP: &str = "\
herelives finds your abandoned git projects and draws their graveyard.

Usage: herelives [folder]... [options]

  folder            look only in these folders, and on GitHub
  --after TIME      how long without a commit is dead: 90d, 6m, 2y (default 1y)
  --safe            hide private projects, for a screenshot you want to share
  --list            one line for each grave
  --no-github       do not contact GitHub
  --help, --version
";

#[derive(Debug, PartialEq)]
pub struct Options {
    pub folders: Vec<PathBuf>,
    pub after: DeadAfter,
    pub safe: bool,
    pub list: bool,
    pub github: bool,
}

#[derive(Debug, PartialEq)]
pub enum Command {
    Say(String),
    Run(Options),
}

pub fn parse(arguments: impl IntoIterator<Item = OsString>) -> Result<Command, String> {
    let mut options = Options { folders: Vec::new(), after: DeadAfter::Months(12), safe: false, list: false, github: true };
    let mut arguments = arguments.into_iter();
    while let Some(argument) = arguments.next() {
        match argument.to_string_lossy().as_ref() {
            "--help" | "-h" => return Ok(Command::Say(HELP.into())),
            "--version" | "-V" => return Ok(Command::Say(concat!(env!("CARGO_PKG_VERSION"), "\n").into())),
            "--safe" => options.safe = true,
            "--list" => options.list = true,
            "--no-github" => options.github = false,
            "--after" => {
                let text = arguments.next().ok_or("--after needs a value.")?;
                let text = text.to_string_lossy();
                options.after = DeadAfter::parse(&text).ok_or_else(|| format!("\"{text}\" is not a time. Try 90d, 6m or 2y."))?;
            }
            option if option.starts_with('-') => return Err(format!("Unknown option {option}. See herelives --help.")),
            folder => match fs::canonicalize(&argument) {
                Ok(path) if path.is_dir() => options.folders.push(path),
                _ => return Err(format!("There is no folder at {folder}.")),
            },
        }
    }
    Ok(Command::Run(options))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(arguments: &[&str]) -> Result<Command, String> {
        parse(arguments.iter().map(OsString::from))
    }

    #[test]
    fn reads_options() {
        let Ok(Command::Run(o)) = read(&["/", "--after", "6m", "/usr", "--safe", "--no-github"]) else { panic!() };
        assert_eq!(o, Options { folders: vec!["/".into(), "/usr".into()], after: DeadAfter::Months(6), safe: true, list: false, github: false });
        let Ok(Command::Run(o)) = read(&[]) else { panic!() };
        assert!(o.github && !o.safe && o.folders.is_empty());
    }

    #[test]
    fn explains_mistakes() {
        for (arguments, answer) in [(&["--after"][..], "--after needs a value."), (&["--after", "soon"], "\"soon\" is not a time. Try 90d, 6m or 2y."),
                                    (&["--reveal"], "Unknown option --reveal. See herelives --help."), (&["/missing"], "There is no folder at /missing.")] {
            assert_eq!(read(arguments), Err(answer.into()));
        }
        assert!(matches!(read(&["--help"]), Ok(Command::Say(text)) if text.contains("--safe")));
    }
}
