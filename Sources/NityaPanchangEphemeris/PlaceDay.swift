//
//  PlaceDay.swift
//  NityaPanchangEphemeris
//
//  Whose midnight a day starts at.
//
//  A caller asks for a day with a Date on the device's own calendar: "the 24th". The panchang of
//  the 24th at a place runs from the 24th's midnight THERE. Cut at the device's midnight instead,
//  the 24th asked for New York on a phone in India began on New York's afternoon of the 23rd, so
//  the day got the 24th's sunrise with the 23rd's sunset, and every muhurat between them was
//  wrong; Auckland got the sunrise of the 25th.
//
//  So days stay dated on the device's calendar everywhere, as calendars, keys and festivals
//  already are, and only the midnight they start at is the place's. Where the device and the
//  place share a clock, all of this is `Calendar.current` and changes nothing.
//

import Foundation

public enum PlaceDay {

    /// The zone of the place the panchang is for. The app sets it once, at launch, to a closure
    /// that reads the place it has saved, so everything here, and every repository made by
    /// `EphemerisPanchaangRepository.atPlace()`, follows a change of place. Left alone it is the
    /// device's own.
    nonisolated(unsafe) public static var zone: @Sendable () -> TimeZone = { .current }

    /// The device's calendar, on the place's clock: for reading instants, not days.
    public static var calendar: Calendar { calendar(in: zone()) }

    static func calendar(in zone: TimeZone) -> Calendar {
        var calendar = Calendar.current
        calendar.timeZone = zone
        return calendar
    }

    private static func sharesClock(_ zone: TimeZone) -> Bool {
        zone.identifier == TimeZone.current.identifier
    }

    // MARK: - Day to instants

    /// The instant `day`, a day on the device's calendar, begins at the place.
    public static func midnight(of day: Date) -> Date { midnight(of: day, in: zone()) }

    static func midnight(of day: Date, in zone: TimeZone) -> Date {
        let device = Calendar.current
        guard !sharesClock(zone) else { return device.startOfDay(for: day) }
        let place = calendar(in: zone)
        let parts = device.dateComponents([.era, .year, .month, .day], from: day)
        // startOfDay again, for the places whose clocks go forward at midnight itself.
        guard let start = place.date(from: parts) else { return device.startOfDay(for: day) }
        return place.startOfDay(for: start)
    }

    /// `day` at the place, from its midnight to the next.
    public static func hours(of day: Date) -> DateInterval {
        let device = Calendar.current
        let start = midnight(of: day)
        let next = device.date(byAdding: .day, value: 1, to: device.startOfDay(for: day)) ?? day
        return DateInterval(start: start, end: max(start, midnight(of: next)))
    }

    /// An instant that is `day` on both calendars, so a caller may read the date off it in either
    /// zone and get the same one. `day` itself where that already holds.
    public static func anchor(_ day: Date) -> Date { anchor(day, in: zone()) }

    static func anchor(_ day: Date, in zone: TimeZone) -> Date {
        guard !sharesClock(zone) else { return day }
        let device = Calendar.current
        let start = midnight(of: day, in: zone)
        let next = device.date(byAdding: .day, value: 1, to: device.startOfDay(for: day)) ?? day
        let end = midnight(of: next, in: zone)
        if day >= start, day < end { return day }
        // Clocks are less than a day apart, so the two days always overlap.
        let from = max(start, device.startOfDay(for: day)), to = min(end, next)
        return from < to ? from.addingTimeInterval(to.timeIntervalSince(from) / 2) : day
    }

    // MARK: - Instant to day

    /// The day it is at the place at `instant`, as a date on the device's calendar: in Delhi, on
    /// the morning of the 24th, New York's is the 23rd. `instant` itself where the two agree.
    public static func day(at instant: Date = Date()) -> Date { day(at: instant, in: zone()) }

    static func day(at instant: Date, in zone: TimeZone) -> Date {
        guard !sharesClock(zone) else { return instant }
        let device = Calendar.current
        let parts: Set<Calendar.Component> = [.era, .year, .month, .day]
        let there = calendar(in: zone).dateComponents(parts, from: instant)
        guard there != device.dateComponents(parts, from: instant),
              let day = device.date(from: there) else { return instant }
        return anchor(day, in: zone)
    }

    /// `day(at:)`, at the device's midnight: the form days are compared and stored in.
    public static func start(at instant: Date = Date()) -> Date {
        Calendar.current.startOfDay(for: day(at: instant))
    }

    public static func isToday(_ date: Date, now: Date = Date()) -> Bool {
        Calendar.current.isDate(date, inSameDayAs: day(at: now))
    }

    /// Whether `instant` comes on `day` at the place.
    public static func falls(_ instant: Date, on day: Date) -> Bool {
        Calendar.current.isDate(self.day(at: instant), inSameDayAs: day)
    }

    /// When the place's day changes next.
    public static func nextMidnight(after instant: Date = Date()) -> Date {
        let zone = zone()
        let place = calendar(in: zone)
        return place.date(byAdding: .day, value: 1, to: place.startOfDay(for: instant))
            ?? instant.addingTimeInterval(86_400)
    }
}
