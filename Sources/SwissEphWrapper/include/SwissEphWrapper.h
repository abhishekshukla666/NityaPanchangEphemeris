//
//  SwissEphWrapper.h
//  NityaPanchangam
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Sunrise and sunset as Julian Days; 0 where the event does not occur.
typedef struct {
    double riseJD;
    double setJD;
} NPSunTimes;

@interface SwissEphWrapper : NSObject

/// Purnimanta tithi number (1–30): Krishna 1–15 (1=Pratipada … 15=Amavasya),
/// then Shukla 16–30 (16=Pratipada … 30=Purnima).
- (int)calculateTithiNumberForJulianDay:(double)jd;
- (NSDictionary *)calculateTithiForDate:(NSDate *)date
                               latitude:(double)latitude
                              longitude:(double)longitude;

- (NSDictionary *)calculateSunriseSunsetForDate:(NSDate *)date
                                       latitude:(double)latitude
                                      longitude:(double)longitude;

/// The same, for the day that begins at `dayStartJD`: the first of each after that instant.
///
/// The ...ForDate: methods begin the day at the DEVICE's midnight, whatever date they are given,
/// which is right only for a place on the device's clock. A place's own day is asked for here.
- (NSDictionary *)calculateSunriseSunsetFromJulianDay:(double)dayStartJD
                                             latitude:(double)latitude
                                            longitude:(double)longitude;

/// Sunrise and sunset only — no moon.
///
/// calculateSunriseSunsetForDate issues four swe_rise_trans searches, and the
/// moon pair is about 60% of its cost. Of its seventeen call sites in
/// EphemerisPanchaangRepository exactly one reads the moon, and a month scan
/// makes tens of these calls, so the rest use this. Returns a struct rather
/// than a dictionary to keep the boxing out of that loop.
- (NPSunTimes)calculateSunTimesForDate:(NSDate *)date
                              latitude:(double)latitude
                             longitude:(double)longitude;

/// See calculateSunriseSunsetFromJulianDay.
- (NPSunTimes)calculateSunTimesFromJulianDay:(double)dayStartJD
                                    latitude:(double)latitude
                                   longitude:(double)longitude;

/// Solar month (Saura Mana): Sun's current sidereal rashi → 1–12 (Chaitra=1…Phalguna=12).
- (int)calculateLunarMonthForJulianDay:(double)jd;

/// Purnimanta month: Sun's rashi at the NEXT upcoming Purnima → 1–12.
/// The upcoming Purnima always closes the current Purnimanta month, regardless of paksha.
- (int)calculatePurnimantaMonthForJulianDay:(double)jd;

/// Amanta month → 1–12. A thin wrapper over the same Amavasya-boundary source
/// of truth calculatePurnimantaMonthForJulianDay: and
/// calculateIsAdhikMaasForJulianDay: already use, so all three can never
/// disagree with each other.
- (int)calculateAmantaMonthForJulianDay:(double)jd;

/// Amanta Adhik Maas: no Sankranti between the two Amavasyas bracketing the current date.
/// Use this for Amanta and Solar calendar display.
- (BOOL)calculateIsAdhikMaasForJulianDay:(double)jd;

/// Purnimanta Adhik Maas: checks whether the upcoming Purnima (which closes the current
/// Purnimanta month) falls within an Amanta Adhik window.
/// This is the correct criterion for Purnimanta display: the Adhik period ends at the
/// Purnima (not the Amavasya), giving a full-length regular month immediately after.
- (BOOL)calculateIsPurnimantaAdhikMaasForJulianDay:(double)jd;

- (double)getJulianDayUTCFromDate:(NSDate *)date;

- (int)calculateYogaForJulianDay:(double)jd;
- (int)calculateNakshatraForJulianDay:(double)jd;
- (double)calculateNakshatraEndTimeForJulianDay:(double)startJD;
/// When the nakshatra holding at `startJD` began. The mirror of the end search
/// above, so Ganda Moola can state its start rather than the sunrise it was
/// first noticed at.
- (double)calculateNakshatraStartTimeForJulianDay:(double)startJD;

- (NSDictionary *)calculateMuhuratsWithSunrise:(double)sunriseJD sunset:(double)sunsetJD weekday:(int)weekday;
- (double)calculateYogaEndTimeForJulianDay:(double)startJD;
- (int)calculateMoonRashiForJulianDay:(double)jd;

/// When the Moon leaves the sign it is in at `startJD`.
///
/// Searched over three days rather than the day and a half the nakshatra and
/// yoga scans use: a rashi is 30 degrees against a nakshatra's 13 degrees 20,
/// and the Moon covers about 13.2 degrees a day, so it sits in one sign for
/// roughly two and a quarter days. A day-and-a-half window would miss the
/// crossing outright and report the end of the search instead.
- (double)calculateMoonRashiEndTimeForJulianDay:(double)startJD;
/// When the Moon's current sign began. The mirror of the end search above, and
/// what lets Panchak state the moment the Moon entered Kumbha rather than the
/// sunrise it was first noticed at.
- (double)calculateMoonRashiStartTimeForJulianDay:(double)startJD;

