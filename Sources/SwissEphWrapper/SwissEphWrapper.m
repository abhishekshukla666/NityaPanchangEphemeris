//
//  SwissEphWrapper.m
//  NityaPanchangam
//

#import "SwissEphWrapper.h"
#import "swephexp.h"

@implementation SwissEphWrapper

// Purnimanta tithi (1–30): Krishna Paksha 1–15, then Shukla Paksha 16–30.
//   1  = Krishna Pratipada  …  15 = Amavasya
//   16 = Shukla Pratipada   …  30 = Purnima
// Formula: shift elongation by 180° so that Purnima (180°) maps to the start of
// Krishna Paksha (tithi 1), then bucket into 12° slots.
- (int)calculateTithiNumberForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double sunPosition[6], moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(jd, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPosition, errorMessage);
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    double e = moonPosition[0] - sunPosition[0];
    if (e < 0) e += 360.0;
    return ((int)((e + 180.0) / 12.0) % 30) + 1;
}

- (NSDictionary *)calculateTithiForDate:(NSDate *)date latitude:(double)latitude longitude:(double)longitude {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    [calendar setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
    NSDateComponents *components = [calendar components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond) fromDate:date];
    double hourDecimal = components.hour + (components.minute / 60.0) + (components.second / 3600.0);
    double julianDayUTC = swe_julday((int)components.year, (int)components.month, (int)components.day, hourDecimal, SE_GREG_CAL);
    double sunPosition[6], moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(julianDayUTC, SE_SUN, SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPosition, errorMessage);
    swe_calc_ut(julianDayUTC, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    double sunLong = sunPosition[0];
    double moonLong = moonPosition[0];
    double angleDifference = moonLong - sunLong;
    if (angleDifference < 0) { angleDifference += 360.0; }
    int tithiNumber = ((int)((angleDifference + 180.0) / 12.0) % 30) + 1;
    double nakshatraLength = 360.0 / 27.0;
    int nakshatraNumber = (int)(moonLong / nakshatraLength) + 1;
    double combinedLong = sunLong + moonLong;
    if (combinedLong >= 360.0) { combinedLong -= 360.0; }
    int yogaNumber = (int)(combinedLong / nakshatraLength) + 1;
    int karanaNumber = (int)(angleDifference / 6.0) + 1;
    double searchJD = julianDayUTC;
    int currentTithi = tithiNumber;
    double stepInterval = 15.0 / 1440.0;
    while (currentTithi == tithiNumber) {
        searchJD += stepInterval;
        currentTithi = [self calculateTithiNumberForJulianDay:searchJD];
        if (searchJD > julianDayUTC + 2.0) { break; }
    }
    if (currentTithi != tithiNumber) {
        searchJD = NPRefineCrossing(searchJD - stepInterval, searchJD, tithiNumber,
                                    ^int(double jd) { return [self calculateTithiNumberForJulianDay:jd]; });
    }
    return @{
        @"julianDay":       @(julianDayUTC),
        @"tithiEndJD":      @(searchJD),
        @"tithiNumber":     @(tithiNumber),
        @"nakshatraNumber": @(nakshatraNumber),
        @"yogaNumber":      @(yogaNumber),
        @"karanaNumber":    @(karanaNumber)
    };
}

- (NSDictionary *)calculateSunriseSunsetForDate:(NSDate *)date latitude:(double)latitude longitude:(double)longitude {
    NSDate *startOfLocalDay = [[NSCalendar currentCalendar] startOfDayForDate:date];
    return [self calculateSunriseSunsetFromJulianDay:[self getJulianDayUTCFromDate:startOfLocalDay]
                        latitude:latitude longitude:longitude];
}

- (NSDictionary *)calculateSunriseSunsetFromJulianDay:(double)dayStartJD latitude:(double)latitude longitude:(double)longitude {
    swe_set_topo(longitude, latitude, 0);

    double riseTret[3]     = {0.0, 0.0, 0.0};
    double setTret[3]      = {0.0, 0.0, 0.0};
    double moonRiseTret[3] = {0.0, 0.0, 0.0};
    double moonSetTret[3]  = {0.0, 0.0, 0.0};

    char errorMessage[256];
    char starname[] = "";
    double geopos[3] = {longitude, latitude, 0.0};

    swe_rise_trans(dayStartJD, SE_SUN,  starname, SEFLG_SWIEPH, SE_CALC_RISE, geopos, 0.0, 0.0, riseTret,     errorMessage);
    swe_rise_trans(dayStartJD, SE_SUN,  starname, SEFLG_SWIEPH, SE_CALC_SET,  geopos, 0.0, 0.0, setTret,      errorMessage);
    swe_rise_trans(dayStartJD, SE_MOON, starname, SEFLG_SWIEPH, SE_CALC_RISE, geopos, 0.0, 0.0, moonRiseTret, errorMessage);
    swe_rise_trans(dayStartJD, SE_MOON, starname, SEFLG_SWIEPH, SE_CALC_SET,  geopos, 0.0, 0.0, moonSetTret,  errorMessage);

    return @{
        @"sunriseJD":  @(riseTret[0]),
        @"sunsetJD":   @(setTret[0]),
        @"moonriseJD": @(moonRiseTret[0]),
        @"moonsetJD":  @(moonSetTret[0])
    };
}

- (NPSunTimes)calculateSunTimesForDate:(NSDate *)date latitude:(double)latitude longitude:(double)longitude {
    NSDate *startOfLocalDay = [[NSCalendar currentCalendar] startOfDayForDate:date];
    return [self calculateSunTimesFromJulianDay:[self getJulianDayUTCFromDate:startOfLocalDay]
                   latitude:latitude longitude:longitude];
}

- (NPSunTimes)calculateSunTimesFromJulianDay:(double)dayStartJD latitude:(double)latitude longitude:(double)longitude {
    swe_set_topo(longitude, latitude, 0);

    double riseTret[3] = {0.0, 0.0, 0.0};
    double setTret[3]  = {0.0, 0.0, 0.0};

    char errorMessage[256];
    char starname[] = "";
    double geopos[3] = {longitude, latitude, 0.0};

    swe_rise_trans(dayStartJD, SE_SUN, starname, SEFLG_SWIEPH, SE_CALC_RISE, geopos, 0.0, 0.0, riseTret, errorMessage);
    swe_rise_trans(dayStartJD, SE_SUN, starname, SEFLG_SWIEPH, SE_CALC_SET,  geopos, 0.0, 0.0, setTret,  errorMessage);

    return (NPSunTimes){ .riseJD = riseTret[0], .setJD = setTret[0] };
}

// Newton-Raphson helper: refines an approximate Purnima JD (elongation = 180°).
// Converges in 5-7 iterations (synodic variability can cause up to ~12 h linear error).
static double refinePurnimaJD(SwissEphWrapper *self, double approxJD) {
    char errorMessage[256];
    double sunPos[6], moonPos[6];
    double purnimaJD = approxJD;
    for (int i = 0; i < 10; i++) {
        if (swe_calc_ut(purnimaJD, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos,  errorMessage) < 0) break;
        if (swe_calc_ut(purnimaJD, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPos, errorMessage) < 0) break;
        double e = moonPos[0] - sunPos[0];
        if (e < 0)    e += 360.0;
        double err = e - 180.0;
        if (err >  180.0) err -= 360.0;
        if (err < -180.0) err += 360.0;
        double correction = err * (29.53059 / 360.0);
        purnimaJD -= correction;
        if (fabs(correction) < 0.00001) break;
    }
    return purnimaJD;
}

// Newton-Raphson helper: refines an approximate Amavasya JD (elongation = 0°).
static double refineAmavasyaJD(SwissEphWrapper *self, double approxJD) {
    char errorMessage[256];
    double sunPos[6], moonPos[6];
    double amavJD = approxJD;
    for (int i = 0; i < 10; i++) {
        if (swe_calc_ut(amavJD, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos,  errorMessage) < 0) break;
        if (swe_calc_ut(amavJD, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPos, errorMessage) < 0) break;
        double e = moonPos[0] - sunPos[0];
        if (e < 0) e += 360.0;
        // Wrap to (−180, 180] so the correction direction is always correct near 0°/360°.
        if (e > 180.0) e -= 360.0;
        double correction = e * (29.53059 / 360.0);
        amavJD -= correction;
        if (fabs(correction) < 0.00001) break;
    }
    return amavJD;
}

/// Solar (Saura Mana): month = Sun's current sidereal rashi.
/// Same formula as the Purnimanta/Amanta but uses the Sun's position RIGHT NOW,
/// not at a Purnima. Mesha(Aries)→Vaishakha(2) … Meena(Pisces)→Chaitra(1).
/// Solar (Saura Mana): month = Sun's current sidereal rashi.
/// Same formula as the Purnimanta/Amanta but uses the Sun's position RIGHT NOW,
/// not at a Purnima. Mesha(Aries)→Vaishakha(2) … Meena(Pisces)→Chaitra(1).
- (int)calculateLunarMonthForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    char errorMessage[256];
    double sunPos[6];
    if (swe_calc_ut(jd, SE_SUN, SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos, errorMessage) < 0) return 0;
    int rashi = (int)(sunPos[0] / 30.0);   // 0=Mesha … 11=Meena
    return ((rashi + 1) % 12) + 1;         // Mesha→2(Vaishakha) … Meena→1(Chaitra)
}

