#import "YTMUNativeTabBar.h"
#import "YTMUNativeTabBarPolicy.h"
#import <objc/message.h>
#import <objc/runtime.h>

static char kCoordinatorKey, kItemRendererKey;

static id YTMUObject(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (![object respondsToSelector:selector]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static NSString *YTMUString(id object) {
    return [object isKindOfClass:NSString.class] && [object length] ? object : nil;
}

static id YTMUItemRenderer(id renderer) {
    return YTMUObject(renderer, @"pivotBarItemRenderer") ?: renderer;
}

static NSDictionary *YTMUOptions(void) {
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:@"YTMUltimate"] ?: @{};
}

BOOL YTMUNativeTabBarEnabled(void) {
    if (@available(iOS 26.0, *)) {
        NSDictionary *options = YTMUOptions();
        return [options[@"YTMUltimateIsEnabled"] boolValue] &&
               [options[@"nativeLiquidGlassTabBar"] boolValue];
    }
    return NO;
}

void YTMUNativeTabBarPrepareCompatibility(void) {
    if (!YTMUNativeTabBarEnabled()) return;
    // Match Eevee's early opt-in. Do not spoof dyld SDK checks or write to the signed bundle.
    @try {
        id info = (__bridge id)CFBundleGetInfoDictionary(CFBundleGetMainBundle());
        if ([info isKindOfClass:NSMutableDictionary.class]) {
            info[@"UIDesignRequiresCompatibility"] = @NO;
        }
        NSLog(@"[YTMU NativeTabBar] host=%@ compatibility=%@; native material will be checked at layout",
              [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
              [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIDesignRequiresCompatibility"]);
    } @catch (NSException *exception) {
        NSLog(@"[YTMU NativeTabBar] Compatibility opt-in unavailable: %@", exception.name);
    }
}

static void YTMUCollectItems(UIView *root, NSMutableArray<UIView *> *items) {
    Class itemClass = NSClassFromString(@"YTPivotBarItemView");
    for (UIView *view in root.subviews) {
        if ([view isKindOfClass:UITabBar.class] || view.hidden) continue;
        if (itemClass && [view isKindOfClass:itemClass]) {
            if (view.bounds.size.width > 0) [items addObject:view];
        } else {
            YTMUCollectItems(view, items);
        }
    }
}

static BOOL YTMUHasGlassInView(UIView *root, UITabBar *bar) {
    // The staging bar itself may have alpha zero, but its material descendants must be visible.
    if (root.hidden || (root != bar && root.alpha <= 0.01) || CGRectIsEmpty(root.bounds)) return NO;
    CGRect rect = [root convertRect:root.bounds toView:bar];
    if (CGRectIsEmpty(CGRectIntersection(rect, bar.bounds))) return NO;
    NSString *name = NSStringFromClass(root.class);
    if ([name hasSuffix:@"PlatterView"] && !CGRectIsEmpty(root.bounds)) return YES;
    if ([root isKindOfClass:UIVisualEffectView.class]) {
        Class glass = NSClassFromString(@"UIGlassEffect");
        if (glass && [((UIVisualEffectView *)root).effect isKindOfClass:glass]) return YES;
    }
    for (UIView *view in root.subviews) {
        if (YTMUHasGlassInView(view, bar)) return YES;
    }
    return NO;
}

static NSString *YTMUTitle(id renderer, UIButton *button) {
    NSString *title = YTMUString([button titleForState:UIControlStateNormal]);
    if (title) return title;
    id formatted = YTMUObject(renderer, @"title");
    title = YTMUString(YTMUObject(formatted, @"string"));
    if (title) return title;
    NSMutableString *runs = [NSMutableString string];
    id array = YTMUObject(formatted, @"runsArray");
    if ([array isKindOfClass:NSArray.class]) {
        for (id run in array) {
            NSString *text = YTMUString(YTMUObject(run, @"text"));
            if (text) [runs appendString:text];
        }
    }
    return YTMUString(runs) ?: YTMUString(button.accessibilityLabel);
}

@interface YTMUNativeTabSource : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIImage *selectedImage;
@property (nonatomic, weak) UIButton *button;
@property (nonatomic) BOOL selected;
@end
@implementation YTMUNativeTabSource
@end

@interface YTMUViewPresentation : NSObject
@property (nonatomic) CGFloat alpha;
@property (nonatomic) BOOL interaction;
@property (nonatomic) BOOL accessibilityHidden;
@end
@implementation YTMUViewPresentation
@end

@interface YTMUNativeTabCoordinator : NSObject <UITabBarDelegate>
@property (nonatomic, weak) UIView *host;
@property (nonatomic, strong) UITabBar *bar;
@property (nonatomic, copy) NSArray<YTMUNativeTabSource *> *sources;
@property (nonatomic, copy) NSString *selectedIdentifier;
@property (nonatomic, strong) NSMapTable<UIView *, YTMUViewPresentation *> *presentations;
@property (nonatomic, strong) UIColor *originalBackground;
@property (nonatomic) BOOL presenting;
@property (nonatomic) BOOL syncing;
@property (nonatomic) BOOL retryScheduled;
@property (nonatomic) NSUInteger retries;
@property (nonatomic, copy) NSString *lastStatus;
@property (nonatomic, strong) id activationObserver;
@property (nonatomic, strong) id deactivationObserver;
- (instancetype)initWithHost:(UIView *)host;
- (void)sync;
- (void)restore;
@end

@implementation YTMUNativeTabCoordinator
- (instancetype)initWithHost:(UIView *)host {
    if ((self = [super init])) {
        _host = host;
        _presentations = [NSMapTable weakToStrongObjectsMapTable];
        __weak typeof(self) weakSelf = self;
        _activationObserver = [NSNotificationCenter.defaultCenter
            addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                YTMUNativeTabCoordinator *self = weakSelf;
                self.retries = 0;
                self.selectedIdentifier = nil;
                [self sync];
            }];
        _deactivationObserver = [NSNotificationCenter.defaultCenter
            addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                YTMUNativeTabCoordinator *self = weakSelf;
                self.selectedIdentifier = nil;
                [self restore];
            }];
    }
    return self;
}

- (void)dealloc {
    if (_activationObserver) [NSNotificationCenter.defaultCenter removeObserver:_activationObserver];
    if (_deactivationObserver) [NSNotificationCenter.defaultCenter removeObserver:_deactivationObserver];
}

- (void)status:(NSString *)status {
    if ([self.lastStatus isEqualToString:status]) return;
    self.lastStatus = status;
    NSLog(@"[YTMU NativeTabBar] %@", status);
}

- (void)retry {
    if (self.retryScheduled || self.retries >= 40 || !self.host.window) return;
    self.retryScheduled = YES;
    self.retries++;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        YTMUNativeTabCoordinator *self = weakSelf;
        self.retryScheduled = NO;
        [self sync];
    });
}

