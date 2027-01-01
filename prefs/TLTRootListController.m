#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSEditableTableCell.h>
#import "../TLTLog.h"
#include <sys/utsname.h>

@interface PSEditableTableCell (TLTTextField)
- (UITextField *)textField;
@end

// A plain cell: newer iOS drops the symbol from the stock button cell
@interface TLTButtonCell : PSTableCell
@end

@implementation TLTButtonCell
@end

// A button with a red title, for what cannot be undone
@interface TLTDestructiveCell : PSTableCell
@end

@implementation TLTDestructiveCell
// Here, as the cell paints its title again after it is made
- (void)layoutSubviews {
    [super layoutSubviews];
    self.textLabel.textColor = UIColor.systemRedColor;
    self.textLabel.highlightedTextColor = UIColor.systemRedColor;
}
@end

// The stock text field, with its value coloured at the far end of the row
@interface TLTFieldCell : PSEditableTableCell
@end

@implementation TLTFieldCell
- (void)layoutSubviews {
    [super layoutSubviews];
    UITextField *field = [self textField];
    field.textAlignment = NSTextAlignmentRight;
    field.textColor = UIColor.systemBlueColor;
}
@end

// A choice made in a pop-up menu on the row itself, instead of a list on a page of its own
@interface TLTMenuCell : PSTableCell
@end

@implementation TLTMenuCell
- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    [self updateMenu];
}

- (void)updateMenu {
    PSSpecifier *specifier = self.specifier;
    PSListController *target = specifier.target;
    NSArray *values = [specifier propertyForKey:@"menuValues"];
    NSArray *titles = [specifier propertyForKey:@"menuTitles"];
    id current = [target readPreferenceValue:specifier] ?: [specifier propertyForKey:@"default"];

    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    NSString *currentTitle = @"";
    for (NSUInteger i = 0; i < values.count && i < titles.count; i++) {
        id value = values[i];
        UIAction *action = [UIAction actionWithTitle:titles[i] image:nil identifier:nil handler:^(UIAction *picked) {
            [target setPreferenceValue:value specifier:specifier];
            [weakSelf updateMenu];
        }];
        if ([value isEqual:current]) {
            action.state = UIMenuElementStateOn;
            currentTitle = titles[i];
        }
        [actions addObject:action];
    }

    UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
    configuration.title = currentTitle;
    configuration.image = [UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11]];
    configuration.imagePlacement = NSDirectionalRectEdgeTrailing;
    configuration.imagePadding = 5;
    configuration.contentInsets = NSDirectionalEdgeInsetsZero;
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.menu = [UIMenu menuWithTitle:@"" children:actions];
    button.showsMenuAsPrimaryAction = YES;
    if (@available(iOS 16.0, *)) button.preferredMenuElementOrder = UIContextMenuConfigurationElementOrderFixed;
    [button sizeToFit];
    self.accessoryView = button;
}

// The button shows the value: not the cell's own detail text as well
- (void)layoutSubviews {
    [super layoutSubviews];
    self.detailTextLabel.hidden = YES;
}
@end

// Every symbol is drawn on the same canvas so the labels line up
static UIImage *TLTRowIcon(NSString *name, UIColor *color) {
    UIImage *symbol = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19]];
    symbol = [symbol imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(29, 29)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGSize size = symbol.size;
        [symbol drawInRect:CGRectMake((29 - size.width) / 2, (29 - size.height) / 2, size.width, size.height)];
    }];
}

@interface TLTRootListController : PSListController <UIGestureRecognizerDelegate>
@end

@implementation TLTRootListController {
    NSMutableDictionary<NSString *, PSSpecifier *> *_customRows; // "format1"/"format2" -> its Custom format row
    NSArray<PSSpecifier *> *_logRows; // Share/Copy/Clear, only listed while Debug is on
}

static NSString *const kSuite = @"com.qn.twolinetime";

// The number pad has no Return key: let a tap outside the field, or a scroll, dismiss the keyboard
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addBanner];
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    tap.delegate = self;
    [self.table addGestureRecognizer:tap];
}