// THE SOURCE OF TRUTH HELPER
// Calculates the true Amanta month and leap status for any given moment.
static void getAmantaMonthDetails(SwissEphWrapper *self, double jd, int *monthIndex, BOOL *isAdhik) {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    char errorMessage[256];
    double sunPos[6], moonPos[6];
    swe_calc_ut(jd, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos,  errorMessage);
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPos, errorMessage);

    double elongation = moonPos[0] - sunPos[0];
    if (elongation < 0) elongation += 360.0;
    
    // Find the Amavasya that ends this month, and the Amavasya that started it
    double degreesToNextAmav = 360.0 - elongation;
    if (degreesToNextAmav < 0.5) degreesToNextAmav = 360.0; // boundary safety
    
    double daysAhead = degreesToNextAmav * 29.53059 / 360.0;
    double nextAmavJD = refineAmavasyaJD(self, jd + daysAhead);
    double prevAmavJD = refineAmavasyaJD(self, nextAmavJD - 29.53059);

    // Get the Sun's Rashi at both boundaries
    double sunAtNext[6], sunAtPrev[6];
    swe_calc_ut(nextAmavJD, SE_SUN, SEFLG_SWIEPH | SEFLG_SIDEREAL, sunAtNext, errorMessage);
    swe_calc_ut(prevAmavJD, SE_SUN, SEFLG_SWIEPH | SEFLG_SIDEREAL, sunAtPrev, errorMessage);

    int rashiNext = (int)(sunAtNext[0] / 30.0);
    int rashiPrev = (int)(sunAtPrev[0] / 30.0);

    // The core Vedic definition of Leap vs Regular months (Zero Sankranti)
    if (rashiNext == rashiPrev) {
        *isAdhik = YES;
        *monthIndex = ((rashiNext + 2 - 1) % 12) + 1; // Takes name of upcoming transit
    } else {
        *isAdhik = NO;
        *monthIndex = ((rashiNext + 1 - 1) % 12) + 1; // Takes name of completed transit
    }
}

