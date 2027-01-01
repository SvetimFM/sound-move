# 0027. Cover each scene before it leaves the foreground

Proposed on December 30, 2026. Applies to Homer and the independent
[Camera Check](../../testing/camera-check.md) project. Extends
[the foreground camera policy](0026-camera-foreground.md).

## Context

A room photograph can fill one iPad window while a second window holds
an estimate. The old implementation took the first connected window
scene when any scene stopped being active.
[Apple’s connected scene collection](https://developer.apple.com/documentation/uikit/uiapplication/connectedscenes)
is a set and can contain both background and foreground scenes.
The first element does not identify the window that needs covering.
This was a code defect. No real household or exposed snapshot was seen.

[UIKit’s background guide](https://developer.apple.com/documentation/uikit/preparing-your-ui-to-run-in-the-background)
describes the system snapshot taken after the background transition.
Repainting a root SwiftUI overlay alone can leave an independently
presented camera or document above it.

## Decision

* Install one observer when the app starts, before constructing the
  window group. Cover all affected app scenes, including when a
  full-screen camera has displaced the original view hierarchy.
* Read the exact window scene from the lifecycle notification. UIKit
  provides the affected scene on
  [deactivation](https://developer.apple.com/documentation/uikit/uiscene/willdeactivatenotification)
  and [disconnection](https://developer.apple.com/documentation/uikit/uiscene/diddisconnectnotification).
  Do not search an unordered list or use whichever window has the keyboard.
* Create one opaque, non-key window above the affected scene’s modals.
  Show it synchronously without animation. Repeat requests for that
  scene reuse it. The only input is the fixed app name. The window
  background is opaque before the SwiftUI content draws.
* A foreground transition still waits for
  [activation](https://developer.apple.com/documentation/uikit/uiscene/didactivatenotification).
  Only activation or disconnection of the same scene removes its cover.
  Reserve a slot before creation and release it before hiding. A nested
  callback can retire a half-built window without disturbing a newer one.
* Leave actual camera permission, preview, stop, storage and sync rules
  independent. A privacy cover cannot make a stale frame eligible.

## Consequences

A brief branded screen during an interruption or relaunch is expected.
The [lifetime tests](../../../ios/Packages/HomerDomain/Tests/HomerDomainTests/ScenePrivacyTests.swift)
check object identity, interleavings, nested callbacks and release of
references. Build checks inspect source membership, startup wiring and
the linked UIKit scene notifications. None of these checks can show
what the compositor actually captured. Run the [multiwindow trial](../../testing/room-scan.md#protect-two-windows) before release.
This design does not prevent a person from taking a screenshot while
the app is active or secure material someone already exported.
