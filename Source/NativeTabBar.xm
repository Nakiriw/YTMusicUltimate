#import "Headers/YTPivotBarView.h"
#import "Headers/YTPivotBarItemView.h"
#import "Headers/YTPivotBarViewController.h"
#import "NativeTabBar/YTMUNativeTabBar.h"

%hook YTPivotBarItemView
- (void)setRenderer:(id)renderer {
    // Capture the renderer even when another hook removes the visible text.
    YTMUNativeTabBarRecordItem(self, renderer);
    %orig;
}
%end

%hook YTPivotBarView
- (void)layoutSubviews {
    %orig;
    YTMUNativeTabBarSync(self);
}
- (void)didMoveToWindow {
    %orig;
    YTMUNativeTabBarSync(self);
}
- (void)setRenderer:(YTIPivotBarRenderer *)renderer {
    YTMUNativeTabBarInvalidate(self);
    %orig;
    // Wait until all existing renderer hooks have finished adding/removing tabs.
    __weak UIView *weakHost = self;
    dispatch_async(dispatch_get_main_queue(), ^{ if (weakHost) YTMUNativeTabBarSync(weakHost); });
}
%end

%hook YTPivotBarViewController
- (void)selectItemWithPivotIdentifier:(NSString *)identifier {
    %orig;
    if (self.isViewLoaded) YTMUNativeTabBarRecordSelection(self.view, identifier);
}
%end

%ctor {
    if (YTMUNativeTabBarEnabled()) {
        YTMUNativeTabBarPrepareCompatibility();
        %init;
    }
}