/// Purnimanta: month = Sun's rashi at the NEXT upcoming Purnima.
/// In Purnimanta, a month spans Krishna Paksha first then Shukla Paksha, and is
/// named after the Purnima that CLOSES it. Therefore the month is always
/// determined by the UPCOMING Purnima, regardless of current paksha.
/// Purnimanta Month Calculator
/// Purnimanta Month Calculator
- (int)calculatePurnimantaMonthForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    char errorMessage[256];
    double sunPos[6], moonPos[6];
    if (swe_calc_ut(jd, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos,  errorMessage) < 0) return 0;
    if (swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPos, errorMessage) < 0) return 0;
    
    double elongation = moonPos[0] - sunPos[0];
    if (elongation < 0) elongation += 360.0;
    
    int currentMonth;
    BOOL currentIsAdhik;
    getAmantaMonthDetails(self, jd, &currentMonth, &currentIsAdhik);
    
    if (elongation >= 180.0) {
        // KRISHNA PAKSHA: Takes the month name of the NEXT Amanta month
        double degreesToNextAmav = 360.0 - elongation;
        double daysToAmav = degreesToNextAmav * 29.53059 / 360.0;
        double nextMonthJD = jd + daysToAmav + 5.0; // Safely lands in next Shukla Paksha
        
        int nextMonth;
        BOOL nextIsAdhik;
        getAmantaMonthDetails(self, nextMonthJD, &nextMonth, &nextIsAdhik);
        return nextMonth;
    } else {
        // SHUKLA PAKSHA: Takes the month name of the CURRENT Amanta month
        return currentMonth;
    }
}

/// Adhik Maas: no solar Sankranti occurred between the bracketing Amavasyas (new moons).
/// Traditional definition (used by all panchangs for both Amanta and Purnimanta display):
/// if the Sun stays in the same rashi from one Amavasya to the next, the month is Adhik.
/// Using Purnima boundaries instead would miss 2026 Adhik Jyeshtha (May 17 – Jun 15).
/// Amanta Adhik Maas Flag
- (BOOL)calculateIsAdhikMaasForJulianDay:(double)jd {
    int currentMonth;
    BOOL currentIsAdhik;
    getAmantaMonthDetails(self, jd, &currentMonth, &currentIsAdhik);
    return currentIsAdhik;
}

/// Purnimanta Adhik Maas: a Purnimanta month is Adhik when the UPCOMING PURNIMA
/// (which closes the month) falls inside an Amanta Adhik window.
/// This is different from the Amanta check — the Purnimanta Adhik period ends at the
/// Purnima, so the next Purnimanta month gets a full ~29 days.
//- (BOOL)calculateIsPurnimantaAdhikMaasForJulianDay:(double)jd {
//    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
//    char errorMessage[256];
//    double sunPos[6], moonPos[6];
//    if (swe_calc_ut(jd, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPos,  errorMessage) < 0) return NO;
//    if (swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPos, errorMessage) < 0) return NO;
//    double elongation = moonPos[0] - sunPos[0];
//    if (elongation < 0) elongation += 360.0;
//    double degreesToNext = fmod(180.0 - elongation + 360.0, 360.0);
//    double daysAhead     = degreesToNext * 29.53059 / 360.0;
//    double nextPurnimaJD = refinePurnimaJD(self, jd + daysAhead);
//    return [self calculateIsAdhikMaasForJulianDay:nextPurnimaJD];
//}

/// Purnimanta Adhik Maas Flag
- (BOOL)calculateIsPurnimantaAdhikMaasForJulianDay:(double)jd {
    int currentMonth;
    BOOL currentIsAdhik;
    
    // CRITICAL FIX: In Purnimanta, BOTH halves (Shukla and Krishna) inherit
    // the Adhik status of the CURRENT underlying Amanta month!
    getAmantaMonthDetails(self, jd, &currentMonth, &currentIsAdhik);
    return currentIsAdhik;
}

/// Amanta month — a thin wrapper over the same source-of-truth helper
/// Purnimanta and the Amanta Adhik flag already call, so all three can never
/// disagree with each other.
- (int)calculateAmantaMonthForJulianDay:(double)jd {
    int month;
    BOOL isAdhik;
    getAmantaMonthDetails(self, jd, &month, &isAdhik);
    return month;
}

- (double)getJulianDayUTCFromDate:(NSDate *)date {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    [calendar setTimeZone:[NSTimeZone timeZoneWithAbbreviation:@"UTC"]];
    NSDateComponents *components = [calendar components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond) fromDate:date];
    double hourDecimal = components.hour + (components.minute / 60.0) + (components.second / 3600.0);
    return swe_julday((int)components.year, (int)components.month, (int)components.day, hourDecimal, SE_GREG_CAL);
}

