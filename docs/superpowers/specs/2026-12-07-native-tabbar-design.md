# Native Liquid Glass tab bar

Approved in chat for YouTube Music 9.49.2 on iOS 27, based on Nakiriw/YTMusicUltimate at e5530b1.

Use a real UIKit UITabBar inside YTPivotBarView. Preserve YouTube Music navigation by forwarding to the corresponding original button, identified by pivotIdentifier. Read the final rendered items after the existing hide/download hooks. Mirror titles, icons, accessibility labels and selection. Keep the original view hierarchy alive and restore its presentation if the adapter cannot prepare a complete, usable native bar.

Add an opt-in nativeLiquidGlassTabBar preference under tab settings, requiring restart like other plugin settings. Older systems keep the stock bar. Only this tab bar is in scope; the mini player retains its existing appearance. Fit the native bar inside the original slot so it follows stock transitions and does not cover the mini player or change the content inset. If the slot is too small, retain the stock bar and log the reason.

## Approaches

Chosen: native UITabBar over the original controls, following EeveeSpotify's architecture. It provides system drawing and selection interaction while retaining original navigation. A UIGlassEffect background alone would keep custom tab interaction and would not meet the requested native tab bar behavior. Replacing the root controller with UITabBarController would interfere with the app's existing player/navigation hierarchy.

## Constraints and verification

Keep the existing iOS 13 deployment target and iOS 16.5 SDK build working by using public UITabBar APIs plus runtime capability checks. On iOS 26 and later, request modern compatibility mode early only when opted in. This is a process-wide UIKit compatibility setting; disabling the switch takes effect after restart. Do not spoof the executable SDK or apply Spotify-specific remote flags.

Require a system glass platter/effect before hiding stock controls. Log the host version and reason for fallback. Compile checks and portable policy tests are possible on Windows; real UIKit rendering, 9.49.2 private selectors, and device interaction require a macOS/iOS build and device validation. No claim of device compatibility without that evidence.
