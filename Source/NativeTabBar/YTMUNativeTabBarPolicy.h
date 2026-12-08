#ifndef YTMU_NATIVE_TAB_BAR_POLICY_H
#define YTMU_NATIVE_TAB_BAR_POLICY_H

#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

/* Never grow into the mini player or ask a bare UITabBar to present a More tab. */
static inline bool YTMUNativeTabBarFits(double width, double height,
                                      double requiredHeight, size_t count) {
    return isfinite(width) && isfinite(height) && isfinite(requiredHeight) &&
           width >= 44.0 * count && requiredHeight > 0 && height >= requiredHeight &&
           count > 0 && count <= 5;
}

static inline ptrdiff_t YTMUNativeTabBarSelectedIndex(size_t count,
                                                    uint64_t selectedMask,
                                                    ptrdiff_t identifierIndex) {
    if (count == 0 || count > 5) return -1;
    uint64_t validMask = selectedMask & ((UINT64_C(1) << count) - 1);
    if (validMask & (validMask - 1)) return -1;
    if (validMask && !(validMask & (validMask - 1))) {
        for (size_t i = 0; i < count; i++) {
            if (validMask & (UINT64_C(1) << i)) return (ptrdiff_t)i;
        }
    }
    return identifierIndex >= 0 && (size_t)identifierIndex < count ? identifierIndex : -1;
}
#endif
