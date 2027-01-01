#import "TLTLunar.h"
#include <math.h>

// The astronomical method of Hồ Ngọc Đức (https://www.informatik.uni-leipzig.de/~duc/amlich/)

static const double kTimeZone = 7.0;
static const double kDegree = M_PI / 180;
static const double kSynodicMonth = 29.530588853;

// Julian day number of a Gregorian date
static long julianDay(int day, int month, int year) {
    long a = (14 - month) / 12, y = year + 4800 - a, m = month + 12 * a - 3;
    return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045;
}

// The day on which the k-th new moon after 1900-01-01 falls
static long newMoonDay(long k) {
    double T = k / 1236.85, T2 = T * T, T3 = T2 * T;
    double jd = 2415020.75933 + 29.53058868 * k + 0.0001178 * T2 - 0.000000155 * T3;
    jd += 0.00033 * sin((166.56 + 132.87 * T - 0.009173 * T2) * kDegree);
    double M = (359.2242 + 29.10535608 * k - 0.0000333 * T2 - 0.00000347 * T3) * kDegree;   // Sun's mean anomaly
    double Mp = (306.0253 + 385.81691806 * k + 0.0107306 * T2 + 0.00001236 * T3) * kDegree; // Moon's mean anomaly
    double F = (21.2964 + 390.67050646 * k - 0.0016528 * T2 - 0.00000239 * T3) * kDegree;   // Moon's argument of latitude
    double C = (0.1734 - 0.000393 * T) * sin(M) + 0.0021 * sin(2 * M)
             - 0.4068 * sin(Mp) + 0.0161 * sin(2 * Mp) - 0.0004 * sin(3 * Mp)
             + 0.0104 * sin(2 * F) - 0.0051 * sin(M + Mp) - 0.0074 * sin(M - Mp)
             + 0.0004 * sin(2 * F + M) - 0.0004 * sin(2 * F - M) - 0.0006 * sin(2 * F + Mp)
             + 0.0010 * sin(2 * F - Mp) + 0.0005 * sin(2 * Mp + M);
    double deltaT = -0.000278 + 0.000265 * T + 0.000262 * T2;
    return (long)floor(jd + C - deltaT + 0.5 + kTimeZone / 24);
}

// Which twelfth (0-11) of its orbit the Sun is in at the start of that day
static int sunSector(long jd) {
    double T = (jd - 2451545.5 - kTimeZone / 24) / 36525, T2 = T * T;
    double M = (357.52910 + 35999.05030 * T - 0.0001559 * T2 - 0.00000048 * T * T2) * kDegree;
    double L0 = 280.46645 + 36000.76983 * T + 0.0003032 * T2;
    double DL = (1.914600 - 0.004817 * T - 0.000014 * T2) * sin(M) + (0.019993 - 0.000101 * T) * sin(2 * M) + 0.000290 * sin(3 * M);
    double L = fmod((L0 + DL) * kDegree, 2 * M_PI);
    if (L < 0) L += 2 * M_PI;
    return (int)floor(L / M_PI * 6);
}

// First day of lunar month 11 (the one with the winter solstice) of a year
static long lunarMonth11(int year) {
    long k = (long)floor((julianDay(31, 12, year) - 2415021) / kSynodicMonth);
    long start = newMoonDay(k);
    return sunSector(start) >= 9 ? newMoonDay(k - 1) : start;
}

// How many months after month 11 the leap month comes: the first one in which the Sun stays in the same sector
static int leapMonthOffset(long month11) {
    long k = (long)floor((month11 - 2415021.076998695) / kSynodicMonth + 0.5);
    int i = 1, sector = sunSector(newMoonDay(k + i)), last;
    do {
        last = sector;
        i++;
        sector = sunSector(newMoonDay(k + i));
    } while (sector != last && i < 14);
    return i - 1;
}

