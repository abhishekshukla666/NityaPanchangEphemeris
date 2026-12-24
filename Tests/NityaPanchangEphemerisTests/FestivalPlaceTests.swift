//
//  FestivalPlaceTests.swift
//  NityaPanchangEphemerisTests
//
//  Festivals dated where the reader is.
//

import XCTest
@testable import NityaPanchangEphemeris

final class FestivalPlaceTests: XCTestCase {

    private struct City {
        let name: String, zone: TimeZone, latitude: Double, longitude: Double
        /// Month and day in 2025, 2026 and 2027; "-" where the published calendar follows another
        /// rule for that festival than this engine does.
        let published: [String: String]
        init(_ name: String, _ zone: String, _ latitude: Double, _ longitude: Double, _ published: [String: String] = [:]) {
            self.name = name; self.zone = TimeZone(identifier: zone)!
            self.latitude = latitude; self.longitude = longitude; self.published = published
        }
    }

    private let cal = Calendar.current

    private func festivals(_ city: City, _ from: (Int, Int), _ to: (Int, Int)) async -> [HinduFestival] {
        let zone = city.zone
        return await EphemerisPanchaangRepository(festivalReference: .india, placeZone: { zone })
            .fetchFestivals(from: cal.date(from: DateComponents(year: from.0, month: from.1, day: 1))!,
                            to: cal.date(from: DateComponents(year: to.0, month: to.1 + 1, day: 0))!,
                            latitude: city.latitude, longitude: city.longitude, ekadashis: .both)
    }

