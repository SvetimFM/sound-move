# 0026. Admit a picture only from a live preview in the presenting window

Proposed on December 30, 2026. Extends the [paper camera](0025-document-camera.md),
[room scan](0020-room-scan.md) and [walkthrough](../live-walkthrough.md).
These are design decisions. The [hardware trial](../../testing/room-scan.md#catch-an-interruption-or-a-buffered-picture)
is still open.

## Context

A camera permission alert can temporarily cover the window that asked.
A second window can stay active. A video sample may arrive late, including
after a person asks for a fresh view. A running AV session can be waiting
for its first visible frame, or an image processor can repeatedly fail
while a preview looks healthy. These are separate questions.

## Decisions

* One [admission state](../../../ios/Packages/HomerData/Sources/HomerData/CameraAdmission.swift)
  belongs to one paper, still or video camera presentation. Ask once in
  the active scene. Wait through the permission alert. Recheck permission
  when the response and foreground have both arrived. A stopped
  presentation cannot restart. Stop an open camera on loss of activity.
  RoomPlan and label scanning have their own attempt tokens.
* For AVFoundation, observe [the presenting scene](https://developer.apple.com/documentation/uikit/uiscene/activationstate-swift.enum/foregroundactive).
  Check its identity and [deactivation](https://developer.apple.com/documentation/uikit/uiscene/willdeactivatenotification)
  independently of other windows. Stop checking a still camera’s preview
  during exposure, when the layer may briefly freeze. A final delivery
  still requires the same active scene and video permission.
* Require a nonempty [rendering preview](https://developer.apple.com/documentation/avfoundation/avcapturevideopreviewlayer/ispreviewing)
  in that window before enabling a shutter or opening
  [the frame window](../../../ios/Packages/HomerData/Sources/HomerData/CameraFrameWindow.swift).
  Check again at the shutter and at the last video handoff. This is a
  check on the rendering layer. It cannot tell what the resident saw or
  establish that no other element covered the picture.
* A frame’s presentation time and the session’s
  [synchronization clock](https://developer.apple.com/documentation/avfoundation/avcapturesession/synchronizationclock)
  share a timebase. Subtract the presentation time from the clock reading
  to estimate the age. Subtract that age from a monotonic arrival stamp
  taken before the clock read. Delays in the read can make a frame look
  older. Use the resulting stamp for the existing comparisons with taps.
  Use the same age for the approximate civil time. These times are local
  estimates and cannot verify when any external event took place.
* Discard untrustworthy, out-of-order, duplicate or more than two-second-old
  samples. Reject a sample from before preview admission. Check age again
  after analysis, encoding and transfer to the main actor. The live
  window retains only timing information for the four most recent queued
  pictures. The existing stream and run keep their own size limits.
  This does not change the separate handling of views already accepted
  into the run, or of a request already in flight.
* Allow ten seconds for an AV preview. During live sampling, allow twelve
  seconds between successful image analyses. This timer measures local
  Vision work, independently of network response or changes in the room.
  A blurry or unchanged view can count as successful analysis even if
  no picture is chosen. End a stalled session and allow review of
  previous suggestions. Never use a raw frame as a fallback when
  analysis fails.
* These durations and the three-second label window check are product
  choices. Record false stops, delayed starts, flash behavior and
  dark-room behavior on hardware before release. The periodic checks
  run on the main actor. A suspended or blocked app may report later.
  A blocked AV startup can delay a queued hardware stop even after
  Homer has stopped accepting samples.

## Alternatives and consequences

Accepting callback arrival as capture time is inexpensive but a buffered
picture can appear newer than a tap. Treating every loss of foreground
as a denial also loses the normal permission flow. Waiting indefinitely
for a usable picture leaves a person with no explanation. A conservative
cutoff can discard genuine images or require restarting a slow camera.
Keep manual counting and previously received suggestions available.

The [room](../../../ios/Packages/HomerData/Tests/HomerDataTests/LiveRoomTests.swift)
and [carton](../../../ios/Packages/HomerData/Tests/HomerDataTests/CartonRunTests.swift)
checks use synthetic pictures and local response doubles. The design
adds no new upload, account permission, payment or analytics. Existing
online consent, scope, pacing, preview and confirmation rules still apply.

## How Homer chooses a clear view

The [previous check](../../../ios/Packages/HomerData/Sources/HomerData/WalkthroughKeyframeDecision.swift)
used the difference in brightness between pixels four places apart
on the same row. An image with distinct horizontal shelves but no
horizontal variation gets a zero. A pattern repeating every four
pixels can get the same result regardless of contrast.

[Measure the first plane](../../../ios/Packages/HomerData/Sources/HomerData/WalkthroughImageDetail.swift)
of the requested full-range or video-range bi-planar image only. Compare
brightness along rows and columns at separations of one, two and four
pixels on a four-pixel grid. Compute six independent mean squares, divide
by 255 squared and use the largest. Taking the largest mean keeps a
single strong direction from being diluted. The current provisional
threshold is 0.015. No unrecognized format gets a passing default.

Space local analyses by at least 125 milliseconds of acquisition time.
A valid observation can keep the camera healthy without qualifying
as a picture. After two seconds of sustained low detail, show a brief
tip. Announce the tip once per session. Reset it on recovery. The first
usable view needs no earlier comparison. Later views must still pass
the change or hold rules, using monotonic time. A failed comparison
breaks a hold. No local measurement authorizes sharing.

The [controlled inputs](../../../ios/Packages/HomerData/Tests/HomerDataTests/WalkthroughImageDetailTests.swift)
are synthetic. Sparse sampling can miss fine edges. High noise,
motion, low contrast, lens distance and lighting can all change the
signal. More orientations may now pass, so compare the actual number
and cost of requests as well as missed views. See the
[rotation checks](../../testing/room-scan.md#rotate-a-clear-view).
