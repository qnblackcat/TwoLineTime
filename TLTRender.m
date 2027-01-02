#import "TLTShared.h"

static BOOL applying;
static NSTimer *ticker;
static NSHashTable<TLTStatusLabel *> *managedLabels;
static int blankedToken = NOTIFY_TOKEN_INVALID;
BOOL settingTransform;

void TLTRenderInit(void) {
    managedLabels = [NSHashTable weakObjectsHashTable];
    notify_register_check(kBlanked, &blankedToken);
}

static UIFont *fontOfSize(TLTLine *line, CGFloat size) {
    UIFont *font = [UIFont systemFontOfSize:size weight:line.bold ? UIFontWeightBold : UIFontWeightRegular];
    if (line.italic) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:font.fontDescriptor.symbolicTraits | UIFontDescriptorTraitItalic];
        if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
    }
    return font;
}

UIFont *lineFont(TLTLine *line, CGFloat scale) {
    return fontOfSize(line, line.size * scale);
}

static CGFloat line1Size(TLTStatusLabel *label) {
    return (!lines[1].formatter && label.tlt_origSize) ? label.tlt_origSize.doubleValue : lines[0].size;
}

UIFont *line1Font(TLTStatusLabel *label, CGFloat scale) {
    return fontOfSize(lines[0], line1Size(label) * scale);
}

static NSAttributedString *lineString(NSString *text, UIFont *font, BOOL tight, BOOL hideColons) {
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = NSTextAlignmentCenter;
    style.lineBreakMode = NSLineBreakByClipping;
    if (tight) style.maximumLineHeight = font.ascender + 1;
    NSDictionary *attributes = @{NSFontAttributeName: font, NSParagraphStyleAttributeName: style};
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:text attributes:attributes];
    if (hideColons) {
        // Keep the colon width while it blinks.
        for (NSUInteger i = 0; i < text.length; i++) {
            if ([text characterAtIndex:i] == ':') [result addAttribute:NSForegroundColorAttributeName value:UIColor.clearColor range:NSMakeRange(i, 1)];
        }
    }
    return result;
}

NSString *line1Text(TLTStatusLabel *label, NSDate *now) {
    NSDateFormatter *formatter = lines[0].formatter;
    if (formatter) return [formatter stringFromDate:now];
    return iosLine1 ? label.tlt_orig : nil;
}

static CGFloat neededWidth(TLTStatusLabel *label) {
    NSDate *now = [NSDate date];
    CGFloat width = 0;
    NSString *first = line1Text(label, now);
    if (first) width = [first sizeWithAttributes:@{NSFontAttributeName: line1Font(label, 1)}].width;
    if (lines[1].formatter) {
        CGFloat w = [[lines[1].formatter stringFromDate:now] sizeWithAttributes:@{NSFontAttributeName: lineFont(lines[1], 1)}].width;
        if (w > width) width = w;
    }
    return width;
}

void applyTo(TLTStatusLabel *label) {
    NSDate *now = [NSDate date];
    CGFloat scale = label.tlt_scale ? label.tlt_scale.doubleValue : 1;
    NSMutableAttributedString *result = [NSMutableAttributedString new];
    NSInteger count = 0;

    NSString *first = line1Text(label, now);
    if (first.length) {
        [result appendAttributedString:lineString(first, line1Font(label, scale), NO, lines[0].blink && (long)floor(now.timeIntervalSince1970) % 2 == 1)];
        count++;
    }
    if (lines[1].formatter) {
        NSString *text = [lines[1].formatter stringFromDate:now];
        if (count) text = [@"\n" stringByAppendingString:text];
        // Tight line height clips glyphs on a standalone line.
        [result appendAttributedString:lineString(text, lineFont(lines[1], scale), count, NO)];
        count++;
    }
    if (!count || (iosLine1 && !lines[0].blink && !lines[0].formatter && !lines[1].formatter)) {
        TLTLog(@"nothing to change, leaving the label to iOS");
        return;
    }

    TLTLog(@"applied %ld line(s) at scale %.2f: %@", (long)count, scale, [result.string stringByReplacingOccurrencesOfString:@"\n" withString:@" / "]);
    label.numberOfLines = count;
    label.attributedText = result;
    label.tlt_managed = YES;
    [managedLabels addObject:label];
    label.tlt_last = result.string;
    alignVertically(label); // A new label may receive no further layout pass.
    alignPill(label);
}

static BOOL screenIsOn(void) {
    uint64_t blanked = 0;
    if (blankedToken != NOTIFY_TOKEN_INVALID) notify_get_state(blankedToken, &blanked);
    return blanked == 0;
}

void refreshLabels(void) {
    for (TLTStatusLabel *label in managedLabels.allObjects) {
        if (enabled) {
            applying = YES;
            applyTo(label);
            applying = NO;
        }
        [label setNeedsLayout];
    }
}

void realignLabels(void) {
    for (TLTStatusLabel *label in managedLabels.allObjects) {
        alignVertically(label);
        [label setNeedsLayout];
    }
}