// The tweak's icon, name and description above the first group, in place of the navigation bar title
- (void)addBanner {
    self.navigationItem.titleView = [UIView new];

    CGFloat width = self.view.bounds.size.width;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 196)];

    UIImage *image = [UIImage imageNamed:@"package" inBundle:[NSBundle bundleForClass:self.class] compatibleWithTraitCollection:nil];
    UIImageView *logo = [[UIImageView alloc] initWithImage:image];
    logo.frame = CGRectMake((width - 112) / 2, 8, 112, 112);
    logo.layer.cornerRadius = 25;
    logo.layer.cornerCurve = kCACornerCurveContinuous;
    logo.clipsToBounds = YES;
    logo.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [header addSubview:logo];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, 126, width, 38)];
    title.text = @"TwoLineTime";
    title.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:title];

    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(0, 166, width, 20)];
    subtitle.text = @"Time on top, date below";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:subtitle];

    self.table.tableHeaderView = header;
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isKindOfClass:UITextField.class]; // tapping another field must still focus it
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        _customRows = [NSMutableDictionary new];

        // On: Face ID iPhones (notch / Dynamic Island). Touch ID iPhones: off by default, and say why.
        BOOL faceID = TLTDeviceHasFaceID();
        PSSpecifier *enabledRow = [self listSpecifierForKey:@"enabled"];
        [enabledRow setProperty:@(faceID) forKey:@"default"];
        if (!faceID && _specifiers.count) {
            [(PSSpecifier *)_specifiers[0] setProperty:@"This device has no Face ID: TwoLineTime is made for iPhones with a notch or the Dynamic Island, so it is off by default here. Settings apply on the next status bar update." forKey:@"footerText"];
        }
        // The tweak writes "pillSupported" once its status bar has a visual provider: a Dynamic Island iPhone cannot get a taller
        // pill, so grey the switch out (no value yet: leave it on). The footer stays the same as on notch iPhones.
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:kSuite];
        if ([prefs objectForKey:@"pillSupported"] && ![prefs boolForKey:@"pillSupported"]) {
            [[self listSpecifierForKey:@"pillTwoLines"] setProperty:@NO forKey:@"enabled"];
        }
        for (NSString *key in @[@"format1", @"format2"]) {
            PSSpecifier *custom = [self specifierForID:[key stringByAppendingString:@"Custom"]];
            if (!custom) continue;
            _customRows[key] = custom;
            // the Custom format row only shows while Custom is selected
            id value = [prefs objectForKey:key];
            if (![value isEqual:@"custom"]) [_specifiers removeObject:custom];
        }

        NSMutableArray<PSSpecifier *> *logRows = [NSMutableArray array];
        for (PSSpecifier *specifier in _specifiers) {
            NSString *symbol = [specifier propertyForKey:@"symbol"];
            if (symbol) {
                // cellClass may already be the class itself, its description is the name either way
                BOOL destructive = [[[specifier propertyForKey:@"cellClass"] description] isEqualToString:@"TLTDestructiveCell"];
                UIImage *icon = TLTRowIcon(symbol, destructive ? UIColor.systemRedColor : UIColor.systemBlueColor);
                // a slider has no room for a row icon: the symbol goes at its left end
                [specifier setProperty:icon forKey:[[specifier propertyForKey:@"key"] isEqual:@"offset"] ? @"leftImage" : @"iconImage"];
            }
            if ([@[@"shareLog", @"copyLog", @"clearLog"] containsObject:specifier.identifier ?: @""]) [logRows addObject:specifier];
        }
        _logRows = logRows;
        if (![prefs boolForKey:@"debug"]) [_specifiers removeObjectsInArray:logRows];
    }
    return _specifiers;
}

- (PSSpecifier *)listSpecifierForKey:(NSString *)key {
    for (PSSpecifier *s in _specifiers) {
        if ([[s propertyForKey:@"key"] isEqual:key]) return s;
    }
    return nil;
}