- (NSDictionary *)calculateMuhuratsWithSunrise:(double)sunriseJD sunset:(double)sunsetJD weekday:(int)weekday {
    double dayDuration    = sunsetJD - sunriseJD;
    double muhuratLength15 = dayDuration / 15.0;
    double muhuratLength8  = dayDuration / 8.0;

    // ── Abhijit (8th of 15) ───────────────────────────────────────────────
    double abhijitStart = sunriseJD + 7.0 * muhuratLength15;
    double abhijitEnd   = abhijitStart + muhuratLength15;

    // ── Vijaya (11th of 15) ───────────────────────────────────────────────
    //
    // The eleventh of the day's fifteen, as Drik Panchang labels it: 1:53-2:36 PM at New
    // Delhi on 25 Nov 2026. This was the tenth, a muhurta early.
    double vijayaStart = sunriseJD + 10.0 * muhuratLength15;
    double vijayaEnd   = vijayaStart + muhuratLength15;

    // ── Rahu / Yama / Gulik (1/8 segments by weekday) ────────────────────
    //
    // Seven of the day's eight parts carry a lord, assigned from the lord of the weekday
    // itself and running in weekday order — Sun, Moon, Mars, Mercury, Jupiter, Venus,
    // Saturn — with the eighth belonging to no one. Gulika is Saturn's part and Yamaganda
    // is Jupiter's, and deriving both from that rather than trusting the tables is what
    // turned up the errors in them:
    //
    //   Sunday   parts 1-7 = Sun Moon Mars Mer Jup Ven Sat  -> Gulika 7, Yamaganda 5
    //   Monday             = Moon Mars Mer Jup Ven Sat Sun  -> Gulika 6, Yamaganda 4
    //   ... each descending by one until it wraps.
    //
    // Gulika held {6,5,4,3,2,1,7}, the right sequence rotated by a day, so every weekday
    // was an eighth of the day out — and Saturday, when Gulika is the first part right
    // after sunrise, pointed at the seventh instead, most of a day away. On a 06:00-18:00
    // day it read 15:00-16:30 where it should read 06:00-07:30. Yamaganda held
    // {5,4,3,2,7,6,1}, right until Thursday and then scrambled across the wrap.
    //
    // Rahu Kaal is not part of that scheme — its Sunday is the unowned eighth part — and
    // its table is the standard one, so it is left as it was.
    int rahuSegments[7]  = {8, 2, 7, 5, 6, 4, 3};
    int yamaSegments[7]  = {5, 4, 3, 2, 1, 7, 6};
    int gulikSegments[7] = {7, 6, 5, 4, 3, 2, 1};
    double rahuStart  = sunriseJD + (rahuSegments[weekday  - 1] - 1) * muhuratLength8;
    double rahuEnd    = rahuStart  + muhuratLength8;
    double yamaStart  = sunriseJD + (yamaSegments[weekday  - 1] - 1) * muhuratLength8;
    double yamaEnd    = yamaStart  + muhuratLength8;
    double gulikStart = sunriseJD + (gulikSegments[weekday - 1] - 1) * muhuratLength8;
    double gulikEnd   = gulikStart + muhuratLength8;

    // ── Brahma Muhurat: the night's fourteenth muhurta ───────────────────
    //
    // The night, sunset to sunrise, in fifteen muhurtas; Brahma Muhurat is the fourteenth,
    // the one before the last. Drik Panchang's times for New Delhi fit this to the minute in
    // December (5:04-5:58 AM, a 54-minute muhurta) and in June (4:04-4:44 AM, 40 minutes).
    // It was a fixed 96-48 minutes before sunrise, ten minutes late on a winter morning.
    //
    // The night before this sunrise is a day less this day's daylight, to well within a
    // minute: the day lengthens or shortens by a minute or two at most from one to the next.
    double nightDuration = 1.0 - dayDuration;
    double nightMuhurta  = nightDuration / 15.0;
    double brahmaStart = sunriseJD - 2.0 * nightMuhurta;
    double brahmaEnd   = sunriseJD - nightMuhurta;

    // Amrit Kaal is not a part of the day. It is worked out from the nakshatra, in the
    // repository -- see NakshatraWindows. It used to be the Amrit chaughariya under another
    // name, which put it on Yamaganda every Wednesday and on Rahu Kaal every Thursday.

    // ── Godhuli Muhurat: one ghati of the night, from sunset ─────────────
    //
    // A ghati of the night -- a thirtieth of it -- beginning as the Sun goes down. Drik
    // Panchang publishes no rule, and its times fit this: 27 minutes on a winter evening at
    // New Delhi (5:22-5:49 PM), 20 in June (7:21-7:41 PM), each starting a minute or two
    // before its sunset. The two minutes here are that lead, fitted to its times; every one
    // of ten dates checked, winter and summer, lands within a minute. It was 24 minutes either
    // side of sunset, starting twenty minutes early.
    double godhuliStart = sunsetJD - (2.0 / 1440.0);
    double godhuliEnd   = godhuliStart + nightDuration / 30.0;

    return @{
        @"abhijitStart":  @(abhijitStart),  @"abhijitEnd":  @(abhijitEnd),
        @"vijayaStart":   @(vijayaStart),   @"vijayaEnd":   @(vijayaEnd),
        @"rahuStart":     @(rahuStart),     @"rahuEnd":     @(rahuEnd),
        @"yamaStart":     @(yamaStart),     @"yamaEnd":     @(yamaEnd),
        @"gulikStart":    @(gulikStart),    @"gulikEnd":    @(gulikEnd),
        @"brahmaStart":   @(brahmaStart),   @"brahmaEnd":   @(brahmaEnd),
        @"godhuliStart":  @(godhuliStart),  @"godhuliEnd":  @(godhuliEnd),
    };
}

- (int)calculateMoonRashiForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    return (int)(moonPosition[0] / 30.0) + 1;
}

- (int)calculateNakshatraForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    return (int)(moonPosition[0] / 13.333333) + 1;
}

- (int)calculateYogaForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double sunPosition[6], moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(jd, SE_SUN, SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPosition, errorMessage);
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    double totalLongitude = sunPosition[0] + moonPosition[0];
    if (totalLongitude >= 360.0) { totalLongitude -= 360.0; }
    return (int)(totalLongitude / 13.333333) + 1;
}

