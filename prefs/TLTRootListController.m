#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSEditableTableCell.h>
#import "../TLTLog.h"
#include <sys/utsname.h>

@interface PSEditableTableCell (TLTTextField)
- (UITextField *)textField;
@end

// The stock button cell drops its symbol on newer iOS versions.
@interface TLTButtonCell : PSTableCell
@end

@implementation TLTButtonCell
@end

@interface TLTDestructiveCell : PSTableCell
@end

@implementation TLTDestructiveCell
- (void)layoutSubviews {
    [super layoutSubviews];
    self.textLabel.textColor = UIColor.systemRedColor;
    self.textLabel.highlightedTextColor = UIColor.systemRedColor;
}
@end

@interface TLTFieldCell : PSEditableTableCell
@end

@implementation TLTFieldCell
- (void)layoutSubviews {
    [super layoutSubviews];
    UITextField *field = [self textField];
    field.textAlignment = NSTextAlignmentRight;
    field.textColor = UIColor.systemBlueColor;
    field.placeholder = [self.specifier propertyForKey:@"hint"];
}
@end

static NSString *LOC(NSString *key) {
    return [[NSBundle bundleForClass:TLTButtonCell.class] localizedStringForKey:key value:nil table:nil];
}

static void TLTLocalize(NSArray<PSSpecifier *> *specifiers) {
    for (PSSpecifier *specifier in specifiers) {
        if (specifier.name.length) specifier.name = LOC(specifier.name);
        for (NSString *property in @[@"footerText", @"staticTextMessage"]) {
            NSString *key = [specifier propertyForKey:property];
            if (key) [specifier setProperty:LOC(key) forKey:property];
        }
        if (specifier.titleDictionary) {
            NSMutableDictionary *titles = [NSMutableDictionary dictionary];
            for (id value in specifier.titleDictionary) titles[value] = LOC(specifier.titleDictionary[value]);
            specifier.titleDictionary = titles;
            specifier.shortTitleDictionary = titles;
        }
    }
}

static NSString *TLTTroubleshootingFooter(BOOL debug) {
    NSString *footer = LOC(@"TROUBLESHOOTING_FOOTER");
    return debug ? [footer stringByAppendingFormat:@"\n\n%@ %@", LOC(@"LOG_PATH"), TLTLogFilePath()] : footer;
}

static UIImage *TLTRowIcon(NSString *name, UIColor *color) {
    UIImage *symbol = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19]];
    symbol = [symbol imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(29, 29)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGSize size = symbol.size;
        [symbol drawInRect:CGRectMake((29 - size.width) / 2, (29 - size.height) / 2, size.width, size.height)];
    }];
}

@interface PSSpecifier (TLTValues)
- (NSArray *)values;
@end

@interface TLTRootListController : PSListController <UIGestureRecognizerDelegate>
- (PSSpecifier *)customRowForKey:(NSString *)key;
@end

@interface TLTFormatListController : PSListController
@end

@implementation TLTFormatListController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

- (void)viewWillDisappear:(BOOL)animated {
    [self.view endEditing:YES];
    [super viewWillDisappear:animated];
}

- (NSString *)currentValue {
    PSSpecifier *link = self.specifier;
    return [(PSListController *)link.target readPreferenceValue:link] ?: [link propertyForKey:@"default"];
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        PSSpecifier *link = self.specifier;
        NSMutableArray *general = [NSMutableArray array], *lunar = [NSMutableArray array], *custom = [NSMutableArray array];
        for (NSString *value in [link values]) {
            PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:link.titleDictionary[value] target:self set:NULL get:NULL detail:Nil cell:PSTitleValueCell edit:Nil];
            [row setProperty:value forKey:@"tltValue"];
            NSMutableArray *group = general;
            if ([value hasPrefix:@"lunar"]) group = lunar;
            else if ([value isEqualToString:@"custom"]) group = custom;
            [group addObject:row];
        }

        NSMutableArray *specifiers = [NSMutableArray array];
        NSArray *groups = @[@[LOC(@"GROUP_GENERAL"), general], @[LOC(@"GROUP_LUNAR"), lunar], @[LOC(@"GROUP_CUSTOM"), custom]];
        for (NSArray *group in groups) {
            if (![group[1] count]) continue;
            PSSpecifier *header = [PSSpecifier preferenceSpecifierNamed:group[0] target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil];
            if (group[1] == custom) [header setProperty:[link propertyForKey:@"staticTextMessage"] forKey:@"footerText"];
            [specifiers addObject:header];
            [specifiers addObjectsFromArray:group[1]];
            if (group[1] == custom && [[self currentValue] isEqual:@"custom"]) {
                PSSpecifier *field = [(TLTRootListController *)link.target customRowForKey:[link propertyForKey:@"key"]];
                if (field) [specifiers addObject:field];
            }
        }
        _specifiers = specifiers;
        self.title = link.name;
    }
    return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    NSString *value = [[self specifierAtIndexPath:indexPath] propertyForKey:@"tltValue"];
    cell.accessoryType = [value isEqual:[self currentValue]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    if (value) cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *value = [[self specifierAtIndexPath:indexPath] propertyForKey:@"tltValue"];
    if (!value) return;
    [self.view endEditing:YES];
    PSSpecifier *link = self.specifier;
    PSListController *target = link.target;
    [target setPreferenceValue:value specifier:link];
    [target reloadSpecifier:link];
    [self reloadSpecifiers];
}

