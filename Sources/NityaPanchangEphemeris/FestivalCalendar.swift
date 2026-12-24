//
//  FestivalCalendar.swift
//  NityaPanchangEphemeris
//
//  Which day each festival is kept on, at one place.
//
//  A festival is a tithi of a lunar month, kept on the day whose sunrise, midday, dusk or
//  midnight holds that tithi. The tithi is the same instant everywhere; the sunrise is not, so
//  the day can differ from one place to another, and a published panchang for New York does not
//  always give India's dates.
//
//  The scan goes tithi by tithi, not day by day. Each tithi is met once, where it begins, with
//  every day it touches, and one of those days is chosen. A day-by-day scan asks each day "is
//  this it?" and loses the festival when every day says no: that is how India had no Rishi
//  Panchami in 2027 and no Dhanteras in 2029. Here some day is always chosen.
//

import Foundation
import SwissEphWrapper

// MARK: - Place

/// Where festivals are dated: a place, and the clock its days are cut by.
struct FestivalPlace {
    let latitude: Double
    let longitude: Double
    let zone: TimeZone

    /// Ujjain, the traditional meridian of Indian panchangs, for the whole of India: a festival
    /// there is one nationally agreed day, the way a printed calendar gives it, and does not
    /// shift between Mumbai and Guwahati.
    static let india = FestivalPlace(latitude: 23.1765, longitude: 75.7885,
                                     zone: TimeZone(identifier: "Asia/Kolkata") ?? TimeZone(secondsFromGMT: 19_800)!)

    /// The place festivals are dated at for a reader at `latitude`, `longitude`: India's one
    /// reference inside India, the reader's own place everywhere else.
    static func forReader(latitude: Double, longitude: Double, zone: TimeZone) -> FestivalPlace {
        ["Asia/Kolkata", "Asia/Calcutta"].contains(zone.identifier)
            ? india : FestivalPlace(latitude: latitude, longitude: longitude, zone: zone)
    }
}

// MARK: - Calendar

/// Always used from the ephemeris queue, like everything else that touches the wrapper.
///
/// Days are counted from the first one asked for: day 0 is `from`, day -1 the day before.
final class FestivalCalendar {

    private let wrapper: SwissEphWrapper
    private let place: FestivalPlace
    private let ekadashis: EkadashiDating

    /// Days are dated on the device's calendar and cut by the place's clock -- see PlaceDay.
    private let device = Calendar.current
    private let first: Date
    private let count: Int

    private var starts: [Int: Double] = [:]
    private var suns: [Int: (rise: Double, set: Double)] = [:]
    private var tithis: [Int: Int] = [:]
    private var found: [(order: Int, festival: HinduFestival)] = []

    init(wrapper: SwissEphWrapper, place: FestivalPlace, ekadashis: EkadashiDating,
         from startDate: Date, to endDate: Date) {
        self.wrapper = wrapper
        self.place = place
        self.ekadashis = ekadashis
        let device = Calendar.current
        first = device.startOfDay(for: startDate)
        count = (device.dateComponents([.day], from: first, to: device.startOfDay(for: endDate)).day ?? -1) + 1
    }

    func festivals() -> [HinduFestival] {
        guard count > 0 else { return [] }
        // From a few days before: a tithi that begins on the last of a month is kept, if it is
        // kept in the next month, by a scan that saw it begin.
        for day in -4..<count { addFestivalsOfTithis(beginningOn: day) }
        for day in 0..<count {
            addWeekdayFestivals(on: day)
            addFixedFestivals(on: day)
        }
        addSolarFestivals()
        return found.sorted { ($0.festival.date, $0.order) < ($1.festival.date, $1.order) }.map(\.festival)
    }

    private func add(_ festival: HinduFestival, order: Int, on day: Int) {
        guard day >= 0, day < count else { return }
        found.append((order, festival))
    }

    // MARK: - Days

    private func date(_ day: Int) -> Date { device.date(byAdding: .day, value: day, to: first) ?? first }