void TLTLunarDate(int day, int month, int year, int *lunarDay, int *lunarMonth, BOOL *leap) {
    long today = julianDay(day, month, year);
    long k = (long)floor((today - 2415021.076998695) / kSynodicMonth);
    long start = newMoonDay(k + 1);
    if (start > today) start = newMoonDay(k);

    long a = lunarMonth11(year), b = a;
    if (a >= start) a = lunarMonth11(year - 1);
    else b = lunarMonth11(year + 1);

    int months = (int)((start - a) / 29);
    int result = months + 11;
    BOOL isLeap = NO;
    if (b - a > 365) { // a leap year: 13 months
        int offset = leapMonthOffset(a);
        if (months >= offset) {
            result = months + 10;
            isLeap = months == offset;
        }
    }
    *lunarDay = (int)(today - start + 1);
    *lunarMonth = result > 12 ? result - 12 : result;
    *leap = isLeap;
}

// "ÂL" too: a bare L would otherwise be read as the month
static NSString *const kCodes = @"\\{thu\\}|\\{d\\}|\\{m\\}|ÂL";

@implementation TLTLunarFormatter {
    NSDateFormatter *_solar; // for what is between the codes
}

+ (BOOL)hasCodes:(NSString *)format {
    return [format containsString:@"{thu}"] || [format containsString:@"{d}"] || [format containsString:@"{m}"];
}

- (NSString *)solarString:(NSString *)format date:(NSDate *)date {
    if (!format.length) return @"";
    if (!_solar) _solar = [NSDateFormatter new];
    _solar.dateFormat = format;
    return [_solar stringFromDate:date];
}

- (NSString *)expand:(NSString *)pattern date:(NSDate *)date codes:(NSDictionary<NSString *, NSString *> *)codes {
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:kCodes options:0 error:NULL];
    NSMutableString *result = [NSMutableString string];
    NSUInteger done = 0;
    for (NSTextCheckingResult *match in [regex matchesInString:pattern options:0 range:NSMakeRange(0, pattern.length)]) {
        [result appendString:[self solarString:[pattern substringWithRange:NSMakeRange(done, match.range.location - done)] date:date]];
        NSString *code = [pattern substringWithRange:match.range];
        [result appendString:codes[code] ?: code];
        done = NSMaxRange(match.range);
    }
    [result appendString:[self solarString:[pattern substringFromIndex:done] date:date]];
    return result;
}

- (NSString *)stringFromDate:(NSDate *)date {
    // Gregorian whatever calendar the device uses
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *c = [calendar components:NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear | NSCalendarUnitWeekday fromDate:date];
    int day, month;
    BOOL leap;
    TLTLunarDate((int)c.day, (int)c.month, (int)c.year, &day, &month, &leap);
    NSString *lunarMonth = [NSString stringWithFormat:@"%d%@", month, leap ? @"N" : @""];
    NSString *lunar = [NSString stringWithFormat:@"%d/%@", day, lunarMonth];
    if (self.pattern) {
        NSString *thu = c.weekday == 1 ? @"CN" : [NSString stringWithFormat:@"Thứ %ld", (long)c.weekday];
        return [self expand:self.pattern date:date codes:@{@"{thu}": thu, @"{d}": @(day).stringValue, @"{m}": lunarMonth}];
    }
    if ([self.preset isEqualToString:@"lunar-solar"]) return [NSString stringWithFormat:@"%02ld/%02ld · %@", (long)c.day, (long)c.month, lunar];
    if ([self.preset isEqualToString:@"lunar-date"]) return [lunar stringByAppendingString:@" ÂL"];
    NSString *prefix = [self.preset isEqualToString:@"lunar-t"] ? @"T" : @"Thứ ";
    NSString *weekday = c.weekday == 1 ? @"CN" : [prefix stringByAppendingFormat:@"%ld", (long)c.weekday];
    return [NSString stringWithFormat:@"%@ %@ ÂL", weekday, lunar];
}

@end
