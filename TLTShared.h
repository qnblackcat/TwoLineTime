#import <UIKit/UIKit.h>
#import <notify.h>
#import "TLTLog.h"

#define TLT_HIDDEN __attribute__((visibility("hidden")))

#define kDomain    @"com.qn.twolinetime"
#define kReloadKey CFSTR("com.qn.twolinetime/settingschanged")
#define kRespring  CFSTR("com.qn.twolinetime/respring")
#define kPillSupportedKey CFSTR("pillSupported")
#define kBlanked   "com.apple.springboard.hasBlankedScreen"

@protocol TLTLabel <NSObject>
@property (nonatomic, assign) BOOL tlt_managed;
@property (nonatomic, strong) NSNumber *tlt_scale;  // nil means full size.
@property (nonatomic, copy) NSString *tlt_orig;     // Original iOS clock text.
@property (nonatomic, copy) NSString *tlt_last;     // Last text applied by the tweak.
@property (nonatomic, strong) NSNumber *tlt_origCap;
@property (nonatomic, strong) NSNumber *tlt_origSize;
@property (nonatomic, strong) NSNumber *tlt_dy;
@property (nonatomic, assign) BOOL tlt_pill;
@end

@interface UILabel (TLTBaseline)
- (BOOL)prefersBaselineAlignment;
@end
typedef UILabel<TLTLabel> TLTStatusLabel;

@interface _UIStatusBarStringView : UILabel <TLTLabel>
@end
@interface STUIStatusBarStringView : UILabel <TLTLabel>
@end

@interface TLTDisplayItem : NSObject
@property (nonatomic, readonly) id identifier;
@property (nonatomic, readonly) UIView *view;
@property (nonatomic, readonly) id item;
@end
@interface TLTTimeItem : NSObject
+ (id)dateDisplayIdentifier;
+ (id)pillTimeDisplayIdentifier;
@end

@interface TLTLine : NSObject
@property (nonatomic, strong) NSDateFormatter *formatter;
@property (nonatomic, assign) CGFloat size;
@property (nonatomic, assign) BOOL bold, italic;
@property (nonatomic, assign) BOOL blink;
@property (nonatomic, assign) BOOL seconds;
@end

TLT_HIDDEN extern BOOL enabled;
TLT_HIDDEN extern BOOL hideBreadcrumb;
TLT_HIDDEN extern BOOL hideFocus;
TLT_HIDDEN extern BOOL pillTwoLines;
TLT_HIDDEN extern BOOL iosLine1;
TLT_HIDDEN extern CGFloat offsetY;
TLT_HIDDEN extern NSArray<TLTLine *> *lines;
TLT_HIDDEN void loadSettings(void);

TLT_HIDDEN extern BOOL settingTransform;
TLT_HIDDEN void TLTRenderInit(void);
TLT_HIDDEN void TLTScreenChanged(void);
TLT_HIDDEN void refreshLabels(void);
TLT_HIDDEN void updateTicker(void);
TLT_HIDDEN void realignLabels(void);
TLT_HIDDEN UIFont *lineFont(TLTLine *line, CGFloat scale);
TLT_HIDDEN UIFont *line1Font(TLTStatusLabel *label, CGFloat scale);
TLT_HIDDEN NSString *line1Text(TLTStatusLabel *label, NSDate *now);
TLT_HIDDEN void applyTo(TLTStatusLabel *label);
TLT_HIDDEN void alignVertically(TLTStatusLabel *label);
TLT_HIDDEN void labelDidSetFont(TLTStatusLabel *label);
TLT_HIDDEN void labelDidLayout(TLTStatusLabel *label);
TLT_HIDDEN void timeItemDidUpdate(id displayItem, Class timeItemClass, Class stringViewClass);

#define kPillDrop 5.0

TLT_HIDDEN BOOL pillCanGrow(id displayItem);
TLT_HIDDEN CGFloat pillHeightScale(TLTStatusLabel *label);
TLT_HIDDEN void alignPill(TLTStatusLabel *label);
TLT_HIDDEN void pillDidLayout(UIView *pill);
TLT_HIDDEN void TLTHookPillProviders(void);
TLT_HIDDEN CGSize tallerPill(id provider, CGSize size);

TLT_HIDDEN BOOL hidesItem(id displayItem);
TLT_HIDDEN BOOL trackBreadcrumb(id displayItem, BOOL isEnabled);
TLT_HIDDEN extern BOOL breadcrumbVisible;