    private func index(of date: Date) -> Int {
        device.dateComponents([.day], from: first, to: device.startOfDay(for: date)).day ?? 0
    }

    /// The day an instant falls on at the place.
    private func index(atJD jd: Double) -> Int {
        index(of: PlaceDay.day(at: Date(timeIntervalSince1970: (jd - 2_440_587.5) * 86_400), in: place.zone))
    }

    /// Midnight at the place, as a Julian day. Kept as one from here on: turned back into a Date
    /// it can come out a fraction before midnight, and so on the day before.
    private func start(_ day: Int) -> Double {
        if let jd = starts[day] { return jd }
        let jd = wrapper.getJulianDayUTC(from: PlaceDay.midnight(of: date(day), in: place.zone))
        starts[day] = jd
        return jd
    }

    private func sun(_ day: Int) -> (rise: Double, set: Double) {
        if let sun = suns[day] { return sun }
        let start = start(day)
        var times = wrapper.calculateSunTimes(fromJulianDay: start, latitude: place.latitude, longitude: place.longitude)
        // Six o'clock where the sun does not rise that day, so that a scan still has a morning.
        let rises = times.riseJD > start && times.riseJD < start + 1.05
        let rise = rises ? times.riseJD : start + 0.25
        if rises, times.setJD < rise {
            // A northern midsummer's sunset can come after midnight, and the first one after
            // midnight is then yesterday's.
            times = wrapper.calculateSunTimes(fromJulianDay: rise, latitude: place.latitude, longitude: place.longitude)
        }
        let set = times.setJD > rise && times.setJD < rise + 1 ? times.setJD : rise + 0.5
        suns[day] = (rise, set)
        return (rise, set)
    }

    private func tithi(at jd: Double) -> Int { Int(wrapper.calculateTithiNumber(forJulianDay: jd)) }

    /// The tithi at sunrise.
    private func tithi(_ day: Int) -> Int {
        if let tithi = tithis[day] { return tithi }
        let tithi = tithi(at: sun(day).rise)
        tithis[day] = tithi
        return tithi
    }

    // MARK: - Tithis

    private static let rules: [Int: [(order: Int, rule: FestivalRule)]] = {
        let fixed = allFestivalRules.enumerated().filter { $0.element.tithiUpperBound == nil }
        return Dictionary(grouping: fixed.map { (order: $0.offset, rule: $0.element) }, by: \.rule.tithiNumber)
    }()
    private static let weekdayRules = allFestivalRules.enumerated().filter { $0.element.tithiUpperBound != nil }

    /// Every festival whose tithi begins between this day's sunrise and the next.
    private func addFestivalsOfTithis(beginningOn day: Int) {
        let before = tithi(day)
        let begun = (tithi(day + 1) - before + 30) % 30
        // One, usually; none before a vriddhi's second sunrise; two across a kshaya tithi.
        guard (1...3).contains(begun) else { return }
        for step in 1...begun {
            let tithi = (before - 1 + step) % 30 + 1
            let isEkadashi = tithi == 11 || tithi == 26
            let rules = Self.rules[tithi] ?? []
            guard !rules.isEmpty || isEkadashi || tithi == 30 else { continue }

            let within = instant(inTithi: step, after: day)
            let month = Int(wrapper.calculatePurnimantaMonth(forJulianDay: within))
            let isAdhik = wrapper.calculateIsAdhikMaas(forJulianDay: within)
            guard (1...12).contains(month) else { continue }

            // The days the tithi touches: the one it begins on, and each whose sunrise holds it.
            var days = [day]
            while days.count < 4, self.tithi(day + days.count) == tithi { days.append(day + days.count) }

            for (order, rule) in rules where rule.lunarMonth == month && keeps(rule, inAdhik: isAdhik, at: within) {
                if isEkadashi {
                    addEkadashi(rule.name, rule: rule, order: order, days: days)
                } else {
                    let kept = self.day(for: rule, among: days)
                    add(HinduFestival(name: rule.name, date: date(kept), emoji: rule.emoji,
                                      hasIcon: rule.hasIcon, regions: rule.regions), order: order, on: kept)
                }
            }
            // An Adhik month's two Ekadashis are kept too, under the names that belong to no
            // month: Padmini in the Shukla paksha, Parama in the Krishna. No rule in the table
            // can reach them, since every rule skips an Adhik month.
            if isEkadashi, isAdhik {
                addEkadashi(PanchaangHelper.getEkadashiName(lunarMonth: month, paksha: tithi == 26 ? .shukla : .krishna,
                                                            isAdhik: true),
                            rule: nil, order: 1000, days: days)
            }
            if tithi == 30, month == 12, !isAdhik { addHoli(purnima: days) }
        }
    }