- (void)restore {
    for (UIView *view in self.presentations) {
        YTMUViewPresentation *saved = [self.presentations objectForKey:view];
        view.alpha = saved.alpha;
        view.userInteractionEnabled = saved.interaction;
        view.accessibilityElementsHidden = saved.accessibilityHidden;
    }
    [self.presentations removeAllObjects];
    if (self.presenting) self.host.backgroundColor = self.originalBackground;
    self.presenting = NO;
    self.bar.hidden = YES;
    self.bar.userInteractionEnabled = NO;
}

- (void)restoreDepartedViews {
    for (UIView *view in self.presentations.keyEnumerator.allObjects) {
        if (view.superview == self.host) continue;
        YTMUViewPresentation *saved = [self.presentations objectForKey:view];
        view.alpha = saved.alpha;
        view.userInteractionEnabled = saved.interaction;
        view.accessibilityElementsHidden = saved.accessibilityHidden;
        [self.presentations removeObjectForKey:view];
    }
}

- (BOOL)isVisibleStockView:(UIView *)view {
    for (UIView *current = view; current && current != self.host; current = current.superview) {
        YTMUViewPresentation *saved = [self.presentations objectForKey:current];
        CGFloat alpha = saved ? saved.alpha : current.alpha;
        if (current.hidden || alpha <= 0.01) return NO;
    }
    return [view isDescendantOfView:self.host];
}

- (void)fallback:(NSString *)reason {
    [self restore];
    [self status:reason];
    [self retry];
}

