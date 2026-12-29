//! Draws the graveyard with 256 colors and block characters, or lists it as plain text.
use crate::{project::Epitaph, time::year};
use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

const NARROWEST: usize = 25;
const WIDEST: usize = 30;
const GOLD: u8 = 222;

/// The same seed always gives the same scene.
struct Dice(u64);
impl Dice {
    fn roll(&mut self, sides: usize) -> usize {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        ((z ^ (z >> 31)) % sides as u64) as usize
    }
}

fn paint(style: &str, text: &str) -> String {
    format!("\x1b[{style}m{text}\x1b[0m")
}

fn cut(text: &str, width: usize) -> String {
    if text.width() <= width {
        return text.into();
    }
    let mut used = 1;
    let kept: String = text.chars().take_while(|c| { used += c.width().unwrap_or(0); used <= width }).collect();
    format!("{}…", kept.trim_end())
}

/// Breaks at spaces, or where the text holds a zero-width space, and inside a piece only when it does not fit a line.
fn wrap(text: &str, width: usize, lines: usize) -> Vec<String> {
    let mut result = vec![String::new()];
    for piece in text.split_inclusive([' ', '\u{200B}']) {
        let visible = piece.trim_end_matches([' ', '\u{200B}']);
        if !result.last().unwrap().is_empty() && result.last().unwrap().width() + visible.width() > width {
            result.push(String::new());
        }
        for c in piece.chars().filter(|c| *c != '\u{200B}') {
            if c != ' ' && result.last().unwrap().width() + c.width().unwrap_or(0) > width {
                result.push(String::new());
            }
            result.last_mut().unwrap().push(c);
        }
    }
    for line in &mut result {
        line.truncate(line.trim_end().len());
    }
    if result.len() > lines {
        let rest = result.split_off(lines - 1).join(" ");
        result.push(cut(&format!("{rest} "), width.min(rest.width())));
        // Shorter than the line, but more text follows.
        if !result[lines - 1].ends_with('…') {
            let last = cut(&result[lines - 1], width - 1);
            result[lines - 1] = format!("{}…", last.trim_end_matches('…'));
        }
    }
    result
}

/// Lets long names break after a separator or before a capital.
fn breakable(name: &str) -> String {
    let (mut result, mut previous) = (String::new(), ' ');
    for c in name.chars() {
        if c.is_uppercase() && previous.is_lowercase() {
            result.push('\u{200B}');
        }
        result.push(c);
        if "-_./".contains(c) {
            result.push('\u{200B}');
        }
        previous = c;
    }
    result
}

fn years(e: &Epitaph) -> String {
    let (born, died) = (year(e.born), year(e.died));
    if born == died { born.to_string() } else { format!("{born}–{died}") }
}

fn commits(count: u64) -> String {
    let digits = count.to_string();
    let mut text = String::new();
    for (i, c) in digits.chars().enumerate() {
        if i > 0 && (digits.len() - i).is_multiple_of(3) {
            text.push(',');
        }
        text.push(c);
    }
    format!("{text} commit{}", if count == 1 { "" } else { "s" })
}