    /// An instant well inside the `step`th tithi to begin after this day's sunrise.
    ///
    /// Nine hours or so past its beginning, never near either end: months turn at the new and full
    /// moons, which are the ends of a tithi, and read within minutes of one the month can come out
    /// as its neighbour. Vat Savitri had no day in Auckland in 2026 for that reason, its Amavasya
    /// read three-quarters of an hour before an Adhik month began. No tithi is shorter than nineteen hours.
    private func instant(inTithi step: Int, after day: Int) -> Double {
        let before = tithi(day)
        var low = sun(day).rise, high = sun(day + 1).rise
        while high - low > 15.0 / 1440.0 {
            let middle = (low + high) / 2
            if (tithi(at: middle) - before + 30) % 30 < step { low = middle } else { high = middle }
        }
        return high + 0.4
    }

    /// An Adhik month keeps no festivals but its own Ekadashis: they wait for the month proper.
    /// A rule marked `prefersAdhikMonth` is the reverse, kept in the Adhik month when there is
    /// one, and so not again a lunation later.
    private func keeps(_ rule: FestivalRule, inAdhik isAdhik: Bool, at jd: Double) -> Bool {
        guard rule.prefersAdhikMonth else { return !isAdhik }
        return isAdhik || !wrapper.calculateIsAdhikMaas(forJulianDay: jd - 29.530_588_853)
    }

    // MARK: - Which of a tithi's days

    /// The day `rule` is kept on, of the days its tithi touches.
    ///
    /// Never nil. When no day holds the tithi at the rule's own hour, it is the day whose sunrise
    /// holds it, and for a tithi that reaches no sunrise either, the day it runs on.
    private func day(for rule: FestivalRule, among days: [Int]) -> Int {
        let tithi = rule.tithiNumber
        let udaya = days.count > 1 ? days[1] : days[0]
        switch rule.observationTime {
        case .sunrise:
            return udaya
        case .midnight:
            return days.first { self.tithi(at: start($0 + 1) - 1.0 / 1440.0) == tithi } ?? udaya
        case .madhyahna:
            return dayOfDaylight(part: 2, tithi: tithi, among: days) ?? udaya
        case .aparahna:
            return dayOfDaylight(part: 3, tithi: tithi, among: days) ?? udaya
        case .pradoshKaal:
            return longest(among: days) { self.minutes(of: tithi, from: self.sun($0).set, to: self.pradoshEnd($0)) } ?? udaya
        }
    }

    /// The first day whose middle of the `part`th fifth of daylight (from 0) holds the tithi --
    /// the third fifth is Madhyahna, the fourth Aparahna -- or else the day that holds the most
    /// of it in that fifth.
    private func dayOfDaylight(part: Double, tithi: Int, among days: [Int]) -> Int? {
        func fifth(_ day: Int, _ parts: Double) -> Double {
            let sun = sun(day)
            return sun.rise + max(sun.set - sun.rise, 1.0 / 1440.0) * parts / 5.0
        }
        return days.first { self.tithi(at: fifth($0, part + 0.5)) == tithi }
            ?? longest(among: days) { self.minutes(of: tithi, from: fifth($0, part), to: fifth($0, part + 1)) }
    }

