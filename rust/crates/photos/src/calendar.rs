use std::ops::Range;

use ente_exif::DateTime;

const DAY_MICROS: i64 = 86_400_000_000;

#[derive(Debug, Clone, Copy)]
pub struct CalendarDate {
    pub year: Option<u16>,
    pub month: Option<u8>,
    pub day: Option<u8>,
}

#[derive(Debug, Clone)]
pub struct CalendarFilter(Vec<Range<i64>>);

impl CalendarFilter {
    pub fn from_query(date: CalendarDate, current_year: u16) -> Option<Self> {
        if date.month.is_some() && date.year.is_some_and(|year| !(1900..=2100).contains(&year)) {
            return None;
        }
        let ranges = date.ranges(current_year);
        (!ranges.is_empty()).then_some(Self(ranges))
    }

    pub fn contains(&self, time: i64) -> bool {
        let index = self.0.partition_point(|range| range.end <= time);
        self.0.get(index).is_some_and(|range| range.start <= time)
    }
}

impl CalendarDate {
    pub fn ranges(self, current_year: u16) -> Vec<Range<i64>> {
        let search_years = 1970..=current_year.saturating_add(1);
        let years = match (self.year, self.month, self.day) {
            (Some(year), None, None) if search_years.contains(&year) => year..=year,
            (Some(year), Some(_), _) => year..=year,
            (None, Some(_), _) => search_years,
            _ => return Vec::new(),
        };
        years.filter_map(|year| self.range_in(year)).collect()
    }

    fn range_in(self, year: u16) -> Option<Range<i64>> {
        let month = self.month.unwrap_or(1);
        let start = midnight(year, month, self.day.unwrap_or(1))?;
        let end = match (self.month, self.day) {
            (_, Some(_)) => start + DAY_MICROS,
            (None | Some(12), None) => midnight(year + 1, 1, 1)?,
            (Some(month), None) => midnight(year, month + 1, 1)?,
        };
        Some(start..end)
    }
}

fn midnight(year: u16, month: u8, day: u8) -> Option<i64> {
    DateTime {
        year,
        month,
        day,
        hour: 0,
        minute: 0,
        second: 0,
        nanosecond: 0,
        offset_minutes: Some(0),
    }
    .unix_micros()
}

#[cfg(test)]
mod tests {
    use super::{CalendarDate, CalendarFilter, DAY_MICROS};

    #[test]
    fn recurring_dates_skip_invalid_days_and_include_next_year() {
        let leap_day = CalendarDate {
            year: None,
            month: Some(2),
            day: Some(29),
        };
        assert_eq!(
            leap_day.ranges(1975),
            [
                789 * DAY_MICROS..790 * DAY_MICROS,
                2250 * DAY_MICROS..2251 * DAY_MICROS,
            ]
        );
    }

    #[test]
    fn an_explicit_month_can_precede_the_year_search_window() {
        let mut date = CalendarDate {
            year: Some(1969),
            month: None,
            day: None,
        };
        assert!(date.ranges(2024).is_empty());
        date.month = Some(12);
        assert_eq!(date.ranges(2024).first(), Some(&(-31 * DAY_MICROS..0)));
        date.day = Some(31);
        assert_eq!(date.ranges(2024).first(), Some(&(-DAY_MICROS..0)));
    }

    #[test]
    fn typed_year_limits_do_not_restrict_resolved_dates() {
        let date = CalendarDate {
            year: Some(2101),
            month: Some(1),
            day: Some(1),
        };
        assert!(CalendarFilter::from_query(date, 2100).is_none());
        assert_eq!(date.ranges(2100).len(), 1);
    }
}