// Show the Custom format row only while Custom is selected
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isEqualToString:@"pillTwoLines"]) {
        [self askToRespring];
        return;
    }
    if ([key isEqualToString:@"debug"]) {
        [self setLogRowsShown:[value boolValue]];
        if (![value boolValue]) TLTLogFileClear(); // turning Debug off deletes the log
        return;
    }
    PSSpecifier *custom = _customRows[key];
    if (!custom || specifier == custom) return;
    BOOL wanted = [value isEqual:@"custom"];
    BOOL shown = [self.specifiers containsObject:custom];
    if (wanted && !shown) [self insertSpecifier:custom afterSpecifier:specifier animated:YES];
    else if (!wanted && shown) [self removeSpecifier:custom animated:YES];
}

- (void)setLogRowsShown:(BOOL)shown {
    BOOL listed = [self.specifiers containsObject:_logRows.firstObject];
    if (shown && !listed) [self insertContiguousSpecifiers:_logRows afterSpecifierID:@"debug" animated:YES];
    else if (!shown && listed) [self removeContiguousSpecifiers:_logRows animated:YES];
}

// The pill size is only read when the status bar lays itself out: a respring applies a change to it at once
- (void)askToRespring {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Respring?" message:@"A respring applies this change right away." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Respring" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self respring];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// A group without footer text gets iOS's default empty-footer height on top of the next header's own space, which makes
// the gap above that header larger than the others: take it away
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    CGFloat height = [super tableView:tableView heightForFooterInSection:section];
    NSInteger group = -1;
    for (PSSpecifier *specifier in self.specifiers) {
        if (specifier.cellType != PSGroupCell || ++group != section) continue;
        if (![specifier propertyForKey:@"footerText"]) return CGFLOAT_MIN;
        break;
    }
    return height;
}

- (void)respring {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.qn.twolinetime/respring"), NULL, NULL, YES);
}

- (NSString *)tweakVersion:(PSSpecifier *)specifier {
    return @TLT_VERSION;
}

- (void)openURLString:(NSString *)string {
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:string] options:@{} completionHandler:nil];
}

- (void)openSourceCode:(PSSpecifier *)specifier {
    [self openURLString:@"https://github.com/qnblackcat/TwoLineTime"];
}

- (void)openTwitter:(PSSpecifier *)specifier {
    [self openURLString:@"https://x.com/t70438299"];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// The log behind a line naming the system and device, nil (with an alert) when there is no log
- (NSString *)debugReport {
    NSString *log = TLTLogFileRead(TLTLogFileMaxBytes);
    if (!log.length) {
        [self showAlertWithTitle:@"Debug log is empty" message:@"Turn on Debug, then wait for the status bar to update."];
        return nil;
    }
    struct utsname system;
    uname(&system);
    NSString *header = [NSString stringWithFormat:@"TwoLineTime %@ debug log, iOS %@, %s\n", @TLT_VERSION, [UIDevice currentDevice].systemVersion, system.machine];
    return [header stringByAppendingString:log];
}

- (void)shareDebugLog {
    NSString *report = [self debugReport];
    if (!report) return;
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"TwoLineTime.log"]];
    NSError *error = nil;
    if (![report writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        [self showAlertWithTitle:@"Share failed" message:error.localizedDescription];
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 0, 0);
    [self presentViewController:share animated:YES completion:nil];
}

- (void)copyDebugLog {
    NSString *report = [self debugReport];
    if (!report) return;
    [UIPasteboard generalPasteboard].string = report;
    [self showAlertWithTitle:@"Copied" message:[NSString stringWithFormat:@"%lu KB of debug log copied to the clipboard.", (unsigned long)(report.length / 1024 + 1)]];
}

- (void)clearDebugLog {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear debug log?" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        TLTLogFileClear();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetOffset {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset vertical offset?" message:@"The offset will go back to 0." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:kSuite];
        [prefs removeObjectForKey:@"offset"];
        [prefs synchronize];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.qn.twolinetime/settingschanged"), NULL, NULL, YES);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
