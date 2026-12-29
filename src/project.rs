use crate::time::DeadAfter;
use std::{collections::HashMap, path::PathBuf};

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Project {
    pub name: String,
    pub path: Option<PathBuf>,
    /// "github.com/owner/name", from `remote_key`.
    pub remote: Option<String>,
    /// True only when GitHub says so.
    pub is_public: bool,
    pub is_fork: bool,
    /// Has at least one commit by the user.
    pub is_mine: bool,
    pub born: i64,
    pub last_commit: i64,
    pub commits: u64,
    /// First line of the user's last commit that is not a merge, as written.
    pub last_words: String,
    /// The last words on GitHub, or None when the project is not known to be there.
    pub github_words: Option<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Grave {
    pub project: Project,
    pub returned_as: Option<Project>,
}

/// One form for the SSH and HTTPS addresses of a repository, or None for a folder on disk.
pub fn remote_key(address: &str) -> Option<String> {
    let address = address.trim();
    let (host, path) = match address.split_once("://") {
        Some(("file", _)) => return None,
        Some((_, rest)) => rest.split_once('/')?,
        None => address.split_once(':').filter(|(host, _)| !host.contains('/'))?,
    };
    let host = host.rsplit('@').next()?.split(':').next()?;
    let path = path.trim_matches('/');
    let path = path.strip_suffix(".git").unwrap_or(path);
    (!host.is_empty() && !path.is_empty()).then(|| format!("{host}/{path}").to_lowercase())
}

/// The user's dead projects, oldest death first.
pub fn graves(projects: &[Project], now: i64, dead_after: DeadAfter) -> Vec<Grave> {
    let limit = dead_after.before(now);
    let (mut living, mut dead): (Vec<_>, Vec<_>) = projects.iter().filter(|p| p.is_mine && !p.is_fork).partition(|p| p.last_commit >= limit);
    living.sort_by_key(|p| p.born);
    dead.sort_by(|a, b| (a.last_commit, &a.name).cmp(&(b.last_commit, &b.name)));
    let successor = |dead: &Project| living.iter().find(|p| returned(p, dead)).map(|p| (*p).clone());
    dead.into_iter().map(|p| Grave { project: p.clone(), returned_as: successor(p) }).collect()
}

/// A newer project carries the old one's whole name.
fn returned(living: &Project, dead: &Project) -> bool {
    let (old, new) = (words(&dead.name), words(&living.name));
    dead.name.chars().count() >= 4 && living.born > dead.last_commit && !old.is_empty() && new.windows(old.len()).any(|w| w == old)
}

/// "RecipeBox", "recipe-box" and "recipe_box" are the same two words.
fn words(name: &str) -> Vec<String> {
    let mut spaced = String::new();
    let mut previous = ' ';
    for c in name.chars() {
        if c.is_uppercase() && previous.is_lowercase() {
            spaced.push(' ');
        }
        spaced.push(if c.is_alphanumeric() { c } else { ' ' });
        previous = c;
    }
    spaced.to_lowercase().split_whitespace().map(String::from).collect()
}

/// Joins copies of one project: several clones, and the one on GitHub.
pub fn merge(projects: Vec<Project>) -> Vec<Project> {
    let mut result: Vec<Project> = Vec::new();
    let mut places: HashMap<String, usize> = HashMap::new();
    for project in projects {
        match project.remote.as_ref().and_then(|r| places.get(r)) {
            Some(&place) => result[place] = join(result[place].clone(), project),
            None => {
                if let Some(remote) = &project.remote {
                    places.insert(remote.clone(), result.len());
                }
                result.push(project);
            }
        }
    }
    result
}

fn join(a: Project, b: Project) -> Project {
    // The copy on GitHub names the project, also after it has been joined with a clone.
    let hub = [&a, &b].into_iter().find(|p| p.github_words.is_some()).cloned();
    let (mut one, other) = if a.last_commit >= b.last_commit { (a, b) } else { (b, a) };
    if let Some(hub) = hub {
        one.name = hub.name;
        one.github_words = hub.github_words;
    }
    one.path = one.path.or(other.path);
    one.is_public |= other.is_public;
    one.is_fork |= other.is_fork;
    one.is_mine |= other.is_mine;
    one.born = one.born.min(other.born);
    one.commits = one.commits.max(other.commits);
    if one.last_words.is_empty() {
        one.last_words = other.last_words;
    }
    one
}

/// What to say when nothing is dead.
pub fn no_graves(projects: &[Project]) -> String {
    match projects.iter().filter(|p| p.is_mine && !p.is_fork).count() {
        0 => "No projects found.".into(),
        1 => "No graves. Your only project is alive.".into(),
        n => format!("No graves. All {n} of your projects are alive."),
    }
}

/// What a stone may say. Anything to be hidden is already gone here, so drawing cannot leak it.
#[derive(Debug, PartialEq)]
pub struct Epitaph {
    /// None when hidden.
    pub name: Option<String>,
    pub words: Option<String>,
    pub born: i64,
    pub died: i64,
    pub commits: u64,
    pub returned_as: Option<String>,
    /// Set for every project that came back, also when its new name is hidden.
    pub returned_on: Option<i64>,
}

impl Epitaph {
    /// `safe` leaves out everything that GitHub does not already show to everyone.
    pub fn new(grave: &Grave, safe: bool) -> Self {
        let (project, living) = (&grave.project, grave.returned_as.as_ref());
        let is_shown = !safe || project.is_public;
        // A clone can hold words that were never pushed.
        let words = if safe { project.github_words.as_ref().filter(|_| is_shown) } else { Some(&project.last_words) };
        Self {
            name: is_shown.then(|| clean(&project.name).unwrap_or("?".into())),
            words: words.and_then(|w| clean(w)),
            born: project.born.min(project.last_commit),
            died: project.last_commit,
            commits: project.commits,
            // The new name contains the old one, so it would give away a hidden project.
            returned_as: living.filter(|l| is_shown && (!safe || l.is_public)).and_then(|l| clean(&l.name)),
            returned_on: living.map(|l| l.born),
        }
    }
}

/// Drops characters that would control the terminal or turn the text around; keeps the rest as written.
fn clean(text: &str) -> Option<String> {
    let kept: String = text.chars().filter(|c| !c.is_control() && !matches!(c, '\u{200E}' | '\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}')).collect();
    let kept = kept.trim();
    (!kept.is_empty()).then(|| kept.to_string())
}

#[cfg(test)]
pub mod tests {
    use super::*;

    pub const NOW: i64 = 1_798_000_000; // December 2026
    const YEAR: f64 = 365.25 * 86_400.0;
    const REMOTE: &str = "github.com/ada/lantern";

    pub fn project(name: &str, born: f64, last: f64) -> Project {
        let ago = |years: f64| NOW - (years * YEAR) as i64;
        Project { name: name.into(), is_mine: true, born: ago(born), last_commit: ago(last), commits: 10, last_words: "done".into(), ..Default::default() }
    }
    fn hub(last: f64, words: &str) -> Project {
        Project { last_words: words.into(), github_words: Some(words.into()), is_public: true, remote: Some(REMOTE.into()), ..project("lantern", 5.0, last) }
    }
    fn clone(last: f64, words: &str, path: &str) -> Project {
        Project { last_words: words.into(), remote: Some(REMOTE.into()), path: Some(path.into()), ..project("folder", 4.0, last) }
    }
    fn dead(projects: &[Project]) -> Vec<Grave> {
        graves(projects, NOW, DeadAfter::Months(12))
    }
    fn names(graves: &[Grave]) -> Vec<&str> {
        graves.iter().map(|g| g.project.name.as_str()).collect()
    }

    #[test]
    fn dead_after_a_year_oldest_first() {
        assert_eq!(names(&dead(&[project("a", 5.0, 1.01), project("b", 5.0, 0.98), project("c", 5.0, 4.0)])), ["c", "a"]);
    }

    #[test]
    fn leaves_out_forks_and_other_peoples_projects() {
        let (a, b) = (Project { is_mine: false, ..project("a", 5.0, 3.0) }, Project { is_fork: true, ..project("b", 5.0, 3.0) });
        assert!(dead(&[a.clone(), b.clone()]).is_empty());
        assert_eq!(no_graves(&[a, b]), "No projects found.");
    }

    #[test]
    fn returns_under_a_longer_name() {
        let back = |old: &str, new: &str, born| dead(&[project(old, 5.0, 3.0), project(new, born, 0.0)])[0].returned_as.is_some();
        assert!(back("lantern", "lantern-app", 0.5) && back("lantern", "Lantern", 0.5));
        assert!(back("RecipeBox", "recipe-box-ios", 0.5) && back("Recipe_Box", "my-recipe-box2-recipe-box", 0.5));
        assert!(!back("lantern", "lanterns", 0.5) && !back("lantern", "lantern-app", 4.0) && !back("web", "web-app", 0.5));
        let theirs = Project { is_mine: false, ..project("lantern-app", 0.5, 0.0) };
        assert_eq!(dead(&[project("lantern", 5.0, 3.0), theirs])[0].returned_as, None);
    }

    #[test]
    fn remote_addresses_meet_in_one_form() {
        for address in ["git@github.com:ada/lantern.git", "https://github.com/ada/lantern", "https://user:token@GitHub.com/Ada/lantern.git/",
                        "ssh://git@github.com:22/ada/lantern.git", "git://github.com/ada/lantern"] {
            assert_eq!(remote_key(address).as_deref(), Some(REMOTE), "{address}");
        }
        for folder in ["/backup/lantern.git", "../lantern", "", "file:///x/y", "./a:b"] {
            assert_eq!(remote_key(folder), None, "{folder}");
        }
    }

    #[test]
    fn newer_copy_wins_and_github_decides_what_is_public() {
        let local = Project { commits: 40, ..clone(1.5, "newer", "/x") };
        for order in [vec![local.clone(), hub(3.0, "older")], vec![hub(3.0, "older"), local.clone()]] {
            let merged = merge(order);
            let one = &merged[0];
            assert_eq!((merged.len(), one.name.as_str(), one.last_words.as_str(), one.commits, one.is_public), (1, "lantern", "newer", 40, true));
            assert_eq!((one.born, one.last_commit, one.path.is_some()), (hub(3.0, "").born, local.last_commit, true));
        }
        assert!(merge(vec![clone(3.0, "", "/x"), Project { is_fork: true, ..hub(3.0, "") }])[0].is_fork);
        assert_eq!(merge(vec![project("a", 2.0, 1.0), project("a", 2.0, 1.0)]).len(), 2);
    }

    #[test]
    fn unpushed_words_are_not_safe() {
        let copies = [hub(3.0, "published"), clone(1.5, "secret", "/x"), clone(1.2, "another secret", "/y")];
        for order in [[0, 1, 2], [1, 0, 2], [2, 1, 0], [1, 2, 0]] {
            let grave = Grave { project: merge(order.map(|i| copies[i].clone()).to_vec()).remove(0), returned_as: None };
            assert_eq!(Epitaph::new(&grave, true).words.as_deref(), Some("published"));
            assert_eq!(Epitaph::new(&grave, false).words.as_deref(), Some("another secret"));
        }
        let grave = Grave { project: merge(vec![hub(1.5, ""), clone(3.0, "secret", "/x")]).remove(0), returned_as: None };
        assert_eq!(Epitaph::new(&grave, true).words, None);
    }

    #[test]
    fn safe_hides_everything_telling_about_a_private_project() {
        let private = Project { last_words: "password".into(), github_words: Some("password".into()), ..project("secret", 5.0, 3.0) };
        let public = Project { is_public: true, ..project("secret-app", 0.5, 0.0) };
        let grave = Grave { project: private.clone(), returned_as: Some(public.clone()) };
        let safe = Epitaph::new(&grave, true);
        assert!(safe.name.is_none() && safe.returned_on.is_some() && safe.commits == 10);
        assert!(!format!("{safe:?}").contains("secret") && !format!("{safe:?}").contains("password"));
        let all = Epitaph::new(&grave, false);
        assert_eq!((all.name.as_deref(), all.words.as_deref(), all.returned_as.as_deref()), (Some("secret"), Some("password"), Some("secret-app")));
        // A public stone does not name its private successor.
        let safe = Epitaph::new(&Grave { project: public, returned_as: Some(private) }, true);
        assert!(safe.name.is_some() && safe.returned_as.is_none() && safe.returned_on.is_some());
    }

    #[test]
    fn cleans_only_control_characters() {
        assert_eq!(clean("a\u{1b}[31mb\u{202e}\u{9b}").as_deref(), Some("a[31mb"));
        assert_eq!(clean("giriş şimdilik İĞÜ").as_deref(), Some("giriş şimdilik İĞÜ"));
        assert_eq!((clean(".").as_deref(), clean("  ")), (Some("."), None));
    }
}