@end

@implementation TLTRootListController {
    NSMutableDictionary<NSString *, PSSpecifier *> *_customRows;
    NSArray<PSSpecifier *> *_logRows;
}

static NSString *const kSuite = @"com.qn.twolinetime";

- (void)viewDidLoad {
    [super viewDidLoad];
    [self addBanner];
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    tap.delegate = self;
    [self.table addGestureRecognizer:tap];
}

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
    subtitle.text = LOC(@"SUBTITLE");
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
    return ![touch.view isKindOfClass:UITextField.class];
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        TLTLocalize(_specifiers);
        _customRows = [NSMutableDictionary new];

        BOOL faceID = TLTDeviceHasFaceID();
        PSSpecifier *enabledRow = [self listSpecifierForKey:@"enabled"];
        [enabledRow setProperty:@(faceID) forKey:@"default"];
        if (!faceID && _specifiers.count) {
            [(PSSpecifier *)_specifiers[0] setProperty:LOC(@"NO_FACE_ID") forKey:@"footerText"];
        }
        // Keep the switch available until SpringBoard reports pill support.
        NSUserDefaults *prefs = [[NSUserDefaults alloc] initWithSuiteName:kSuite];
        if ([prefs objectForKey:@"pillSupported"] && ![prefs boolForKey:@"pillSupported"]) {
            [[self listSpecifierForKey:@"pillTwoLines"] setProperty:@NO forKey:@"enabled"];
        }
        for (NSString *key in @[@"format1", @"format2"]) {
            PSSpecifier *custom = [self specifierForID:[key stringByAppendingString:@"Custom"]];
            if (custom) _customRows[key] = custom;
        }

        NSMutableArray<PSSpecifier *> *logRows = [NSMutableArray array];
        for (PSSpecifier *specifier in _specifiers) {
            NSString *symbol = [specifier propertyForKey:@"symbol"];
            if (symbol) {
                // cellClass can be a Class or a class name.
                BOOL destructive = [[[specifier propertyForKey:@"cellClass"] description] isEqualToString:@"TLTDestructiveCell"];
                UIImage *icon = TLTRowIcon(symbol, destructive ? UIColor.systemRedColor : UIColor.systemBlueColor);
                [specifier setProperty:icon forKey:[[specifier propertyForKey:@"key"] isEqual:@"offset"] ? @"leftImage" : @"iconImage"];
            }
            if ([@[@"shareLog", @"copyLog", @"clearLog"] containsObject:specifier.identifier ?: @""]) [logRows addObject:specifier];
        }
        _logRows = logRows;
        [_specifiers removeObjectsInArray:_customRows.allValues];
        if (![prefs boolForKey:@"debug"]) [_specifiers removeObjectsInArray:logRows];
        else [[self specifierForID:@"troubleshootingGroup"] setProperty:TLTTroubleshootingFooter(YES) forKey:@"footerText"];
    }
    return _specifiers;
}

- (PSSpecifier *)listSpecifierForKey:(NSString *)key {
    for (PSSpecifier *s in _specifiers) {
        if ([[s propertyForKey:@"key"] isEqual:key]) return s;
    }
    return nil;
}

- (PSSpecifier *)customRowForKey:(NSString *)key {
    return _customRows[key];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isEqualToString:@"pillTwoLines"]) {
        [self askToRespring];
        return;
    }
    if ([key isEqualToString:@"debug"]) {
        [self setLogRowsShown:[value boolValue]];
        if (![value boolValue]) TLTLogFileClear();
    }
}

- (void)setLogRowsShown:(BOOL)shown {
    BOOL listed = [self.specifiers containsObject:_logRows.firstObject];
    if (shown && !listed) [self insertContiguousSpecifiers:_logRows afterSpecifierID:@"debug" animated:YES];
    else if (!shown && listed) [self removeContiguousSpecifiers:_logRows animated:YES];

    PSSpecifier *group = [self specifierForID:@"troubleshootingGroup"];
    [group setProperty:TLTTroubleshootingFooter(shown) forKey:@"footerText"];
    [self reloadSpecifier:group animated:YES];
}

// The status bar reads pill size during layout.
- (void)askToRespring {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LOC(@"RESPRING_TITLE") message:LOC(@"RESPRING_MESSAGE") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CANCEL") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"RESPRING") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self respring];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// An empty footer adds extra space above the next header.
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
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"OK") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)debugReport {
    NSString *log = TLTLogFileRead(TLTLogFileMaxBytes);
    if (!log.length) {
        [self showAlertWithTitle:LOC(@"LOG_EMPTY_TITLE") message:LOC(@"LOG_EMPTY_MESSAGE")];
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
        [self showAlertWithTitle:LOC(@"SHARE_FAILED") message:error.localizedDescription];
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
    [self showAlertWithTitle:LOC(@"COPIED_TITLE") message:[NSString stringWithFormat:LOC(@"COPIED_MESSAGE"), (unsigned long)(report.length / 1024 + 1)]];
}

- (void)clearDebugLog {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LOC(@"CLEAR_TITLE") message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CANCEL") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CLEAR") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        TLTLogFileClear();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetOffset {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:LOC(@"RESET_TITLE") message:LOC(@"RESET_MESSAGE") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"CANCEL") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:LOC(@"OK") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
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
