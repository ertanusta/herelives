//! Reads the user's own repositories through their `gh` login.
use crate::{project::{Project, remote_key}, time, tool};
use serde_json::{Value, json};
use std::{collections::{HashMap, HashSet}, path::Path, sync::{Mutex, atomic::{AtomicUsize, Ordering}}, thread};

struct Me { id: String, login: String, number: i64 }
struct Entry { project: Project, id: String, head: String }
struct Page { me: Me, entries: Vec<Entry>, next: Option<String> }
#[derive(Debug, PartialEq)]
struct Details { is_mine: bool, words: String, first: Option<i64> }

/// First one light list, then the histories in small groups at the same time: GitHub takes long to search a history.
/// None when GitHub does not answer in full.
pub fn projects(gh: &Path, emails: &HashSet<String>) -> Option<Vec<Project>> {
    let ask = |query: &str, after: Option<&str>| -> Option<Value> {
        let mut arguments = vec!["api".to_string(), "graphql".into(), "--hostname".into(), "github.com".into(), "-f".into(), format!("query={query}")];
        if let Some(after) = after {
            arguments.extend(["-f".into(), format!("after={after}")]);
        }
        serde_json::from_slice(&tool::run(gh, arguments, 30)?).ok()
    };
    let query = "query($after:String){viewer{id login databaseId repositories(first:100,after:$after,ownerAffiliations:OWNER){pageInfo{hasNextPage endCursor}
        nodes{id name nameWithOwner isPrivate isFork createdAt defaultBranchRef{target{...on Commit{oid history(first:1){totalCount nodes{committedDate}}}}}}}}}";
    let mut page = read_page(&ask(query, None)?)?;
    let mut entries = page.entries;
    while let Some(next) = page.next {
        page = read_page(&ask(query, Some(&next))?)?;
        entries.append(&mut page.entries);
    }

    let wanted: Vec<usize> = (0..entries.len()).filter(|i| !entries[*i].project.is_fork).collect();
    let groups: Vec<&[usize]> = wanted.chunks(5).collect();
    let (next, details, failed) = (AtomicUsize::new(0), Mutex::new(HashMap::new()), AtomicUsize::new(0));
    thread::scope(|scope| {
        for _ in 0..groups.len().min(8) {
            scope.spawn(|| {
                while let Some(group) = groups.get(next.fetch_add(1, Ordering::Relaxed)) {
                    let parts: Vec<String> = group.iter().map(|i| detail_query(*i, &entries[*i], &page.me, emails)).collect();
                    match ask(&format!("{{{}}}", parts.join(" ")), None).as_ref().and_then(read_details) {
                        Some(found) => details.lock().unwrap().extend(found),
                        None => drop(failed.fetch_add(1, Ordering::Relaxed)),
                    }
                }
            });
        }
    });
    // Without its details a project would silently count as someone else's.
    if failed.into_inner() > 0 {
        return None;
    }
    let mut details = details.into_inner().unwrap();
    Some(entries.into_iter().enumerate().map(|(i, entry)| complete(entry.project, details.remove(&i))).collect())
}

fn detail_query(index: usize, entry: &Entry, me: &Me, emails: &HashSet<String>) -> String {
    // GitHub does not connect every email to the account, so it is asked for these too.
    let mut addresses: Vec<String> = emails.iter().cloned().collect();
    addresses.extend([format!("{}+{}@users.noreply.github.com", me.number, me.login), format!("{}@users.noreply.github.com", me.login)]);
    addresses.sort();
    // An author filter takes either the account or the emails.
    let history = |author: String| format!("history(first:20,author:{{{author}}}){{nodes{{message committedDate parents{{totalCount}}}}}}");
    // The oldest commit is at the end of the history.
    let first = if entry.project.commits < 2 { String::new() } else { format!(",after:\"{} {}\"", entry.head, entry.project.commits - 2) };
    format!("r{index}:node(id:{}){{...on Repository{{defaultBranchRef{{target{{...on Commit{{mine:{} mail:{} first:history(first:1{first}){{nodes{{authoredDate}}}}}}}}}}}}}}",
            json!(entry.id), history(format!("id:{}", json!(me.id))), history(format!("emails:{}", json!(addresses))))
}

fn complete(mut project: Project, details: Option<Details>) -> Project {
    if let Some(details) = details {
        project.is_mine = details.is_mine;
        project.last_words = details.words.clone();
        project.github_words = Some(details.words);
        project.born = details.first.map_or(project.born, |first| first.min(project.last_commit));
    }
    project
}

fn date(value: &Value) -> Option<i64> {
    time::parse(value.as_str()?)
}

fn read_page(answer: &Value) -> Option<Page> {
    let viewer = &answer["data"]["viewer"];
    let text = |value: &Value| value.as_str().map(String::from);
    let list = &viewer["repositories"];
    let mut entries = Vec::new();
    for node in list["nodes"].as_array()? {
        let target = &node["defaultBranchRef"]["target"];
        // An empty repository has no branch.
        let (Some(head), Some(last), Some(commits)) = (text(&target["oid"]), date(&target["history"]["nodes"][0]["committedDate"]), target["history"]["totalCount"].as_u64()) else { continue };
        let project = Project {
            name: text(&node["name"])?,
            remote: remote_key(&format!("https://github.com/{}", node["nameWithOwner"].as_str()?)),
            is_public: !node["isPrivate"].as_bool()?,
            is_fork: node["isFork"].as_bool()?,
            // Stands in until the first commit is known.
            born: date(&node["createdAt"])?.min(last),
            last_commit: last,
            commits,
            github_words: Some(String::new()),
            ..Default::default()
        };
        entries.push(Entry { project, id: text(&node["id"])?, head });
    }
    let next = list["pageInfo"]["hasNextPage"].as_bool()?.then(|| text(&list["pageInfo"]["endCursor"])).flatten();
    Some(Page { me: Me { id: text(&viewer["id"])?, login: text(&viewer["login"])?, number: viewer["databaseId"].as_i64()? }, entries, next })
}

