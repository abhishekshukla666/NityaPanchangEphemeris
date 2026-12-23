import XCTest
@testable import NityaPanchangEphemeris

/// A place on another clock than the device's: its days start at its own midnight.
final class PlaceDayTests: XCTestCase {

    private struct Place {
        let name: String, zone: TimeZone, latitude: Double, longitude: Double
        init(_ name: String, _ zone: String, _ latitude: Double, _ longitude: Double) {
            self.name = name; self.zone = TimeZone(identifier: zone)!
            self.latitude = latitude; self.longitude = longitude
        }
    }

    private let places = [
        Place("Delhi", "Asia/Kolkata", 28.61, 77.21), Place("Kathmandu", "Asia/Kathmandu", 27.72, 85.32),
        Place("Dubai", "Asia/Dubai", 25.20, 55.27), Place("London", "Europe/London", 51.51, -0.13),
        Place("New York", "America/New_York", 40.71, -74.01),
        Place("San Francisco", "America/Los_Angeles", 37.77, -122.42),
        Place("Honolulu", "Pacific/Honolulu", 21.31, -157.86), Place("Sydney", "Australia/Sydney", -33.87, 151.21),
        Place("Auckland", "Pacific/Auckland", -36.85, 174.76), Place("Kiritimati", "Pacific/Kiritimati", 1.87, -157.47),
    ]

    private func repository(_ place: Place) -> EphemerisPanchaangRepository {
        let zone = place.zone
        return EphemerisPanchaangRepository(
            festivalReference: (EphemerisPanchaangRepository.ujjainLatitude, EphemerisPanchaangRepository.ujjainLongitude),
            placeZone: { zone })
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d))!
    }

    /// The fault: sunrise of one day with the sunset of another.
    func testSunriseAndSunsetAreOfTheDayAskedForEverywhere() async {
        for place in places {
            var cal = Calendar.current
            cal.timeZone = place.zone
            for (m, d) in [(1, 14), (3, 8), (3, 29), (6, 21), (11, 1), (12, 24)] {
                let p = await repository(place).fetchPanchang(for: day(2026, m, d), latitude: place.latitude,
                                                              longitude: place.longitude)
                for (what, time) in [("sunrise", p.sunrise), ("sunset", p.sunset)] {
                    let c = cal.dateComponents([.month, .day], from: time)
                    XCTAssertEqual([c.month, c.day], [m, d], "\(place.name) \(what)")
                }
                XCTAssertLessThan(p.sunrise, p.sunset, place.name)
                XCTAssertGreaterThan(p.nextSunrise ?? .distantPast, p.sunset, place.name)
            }
        }
    }

    /// The date on a day reads the same on the device's calendar and on the place's.
    func testADaysDateIsTheSameDayOnBothClocks() async {
        for place in places {
            let p = await repository(place).fetchPanchang(for: day(2026, 12, 1), latitude: place.latitude,
                                                          longitude: place.longitude)
            var there = Calendar.current
            there.timeZone = place.zone
            for cal in [Calendar.current, there] {
                XCTAssertEqual(cal.dateComponents([.month, .day], from: p.date), DateComponents(month: 12, day: 1),
                               place.name)
            }
            XCTAssertEqual(p.vara, "Tuesday", place.name)
        }
    }

    /// The three ways to ask agree on a day's tithi.
    func testTheMonthAndTheScanAgreeWithTheDay() async {
        for place in places {
            let repo = repository(place)
            let month = await repo.fetchMonthTithis(year: 2026, month: 12, latitude: place.latitude,
                                                    longitude: place.longitude)
            let scan = await repo.fetchDailyPanchangSummaries(from: day(2026, 12, 1), to: day(2026, 12, 31),
                                                              latitude: place.latitude, longitude: place.longitude)
            XCTAssertEqual(scan.count, 31)
            for summary in scan {
                let d = Calendar.current.component(.day, from: summary.date)
                XCTAssertEqual(month[d]?.sunriseTithi, summary.tithiNumber, "\(place.name) \(d)")
                XCTAssertEqual(month[d]?.isPradoshVrat, summary.isPradoshVrat, "\(place.name) \(d)")
                XCTAssertEqual(month[d]?.isSankashtiChaturthi, summary.isSankashtiChaturthi, "\(place.name) \(d)")
            }
            for d in [3, 24] {
                let p = await repo.fetchPanchang(for: day(2026, 12, d), latitude: place.latitude,
                                                 longitude: place.longitude)
                XCTAssertEqual(month[d]?.sunriseTithi, p.tithiNumber, "\(place.name) \(d)")
            }
        }
    }

    // MARK: Today at the place

    func testTodayIsThePlacesDate() {
        let instant = ISO8601DateFormatter().date(from: "2026-12-24T02:30:00Z")!   // 8 AM in Delhi
        for (zone, expected) in [("Asia/Kolkata", 24), ("America/New_York", 23), ("Pacific/Auckland", 24)] {
            let day = PlaceDay.day(at: instant, in: TimeZone(identifier: zone)!)
            XCTAssertEqual(Calendar.current.component(.day, from: day), expected, zone)
        }
    }

    func testAPlaceOnTheDevicesClockChangesNothing() {
        let now = Date()
        XCTAssertEqual(PlaceDay.day(at: now, in: .current), now)
        XCTAssertEqual(PlaceDay.anchor(now, in: .current), now)
        XCTAssertEqual(PlaceDay.midnight(of: now, in: .current), Calendar.current.startOfDay(for: now))
    }

    /// The app's own setting: only repositories made for the place follow it. One made plainly,
    /// as the kundli screens make theirs for a place of their own, keeps to the device's clock.
    func testOnlyARepositoryForThePlaceFollowsTheZoneTheAppSets() async {
        let far = ["America/New_York", "Pacific/Auckland"].compactMap(TimeZone.init(identifier:))
            .first { $0.secondsFromGMT() != TimeZone.current.secondsFromGMT() }!
        let plain = EphemerisPanchaangRepository(), place = EphemerisPanchaangRepository.atPlace()
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        let before = await plain.fetchPanchang(for: day, latitude: 40.71, longitude: -74.01)

        PlaceDay.zone = { far }
        defer { PlaceDay.zone = { .current } }
        let after = await plain.fetchPanchang(for: day, latitude: 40.71, longitude: -74.01)
        XCTAssertEqual(before.sunrise, after.sunrise)
        XCTAssertEqual(before.sunset, after.sunset)

        let there = await place.fetchPanchang(for: day, latitude: 40.71, longitude: -74.01)
        let hours = PlaceDay.hours(of: day)
        XCTAssertTrue(hours.contains(there.sunrise) || far.identifier != "America/New_York")
        XCTAssertEqual(hours.duration, 86_400)
        XCTAssertTrue(PlaceDay.falls(hours.start, on: day))
        XCTAssertFalse(PlaceDay.falls(hours.start.addingTimeInterval(-1), on: day))
        XCTAssertFalse(PlaceDay.falls(hours.end, on: day))
        XCTAssertEqual(PlaceDay.nextMidnight(after: hours.start), hours.end)
        XCTAssertTrue(PlaceDay.isToday(day, now: hours.start.addingTimeInterval(3600)))
    }
}