    /// Pradosh Kaal runs from sunset for a fifth of the night.
    private func pradoshEnd(_ day: Int) -> Double {
        let set = sun(day).set
        return set + max(sun(day + 1).rise - set, 1.0 / 1440.0) / 5.0
    }

    /// The day with the most minutes, the earlier of two that tie. Nil when none has any.
    private func longest(among days: [Int], _ minutes: (Int) -> Int) -> Int? {
        var best: (day: Int, minutes: Int)?
        for day in days {
            let held = minutes(day)
            if held > (best?.minutes ?? 0) { best = (day, held) }
        }
        return best?.day
    }

    /// Minutes of `tithi` between two instants a few hours apart. A tithi is far longer than
    /// that, so at most one boundary falls inside: read the ends, and bisect only if they differ.
    private func minutes(of tithi: Int, from start: Double, to end: Double) -> Int {
        let atStart = self.tithi(at: start), atEnd = self.tithi(at: end)
        if atStart == atEnd { return atStart == tithi ? Int(((end - start) * 1440).rounded()) : 0 }
        guard atStart == tithi || atEnd == tithi else { return 0 }
        var low = start, high = end
        while high - low > 1.0 / 1440.0 {
            let middle = (low + high) / 2
            if self.tithi(at: middle) == atStart { low = middle } else { high = middle }
        }
        let boundary = (low + high) / 2
        return max(0, Int(((atStart == tithi ? boundary - start : end - boundary) * 1440).rounded()))
    }

    // MARK: - Ekadashi

    /// One festival where both traditions keep the same day, or one was asked for; two, each
    /// tagged, where they part.
    private func addEkadashi(_ name: String, rule: FestivalRule?, order: Int, days: [Int]) {
        func keep(_ day: Int, _ tradition: EkadashiTradition?) {
            add(HinduFestival(name: name, date: date(day), emoji: rule?.emoji ?? "🛕", hasIcon: rule?.hasIcon ?? false,
                              regions: rule?.regions ?? .all, tradition: tradition), order: order, on: day)
        }
        switch ekadashis {
        case .tradition(let tradition):
            keep(ekadashiDay(days, tradition), nil)
        case .both:
            let smarta = ekadashiDay(days, .smarta), vaishnava = ekadashiDay(days, .vaishnava)
            if smarta == vaishnava {
                keep(smarta, nil)
            } else {
                keep(smarta, .smarta)
                keep(vaishnava, .vaishnava)
            }
        }
    }

    /// The day an Ekadashi's vrat is kept, under a tradition.
    ///
    /// Fitted to, and tested against, Drik Panchang's Smartha and ISKCON lists for 2023-2028:
    /// 149 Ekadashis, of which the two traditions part on 30. Every one of those 30 is one of the
    /// cases below. A Smarta keeps:
    ///
    ///  - **the Udaya day**, the first whose sunrise holds the tithi, ordinarily;
    ///  - **the second day of a vriddhi** Ekadashi, one holding two sunrises -- so Amalaki 2023,
    ///    Nirjala 2024, Rama 2024 and Vijaya 2027 were published, and so are the other three in
    ///    those six years, under both traditions;
    ///  - **the day before a trisprisha** -- when Ekadashi, Dwadashi and Trayodashi all touch the
    ///    Udaya day, the Smartha list takes the day the Ekadashi began instead, and lists the
    ///    trisprisha day as the second, "Gauna", one. Six times in six years, and the Smartha list
    ///    never once kept a trisprisha day;
    ///  - **the day it runs**, for a kshaya one that holds no sunrise.
    ///
    /// A Vaishnava starts from the Smarta day and moves to the next on any of the three
    /// Mahadvadashi conditions the Gaudiya calendar applies (see `vaishnavaMovesOn`).
    private func ekadashiDay(_ days: [Int], _ tradition: EkadashiTradition) -> Int {
        let ekadashi = tithiOf(days)
        let smarta: Int
        if days.count == 1 { smarta = days[0] }                                 // kshaya
        else if days.count > 2 { smarta = days[2] }                             // vriddhi
        else if tithi(days[1] + 1) == ekadashi + 2 { smarta = days[0] }         // trisprisha
        else { smarta = days[1] }
        guard tradition == .vaishnava else { return smarta }
        return vaishnavaMovesOn(smarta, tithi: ekadashi) ? smarta + 1 : smarta
    }