fn read_details(answer: &Value) -> Option<HashMap<usize, Details>> {
    let mut result = HashMap::new();
    for (key, node) in answer["data"].as_object()? {
        let target = &node["defaultBranchRef"]["target"];
        let (Some(mine), Some(mail)) = (target["mine"]["nodes"].as_array(), target["mail"]["nodes"].as_array()) else { continue };
        // Both lists come newest first; a stable sort puts them together.
        let mut commits: Vec<&Value> = mine.iter().chain(mail).collect();
        commits.sort_by_key(|c| std::cmp::Reverse(date(&c["committedDate"])));
        let words = commits.iter().find(|c| c["parents"]["totalCount"].as_u64() < Some(2)).or(commits.first());
        let text = words.and_then(|c| c["message"].as_str()?.lines().next()).unwrap_or_default().to_string();
        result.insert(key.strip_prefix('r')?.parse().ok()?, Details { is_mine: words.is_some(), words: text, first: date(&target["first"]["nodes"][0]["authoredDate"]) });
    }
    Some(result)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn page() -> Page {
        read_page(&json!({"data":{"viewer":{"id":"U1","login":"ada","databaseId":7,"repositories":{"pageInfo":{"hasNextPage":false,"endCursor":"x"},"nodes":[
            {"id":"R1","nameWithOwner":"Ada/Lantern","name":"Lantern","isPrivate":false,"isFork":false,"createdAt":"2019-01-02T00:00:00Z","defaultBranchRef":{"target":{
                "oid":"abc","history":{"totalCount":35,"nodes":[{"committedDate":"2019-05-04T10:00:00Z"}]}}}},
            {"id":"R2","nameWithOwner":"ada/quiet","name":"quiet","isPrivate":true,"isFork":true,"createdAt":"2020-01-02T00:00:00Z","defaultBranchRef":{"target":{
                "oid":"def","history":{"totalCount":1,"nodes":[{"committedDate":"2020-01-01T00:00:00Z"}]}}}},
            {"id":"R3","nameWithOwner":"ada/empty","name":"empty","isPrivate":true,"isFork":false,"createdAt":"2020-01-02T00:00:00Z","defaultBranchRef":null}
        ]}}}})).unwrap()
    }

    #[test]
    fn reads_the_list() {
        let page = page();
        assert_eq!(page.entries.iter().map(|e| e.id.as_str()).collect::<Vec<_>>(), ["R1", "R2"]);
        assert_eq!((page.me.id.as_str(), page.me.login.as_str(), page.me.number, page.next), ("U1", "ada", 7, None));
        let (p, fork) = (&page.entries[0].project, &page.entries[1].project);
        assert!(p.is_public && !p.is_mine && !fork.is_public && fork.is_fork);
        assert_eq!((p.commits, p.born, p.remote.as_deref()), (35, 1_546_387_200, Some("github.com/ada/lantern")));
        assert_eq!(fork.born, fork.last_commit);
    }

    #[test]
    fn adds_the_details() {
        let commit = |message: &str, date: &str, parents: u64| json!({"message":message,"committedDate":date,"parents":{"totalCount":parents}});
        let mut found = read_details(&json!({"data":{
            "r0":{"defaultBranchRef":{"target":{
                "mine":{"nodes":[commit("Merge x", "2019-05-04T10:00:00Z", 2), commit("older", "2019-02-01T00:00:00Z", 1)]},
                "mail":{"nodes":[commit("son hali\n\nmore", "2019-05-03T10:00:00Z", 1)]},
                "first":{"nodes":[{"authoredDate":"2018-12-25T00:00:00Z"}]}}}},
            "r4":{"defaultBranchRef":{"target":{"mine":{"nodes":[]},"mail":{"nodes":[]},"first":{"nodes":[]}}}},
            "r5":null}})).unwrap();
        assert_eq!(found.len(), 2);
        assert_eq!(found[&4], Details { is_mine: false, words: String::new(), first: None });
        let p = complete(page().entries.remove(0).project, found.remove(&0));
        assert_eq!((p.is_mine, p.last_words.as_str(), p.github_words.as_deref(), p.born), (true, "son hali", Some("son hali"), 1_545_696_000));
    }

    #[test]
    fn asks_for_the_oldest_commit() {
        let page = page();
        let long = detail_query(0, &page.entries[0], &page.me, &HashSet::from(["a@b.c".into()]));
        for part in [r#"after:"abc 33""#, r#"id:"U1""#, r#""7+ada@users.noreply.github.com""#, r#""a@b.c""#] {
            assert!(long.contains(part), "{part}");
        }
        assert!(detail_query(1, &page.entries[1], &page.me, &HashSet::new()).contains("first:history(first:1){"));
        assert_eq!(long.matches('{').count(), long.matches('}').count());
    }

    #[test]
    fn refuses_other_answers() {
        for bad in [json!({"message":"Bad credentials"}), json!({}), json!({"data":null})] {
            assert!(read_page(&bad).is_none() && read_details(&bad).is_none());
        }
    }
}
