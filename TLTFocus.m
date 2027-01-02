#import "TLTShared.h"

// Suppressing updates lets the Focus icon flash when Control Center closes.
@interface TLTStatusBarItem : NSObject
- (UIView *)statusBar;
@end

static BOOL inControlCenter(id item) {
    UIView *bar = [(TLTStatusBarItem *)item respondsToSelector:@selector(statusBar)] ? [(TLTStatusBarItem *)item statusBar] : nil;
    for (UIView *v = bar; v; v = v.superview) {
        // SBControlCenterWindow can also host the regular status bar.
        if ([NSStringFromClass(v.class) hasPrefix:@"CCUIStatusBar"]) return YES;
    }
    return NO;
}

static BOOL isFocusItem(id item) {
    static Class classes[4];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        classes[0] = NSClassFromString(@"_UIStatusBarIndicatorQuietModeItem");
        classes[1] = NSClassFromString(@"_UIStatusBarIndicatorQuietModeAnnounceItem");
        classes[2] = NSClassFromString(@"STUIStatusBarIndicatorQuietModeItem");
        classes[3] = NSClassFromString(@"STUIStatusBarIndicatorQuietModeAnnounceItem");
    });
    for (int i = 0; i < 4; i++) {
        if (classes[i] && [item isKindOfClass:classes[i]]) return YES;
    }
    return NO;
}

static BOOL isBreadcrumbItem(id item) {
    static Class classes[2];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        classes[0] = NSClassFromString(@"_UIStatusBarNavigationItem");
        classes[1] = NSClassFromString(@"STUIStatusBarNavigationItem");
    });
    for (int i = 0; i < 2; i++) {
        if (classes[i] && [item isKindOfClass:classes[i]]) return YES;
    }
    return NO;
}

BOOL breadcrumbVisible;

// Navigation entries can outlive the visible breadcrumb. Track visibility per item.
BOOL trackBreadcrumb(id displayItem, BOOL isEnabled) {
    static NSHashTable *shownItems;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shownItems = [NSHashTable weakObjectsHashTable]; });
    id item = [(TLTDisplayItem *)displayItem item];
    if (!isBreadcrumbItem(item)) return isEnabled;
    BOOL shown = isEnabled && !inControlCenter(item);
    if (shown) [shownItems addObject:displayItem]; else [shownItems removeObject:displayItem];
    BOOL visible = shownItems.count > 0;
    if (visible != breadcrumbVisible) {
        breadcrumbVisible = visible;
        TLTLog(@"breadcrumb %@", visible ? @"shown" : @"gone");
        dispatch_async(dispatch_get_main_queue(), ^{ realignLabels(); });
    }
    return isEnabled;
}

BOOL hidesItem(id displayItem) {
    if (!enabled || !(hideFocus || hideBreadcrumb)) return NO;
    id item = [(TLTDisplayItem *)displayItem item];
    if (hideFocus && isFocusItem(item)) return !inControlCenter(item);
    if (hideBreadcrumb && isBreadcrumbItem(item)) return YES;
    return NO;
}
