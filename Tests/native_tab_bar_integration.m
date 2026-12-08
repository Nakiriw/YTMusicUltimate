#import <UIKit/UIKit.h>
#import "../Source/NativeTabBar/YTMUNativeTabBar.m"

// Real UIKit controls, with only the application's private data boundary substituted.
@interface YTPivotBarItemView : UIView
@property (nonatomic, strong) UIButton *navigationButton;
@end
@implementation YTPivotBarItemView
@end
@interface YTPivotBarView : UIView
@property (nonatomic, strong) id renderer;
@end
@implementation YTPivotBarView
@end
@interface TestItemRenderer : NSObject
@property (nonatomic, copy) NSString *pivotIdentifier;
@end
@implementation TestItemRenderer
@end
@interface TestBarRenderer : NSObject
@property (nonatomic, copy) NSArray *itemsArray;
@end
@implementation TestBarRenderer
@end
@interface TestAction : NSObject
@property (nonatomic) NSInteger count;
- (void)press:(id)sender;
@end
@implementation TestAction
- (void)press:(id)sender { self.count++; }
@end

@interface TestPlatterView : UIView
@end
@implementation TestPlatterView
@end

static unsigned checks;
static void check(BOOL condition, const char *message) {
    if (!condition) { fprintf(stderr, "FAIL: %s\n", message); exit(1); }
    checks++;
}

static YTPivotBarItemView *addItem(YTPivotBarView *host, NSString *identifier, TestAction *action) {
    YTPivotBarItemView *view = [[YTPivotBarItemView alloc] initWithFrame:CGRectMake(0, 0, 80, 49)];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = view.bounds;
    [button setTitle:identifier forState:UIControlStateNormal];
    [button setImage:[UIImage systemImageNamed:@"house"] forState:UIControlStateNormal];
    [button addTarget:action action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
    [button addTarget:action action:@selector(press:) forControlEvents:UIControlEventPrimaryActionTriggered];
    view.navigationButton = button;
    [view addSubview:button];
    [host addSubview:view];
    TestItemRenderer *renderer = [TestItemRenderer new];
    renderer.pivotIdentifier = identifier;
    YTMUNativeTabBarRecordItem(view, renderer);
    return view;
}

static void render(YTPivotBarView *host, NSArray<NSString *> *identifiers) {
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *identifier in identifiers) {
        TestItemRenderer *item = [TestItemRenderer new];
        item.pivotIdentifier = identifier;
        [items addObject:item];
    }
    TestBarRenderer *renderer = [TestBarRenderer new];
    renderer.itemsArray = items;
    host.renderer = renderer;
}

