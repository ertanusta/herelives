//! Dates as seconds since 1970, in UTC.
use std::time::{SystemTime, UNIX_EPOCH};

const DAY: i64 = 86_400;

pub fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64)
}

/// Year, month and day. From Howard Hinnant's "chrono-compatible low-level date algorithms".
fn civil(time: i64) -> (i64, i64, i64) {
    let z = time.div_euclid(DAY) + 719_468;
    let (era, doe) = (z.div_euclid(146_097), z.rem_euclid(146_097));
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    (yoe + era * 400 + i64::from(month <= 2), month, doy - (153 * mp + 2) / 5 + 1)
}

fn days(year: i64, month: i64, day: i64) -> i64 {
    let y = year - i64::from(month <= 2);
    let (era, yoe) = (y.div_euclid(400), y.rem_euclid(400));
    let doy = (153 * (month + if month > 2 { -3 } else { 9 }) + 2) / 5 + day - 1;
    era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
}

pub fn year(time: i64) -> i64 {
    civil(time).0
}

/// "2019-05-04T10:00:00Z", or with an offset such as "+03:00".
pub fn parse(text: &str) -> Option<i64> {
    let number = |from: usize, to: usize| text.get(from..to)?.parse::<i64>().ok();
    let local = days(number(0, 4)?, number(5, 7)?, number(8, 10)?) * DAY + number(11, 13)? * 3600 + number(14, 16)? * 60 + number(17, 19)?;
    let offset = match text.get(19..20)? {
        "Z" => 0,
        sign => (number(20, 22)? * 3600 + number(23, 25)? * 60) * if sign == "-" { -1 } else { 1 },
    };
    Some(local - offset)
}

/// How long without a commit counts as dead: "90d", "3w", "6m" or "2y".
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum DeadAfter {
    Days(i64),
    Months(i64),
}

impl DeadAfter {
    pub fn parse(text: &str) -> Option<Self> {
        let unit = text.chars().last()?;
        let digits = &text[..text.len() - unit.len_utf8()];
        let count: i64 = digits.parse().ok().filter(|n| (1..=10_000).contains(n) && digits.bytes().all(|b| b.is_ascii_digit()))?;
        match unit {
            'd' => Some(Self::Days(count)),
            'w' => Some(Self::Days(count * 7)),
            'm' => Some(Self::Months(count)),
            'y' => Some(Self::Months(count * 12)),
            _ => None,
        }
    }

    pub fn before(self, now: i64) -> i64 {
        match self {
            Self::Days(n) => now - n * DAY,
            Self::Months(n) => {
                let (y, m, d) = civil(now);
                let total = y * 12 + m - 1 - n;
                let (y, m) = (total.div_euclid(12), total.rem_euclid(12) + 1);
                let next = if m == 12 { days(y + 1, 1, 1) } else { days(y, m + 1, 1) };
                (days(y, m, 1) + d - 1).min(next - 1) * DAY + now.rem_euclid(DAY)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_and_writes_dates() {
        assert_eq!(parse("2019-01-02T00:00:00Z"), Some(1_546_387_200));
        assert_eq!(parse("2019-01-02T03:00:00+03:00"), Some(1_546_387_200));
        assert_eq!(parse("2019"), None);
        assert_eq!(parse(""), None);
        assert_eq!(civil(1_582_934_400), (2020, 2, 29));
        assert_eq!((year(0), year(-1), year(1_546_300_799), year(1_546_300_800)), (1970, 1969, 2018, 2019));
    }

    #[test]
    fn reads_durations() {
        let now = parse("2026-12-31T10:00:00Z").unwrap();
        let before = |text| DeadAfter::parse(text).unwrap().before(now);
        assert_eq!(before("1y"), parse("2025-12-31T10:00:00Z").unwrap());
        assert_eq!(before("10m"), parse("2026-02-28T10:00:00Z").unwrap());
        assert_eq!(before("3w"), before("21d"));
        for bad in ["", "m", "0m", "-1y", "+1y", "6", "6x", "99999999999999999999y", "1.5y", "1ş"] {
            assert_eq!(DeadAfter::parse(bad), None, "{bad}");
        }
    }
}
