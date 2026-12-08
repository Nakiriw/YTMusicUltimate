#include <assert.h>
#include <math.h>
#include <stdio.h>
#include "../Source/NativeTabBar/YTMUNativeTabBarPolicy.h"

int main(void) {
    /* Removing the fit guard would allow a native bar to cover the mini player. */
    assert(YTMUNativeTabBarFits(390, 83, 83, 5));
    assert(YTMUNativeTabBarFits(390, 83, 62, 1));
    assert(!YTMUNativeTabBarFits(390, 49, 62, 4));
    assert(!YTMUNativeTabBarFits(0, 83, 62, 4));
    assert(!YTMUNativeTabBarFits(390, 0, 62, 4));
    assert(!YTMUNativeTabBarFits(390, 83, 0, 4));
    assert(!YTMUNativeTabBarFits(NAN, 83, 62, 4));
    assert(!YTMUNativeTabBarFits(390, INFINITY, 62, 4));
    assert(!YTMUNativeTabBarFits(390, 83, NAN, 4));
    assert(!YTMUNativeTabBarFits(390, 83, 62, 0));
    assert(!YTMUNativeTabBarFits(390, 83, 62, 6));
    assert(!YTMUNativeTabBarFits(1, 83, 62, 5));
    assert(!YTMUNativeTabBarFits(219, 83, 62, 5));
    assert(YTMUNativeTabBarFits(220, 83, 62, 5));
    /* A newly observed stock selection overrides an older controller identifier. */
    assert(YTMUNativeTabBarSelectedIndex(5, 1u << 3, 0) == 3);
    assert(YTMUNativeTabBarSelectedIndex(5, 1u << 4, -1) == 4);
    assert(YTMUNativeTabBarSelectedIndex(4, 0, 2) == 2);
    assert(YTMUNativeTabBarSelectedIndex(4, 0, -1) == -1);
    assert(YTMUNativeTabBarSelectedIndex(4, 0, 4) == -1);
    assert(YTMUNativeTabBarSelectedIndex(4, 3, -1) == -1);
    assert(YTMUNativeTabBarSelectedIndex(4, 3, 2) == -1);
    assert(YTMUNativeTabBarSelectedIndex(4, 1u << 6, -1) == -1);
    assert(YTMUNativeTabBarSelectedIndex(0, 1, 0) == -1);
    assert(YTMUNativeTabBarSelectedIndex(6, 1, 0) == -1);
    puts("Native tab bar policy: 24 checks passed");
    return 0;
}
