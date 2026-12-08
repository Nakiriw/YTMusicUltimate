#import <UIKit/UIKit.h>

FOUNDATION_EXPORT BOOL YTMUNativeTabBarEnabled(void);
FOUNDATION_EXPORT void YTMUNativeTabBarPrepareCompatibility(void);
FOUNDATION_EXPORT void YTMUNativeTabBarSync(UIView *host);
FOUNDATION_EXPORT void YTMUNativeTabBarInvalidate(UIView *host);
FOUNDATION_EXPORT void YTMUNativeTabBarRecordItem(UIView *item, id renderer);
FOUNDATION_EXPORT void YTMUNativeTabBarRecordSelection(UIView *root, NSString *identifier);