static int runTests(void) {
    @autoreleasepool {
        check(UIApplication.sharedApplication != nil, "UIKit action tests require UIApplicationMain");
        TestAction *baselineAction = [TestAction new];
        UIButton *baselineButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [baselineButton addTarget:baselineAction action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
        [baselineButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        check(baselineAction.count == 1, "test host must dispatch UIKit actions before adapter tests run");
        YTPivotBarView *host = [[YTPivotBarView alloc] initWithFrame:CGRectMake(0, 0, 390, 83)];
        TestAction *actionA = [TestAction new], *actionB = [TestAction new];
        YTPivotBarItemView *a = addItem(host, @"A", actionA);
        YTPivotBarItemView *b = addItem(host, @"B", actionB);
        YTMUNativeTabCoordinator *coordinator = [[YTMUNativeTabCoordinator alloc] initWithHost:host];
        render(host, @[@"B", @"A"]);
        NSArray *sources = [coordinator readSources];
        check(sources.count == 2 && [[sources[0] valueForKey:@"identifier"] isEqual:@"B"], "renderer order wins over view order");
        coordinator.sources = sources;
        UITabBar *bar = [[UITabBar alloc] initWithFrame:host.bounds];
        bar.items = @[[[UITabBarItem alloc] initWithTitle:@"B" image:nil tag:0],
                      [[UITabBarItem alloc] initWithTitle:@"A" image:nil tag:1]];
        coordinator.bar = bar;
        [coordinator tabBar:bar didSelectItem:bar.items[0]];
        if (actionB.count != 1 || actionA.count != 0) {
            fprintf(stderr, "Tap diagnostics: A=%ld B=%ld application=%p\n", (long)actionA.count,
                    (long)actionB.count, (__bridge void *)UIApplication.sharedApplication);
        }
        check(actionB.count == 1 && actionA.count == 0, "one native tap forwards exactly one event to B");
        render(host, @[@"A"]); // B remains attached, but is no longer a current route.
        [coordinator tabBar:bar didSelectItem:bar.items[0]];
        check(actionB.count == 1, "stale attached source must not navigate");
        render(host, @[@"A", @"A"]);
        check([coordinator readSources].count == 0, "duplicate renderer identifiers cannot hide stock navigation");
        render(host, @[@"A", @"B"]);
        [a.navigationButton removeTarget:actionA action:@selector(press:) forControlEvents:UIControlEventAllEvents];
        check([coordinator readSources].count == 0, "button without navigation event is not ready");
        [a.navigationButton addTarget:actionA action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
        a.hidden = YES;
        check([coordinator readSources].count == 0, "hidden current source is not ready");
        a.hidden = NO;
        a.alpha = 0;
        check([coordinator readSources].count == 0, "transparent unsuppressed source is not ready");
        a.alpha = 1;
        [a.navigationButton removeFromSuperview];
        check([coordinator readSources].count == 0, "button outside item is not ready");
        [a addSubview:a.navigationButton];
        b.navigationButton.enabled = NO;
        sources = [coordinator readSources];
        check(sources.count == 2, "disabled item can be represented as a disabled native tab");
        coordinator.sources = sources;
        [coordinator tabBar:bar didSelectItem:bar.items[1]];
        check(actionB.count == 1, "disabled source is never forwarded");

        UIView *departed = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 20, 20)];
        YTMUViewPresentation *saved = [YTMUViewPresentation new];
        saved.alpha = 0.4;
        saved.interaction = YES;
        saved.accessibilityHidden = NO;
        [coordinator.presentations setObject:saved forKey:departed];
        departed.alpha = 0;
        departed.userInteractionEnabled = NO;
        departed.accessibilityElementsHidden = YES;
        UIView *otherHost = [UIView new];
        [otherHost addSubview:departed];
        [coordinator readSources];
        check(fabs(departed.alpha - 0.4) < 0.001 && departed.userInteractionEnabled &&
              !departed.accessibilityElementsHidden && coordinator.presentations.count == 0,
              "reparented stock view regains its original presentation");
        [host addSubview:departed];
        [coordinator.presentations setObject:saved forKey:departed];
        coordinator.originalBackground = UIColor.redColor;
        coordinator.presenting = YES;
        host.backgroundColor = UIColor.clearColor;
        departed.alpha = 0;
        departed.userInteractionEnabled = NO;
        departed.accessibilityElementsHidden = YES;
        [coordinator restore];
        check(fabs(departed.alpha - 0.4) < 0.001 && departed.userInteractionEnabled &&
              !departed.accessibilityElementsHidden && [host.backgroundColor isEqual:UIColor.redColor],
              "fallback restores all saved presentation fields");
        coordinator.selectedIdentifier = @"B";
        [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
        check(coordinator.selectedIdentifier == nil, "foreground invalidates old selection evidence");

        UITabBar *materialBar = [[UITabBar alloc] initWithFrame:CGRectMake(0, 0, 390, 83)];
        for (UIView *child in materialBar.subviews.copy) [child removeFromSuperview];
        TestPlatterView *platter = [[TestPlatterView alloc] initWithFrame:CGRectMake(0, 0, 200, 62)];
        [materialBar addSubview:platter];
        materialBar.alpha = 0;
        check(YTMUHasGlassInView(materialBar, materialBar), "staging alpha does not hide a valid platter from validation");
        platter.hidden = YES;
        check(!YTMUHasGlassInView(materialBar, materialBar), "hidden platter cannot authorize takeover");
        platter.hidden = NO;
        platter.frame = CGRectMake(500, 0, 200, 62);
        check(!YTMUHasGlassInView(materialBar, materialBar), "platter outside the slot cannot authorize takeover");
        platter.frame = CGRectZero;
        check(!YTMUHasGlassInView(materialBar, materialBar), "empty platter cannot authorize takeover");
        printf("Native tab bar UIKit integration: %u checks passed\n", checks);
    }
    return 0;
}

@interface NativeTabBarTestSceneDelegate : NSObject <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic) BOOL testsStarted;
@end

@implementation NativeTabBarTestSceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [UIViewController new];
    [self.window makeKeyAndVisible];
}

- (void)sceneDidBecomeActive:(UIScene *)scene {
    if (self.testsStarted) return;
    self.testsStarted = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ exit(runTests()); });
}
@end

@interface NativeTabBarTestDelegate : NSObject <UIApplicationDelegate>
@end
@implementation NativeTabBarTestDelegate
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(NativeTabBarTestDelegate.class));
    }
}
