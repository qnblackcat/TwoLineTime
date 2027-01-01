#import <Foundation/Foundation.h>

// Vietnamese lunar date of a Gregorian date (computed for UTC+7: iOS's Chinese calendar follows China's UTC+8 and is
// sometimes a day, or a whole month, off).
__attribute__((visibility("hidden")))
void TLTLunarDate(int day, int month, int year, int *lunarDay, int *lunarMonth, BOOL *leap);

// A date formatter that writes lunar dates ("6N" is a leap month), so that the code drawing the lines treats it like
// any other format
__attribute__((visibility("hidden")))
@interface TLTLunarFormatter : NSDateFormatter
// "lunar" (Thứ 6 5/10 ÂL), "lunar-t" (T6 5/10 ÂL), "lunar-date" (5/10 ÂL) or "lunar-solar" (13/11 · 5/10)
@property (nonatomic, copy) NSString *preset;
// A custom format with lunar codes, used instead of a preset: {thu} (Thứ 6 / CN), {d} (lunar day), {m} (lunar month).
// "ÂL" is kept as typed; everything else is a normal date format.
@property (nonatomic, copy) NSString *pattern;
+ (BOOL)hasCodes:(NSString *)format;
@end