/// A line of the stone: its text, and the style of that text.
type Line = (String, &'static str);

fn inscription(e: &Epitaph, width: usize) -> Vec<Line> {
    let mut lines: Vec<Line> = match &e.name {
        Some(name) => wrap(&breakable(name), width, 2).into_iter().map(|l| (l, "1")).collect(),
        None => vec![("Unnamed".into(), "3;38;5;240")],
    };
    let facts = format!("{} · {}", years(e), commits(e.commits));
    if facts.width() <= width {
        lines.push((facts, "38;5;237"));
    } else {
        lines.extend([(years(e), "38;5;237"), (commits(e.commits), "38;5;237")]);
    }
    if let Some(words) = &e.words {
        // Room for the closing mark.
        let mut quote = wrap(&format!("“{words}"), width - 1, 2);
        quote.last_mut().unwrap().push('”');
        lines.extend(quote.into_iter().map(|l| (l, "3")));
    }
    lines
}

/// The stone's lines, `width` columns each. `height` is the number of lines between the title and the grass.
fn stone(e: &Epitaph, width: usize, height: usize) -> Vec<String> {
    let has_returned = e.returned_on.is_some();
    let mut dice = Dice(e.died as u64);
    let (shape, color) = (dice.roll(4), if has_returned { GOLD } else { [252, 250, 248, 246][dice.roll(4)] });
    let (edge, face) = (format!("38;5;{color}"), format!("48;5;{color};38;5;234"));
    let center = |text: &str, style: &str, width: usize| {
        let left = width.saturating_sub(text.width()) / 2;
        let styled = if style.is_empty() { text.into() } else { format!("\x1b[{style}m{text}\x1b[0;{face}m") };
        paint(&face, &format!("{}{styled}{}", " ".repeat(left), " ".repeat(width.saturating_sub(left + text.width()))))
    };

    let title = |width: usize| {
        if !has_returned {
            return center("HERE LIES", "", width);
        }
        // Someone corrected the stone by hand.
        center("HERE LIVES", "", width).replace("LIVES", &format!("LI\x1b[1;38;5;160mV\x1b[0;{face}mES"))
    };
    let top = |indent: usize| format!("{0}{1}{0}", " ".repeat(indent), paint(&edge, &"▄".repeat(width - 2 * indent)));
    let mut lines = match shape {
        0 => vec![top(2), format!("{}{}{}", paint(&edge, "▟"), title(width - 2), paint(&edge, "▙"))],
        1 => vec![top(1), title(width)],
        2 => vec![top(5), format!("{0}{1}{0}", paint(&edge, "▄▄▄▄▄"), title(width - 10))],
        _ => vec![top(width / 2 - 3), format!("{}{}{}", paint(&edge, "▗▄▟"), title(width - 6), paint(&edge, "▙▄▖"))],
    };

    let mut text = inscription(e, width - 2);
    let plaque = e.returned_on.map(|born| match &e.returned_as {
        Some(name) => {
            let now = if name.width() + 14 <= width { "now " } else { "" };
            format!("{now}{}, {}", cut(name, width - 10), year(born))
        }
        None => format!("it came back, {}", year(born)),
    });
    text.resize(height - usize::from(plaque.is_some()), (String::new(), ""));
    lines.extend(text.iter().map(|(line, style)| center(line, style, width)));
    lines.extend(plaque.map(|line| center(&format!(" {line} "), "1;48;5;178;38;5;234", width)));
    let grass: String = (0..width).map(|_| ['▁', '▂', '▃', '▂', '▄', '▁'][dice.roll(6)]).collect();
    lines.push(paint(&format!("48;5;{color};38;5;65"), &grass));
    lines
}

/// The whole graveyard for a terminal this wide.
pub fn graveyard(epitaphs: &[Epitaph], width: usize) -> String {
    let columns = (width / (NARROWEST + 1)).clamp(1, epitaphs.len().max(1));
    let size = (width.saturating_sub(columns) / columns).clamp(20, WIDEST); // below 20 the title does not fit
    let across = columns * (size + 1) - 1;
    let margin = " ".repeat(width.saturating_sub(across) / 2);
    let mut out = String::from("\n");

    let title = if epitaphs.len() == 1 { "HERE LIES 1 PROJECT".into() } else { format!("HERE LIE {} PROJECTS", epitaphs.len()) };
    let mut dice = Dice(7);
    for row in 0..3 {
        // Stars keep clear of the title and the moon.
        let mut sky: Vec<String> = (0..across).map(|_| if dice.roll(16) == 0 { paint("38;5;244", ["·", ".", "*"][dice.roll(3)]) } else { " ".into() }).collect();
        if row == 1 && across > title.width() + 8 {
            sky[across - 4] = paint("1;38;5;229", "☾");
            let start = (across - title.width()) / 2;
            sky.splice(start - 2..start + title.width() + 2, [format!("  {}  ", paint("1", &title))]);
        } else if row == 1 {
            sky = vec![paint("1", &title)];
        }
        out += &format!("{margin}{}\n", sky.concat().trim_end());
    }

    for row in epitaphs.chunks(columns) {
        let height = row.iter().map(|e| inscription(e, size - 2).len() + usize::from(e.returned_on.is_some())).max().unwrap_or(0);
        let stones: Vec<Vec<String>> = row.iter().map(|e| stone(e, size, height)).collect();
        let indent = " ".repeat((columns - row.len()) * (size + 1) / 2);
        for line in 0..stones[0].len() {
            let line: Vec<&str> = stones.iter().map(|s| s[line].as_str()).collect();
            out += &format!("{margin}{indent}{}\n", line.join(" "));
        }
        out.push('\n');
    }
    out
}

/// One line for each grave.
pub fn list(epitaphs: &[Epitaph], width: usize) -> String {
    let name = |e: &Epitaph| cut(e.name.as_deref().unwrap_or("Unnamed"), 40);
    let names = epitaphs.iter().map(|e| name(e).width()).max().unwrap_or(0);
    let counts = epitaphs.iter().map(|e| commits(e.commits).len()).max().unwrap_or(0);
    let mut out = String::new();
    for e in epitaphs {
        let mut line = format!("{}{}  {:<9}  {:>counts$}", name(e), " ".repeat(names - name(e).width()), years(e), commits(e.commits));
        if let Some(words) = &e.words {
            line += &format!("  \"{words}\"");
        }
        if let Some(born) = e.returned_on {
            line += &format!("  -> {}, {}", e.returned_as.as_deref().unwrap_or("it came back"), year(born));
        }
        out += &format!("{}\n", cut(&line, width));
    }
    out
}

/// One frame of the walk among the projects: a lantern passes the stones and lights the nearest.
pub fn walk(frame: usize, width: usize) -> String {
    let text = "Walking among your projects…";
    let path = width.saturating_sub(text.width() + 4).min(40);
    let lantern = frame % path.max(1);
    let scene: String = (0..path)
        .map(|x| match (x.abs_diff(lantern), x % 4 == 2) {
            (0, _) => paint("1;38;5;221", "●"),
            (distance, true) => paint(["38;5;229", "38;5;229", "38;5;180", "38;5;137", "38;5;95"].get(distance).unwrap_or(&"38;5;240"), "∩"),
            _ => " ".into(),
        })
        .collect();
    format!("\r{} {scene}\x1b[K", cut(text, width.saturating_sub(2)))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn epitaph(name: Option<&str>, words: Option<&str>, commits: u64) -> Epitaph {
        Epitaph { name: name.map(Into::into), words: words.map(Into::into), born: 1_546_387_200, died: 1_600_000_000 + commits as i64 * 977, commits, returned_as: None, returned_on: None }
    }
    fn plain(text: &str) -> String {
        let mut parts = text.split('\x1b');
        let first = parts.next().unwrap().to_string();
        parts.fold(first, |all, part| all + part.split_once(['m', 'K']).unwrap().1)
    }
    fn all() -> Vec<Epitaph> {
        let long = "refactor(core): split the invoice pipeline into smaller steps so that we can finally test it";
        let mut all = vec![
            epitaph(Some("lantern"), Some("it works on my machine"), 35), epitaph(None, None, 1), epitaph(Some("SuperDuperEnterpriseInvoiceGeneratorFactory"), Some(long), 1_234_567),
            epitaph(Some("漢字のプロジェクト名前とても長い"), Some("最後のコミット 🚀 最後のコミット 最後のコミット"), 2), epitaph(Some("a"), Some("."), 3),
            epitaph(Some(&"x".repeat(200)), Some(&"y".repeat(200)), 4),
        ];
        for (i, name) in [Some("lantern-app-with-a-rather-long-name"), None].into_iter().enumerate() {
            all[i].returned_on = Some(1_770_000_000);
            all[i].returned_as = name.map(Into::into);
        }
        all
    }

    #[test]
    fn every_line_fits_the_terminal() {
        for width in [12, 20, 30, 52, 80, 81, 120, 200, 400] {
            for count in 1..=all().len() {
                for line in plain(&graveyard(&all()[..count], width)).lines() {
                    assert!(line.width() <= width.max(20), "{width} columns, {count} graves: {line}");
                }
            }
            assert!(plain(&walk(7, width)).trim_start().width() <= width);
        }
    }

    #[test]
    fn stones_are_straight() {
        for e in all() {
            for width in [20, 25, 30] {
                let height = inscription(&e, width - 2).len() + 1;
                for line in stone(&e, width, height) {
                    assert_eq!(plain(&line).width(), width, "{line}");
                }
            }
        }
    }

    #[test]
    fn stones_say_what_they_know() {
        let text = plain(&graveyard(&all(), 120));
        for part in ["HERE LIE 6 PROJECTS", "HERE LIES", "HERE LIVES", "“it works on my", "2019–2020 · 35 commits", "Unnamed", "it came back, 2026", "“.”"] {
            assert!(text.contains(part), "{part}");
        }
        assert!(plain(&graveyard(&all()[..1], 80)).contains("HERE LIES 1 PROJECT"));
    }

    #[test]
    fn wraps_and_cuts() {
        assert_eq!(wrap("one two three", 7, 2), ["one two", "three"]);
        assert_eq!(wrap("one two three four", 7, 2), ["one two", "three…"]);
        assert_eq!(wrap("one two abc d", 7, 1), ["one tw…"]);
        assert_eq!(wrap("abcdefghij", 4, 5), ["abcd", "efgh", "ij"]);
        assert_eq!(wrap(&breakable("swoole-websocket"), 12, 2), ["swoole-", "websocket"]);
        assert_eq!(wrap(&breakable("InvoiceGenerator"), 12, 2), ["Invoice", "Generator"]);
        assert_eq!((cut("abc", 3), cut("abcd", 3)), ("abc".into(), "ab…".into()));
    }

    #[test]
    fn lists_without_colors() {
        let text = list(&all(), 60);
        assert!(!text.contains('\x1b') && text.lines().count() == 6 && text.lines().all(|l| l.width() <= 60));
        assert!(list(&all(), 500).contains("\"it works on my machine\"  -> lantern-app-with-a-rather-long-name, 2026"));
    }
}