- (int)calculateKaranaForJulianDay:(double)jd;
- (double)calculateKaranaEndTimeForJulianDay:(double)startJD;
/// When the karana holding at `startJD` began. The mirror of the end search
/// above, and the only way to state a Bhadra's start without rounding it.
- (double)calculateKaranaStartTimeForJulianDay:(double)startJD;

/// Returns an array of 9 NSDictionary objects (one per Navagraha).
/// Each dict has: planetIndex (0–8), longitude (0–360), rashiNumber (1–12), degreesInSign (0–30).
- (NSArray<NSDictionary *> *)calculatePlanetPositionsForJulianDay:(double)jd;

/// Uranus, Neptune and Pluto — three NSDictionary objects shaped exactly like
/// `calculatePlanetPositionsForJulianDay:`, with planetIndex 9, 10 and 11.
///
/// Separate from the Navagraha call on purpose: that array is read by code that
/// reasons about the nine, and no classical rule has a place for these three.
- (NSArray<NSDictionary *> *)calculateOuterPlanetPositionsForJulianDay:(double)jd;

/// Declination (kranti) in degrees for the seven classical grahas, keyed by the
/// same planet indices 0-6. North is positive.
///
/// Its own call rather than a field on the position dictionary, for the reason
/// the outer planets have their own: that dictionary is built for every panchang
/// day, and this needs a second ephemeris pass per graha. Only Ayana Bala wants
/// it, and that is computed once for a birth chart.
///
/// Read from the ephemeris with SEFLG_EQUATORIAL rather than derived from the
/// longitude already in hand. The textbook route -- sin(decl) = sin(obliquity) x
/// sin(tropical longitude) -- assumes the body sits exactly on the ecliptic, and
/// the Moon can be five degrees off it. It would also need the ayanamsa added
/// back to undo the sidereal correction, which is an extra place to be wrong.
- (NSDictionary<NSNumber *, NSNumber *> *)calculateDeclinationsForJulianDay:(double)jd;

/// The graha's sidereal longitude (0–360) at `jd`, by the same planet indices
/// `calculatePlanetPositionsForJulianDay:` uses — 0 Sun, 1 Moon, 2 Mars,
/// 3 Mercury, 4 Jupiter, 5 Venus, 6 Saturn, 7 Rahu, 8 Ketu. Returns -1 for an
/// index outside those nine.
- (double)calculatePlanetLongitudeForPlanet:(int)planetIndex julianDay:(double)jd;

/// When the graha next changes rashi — Rashi Parivartan — as a Julian Day, or 0
/// if it does not within the search window.
///
/// The window has to cover the worst case, which is not the average: Saturn
/// crosses a sign in about two and a half years, but a retrograde loop
/// straddling the boundary can hold it there for three. So the search runs to
/// 1200 days for every graha and reports nothing rather than guessing.
- (double)calculateRashiChangeJDForPlanet:(int)planetIndex fromJulianDay:(double)startJD;

/// Returns the sidereal Ascendant (Lagna) longitude in degrees (0–360) using Lahiri ayanamsha.
- (double)calculateAscendantAtJD:(double)jd latitude:(double)lat longitude:(double)lon;

#pragma mark - Eclipses (Grahan)

/// Next solar eclipse VISIBLE FROM the given place, searching forward from `startJD`.
///
/// Uses swe_sol_eclipse_when_loc, which is the location-aware search: it returns
/// only eclipses actually visible at that latitude/longitude, and reports the
/// local contact times rather than global ones. This is the distinction that
/// matters for observance — Sutak is kept only where the eclipse is visible.
///
/// Returns nil if none is found inside the search window. Otherwise a dict with:
///   maxJD, firstContactJD, secondContactJD, thirdContactJD, fourthContactJD (double)
///   — second/third are 0 when the eclipse is not total/annular at this place.
///   isTotal, isAnnular, isPartial (BOOL)
///   magnitude (double), isVisible (BOOL — always YES for this call)
- (nullable NSDictionary *)nextSolarEclipseVisibleFromJD:(double)startJD
                                                latitude:(double)lat
                                               longitude:(double)lon
                                             maxDaysAhead:(double)maxDays;

/// Next lunar eclipse VISIBLE FROM the given place, searching forward from `startJD`.
///
/// Uses swe_lun_eclipse_when_loc. A lunar eclipse is visible wherever the Moon is
/// above the horizon during it, so this can differ from the solar case in how much
/// of the event is observable locally.
///
/// Returns nil if none is found. Otherwise a dict with:
///   maxJD, partialBeginJD, partialEndJD, totalBeginJD, totalEndJD,
///   penumbralBeginJD, penumbralEndJD (double) — 0 where the phase does not occur
///   isTotal, isPartial, isPenumbral (BOOL)
///   magnitude (double), isVisible (BOOL)
- (nullable NSDictionary *)nextLunarEclipseVisibleFromJD:(double)startJD
                                                latitude:(double)lat
                                               longitude:(double)lon
                                             maxDaysAhead:(double)maxDays;

@end

NS_ASSUME_NONNULL_END