    /// Which Ekadashi these are the days of: the one of the paksha running.
    private func tithiOf(_ days: [Int]) -> Int { tithi(days[0]) < 15 ? 11 : 26 }

    /// Whether a Vaishnava keeps the day after the Smarta one -- the Dwadashi. On any of:
    ///
    ///  - **Dashami at arunodaya.** The Ekadashi had not begun ninety-six minutes before sunrise,
    ///    so Dashami touched the vrat's day. This covers the trisprisha and kshaya days as well,
    ///    whose Smarta day has Dashami at sunrise itself.
    ///  - **Vyanjuli.** Dwadashi holds two sunrises.
    ///  - **Pakshavardhini.** The Purnima or Amavasya ending the paksha holds two sunrises.
    ///
    /// The Gaudiya calendar's other Mahadvadashis, set by the nakshatra on the Dwadashi, moved no
    /// Ekadashi in 2023-2028 and are not modelled.
    private func vaishnavaMovesOn(_ smarta: Int, tithi: Int) -> Bool {
        if self.tithi(at: sun(smarta).rise - Self.arunodaya) != tithi { return true }
        if self.tithi(smarta + 1) == tithi + 1, self.tithi(smarta + 2) == tithi + 1 { return true }
        for day in smarta + 1...smarta + 6 where self.tithi(day) == tithi + 4 {
            return self.tithi(day + 1) == tithi + 4
        }
        return false
    }

    /// Four ghatis before sunrise, as a fraction of a day.
    private static let arunodaya = 96.0 / 1440.0

    // MARK: - Holika Dahan and Holi

    /// Holika Dahan is lit in Pradosh Kaal while Phalguna Purnima runs, but not in Bhadra. If
    /// Bhadra ends before midnight the fire is lit later that night. If it runs past midnight the
    /// fire waits for the next evening -- provided Purnima lasts three and a half of the next
    /// day's four quarters. If it does not, the first night keeps it, Bhadra or no Bhadra. Holi is
    /// the day after, whichever that is.
    ///
    /// The second condition is why 2026 and 2027 differ in India. Bhadra runs past midnight in
    /// both; Purnima ends at 17:07 the next day in 2026, late enough to wait for, and at 16:14 in
    /// 2027, which is not. Mumbai's longer day tips even 2026 the other way, as published.
    private func addHoli(purnima days: [Int]) {
        let evening = days.first { day in
                let set = sun(day).set
                return tithi(at: set + (pradoshEnd(day) - set) / 2) == 30
            }
            ?? longest(among: days) { self.minutes(of: 30, from: self.sun($0).set, to: self.pradoshEnd($0)) }
            ?? (days.count > 1 ? days[1] : days[0])
        let next = sun(evening + 1)
        let waits = bhadraRunsPastMidnight(evening)
            && tithi(at: next.rise + (next.set - next.rise) * 3.5 / 4) == 30
        let dahan = waits ? evening + 1 : evening
        add(HinduFestival(name: "Holika Dahan", date: date(dahan), emoji: "🔥", hasIcon: false), order: 3000, on: dahan)
        add(HinduFestival(name: "Holi", date: date(dahan + 1), emoji: "holi", hasIcon: true), order: 3001, on: dahan + 1)
    }