    private func text(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func rows(_ festivals: [HinduFestival]) -> [String] {
        festivals.map { "\(text($0.date)) \($0.name) \($0.tradition?.rawValue ?? "")" }.sorted()
    }

    // MARK: - Published calendars

    /// Drik Panchang's Hindu calendar for each city.
    private let cities = [
        City("New York", "America/New_York", 40.7128, -74.006, [
            "Holika Dahan": "03-13 03-02 03-21",
            "Holi": "03-14 03-03 03-22",
            "Navratri (Chaitra)": "03-29 03-19 04-07",
            "Hanuman Jayanti": "04-12 04-01 04-20",
            "Akshaya Tritiya": "04-29 04-19 05-08",
            "Vat Savitri Vrat": "05-26 05-16 06-04",
            "Raksha Bandhan": "08-08 08-27 08-16",
            "Krishna Janmashtami": "08-16 09-04 -",
            "Ganesh Chaturthi": "08-26 09-14 09-03",
            "Navratri": "09-22 10-11 09-30",
            "Durga Ashtami": "09-30 10-18 10-07",
            "Dussehra": "- 10-20 10-09",
            "Karwa Chauth": "10-09 10-28 10-18",
            "Dhanteras": "10-18 11-06 10-26",
            "Diwali": "10-20 11-08 10-28",
            "Chhath Puja": "10-27 11-15 11-04",
            "Tulsi Vivah": "11-02 11-21 11-10",
        ]),
        City("Los Angeles", "America/Los_Angeles", 34.05, -118.24, [
            "Holika Dahan": "03-13 03-02 03-21",
            "Holi": "03-14 03-03 03-22",
            "Navratri (Chaitra)": "03-29 03-19 04-07",
            "Hanuman Jayanti": "04-12 04-01 04-20",
            "Akshaya Tritiya": "04-29 04-19 05-08",
            "Vat Savitri Vrat": "05-26 05-16 06-04",
            "Raksha Bandhan": "08-08 08-27 08-16",
            "Krishna Janmashtami": "08-16 09-04 08-25",
            "Ganesh Chaturthi": "08-26 09-14 09-03",
            "Navratri": "09-22 10-11 09-30",
            "Durga Ashtami": "09-29 10-18 10-07",
            "Dussehra": "10-01 10-20 10-09",
            "Karwa Chauth": "10-09 10-28 10-18",
            "Dhanteras": "10-18 11-06 10-26",
            "Diwali": "10-20 11-08 10-28",
            "Chhath Puja": "10-27 11-15 11-03",
            "Tulsi Vivah": "11-02 11-21 11-10",
        ]),
        City("London", "Europe/London", 51.51, -0.13, [
            "Holika Dahan": "03-13 03-02 03-21",
            "Holi": "03-14 03-03 03-22",
            "Navratri (Chaitra)": "03-30 03-19 04-07",
            "Hanuman Jayanti": "04-12 04-01 04-20",
            "Akshaya Tritiya": "- 04-19 05-08",
            "Vat Savitri Vrat": "05-26 05-16 06-04",
            "Raksha Bandhan": "08-09 08-27 -",
            "Krishna Janmashtami": "08-16 09-04 -",
            "Ganesh Chaturthi": "08-26 09-14 09-03",
            "Navratri": "09-22 10-11 09-30",
            "Durga Ashtami": "09-30 10-18 10-07",
            "Dussehra": "- 10-20 10-09",
            "Karwa Chauth": "10-09 10-29 10-18",
            "Dhanteras": "10-18 11-06 10-27",
            "Diwali": "10-20 11-08 10-28",
            "Chhath Puja": "10-27 11-15 11-04",
            "Tulsi Vivah": "11-02 11-21 11-10",
        ]),
        City("Dubai", "Asia/Dubai", 25.2, 55.27, [
            "Holika Dahan": "03-13 03-02 03-21",
            "Holi": "03-14 03-03 03-22",
            "Navratri (Chaitra)": "03-30 03-19 04-07",
            "Hanuman Jayanti": "04-12 04-01 04-20",
            "Akshaya Tritiya": "04-30 04-19 05-08",
            "Vat Savitri Vrat": "05-26 05-16 06-04",
            "Raksha Bandhan": "08-09 - 08-17",
            "Krishna Janmashtami": "08-16 - -",
            "Ganesh Chaturthi": "08-27 09-14 09-03",
            "Navratri": "09-22 10-11 09-30",
            "Durga Ashtami": "09-30 10-19 10-07",
            "Dussehra": "10-02 10-20 10-09",
            "Karwa Chauth": "10-10 10-29 10-18",
            "Dhanteras": "10-18 11-06 10-27",
            "Diwali": "10-20 11-08 10-28",
            "Chhath Puja": "10-27 11-15 11-04",
            "Tulsi Vivah": "11-02 11-21 11-11",
        ]),
        City("Singapore", "Asia/Singapore", 1.35, 103.82, [
            "Holika Dahan": "03-13 03-03 03-22",
            "Holi": "03-14 03-04 03-23",
            "Navratri (Chaitra)": "03-30 - 04-07",
            "Hanuman Jayanti": "04-12 04-02 04-20",
            "Akshaya Tritiya": "04-30 - -",
            "Vat Savitri Vrat": "05-27 05-16 06-04",
            "Raksha Bandhan": "08-09 08-28 08-17",
            "Krishna Janmashtami": "- - -",
            "Ganesh Chaturthi": "08-27 09-14 09-04",
            "Navratri": "09-22 10-11 10-01",
            "Durga Ashtami": "09-30 10-19 10-07",
            "Dussehra": "10-02 - 10-09",
            "Karwa Chauth": "10-10 10-29 10-18",
            "Dhanteras": "10-18 11-06 10-27",
            "Diwali": "- 11-08 10-29",
            "Chhath Puja": "10-28 11-15 11-04",
            "Tulsi Vivah": "11-03 11-22 11-11",
        ]),
        City("Sydney", "Australia/Sydney", -33.87, 151.21, [
            "Holika Dahan": "03-14 03-03 03-22",
            "Holi": "03-15 03-04 03-23",
            "Navratri (Chaitra)": "03-30 03-20 04-08",
            "Hanuman Jayanti": "04-13 04-02 04-21",
            "Akshaya Tritiya": "04-30 04-20 05-09",
            "Vat Savitri Vrat": "05-27 05-16 06-04",
            "Raksha Bandhan": "08-09 08-28 08-17",
            "Krishna Janmashtami": "- - -",
            "Ganesh Chaturthi": "08-27 - 09-04",
            "Navratri": "09-23 10-11 10-01",
            "Durga Ashtami": "09-30 10-19 10-08",
            "Dussehra": "10-02 10-21 10-09",
            "Karwa Chauth": "10-10 10-29 10-19",
            "Dhanteras": "10-18 11-06 10-27",
            "Diwali": "10-21 11-08 10-29",
            "Chhath Puja": "10-28 11-15 11-04",
            "Tulsi Vivah": "11-03 11-22 11-11",
        ]),
        City("Auckland", "Pacific/Auckland", -36.85, 174.76, [
            "Holika Dahan": "03-14 03-03 03-22",
            "Holi": "03-15 03-04 03-23",
            "Navratri (Chaitra)": "03-30 03-20 04-08",
            "Hanuman Jayanti": "04-13 04-02 04-21",
            "Akshaya Tritiya": "04-30 04-20 05-09",
            "Vat Savitri Vrat": "05-27 05-16 06-04",
            "Raksha Bandhan": "08-09 08-28 08-17",
            "Krishna Janmashtami": "- 09-05 -",
            "Ganesh Chaturthi": "08-27 09-15 09-04",
            "Navratri": "09-23 10-11 10-01",
            "Durga Ashtami": "09-30 10-19 10-08",
            "Dussehra": "10-02 10-21 10-10",
            "Karwa Chauth": "10-10 10-29 10-19",
            "Dhanteras": "- 11-06 10-27",
            "Diwali": "10-21 11-08 10-29",
            "Chhath Puja": "10-28 11-16 11-04",
            "Tulsi Vivah": "11-03 11-22 11-11",
        ]),
    ]

    func testFestivalsAreOnTheDaysPublishedForEachCity() async {
        for city in cities {
            let all = await festivals(city, (2025, 1), (2027, 12))
            for (name, dates) in city.published {
                for (year, date) in zip(2025...2027, dates.split(separator: " ")) where date != "-" {
                    let ours = all.filter { $0.name == name }.map { text($0.date) }.filter { $0.hasPrefix("\(year)") }
                    XCTAssertEqual(ours, ["\(year)-\(date)"], "\(city.name) \(name)")
                }
            }
        }
    }

    // MARK: - India

    private let ujjain = City("Ujjain", "Asia/Kolkata", 23.1765, 75.7885)

    /// One date for the country, and the same one a caller that names no place gets.
    func testIndiaKeepsOneDateEverywhere() async {
        let national = rows(await festivals(ujjain, (2026, 1), (2027, 12)))
        for city in [City("Mumbai", "Asia/Kolkata", 19.08, 72.88), City("Guwahati", "Asia/Kolkata", 26.14, 91.74)] {
            let own = rows(await festivals(city, (2026, 1), (2027, 12)))
            XCTAssertEqual(own, national, city.name)
        }
        let unplaced = await EphemerisPanchaangRepository(festivalReference: .india, placeZone: { TimeZone(identifier: "America/New_York")! })
            .fetchFestivals(from: cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!,
                            to: cal.date(from: DateComponents(year: 2027, month: 12, day: 31))!, ekadashis: .both)
        XCTAssertEqual(rows(unplaced), national)
    }

    /// Bhadra runs past midnight in both 2026 and 2027, but only in 2026 does Purnima last long
    /// enough the next day for the fire to wait. 2020-2025 as they were kept.
    func testHoliWaitsForBhadraOnlyWhilePurnimaLasts() async {
        let holi = await festivals(ujjain, (2020, 1), (2029, 12)).filter { $0.name == "Holi" }.map { text($0.date) }
        XCTAssertEqual(holi, ["2020-03-10", "2021-03-29", "2022-03-18", "2023-03-08", "2024-03-25", "2025-03-14",
                              "2026-03-04", "2027-03-22", "2028-03-11", "2029-03-01"])
    }

    func testDatesCorrectedForIndia() async {
        let all = await festivals(ujjain, (2023, 1), (2030, 12))
        func dates(_ name: String) -> [String] { all.filter { $0.name == name }.map { text($0.date) } }
        let varalakshmi = dates("Varalakshmi Vratam")
        for date in ["2025-08-08", "2026-08-28", "2029-08-24"] { XCTAssertTrue(varalakshmi.contains(date), date) }
        XCTAssertEqual(varalakshmi.count, 8)
        for date in ["2025-05-26", "2026-05-16", "2028-05-24", "2029-06-11", "2030-05-31"] {
            XCTAssertTrue(dates("Vat Savitri Vrat").contains(date), date)
        }
        for date in ["2023-06-03", "2024-06-21", "2025-06-10", "2028-06-06", "2029-06-25"] {
            XCTAssertTrue(dates("Vat Savitri Purnima").contains(date), date)
        }
        // In the Adhik Jyeshtha of 2026, and once.
        XCTAssertEqual(dates("Ganga Dussehra").filter { $0.hasPrefix("2026") }, ["2026-05-25"])
        XCTAssertTrue(dates("Rishi Panchami").contains("2027-09-04"))
        XCTAssertTrue(dates("Dhanteras").contains("2029-11-04"))
        // Twice in one year, eleven lunations apart from the next.
        XCTAssertEqual(dates("Pausha Purnima").filter { $0.hasPrefix("2028") }, ["2028-01-12", "2028-12-31"])
    }

    // MARK: - Everywhere

    private let everywhere = [
        City("Ujjain", "Asia/Kolkata", 23.1765, 75.7885), City("Kathmandu", "Asia/Kathmandu", 27.72, 85.32),
        City("New York", "America/New_York", 40.7128, -74.0060), City("Honolulu", "Pacific/Honolulu", 21.31, -157.86),
        City("Kiritimati", "Pacific/Kiritimati", 1.87, -157.47), City("Auckland", "Pacific/Auckland", -36.85, 174.76),
        City("Reykjavik", "Atlantic/Reykjavik", 64.15, -21.94), City("Tromso", "Europe/Oslo", 69.65, 18.96),
    ]

    /// Every festival comes round again in about a year, at every place: none is ever skipped,
    /// and none comes twice.
    func testNoFestivalIsEverMissing() async {
        for city in everywhere {
            let all = await festivals(city, (2025, 1), (2030, 12)).filter { $0.tradition != .vaishnava }
            for (name, days) in Dictionary(grouping: all, by: \.name) where !["Padmini Ekadashi", "Parama Ekadashi"].contains(name) {
                XCTAssertGreaterThanOrEqual(days.count, 5, "\(city.name) \(name)")
                for (one, next) in zip(days, days.dropFirst()) {
                    let gap = cal.dateComponents([.day], from: one.date, to: next.date).day!
                    XCTAssertTrue((340...395).contains(gap), "\(city.name) \(name): \(text(one.date)), then \(text(next.date))")
                }
            }
        }
    }

    /// Asked for a month at a time, as the calendar does, or a year at once.
    func testAMonthAtATimeGivesTheYear() async {
        for city in [everywhere[0], everywhere[2], everywhere[5]] {
            var months: [HinduFestival] = []
            for month in 1...12 { months += await festivals(city, (2026, month), (2026, month)) }
            let year = await festivals(city, (2026, 1), (2026, 12))
            XCTAssertEqual(rows(months), rows(year), city.name)
        }
    }
}