- (NSArray<YTMUNativeTabSource *> *)readSources {
    [self restoreDepartedViews];
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    YTMUCollectItems(self.host, views);
    NSMutableDictionary<NSString *, UIView *> *byIdentifier = [NSMutableDictionary dictionary];
    for (UIView *view in views) {
        id renderer = objc_getAssociatedObject(view, &kItemRendererKey);
        NSString *identifier = YTMUString(YTMUObject(renderer, @"pivotIdentifier"));
        if (!identifier || byIdentifier[identifier]) return nil;
        byIdentifier[identifier] = view;
    }
    id renderers = YTMUObject(YTMUObject(self.host, @"renderer"), @"itemsArray");
    if (![renderers isKindOfClass:NSArray.class] || ![renderers count]) return nil;
    NSMutableArray *sources = [NSMutableArray array];
    NSMutableSet *consumed = [NSMutableSet set];
    for (id wrapped in renderers) {
        id renderer = YTMUItemRenderer(wrapped);
        NSString *identifier = YTMUString(YTMUObject(renderer, @"pivotIdentifier"));
        UIView *view = identifier ? byIdentifier[identifier] : nil;
        if (!view || [consumed containsObject:identifier]) return nil;
        [consumed addObject:identifier];
        id control = YTMUObject(view, @"navigationButton");
        if (![control isKindOfClass:UIButton.class]) return nil;
        UIButton *button = control;
        if (![button isDescendantOfView:view] || ![self isVisibleStockView:button] ||
            !(button.allControlEvents & (UIControlEventTouchUpInside | UIControlEventPrimaryActionTriggered))) return nil;
        NSString *title = YTMUTitle(renderer, button);
        UIImage *normal = [button imageForState:UIControlStateNormal] ?: button.imageView.image;
        UIImage *selected = [button imageForState:UIControlStateSelected] ?: normal;
        if (!title.length || !normal) return nil;
        YTMUNativeTabSource *source = [YTMUNativeTabSource new];
        source.identifier = identifier;
        source.title = title;
        source.image = [normal imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        source.selectedImage = [selected imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        source.button = button;
        source.selected = button.selected || (button.accessibilityTraits & UIAccessibilityTraitSelected) ||
                          (view.accessibilityTraits & UIAccessibilityTraitSelected);
        [sources addObject:source];
    }
    return sources.count == byIdentifier.count ? sources : nil;
}

- (void)updateBar:(NSArray<YTMUNativeTabSource *> *)sources selectedIndex:(NSUInteger)index {
    BOOL hideLabels = [YTMUOptions()[@"noTabBarLabels"] boolValue];
    BOOL rebuild = self.bar.items.count != sources.count;
    for (NSUInteger i = 0; !rebuild && i < sources.count; i++) {
        rebuild = ![self.sources[i].identifier isEqualToString:sources[i].identifier];
    }
    if (rebuild) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSUInteger i = 0; i < sources.count; i++) {
            [items addObject:[[UITabBarItem alloc] initWithTitle:nil image:nil tag:i]];
        }
        [self.bar setItems:items animated:NO];
    }
    self.sources = sources;
    for (NSUInteger i = 0; i < sources.count; i++) {
        UITabBarItem *item = self.bar.items[i];
        YTMUNativeTabSource *source = sources[i];
        item.title = hideLabels ? nil : source.title;
        item.accessibilityLabel = source.title;
        item.image = source.image;
        item.selectedImage = source.selectedImage;
        item.enabled = source.button.enabled;
    }
    self.bar.selectedItem = self.bar.items[index];
}

- (void)sync {
    if (self.syncing) return;
    self.syncing = YES;
    @try {
        UIView *host = self.host;
        [self restoreDepartedViews];
        if (!YTMUNativeTabBarEnabled() || !host.window) {
            [self restore];
            return;
        }
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
            [self fallback:@"Waiting for foreground activation"];
            return;
        }
        NSArray<YTMUNativeTabSource *> *sources = [self readSources];
        if (!sources.count || sources.count > 5) {
            [self fallback:@"Stock fallback: waiting for complete renderer/button mapping (1-5 tabs)"];
            return;
        }
        CGRect bounds = host.bounds;
        if (!isfinite(bounds.origin.x) || !isfinite(bounds.origin.y) ||
            !YTMUNativeTabBarFits(bounds.size.width, bounds.size.height, 62, sources.count)) {
            [self fallback:@"Stock fallback: slot is invalid or too small for native tab targets"];
            return;
        }
        uint64_t selectedMask = 0;
        ptrdiff_t identifierIndex = -1;
        for (NSUInteger i = 0; i < sources.count; i++) {
            if (sources[i].selected) selectedMask |= UINT64_C(1) << i;
            if ([sources[i].identifier isEqualToString:self.selectedIdentifier]) identifierIndex = i;
        }
        ptrdiff_t index = YTMUNativeTabBarSelectedIndex(sources.count, selectedMask, identifierIndex);
        if (index < 0) {
            [self fallback:@"Stock fallback: selected tab not yet known"];
            return;
        }
        if (!self.bar) {
            self.bar = [[UITabBar alloc] initWithFrame:host.bounds];
            self.bar.alpha = 0;
            self.bar.userInteractionEnabled = NO;
            self.bar.delegate = self;
            [host addSubview:self.bar];
        }
        if (!self.presenting) {
            self.bar.alpha = 0;
            self.bar.userInteractionEnabled = NO;
        }
        self.bar.hidden = NO; // UIKit must lay out a visible bar before stock UI is hidden.
        self.bar.frame = host.bounds;
        self.bar.semanticContentAttribute = host.semanticContentAttribute;
        [self updateBar:sources selectedIndex:(NSUInteger)index];
        [self.bar setNeedsLayout];
        [self.bar layoutIfNeeded];
        CGFloat required = MAX(62.0, [self.bar sizeThatFits:host.bounds.size].height);
        if (!YTMUNativeTabBarFits(host.bounds.size.width, host.bounds.size.height, required, sources.count)) {
            [self fallback:[NSString stringWithFormat:@"Stock fallback: slot %.1fpt, native bar needs %.1fpt",
                            host.bounds.size.height, required]];
            return;
        }
        if (!YTMUHasGlassInView(self.bar, self.bar)) {
            [self fallback:@"Stock fallback: native glass material unavailable; check host SDK/compatibility mode"];
            return;
        }
        if (!self.presenting) {
            self.originalBackground = host.backgroundColor;
            self.presenting = YES;
        }
        host.backgroundColor = UIColor.clearColor;
        for (UIView *view in host.subviews) {
            if (view == self.bar) continue;
            if (![self.presentations objectForKey:view]) {
                YTMUViewPresentation *saved = [YTMUViewPresentation new];
                saved.alpha = view.alpha;
                saved.interaction = view.userInteractionEnabled;
                saved.accessibilityHidden = view.accessibilityElementsHidden;
                [self.presentations setObject:saved forKey:view];
            }
            view.alpha = 0;
            view.userInteractionEnabled = NO;
            view.accessibilityElementsHidden = YES;
        }
        [host bringSubviewToFront:self.bar];
        self.bar.alpha = 1;
        self.bar.userInteractionEnabled = YES;
        [self status:@"Native Liquid Glass tab bar active"];
    } @catch (NSException *exception) {
        [self fallback:[NSString stringWithFormat:@"Stock fallback: runtime adapter exception %@", exception.name]];
    } @finally {
        self.syncing = NO;
    }
}

- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    NSUInteger index = [tabBar.items indexOfObjectIdenticalTo:item];
    if (index == NSNotFound || index >= self.sources.count) { [self sync]; return; }
    YTMUNativeTabSource *source = self.sources[index];
    NSArray<YTMUNativeTabSource *> *current = [self readSources];
    UIButton *button = nil;
    for (YTMUNativeTabSource *candidate in current) {
        if ([candidate.identifier isEqualToString:source.identifier] && candidate.button == source.button) {
            button = candidate.button;
            break;
        }
    }
    UIControlEvents events = button.allControlEvents;
    if (button.enabled &&
        (events & (UIControlEventTouchUpInside | UIControlEventPrimaryActionTriggered))) {
        // Send ONE registered event. Sending both can navigate twice.
        UIControlEvents event = (events & UIControlEventTouchUpInside) ?
            UIControlEventTouchUpInside : UIControlEventPrimaryActionTriggered;
        [button sendActionsForControlEvents:event];
    } else {
        [self status:@"Stock fallback: selected source changed or has no registered action"];
        [self restore];
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf sync]; });
}
@end

static YTMUNativeTabCoordinator *YTMUCoordinator(UIView *host, BOOL create) {
    YTMUNativeTabCoordinator *coordinator = objc_getAssociatedObject(host, &kCoordinatorKey);
    if (!coordinator && create) {
        coordinator = [[YTMUNativeTabCoordinator alloc] initWithHost:host];
        objc_setAssociatedObject(host, &kCoordinatorKey, coordinator, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return coordinator;
}

void YTMUNativeTabBarSync(UIView *host) {
    if (!NSThread.isMainThread) {
        __weak UIView *weakHost = host;
        dispatch_async(dispatch_get_main_queue(), ^{ if (weakHost) YTMUNativeTabBarSync(weakHost); });
        return;
    }
    [YTMUCoordinator(host, YTMUNativeTabBarEnabled() && host.window != nil) sync];
}

void YTMUNativeTabBarRecordItem(UIView *item, id renderer) {
    objc_setAssociatedObject(item, &kItemRendererKey, YTMUItemRenderer(renderer), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void YTMUNativeTabBarInvalidate(UIView *host) {
    YTMUNativeTabCoordinator *coordinator = YTMUCoordinator(host, NO);
    coordinator.selectedIdentifier = nil;
    coordinator.retries = 0;
    [coordinator restore];
}

void YTMUNativeTabBarRecordSelection(UIView *root, NSString *identifier) {
    Class hostClass = NSClassFromString(@"YTPivotBarView");
    if (hostClass && [root isKindOfClass:hostClass]) {
        YTMUNativeTabCoordinator *coordinator = YTMUCoordinator(root, YTMUNativeTabBarEnabled());
        coordinator.selectedIdentifier = identifier;
        [coordinator sync];
        return;
    }
    for (UIView *view in root.subviews) YTMUNativeTabBarRecordSelection(view, identifier);
}
