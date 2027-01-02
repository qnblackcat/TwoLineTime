#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// TLTLog skips argument evaluation while debugging is off.

#define TLTLogFileMaxBytes (256 * 1024)

#define TLTLog(fmt, ...) do { if (TLTDebugOn) TLTLogWrite(@"" fmt, ##__VA_ARGS__); } while (0)

extern BOOL TLTDebugOn;

void TLTLogWrite(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

// Returns the most recent log entries in chronological order.
NSString *TLTLogFileRead(NSUInteger maxBytes);
void TLTLogFileClear(void);
NSString *TLTLogFilePath(void);

BOOL TLTDeviceHasFaceID(void);

#ifdef __cplusplus
}
#endif