// Refines a coarse end time to the second.
//
// The scans below step in fifteen-minute jumps and stop at the first sample that
// no longer holds the starting value, so what they return is the true crossing
// rounded UP to that grid — measured across 240 transitions it ran 7.3 minutes
// late on average and as much as 14.9. Every end time the app prints came from
// one of them, the tithi-end capsule on the dashboard included.
//
// The crossing is bracketed by the last sample that held and the first that did
// not, so twenty halvings of that fifteen-minute window land inside a
// millisecond. Cheap beside the scan itself, which is up to 144 ephemeris calls.
//
// Returns the far side of the bracket, not its midpoint. An end time has to be
// an instant at which the limb has *actually* changed: callers walk a day by
// taking one period's end as the next one's start, and a midpoint sitting on the
// boundary can still read as the old value, leaving the walk stuck on the same
// period forever. computeBhadraKaal did exactly that. The far side is at most a
// millisecond past the true crossing, which no displayed time can show.
typedef int (^NPLimbValue)(double);
static double NPRefineCrossing(double lastHolding, double firstNotHolding,
                               int startingValue, NPLimbValue valueAt) {
    double lo = lastHolding, hi = firstNotHolding;
    for (int i = 0; i < 20; i++) {
        double mid = (lo + hi) / 2.0;
        if (valueAt(mid) == startingValue) { lo = mid; } else { hi = mid; }
    }
    return hi;
}