    /// Whether a Bhadra touching this evening's Pradosh Kaal is still running at midnight.
    private func bhadraRunsPastMidnight(_ day: Int) -> Bool {
        let step = 15.0 / 1440.0, midnight = start(day + 1)
        var time = sun(day).set
        let end = pradoshEnd(day)
        while time <= end, !isBhadra(at: time) { time += step }
        guard time <= end else { return false }
        while isBhadra(at: time) {
            if time >= midnight { return true }
            time += step
        }
        return time >= midnight
    }

    private func isBhadra(at jd: Double) -> Bool {
        let karana = Int(wrapper.calculateKarana(forJulianDay: jd))
        return karana >= 2 && karana <= 57 && (karana - 2) % 7 == 6
    }

    // MARK: - Weekdays and fixed dates

    /// Varalakshmi Vratam is the last Friday up to Shravana Purnima, the full moon itself
    /// included. Two Fridays can fall in the rule's tithis, and it is the later one.
    private func addWeekdayFestivals(on day: Int) {
        for (order, rule) in Self.weekdayRules {
            guard device.component(.weekday, from: date(day)) == rule.weekday, matches(rule, day),
                  !matches(rule, day + 7) else { continue }
            add(HinduFestival(name: rule.name, date: date(day), emoji: rule.emoji, hasIcon: rule.hasIcon,
                              regions: rule.regions), order: order, on: day)
        }
    }

    private func matches(_ rule: FestivalRule, _ day: Int) -> Bool {
        guard rule.matches(tithi: tithi(day)) else { return false }
        let sunrise = sun(day).rise
        return Int(wrapper.calculatePurnimantaMonth(forJulianDay: sunrise)) == rule.lunarMonth
            && !wrapper.calculateIsAdhikMaas(forJulianDay: sunrise)
    }

    private func addFixedFestivals(on day: Int) {
        let date = date(day)
        let month = device.component(.month, from: date), dayOfMonth = device.component(.day, from: date)
        for rule in allStaticFestivalRules where rule.month == month && rule.day == dayOfMonth {
            add(HinduFestival(name: rule.name, date: date, emoji: rule.emoji, hasIcon: rule.hasIcon),
                order: 2000, on: day)
        }
    }

    // MARK: - The sun's own festivals

    /// Festivals no tithi can express: the solar ingresses, under two conventions, and one
    /// Gregorian computus.
    private func addSolarFestivals() {
        func keep(_ name: String, _ day: Int, _ emoji: String, _ regions: FestivalRegion = .all) {
            add(HinduFestival(name: name, date: date(day), emoji: emoji, hasIcon: false, regions: regions),
                order: 4000, on: day)
        }
        for year in device.component(.year, from: first)...device.component(.year, from: date(count - 1)) {
            if let jd = solarIngress(year: year, month: 1, day: 10, longitude: 270) {
                let makarSankranti = dayDeferringPastSunset(jd)
                keep("Makar Sankranti", makarSankranti, "🌾")
                // Lohri is the last night of Poh, the eve of Maghi, so it follows the Sankranti
                // rather than sitting on a fixed 13 January. The static date is wrong in the
                // two-in-five years the Sankranti falls on the 15th. Taken from the observed
                // Sankranti, not the ingress day, which is what settles 2023: the ingress was on
                // the 14th at 20:45 IST, after sunset, so Maghi moved to the 15th and Lohri with it.
                keep("Lohri", makarSankranti - 1, "🔥")
                // The Telugu Sankranti is three days, its outer two the middle one's eve and morrow.
                keep("Bhogi", makarSankranti - 1, "🔥", .telugu)
                keep("Kanuma", makarSankranti + 1, "🐄", .telugu)
            }
            // Karka opens Dakshinayana, and Tula the second half of the ritual year.
            if let jd = solarIngress(year: year, month: 7, day: 12, longitude: 90) {
                keep("Karka Sankranti", hinduDay(jd), "🌧️")
            }
            if let jd = solarIngress(year: year, month: 10, day: 13, longitude: 180) {
                keep("Tula Sankranti", hinduDay(jd), "🍂")
            }
            if let jd = solarIngress(year: year, month: 9, day: 12, longitude: 150) {
                keep("Vishwakarma Puja", dayDeferringPastSunset(jd), "🛠️")
            }
            if let jd = solarIngress(year: year, month: 4, day: 8, longitude: 0) {
                keep("Baisakhi", hinduDay(jd), "🌾")
                keep("Solar New Year", hinduDay(jd), "☀️")
            }
            if let friday = goodFriday(year: year) { keep("Good Friday", index(of: friday), "✝️") }
        }
    }

