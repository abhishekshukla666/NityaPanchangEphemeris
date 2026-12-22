import XCTest
import SwissEphWrapper
@testable import NityaPanchangEphemeris

/// `fetchLongitudeCrossings` — when a graha reaches a given longitude.
///
/// The same claims the sign-change search is held to: every answer is a real crossing, none is
/// skipped, and a sign boundary found this way is the instant `fetchRashiChanges` finds.
final class LongitudeCrossingTests: XCTestCase {

    private let wrapper = SwissEphWrapper()
    private let repo = EphemerisPanchaangRepository()

    private var ist: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        ist.date(from: DateComponents(year: y, month: m, day: d, hour: 6))!
    }

    private func longitude(_ planet: Int, at date: Date) -> Double {
        wrapper.calculatePlanetLongitude(forPlanet: Int32(planet),
                                         julianDay: wrapper.getJulianDayUTC(from: date))
    }

    /// The kakshya edges: 96 of them, 3°45′ apart.
    private let kakshyaEdges = (0..<96).map { Double($0) * 3.75 }

    func testEveryCrossingIsReal() async {
        for planet in [4, 6, 7] {
            let found = await repo.fetchLongitudeCrossings(
                planet: planet, targets: kakshyaEdges, from: date(2025, 1, 1), to: date(2027, 1, 1))
            XCTAssertFalse(found.isEmpty, "planet \(planet): nothing found")
            for crossing in found {
                let before = EphemerisPanchaangRepository.offset(
                    longitude(planet, at: crossing.date - 60), from: crossing.target)
                let after = EphemerisPanchaangRepository.offset(
                    longitude(planet, at: crossing.date + 60), from: crossing.target)
                XCTAssertNotEqual(before < 0, after < 0,
                                  "planet \(planet) at \(crossing.target): no crossing at \(crossing.date)")
                XCTAssertEqual(crossing.isForward, after > before)
            }
        }
    }

    /// Mars, which turns retrograde in 2027, swept every six hours for two years against the
    /// kakshya edges: the sweep sees as many crossings as the search reports, and each one
    /// the search reports falls inside a six-hour step the sweep saw it in.
    func testNothingIsSkipped() async {
        let start = date(2026, 1, 1), end = date(2028, 1, 1)
        let found = await repo.fetchLongitudeCrossings(planet: 2, targets: kakshyaEdges,
                                                       from: start, to: end)
        var swept: [(Date, Double)] = []
        var t = start
        var here = longitude(2, at: t)
        while t < end {
            let next = min(t + 6 * 3600, end)
            let there = longitude(2, at: next)
            for target in kakshyaEdges {
                let a = EphemerisPanchaangRepository.offset(here, from: target)
                let b = EphemerisPanchaangRepository.offset(there, from: target)
                if (a < 0) != (b < 0), abs(a - b) < 90 { swept.append((next, target)) }
            }
            t = next; here = there
        }
        XCTAssertEqual(found.count, swept.count)
        XCTAssertTrue(found.contains { !$0.isForward }, "Mars's 2027 retrograde should cross back")
        for (crossing, sweep) in zip(found, swept) {
            XCTAssertEqual(crossing.target, sweep.1)
            XCTAssertLessThanOrEqual(abs(crossing.date.timeIntervalSince(sweep.0)), 6 * 3600)
        }
    }

    /// A sign boundary is a crossing of a multiple of 30: Saturn's from 2020 to 2030, found
    /// both ways, agree to the minute.
    func testSignBoundariesMatchTheRashiChangeSearch() async {
        let start = date(2020, 1, 1), end = date(2030, 1, 1)
        let found = await repo.fetchLongitudeCrossings(
            planet: 6, targets: (0..<12).map { Double($0) * 30 }, from: start, to: end)
        var walked: [Date] = []
        var at = start
        // From a minute past each change: from the instant itself the search can find the same
        // crossing again.
        while let next = await repo.fetchRashiChanges(from: at + 60).first(where: { $0.planetID == 6 }),
              next.date < end {
            walked.append(next.date)
            at = next.date
        }
        XCTAssertEqual(found.count, walked.count)
        for (a, b) in zip(found.map(\.date), walked) {
            XCTAssertLessThanOrEqual(abs(a.timeIntervalSince(b)), 60)
        }
    }

    /// Rahu and Ketu, the mean nodes, only ever move backwards.
    func testTheNodesCrossBackwards() async {
        for planet in [7, 8] {
            let found = await repo.fetchLongitudeCrossings(
                planet: planet, targets: kakshyaEdges, from: date(2026, 1, 1), to: date(2027, 1, 1))
            XCTAssertFalse(found.isEmpty)
            XCTAssertTrue(found.allSatisfy { !$0.isForward }, "planet \(planet)")
        }
    }

    /// An orb's two edges around a point, and the targets as given: a graha passing 5° either
    /// side of 0° Mesha reports 355 and 5, not 355 and -5.
    func testOrbEdgesAcrossZero() async {
        // Jupiter was in Meena and Mesha through 2023.
        let found = await repo.fetchLongitudeCrossings(planet: 4, targets: [355, 5],
                                                       from: date(2023, 1, 1), to: date(2024, 1, 1))
        XCTAssertEqual(Set(found.map(\.target)), [355, 5])
    }

    func testNothingForABadRequest() async {
        let a = await repo.fetchLongitudeCrossings(planet: 9, targets: [0], from: date(2026, 1, 1), to: date(2027, 1, 1))
        let b = await repo.fetchLongitudeCrossings(planet: 6, targets: [], from: date(2026, 1, 1), to: date(2027, 1, 1))
        let c = await repo.fetchLongitudeCrossings(planet: 6, targets: [0], from: date(2027, 1, 1), to: date(2026, 1, 1))
        XCTAssertTrue(a.isEmpty && b.isEmpty && c.isEmpty)
    }
}