void updateTicker(void) {
    BOOL want = enabled && (lines[0].seconds || lines[1].seconds || lines[0].blink) && screenIsOn();
    if (want && !ticker) {
        NSDate *start = [NSDate dateWithTimeIntervalSince1970:ceil([NSDate date].timeIntervalSince1970)];
        ticker = [[NSTimer alloc] initWithFireDate:start interval:1 repeats:YES block:^(NSTimer *timer) { refreshLabels(); }];
        ticker.tolerance = 0.05;
        [[NSRunLoop mainRunLoop] addTimer:ticker forMode:NSRunLoopCommonModes];
        TLTLog(@"ticker started");
    } else if (!want && ticker) {
        [ticker invalidate];
        ticker = nil;
        TLTLog(@"ticker stopped");
    }
}

// UIKit restyling overwrites the attributed fonts between clock updates.
void labelDidSetFont(TLTStatusLabel *label) {
    if (enabled && !applying && label.tlt_managed) {
        applying = YES;
        applyTo(label);
        applying = NO;
    }
}

// Dynamic Island aligns the last baseline, shifting a two-line label upward.
void alignVertically(TLTStatusLabel *label) {
    CGFloat dy = 0;
    BOOL baseline = [label respondsToSelector:@selector(prefersBaselineAlignment)] && [label prefersBaselineAlignment];
    if (enabled && label.tlt_managed) {
        if (label.numberOfLines == 2) {
            if (baseline) {
                CGFloat scale = label.tlt_scale ? label.tlt_scale.doubleValue : 1;
                UIFont *font = lineFont(lines[1], scale);
                CGFloat cap = label.tlt_origCap ? label.tlt_origCap.doubleValue : 11;
                dy = MAX(0, (font.ascender + 1 + font.capHeight - cap) / 2);
            }
            if (label.tlt_pill && pillTwoLines) dy += kPillDrop;
            // Applying the saved offset here can overlap the breadcrumb.
            if (!breadcrumbVisible) dy += offsetY;
        }
    }
    if (!label.tlt_dy && dy == 0) return;
    label.tlt_dy = @(dy);
    // UIKit can reset the transform between layouts.
    if (fabs(label.transform.ty - dy) < 0.1) return;
    TLTLog(@"label %p vertical shift %.1f pt (baseline aligned=%d, manual offset %.1f, iOS cap %.1f, window %@)", label, dy, baseline, offsetY,
           label.tlt_origCap.doubleValue, label.window.class);
    settingTransform = YES;
    label.transform = CGAffineTransformMakeTranslation(0, dy);
    settingTransform = NO;
}

void labelDidLayout(TLTStatusLabel *label) {
    alignVertically(label);
    alignPill(label);
    if (!enabled || !label.tlt_managed) return;
    CGFloat available = label.bounds.size.width;
    CGFloat needed = neededWidth(label);
    if (available <= 0 || needed <= 0) return;

    CGFloat current = label.tlt_scale ? label.tlt_scale.doubleValue : 1;
    CGFloat scale;
    if (needed <= available) scale = 1;
    else if (needed * current <= available + 0.5 && !label.tlt_pill) return;  // Avoid resizing again in response to our own layout.
    else scale = MAX(0.5, available / needed);
    if (label.tlt_pill) {
        scale = MIN(scale, pillHeightScale(label));
        TLTLog(@"pill label %p: superview %@ %@, bounds %@, height scale %.2f", label, label.superview.class,
               NSStringFromCGRect(label.superview.bounds), NSStringFromCGRect(label.bounds), scale);
    }
    if (fabs(scale - current) < 0.01) return;

    TLTLog(@"layout: width %.1f, needs %.1f, scale %.2f", available, needed, scale);
    label.tlt_scale = @(scale);
    applyTo(label);
}

void timeItemDidUpdate(id displayItem, Class timeItemClass, Class stringViewClass) {
    TLTDisplayItem *item = displayItem;
    UIView *view = item.view;
    BOOL isString = [view isKindOfClass:stringViewClass];
    BOOL canGrow = pillCanGrow(item); // Publish support before a pill first appears.
    BOOL isPill = canGrow && [item.identifier isEqual:[(id)timeItemClass pillTimeDisplayIdentifier]];
    BOOL isAnyPill = [item.identifier isEqual:[(id)timeItemClass pillTimeDisplayIdentifier]];
    BOOL skip = [item.identifier isEqual:[(id)timeItemClass dateDisplayIdentifier]] || (isAnyPill && !(isPill && pillTwoLines));
    TLTLog(@"time item update: id=%@ view=%@ string=%d skip=%d enabled=%d", item.identifier, view.class, isString, skip, enabled);
    if (!isString) return;

    TLTStatusLabel *label = (TLTStatusLabel *)view;
    label.tlt_pill = isPill;
    // iOS can leave our formatted text on the label between updates.
    NSString *drawn = label.text;
    if (drawn.length && ![drawn isEqual:label.tlt_last]) {
        label.tlt_orig = drawn;
        label.tlt_origSize = @(label.font.pointSize);
        label.tlt_origCap = @(label.font.capHeight);
    }
    if (enabled && !skip) applyTo(label);
}

void TLTScreenChanged(void) {
    TLTLog(@"screen %@", screenIsOn() ? @"on" : @"off");
    updateTicker();
    if (ticker) refreshLabels();
}