    /// The instant the Sun reaches `longitude` sidereally, bisected inside a ten-day window
    /// opening on `month`/`day`, across which the longitude rises monotonically.
    ///
    /// The wrap handling matters for Mesha, whose target is 0°: without it the
    /// comparison would read the Sun at 359° as being past the target.
    private func solarIngress(year: Int, month: Int, day: Int, longitude: Double) -> Double? {
        guard let from = device.date(from: DateComponents(year: year, month: month, day: day)),
              let to   = device.date(byAdding: .day, value: 10, to: from) else { return nil }

        func sunLongitude(_ jd: Double) -> Double {
            let raw = wrapper.calculatePlanetPositions(forJulianDay: jd) as? [[String: Any]] ?? []
            return raw.first(where: { ($0["planetIndex"] as? Int) == 0 })?["longitude"] as? Double ?? 0
        }
        var low = wrapper.getJulianDayUTC(from: from)
        var high = wrapper.getJulianDayUTC(from: to)
        while high - low > 1.0 / 86_400.0 {
            let middle = (low + high) / 2.0
            var delta = sunLongitude(middle) - longitude
            if delta < -180 { delta += 360 }
            if delta >  180 { delta -= 360 }
            if delta < 0 { low = middle } else { high = middle }
        }
        return (low + high) / 2.0
    }

    /// Makar Sankranti and Vishwakarma Puja: the ingress day, or the next one
    /// when the Sankranti itself falls after sunset, its punya kaal needing
    /// daylight.
    ///
    /// Reproduces Makar Sankranti 2024 15 Jan, 2025 14, 2026 14, 2027 15,
    /// 2028 15, 2029 14, 2030 14, 2031 15, and Vishwakarma Puja on
    /// 17 September through 2023–2027.
    private func dayDeferringPastSunset(_ ingress: Double) -> Int {
        let day = index(atJD: ingress)
        return ingress > sun(day).set ? day + 1 : day
    }

    /// Baisakhi and the solar new year: the *Hindu* day holding the ingress,
    /// which runs sunrise to sunrise rather than midnight to midnight.
    ///
    /// Deliberately not the rule above. Mesha Sankranti fell at 03:21 on
    /// 14 Apr 2025 and Baisakhi was kept on the 13th, because 03:21 still
    /// belongs to the day that began at the 13th's sunrise. Reproduces
    /// 2023 14 Apr, 2024 13 Apr, 2025 13 Apr, where deferring past sunset
    /// instead would miss both 2024 and 2025.
    private func hinduDay(_ ingress: Double) -> Int {
        let day = index(atJD: ingress)
        return ingress < sun(day).rise ? day - 1 : day
    }

    /// Good Friday — the Friday before Easter, by the Gregorian computus.
    ///
    /// Neither solar nor lunar in this calendar's sense: Easter is the first
    /// Sunday after the ecclesiastical full moon on or after 21 March,
    /// computed from tables rather than from an ephemeris, so it cannot come
    /// from a tithi rule. Gives 2023 7 Apr, 2024 29 Mar, 2025 18 Apr,
    /// 2026 3 Apr, 2027 26 Mar.
    private func goodFriday(year: Int) -> Date? {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31        // 3 = March, 4 = April
        let day   = ((h + l - 7 * m + 114) % 31) + 1

        guard let easter = device.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        return device.date(byAdding: .day, value: -2, to: easter)   // Easter Sunday → Good Friday
    }
}