- (double)calculateNakshatraEndTimeForJulianDay:(double)startJD {
    int startingNakshatra = [self calculateNakshatraForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchNakshatra = startingNakshatra;
    while (searchNakshatra == startingNakshatra) {
        searchJD += step;
        searchNakshatra = [self calculateNakshatraForJulianDay:searchJD];
        if (searchJD > startJD + 1.5) { return searchJD; }
    }
    return NPRefineCrossing(searchJD - step, searchJD, startingNakshatra,
                            ^int(double jd) { return [self calculateNakshatraForJulianDay:jd]; });
}

// The same search run backwards, for when a nakshatra BEGAN.
//
// Ganda Moola is the Moon in one of six nakshatras, so it is a period like the
// others on the advisory card, and its start is a crossing rather than the
// sunrise of whichever day first noticed it.
- (double)calculateNakshatraStartTimeForJulianDay:(double)startJD {
    int startingNakshatra = [self calculateNakshatraForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchNakshatra = startingNakshatra;
    while (searchNakshatra == startingNakshatra) {
        searchJD -= step;
        searchNakshatra = [self calculateNakshatraForJulianDay:searchJD];
        if (searchJD < startJD - 1.5) { return searchJD; }
    }
    return NPRefineCrossing(searchJD + step, searchJD, startingNakshatra,
                            ^int(double jd) { return [self calculateNakshatraForJulianDay:jd]; });
}

- (double)calculateMoonRashiEndTimeForJulianDay:(double)startJD {
    int startingRashi = [self calculateMoonRashiForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchRashi = startingRashi;
    while (searchRashi == startingRashi) {
        searchJD += step;
        searchRashi = [self calculateMoonRashiForJulianDay:searchJD];
        if (searchJD > startJD + 3.0) { return searchJD; }
    }
    return NPRefineCrossing(searchJD - step, searchJD, startingRashi,
                            ^int(double jd) { return [self calculateMoonRashiForJulianDay:jd]; });
}

// The same search run backwards, for when the Moon's current sign BEGAN.
//
// Panchak is the Moon's passage through Kumbha and Meena, so its start is the
// instant the Moon entered Kumbha — which is usually before the sunrise of the
// day that first reports it. A period cannot be stated from a day flag.
//
// Three days of cap, matching the forward search: the Moon crosses a sign in
// about two and a quarter.
- (double)calculateMoonRashiStartTimeForJulianDay:(double)startJD {
    int startingRashi = [self calculateMoonRashiForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchRashi = startingRashi;
    while (searchRashi == startingRashi) {
        searchJD -= step;
        searchRashi = [self calculateMoonRashiForJulianDay:searchJD];
        if (searchJD < startJD - 3.0) { return searchJD; }
    }
    return NPRefineCrossing(searchJD + step, searchJD, startingRashi,
                            ^int(double jd) { return [self calculateMoonRashiForJulianDay:jd]; });
}

- (double)calculateYogaEndTimeForJulianDay:(double)startJD {
    int startingYoga = [self calculateYogaForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchYoga = startingYoga;
    while (searchYoga == startingYoga) {
        searchJD += step;
        searchYoga = [self calculateYogaForJulianDay:searchJD];
        if (searchJD > startJD + 1.5) { return searchJD; }
    }
    return NPRefineCrossing(searchJD - step, searchJD, startingYoga,
                            ^int(double jd) { return [self calculateYogaForJulianDay:jd]; });
}

// Karana (half-tithi, 1–60 per lunar month) — same Sun/Moon elongation used by
// calculateTithiForDate:, just as a reusable per-instant primitive so a karana
// boundary can be searched for independently of a tithi calculation.
- (int)calculateKaranaForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double sunPosition[6], moonPosition[6];
    char errorMessage[256];
    swe_calc_ut(jd, SE_SUN,  SEFLG_SWIEPH | SEFLG_SIDEREAL, sunPosition, errorMessage);
    swe_calc_ut(jd, SE_MOON, SEFLG_SWIEPH | SEFLG_SIDEREAL, moonPosition, errorMessage);
    double e = moonPosition[0] - sunPosition[0];
    if (e < 0) e += 360.0;
    return (int)(e / 6.0) + 1;
}

// A karana is half a tithi (~10–13h in practice), much shorter than a
// nakshatra/yoga — capped well below their 1.5-day search window.
- (double)calculateKaranaEndTimeForJulianDay:(double)startJD {
    int startingKarana = [self calculateKaranaForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchKarana = startingKarana;
    while (searchKarana == startingKarana) {
        searchJD += step;
        searchKarana = [self calculateKaranaForJulianDay:searchJD];
        if (searchJD > startJD + 0.833) { return searchJD; }
    }
    return NPRefineCrossing(searchJD - step, searchJD, startingKarana,
                            ^int(double jd) { return [self calculateKaranaForJulianDay:jd]; });
}

// The same search run backwards, for when a karana BEGAN.
//
// Bhadra used to find its start by stepping back in fifteen-minute hops and
// stopping on the last grid point still inside the karana, which is accurate
// only to a quarter of an hour — and worse, the grid is anchored to whichever
// sunrise the scan started from, so two consecutive days reported starts
// thirteen minutes apart for the SAME Bhadra. A warning whose start time moves
// depending on which day you read it from is not a warning anyone can plan
// around.
//
// The bracket is passed the same way round as the forward case — the holding
// side first — so the refiner's own invariant is unchanged; only the direction
// of the walk differs. What comes back is the crossing to within a
// millisecond, which is closer than any displayed time can show.
- (double)calculateKaranaStartTimeForJulianDay:(double)startJD {
    int startingKarana = [self calculateKaranaForJulianDay:startJD];
    double step = 15.0 / (24.0 * 60.0);
    double searchJD = startJD;
    int searchKarana = startingKarana;
    while (searchKarana == startingKarana) {
        searchJD -= step;
        searchKarana = [self calculateKaranaForJulianDay:searchJD];
        // A karana runs 10-13 hours; 0.833 of a day is the same cap the forward
        // search uses, and reaching it means something is wrong rather than
        // that the karana is unusually long.
        if (searchJD < startJD - 0.833) { return searchJD; }
    }
    return NPRefineCrossing(searchJD + step, searchJD, startingKarana,
                            ^int(double jd) { return [self calculateKaranaForJulianDay:jd]; });
}

// MARK: - Navagraha (9 Planet) Positions

- (NSArray<NSDictionary *> *)calculatePlanetPositionsForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    // SEFLG_SPEED fills pos[3] with daily motion in longitude. A negative
    // value is Vakri (retrograde) — apparent backward motion against the
    // zodiac. Without the flag pos[3] is not populated.
    long flags = SEFLG_SWIEPH | SEFLG_SIDEREAL | SEFLG_SPEED;
    char errorMessage[256];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:9];

    // SE planet IDs for the 7 classical planets
    int seIds[7] = { SE_SUN, SE_MOON, SE_MARS, SE_MERCURY, SE_JUPITER, SE_VENUS, SE_SATURN };

    for (int i = 0; i < 7; i++) {
        double pos[6];
        swe_calc_ut(jd, seIds[i], flags, pos, errorMessage);
        double lon = pos[0];
        while (lon <   0) lon += 360.0;
        while (lon >= 360) lon -= 360.0;
        int rashi = (int)(lon / 30.0) + 1;
        double deg = fmod(lon, 30.0);
        [result addObject:@{
            @"planetIndex":  @(i),
            @"longitude":    @(lon),
            @"rashiNumber":  @(rashi),
            @"degrees":      @(deg),
            @"isRetrograde": @(pos[3] < 0),
            // The magnitude as well as the sign. Cheshta Bala is graded on how
            // fast a graha is moving against its own mean motion, so the number
            // the retrograde test throws away is the number that reading needs.
            @"speed":        @(pos[3])
        }];
    }

    // Rahu — Mean North Node (index 7)
    double rahuPos[6];
    swe_calc_ut(jd, SE_MEAN_NODE, flags, rahuPos, errorMessage);
    double rahuLon = rahuPos[0];
    while (rahuLon <   0) rahuLon += 360.0;
    while (rahuLon >= 360) rahuLon -= 360.0;
    int rahuRashi = (int)(rahuLon / 30.0) + 1;
    // The mean node always moves backward, so Rahu is perpetually Vakri.
    // Read from the computed speed rather than hard-coded, so it stays true
    // to whatever node model the flags select.
    BOOL rahuRetrograde = rahuPos[3] < 0;
    [result addObject:@{
        @"planetIndex":  @(7),
        @"longitude":    @(rahuLon),
        @"rashiNumber":  @(rahuRashi),
        @"degrees":      @(fmod(rahuLon, 30.0)),
        @"isRetrograde": @(rahuRetrograde),
        @"speed":        @(rahuPos[3])
    }];

    // Ketu — South Node = Rahu + 180° (index 8)
    double ketuLon = fmod(rahuLon + 180.0, 360.0);
    int ketuRashi = (int)(ketuLon / 30.0) + 1;
    // Ketu is Rahu's opposite point, so it shares Rahu's direction.
    [result addObject:@{
        @"planetIndex":  @(8),
        @"longitude":    @(ketuLon),
        @"rashiNumber":  @(ketuRashi),
        @"degrees":      @(fmod(ketuLon, 30.0)),
        @"isRetrograde": @(rahuRetrograde),
        // Ketu is Rahu's opposite point, so it moves at Rahu's speed, not its
        // negation: both travel backward together.
        @"speed":        @(rahuPos[3])
    }];

    return [result copy];
}

// MARK: - Declination (kranti)

// SEFLG_EQUATORIAL swaps the returned frame: pos[0] becomes right ascension and
// pos[1] the declination, in place of longitude and latitude. NOT combined with
// SEFLG_SIDEREAL -- declination is measured from the celestial equator, which the
// ayanamsa does not move, and asking for both is a contradiction rather than a
// refinement.
- (NSDictionary<NSNumber *, NSNumber *> *)calculateDeclinationsForJulianDay:(double)jd {
    long flags = SEFLG_SWIEPH | SEFLG_EQUATORIAL;
    char errorMessage[256];
    NSMutableDictionary *result = [NSMutableDictionary dictionaryWithCapacity:7];

    int seIds[7] = { SE_SUN, SE_MOON, SE_MARS, SE_MERCURY, SE_JUPITER, SE_VENUS, SE_SATURN };
    for (int i = 0; i < 7; i++) {
        double pos[6];
        if (swe_calc_ut(jd, seIds[i], flags, pos, errorMessage) < 0) continue;
        result[@(i)] = @(pos[1]);
    }
    return [result copy];
}

// MARK: - Uranus, Neptune, Pluto

// Their own call, not appended to calculatePlanetPositionsForJulianDay:. That
// array is the Navagraha, and it is read by code that reasons about the nine —
// a dasha lord, a sign lordship, a hora. Three more bodies quietly appearing in
// it would be found by all of that rather than only by the screens meant to
// show them.
- (NSArray<NSDictionary *> *)calculateOuterPlanetPositionsForJulianDay:(double)jd {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    long flags = SEFLG_SWIEPH | SEFLG_SIDEREAL | SEFLG_SPEED;
    char errorMessage[256];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:3];

    int seIds[3] = { SE_URANUS, SE_NEPTUNE, SE_PLUTO };
    for (int i = 0; i < 3; i++) {
        double pos[6];
        swe_calc_ut(jd, seIds[i], flags, pos, errorMessage);
        double lon = pos[0];
        while (lon <    0.0) { lon += 360.0; }
        while (lon >= 360.0) { lon -= 360.0; }
        [result addObject:@{
            @"planetIndex":  @(9 + i),
            @"longitude":    @(lon),
            @"rashiNumber":  @((int)(lon / 30.0) + 1),
            @"degrees":      @(fmod(lon, 30.0)),
            // All three are retrograde for roughly five months of every year,
            // which is most of what there is to say about their motion.
            @"isRetrograde": @(pos[3] < 0),
            @"speed":        @(pos[3])
        }];
    }
    return [result copy];
}

// MARK: - Rashi Parivartan (a graha's next sign change)

// The nine grahas' greatest apparent speed in longitude, degrees per day, with a
// little headroom. These are what make the scan below cheap: a graha cannot
// leave its sign sooner than (degrees to the nearest boundary) / (its top
// speed), so the search can stride that far without any risk of stepping over a
// crossing. In the middle of a sign that lets Saturn jump a hundred days at a
// time, and it closes to minutes as a boundary approaches — a fixed step fine
// enough for the Moon would have cost eight thousand ephemeris calls for
// Saturn's three-year worst case.
//
// Both directions count. A retrograde graha leaves through the boundary behind
// it, so the stride is measured to whichever boundary is nearer.
static const double NPMaxSpeedDegreesPerDay[12] = {
    1.05,   // Sun
    15.40,  // Moon
    0.85,   // Mars
    2.30,   // Mercury
    0.26,   // Jupiter
    1.30,   // Venus
    0.14,   // Saturn
    0.06,   // Rahu — the mean node moves uniformly
    0.06,   // Ketu
    0.07,   // Uranus
    0.05,   // Neptune
    0.05    // Pluto
};

// How far forward to look for a sign change, in days.
//
// The nine never need more than three years: Saturn is the slowest of them, and
// a retrograde loop across a boundary can hold it in one sign for about that
// long. The modern three are a different order of slow — Uranus spends seven
// years in a sign, Neptune fourteen, and Pluto anywhere from twelve to thirty
// depending on where in its lopsided orbit it is. Thirty-three years covers the
// worst of that, and costs nothing to search: the stride below is measured in
// degrees to the boundary over top speed, so Pluto crosses the middle of a sign
// in strides of nearly a year.
static double NPRashiSearchWindowDays(int planetIndex) {
    return planetIndex >= 9 ? 12000.0 : 1200.0;
}

- (double)calculatePlanetLongitudeForPlanet:(int)planetIndex julianDay:(double)jd {
    if (planetIndex < 0 || planetIndex > 11) { return -1.0; }
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    long flags = SEFLG_SWIEPH | SEFLG_SIDEREAL | SEFLG_SPEED;
    char errorMessage[256];
    double pos[6];

    // Same order as calculatePlanetPositionsForJulianDay:, which is not the
    // Swiss Ephemeris' own — Mars precedes Mercury here.
    int seIds[7] = { SE_SUN, SE_MOON, SE_MARS, SE_MERCURY, SE_JUPITER, SE_VENUS, SE_SATURN };
    int outerIds[3] = { SE_URANUS, SE_NEPTUNE, SE_PLUTO };
    int seId;
    if (planetIndex < 7)       { seId = seIds[planetIndex]; }
    else if (planetIndex < 9)  { seId = SE_MEAN_NODE; }
    else                       { seId = outerIds[planetIndex - 9]; }

    swe_calc_ut(jd, seId, flags, pos, errorMessage);
    double lon = pos[0];
    // Ketu is Rahu's opposite point, computed rather than looked up.
    if (planetIndex == 8) { lon += 180.0; }
    while (lon <    0.0) { lon += 360.0; }
    while (lon >= 360.0) { lon -= 360.0; }
    return lon;
}

- (double)calculateRashiChangeJDForPlanet:(int)planetIndex fromJulianDay:(double)startJD {
    if (planetIndex < 0 || planetIndex > 11) { return 0.0; }

    int (^rashiAt)(double) = ^int(double jd) {
        return (int)([self calculatePlanetLongitudeForPlanet:planetIndex julianDay:jd] / 30.0) + 1;
    };

    int startingRashi = rashiAt(startJD);
    double maxSpeed = NPMaxSpeedDegreesPerDay[planetIndex];
    double searchJD = startJD;
    double limitJD  = startJD + NPRashiSearchWindowDays(planetIndex);

    while (searchJD < limitJD) {
        double lon = [self calculatePlanetLongitudeForPlanet:planetIndex julianDay:searchJD];
        double intoSign = fmod(lon, 30.0);
        double toNearestBoundary = fmin(intoSign, 30.0 - intoSign);
        // A minute's floor so a graha sitting exactly on a boundary still
        // advances; without it the stride is zero and the loop never ends.
        double stride = fmax(toNearestBoundary / maxSpeed, 1.0 / 1440.0);

        double nextJD = searchJD + stride;
        if (rashiAt(nextJD) != startingRashi) {
            return NPRefineCrossing(searchJD, nextJD, startingRashi, rashiAt);
        }
        searchJD = nextJD;
    }
    return 0.0;
}

// MARK: - Ascendant (Lagna)

- (double)calculateAscendantAtJD:(double)jd latitude:(double)lat longitude:(double)lon {
    swe_set_sid_mode(SE_SIDM_LAHIRI, 0, 0);
    double cusps[13] = {0};
    double ascmc[10] = {0};
    // Whole Sign houses — Vedic standard; ascmc[0] is the sidereal Ascendant degree
    swe_houses_ex(jd, SEFLG_SIDEREAL, lat, lon, 'W', cusps, ascmc);
    double asc = ascmc[0];
    while (asc <    0.0) asc += 360.0;
    while (asc >= 360.0) asc -= 360.0;
    return asc;
}

// MARK: - Eclipses (Grahan)
//
// Both use the *_when_loc variants rather than *_when_glob. The global search
// finds every eclipse on Earth; the local search finds only those actually
// visible from the given place and returns local contact times. That is the
// distinction the app needs, because Sutak is observed only where the eclipse
// is visible — reporting a Chilean eclipse to a user in Ujjain would imply an
// observance that does not apply.
//
// Swiss Ephemeris requires tret[10] and attr[20]; both are oversized here so a
// future flag that writes further into the arrays cannot overflow the stack.

- (nullable NSDictionary *)nextSolarEclipseVisibleFromJD:(double)startJD
                                                latitude:(double)lat
                                               longitude:(double)lon
                                             maxDaysAhead:(double)maxDays {
    // geopos is longitude-first, then latitude, then altitude in metres.
    double geopos[3] = { lon, lat, 0.0 };
    double tret[20]  = {0};
    double attr[20]  = {0};
    char errorMessage[256] = {0};

    int32 result = swe_sol_eclipse_when_loc(startJD, SEFLG_SWIEPH, geopos, tret, attr, 0, errorMessage);
    if (result < 0) { return nil; }

    double maxJD = tret[0];
    // The local search will happily run years ahead to find a visible eclipse;
    // anything past the caller's window is not an answer they asked for.
    if (maxJD <= 0 || maxJD > startJD + maxDays) { return nil; }

    return @{
        @"maxJD":           @(maxJD),
        @"firstContactJD":  @(tret[1]),
        @"secondContactJD": @(tret[2]),
        @"thirdContactJD":  @(tret[3]),
        @"fourthContactJD": @(tret[4]),
        @"isTotal":         @((result & SE_ECL_TOTAL)   != 0),
        @"isAnnular":       @((result & (SE_ECL_ANNULAR | SE_ECL_ANNULAR_TOTAL)) != 0),
        @"isPartial":       @((result & SE_ECL_PARTIAL) != 0),
        // attr[0] is the fraction of the solar diameter covered at this place.
        @"magnitude":       @(attr[0]),
        @"isVisible":       @YES
    };
}

- (nullable NSDictionary *)nextLunarEclipseVisibleFromJD:(double)startJD
                                                latitude:(double)lat
                                               longitude:(double)lon
                                             maxDaysAhead:(double)maxDays {
    double geopos[3] = { lon, lat, 0.0 };
    double tret[20]  = {0};
    double attr[20]  = {0};
    char errorMessage[256] = {0};

    int32 result = swe_lun_eclipse_when_loc(startJD, SEFLG_SWIEPH, geopos, tret, attr, 0, errorMessage);
    if (result < 0) { return nil; }

    double maxJD = tret[0];
    if (maxJD <= 0 || maxJD > startJD + maxDays) { return nil; }

    // Lunar tret layout differs from solar: [1] is unused, the phases start at [2].
    return @{
        @"maxJD":             @(maxJD),
        @"partialBeginJD":    @(tret[2]),
        @"partialEndJD":      @(tret[3]),
        @"totalBeginJD":      @(tret[4]),
        @"totalEndJD":        @(tret[5]),
        @"penumbralBeginJD":  @(tret[6]),
        @"penumbralEndJD":    @(tret[7]),
        @"isTotal":           @((result & SE_ECL_TOTAL)     != 0),
        @"isPartial":         @((result & SE_ECL_PARTIAL)   != 0),
        @"isPenumbral":       @((result & SE_ECL_PENUMBRAL) != 0),
        // Two magnitudes, and which one is meaningful depends on the eclipse:
        // attr[0] is umbral, attr[1] penumbral. A penumbral eclipse never enters
        // the umbra, so its attr[0] is legitimately 0 — reporting that as "the"
        // magnitude would make a real eclipse look like a null result.
        @"umbralMagnitude":    @(attr[0]),
        @"penumbralMagnitude": @(attr[1]),
        @"isVisible":          @YES
    };
}

@end
