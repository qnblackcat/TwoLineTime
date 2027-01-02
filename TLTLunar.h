#import <Foundation/Foundation.h>

// Vietnamese lunar dates use UTC+7. The iOS Chinese calendar uses UTC+8.
__attribute__((visibility("hidden")))
void TLTLunarDate(int day, int month, int year, int *lunarDay, int *lunarMonth, BOOL *leap);

__attribute__((visibility("hidden")))
@interface TLTLunarFormatter : NSDateFormatter
@property (nonatomic, copy) NSString *preset;
// Custom lunar fields: {thu} weekday, {d} day, {m} month (N marks a leap month).
@property (nonatomic, copy) NSString *pattern;
+ (BOOL)hasCodes:(NSString *)format;
@end
