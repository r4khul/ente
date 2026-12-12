use std::str::FromStr;

use chrono::{
    DateTime, Datelike, Local, NaiveDate, NaiveDateTime, NaiveTime, Offset, TimeDelta, TimeZone,
};
use ente_photos::calendar::{CalendarDate, CalendarFilter};

const HINT: &str = "use YYYY-MM-DD, YYYY-MM-DDTHH:MM or RFC3339 with a timezone";

pub fn parse_date(input: &str) -> Result<i64, String> {
    parse_date_in(input, &Local)
}

fn parse_date_in(input: &str, zone: &impl TimeZone) -> Result<i64, String> {
    if let Ok(instant) = DateTime::parse_from_rfc3339(input) {
        return Ok(instant.timestamp_micros());
    }
    let time = parse_local(input).ok_or(HINT)?;
    let instant = zone.from_local_datetime(&time).earliest().map_or_else(
        || {
            let offset_before_skip = zone
                .offset_from_utc_datetime(&(time - TimeDelta::days(1)))
                .fix();
            (time - offset_before_skip).and_utc()
        },
        |instant| instant.to_utc(),
    );
    Ok(instant.timestamp_micros())
}

pub fn parse_photo_time(input: &str) -> Result<i64, String> {
    parse_photo_time_in(input, &Local)
}

fn parse_photo_time_in(input: &str, zone: &impl TimeZone) -> Result<i64, String> {
    let time = match DateTime::parse_from_rfc3339(input) {
        Ok(instant) => instant.with_timezone(zone).naive_local(),
        Err(_) => parse_local(input).ok_or(HINT)?,
    };
    Ok(time.and_utc().timestamp_micros())
}

pub fn parse_calendar(input: &str) -> Result<CalendarFilter, String> {
    const FORMAT: &str = "use MM, MM-DD, YYYY, YYYY-MM or YYYY-MM-DD";

    fn number<T: FromStr>(part: &str, width: usize) -> Result<T, &'static str> {
        if part.len() != width || !part.bytes().all(|b| b.is_ascii_digit()) {
            return Err(FORMAT);
        }
        part.parse().map_err(|_| FORMAT)
    }

    let mut parts = input.split('-').peekable();
    let year = parts.next_if(|part| part.len() == 4);
    let date = CalendarDate {
        year: year.map(|s| number(s, 4)).transpose()?,
        month: parts.next().map(|s| number(s, 2)).transpose()?,
        day: parts.next().map(|s| number(s, 2)).transpose()?,
    };
    if parts.next().is_some() {
        return Err(FORMAT.into());
    }
    CalendarFilter::from_query(date, Local::now().year() as u16).ok_or_else(|| {
        "use a year from 1970 through next year, or a valid month or day from 1900 through 2100"
            .into()
    })
}

fn parse_local(input: &str) -> Option<NaiveDateTime> {
    if input.len() == 10
        && let Ok(date) = NaiveDate::parse_from_str(input, "%Y-%m-%d")
    {
        return Some(date.and_time(NaiveTime::MIN));
    }
    ["%Y-%m-%dT%H:%M:%S%.f", "%Y-%m-%dT%H:%M"]
        .iter()
        .find_map(|format| NaiveDateTime::parse_from_str(input, format).ok())
}

#[cfg(test)]
mod tests {
    use chrono::{FixedOffset, Utc};

    use super::{parse_date_in, parse_photo_time_in};

    #[test]
    fn dates_use_local_time_or_explicit_offsets() {
        let kolkata = FixedOffset::east_opt(19_800).unwrap();
        for input in [
            "2030-01-01T00:00:00Z",
            "2030-01-01T05:30:00+05:30",
            "2030-01-01T05:30:00",
            "2030-01-01T05:30",
        ] {
            assert_eq!(parse_date_in(input, &kolkata).unwrap(), 1893456000000000);
        }
        assert_eq!(parse_date_in("2030-01-01", &Utc).unwrap(), 1893456000000000);
        assert_eq!(
            parse_date_in("2030-01-01", &kolkata).unwrap(),
            1893456000000000 - 19_800_000_000
        );
        for input in ["2030-02-30", "2030-01-01 18:00:00", "2030-01-01T25:00"] {
            assert!(parse_date_in(input, &Utc).is_err(), "{input}");
        }
        for input in [
            "2030-01-01",
            "2030-01-01T00:00",
            "2030-01-01T00:00:00",
            "2029-12-31T18:30:00Z",
        ] {
            assert_eq!(
                parse_photo_time_in(input, &kolkata).unwrap(),
                1893456000000000
            );
        }
    }
}
