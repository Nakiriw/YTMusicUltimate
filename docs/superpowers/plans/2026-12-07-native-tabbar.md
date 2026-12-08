# Native Liquid Glass Tab Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an opt-in native Liquid Glass tab bar targeting YouTube Music 9.49.2.

**Architecture:** A coordinator associated with YTPivotBarView owns a native UITabBar and weak references to the stock buttons. Hooks record item renderers and controller selection; all presentation is scoped to the stock bar. Restore the original controls when preparation or runtime capability checks fail.

**Tech Stack:** Objective-C, Logos, UIKit, Theos, portable C policy tests.

**Spec:** ../specs/2026-12-07-native-tabbar-design.md

## Global Constraints

- Keep the existing iOS 13 deployment target and iOS 16.5 SDK build working.
- Target YouTube Music 9.49.2 on iOS 27; older systems keep stock UI.
- Native bar must fit the original slot, preserving mini player layout.
- Feature is opt-in and requires restart; no unrelated playback changes.

## Review Focus

- Reordered/hidden/download tabs must forward to the matching live button, never a stale numeric index.
- Cold launch, background/foreground and renderer replacement must never hide working navigation before a replacement is ready.
- Missing/ambiguous selected state must not fabricate a different selected tab.
- Small/zero/invalid geometry must preserve stock controls.
- Disable and fallback must restore alpha, interaction, accessibility and background state.

### Task 1: Native bar coordinator and hooks

**Files:** Source/NativeTabBar/YTMUNativeTabBar.{h,m}, Source/NativeTabBar/YTMUNativeTabBarPolicy.h, Source/NativeTabBar.xm, Tests/test_native_tab_bar_policy.c.

**Interfaces:** YTMUNativeTabBarEnabled(), YTMUNativeTabBarPrepareCompatibility(), YTMUNativeTabBarSync(UIView *), YTMUNativeTabBarRecordItem(UIView *, id), YTMUNativeTabBarRecordSelection(UIView *, NSString *).

- [x] Write and run C tests for insufficient/invalid geometry, item count limits and ambiguous or absent selection; expect missing policy header before implementation.
- [x] Implement policy and coordinator: final renderer identifiers, native item mirroring, exactly one stock action, bounded retries, runtime native-material checks, restoration and foreground sync.
- [x] Add scoped hooks for renderer capture, layout/window sync and controller selection.
- [x] Run C tests and compile/preprocess new Objective-C/Logos against the existing SDK; review lifecycle and restoration manually.

### Task 2: Settings, build and handoff

**Files:** Source/Prefs/TabBarSettingsController.m, localized strings, .github/workflows/native-tabbar.yml, docs/native-tabbar.md.

**Interfaces:** nativeLiquidGlassTabBar boolean in the existing YTMUltimate dictionary; uses Task 1's enabled/compatibility interface.

- [x] Add the preference and restart/OS explanation, retaining existing setting indices.
- [x] Add a macOS source-only build workflow with package artifacts; keep the existing IPA workflow.
- [x] Document target version, fallback logs and a real-device checklist including renderer changes, labels, Downloads, safe area, player transitions and VoiceOver.
- [ ] Run policy tests, compile checks, localization/plist checks and git diff --check; package a source zip and git patch for the user.
- [ ] Obtain a fresh code review, address important findings, then verify final artifacts. Remote push/Actions execution is not assumed by this plan.

## Verification record

24 policy assertions passed after the expected initial failure and review regressions. Four translation units (adapter, generated Logos Objective-C++, settings controller, UIKit integration test) compiled to arm64 iOS objects with the existing 16.5 SDK and iOS 13 deployment target. Six shared function symbols matched across the actual .m/.xm objects after reproducing and fixing C++ name mangling. The standalone settings compile used an empty rootless.h shim for unused header macros; the real Theos workflow uses its own header.

Fresh read-only review completed; important source mapping, stale selection, restoration, geometry and material visibility findings addressed. UIKit integration tests are supplied for macOS but were not executed on Windows. Full Theos linking and real 9.49.2 behavior remain unverified until their respective environments run.
