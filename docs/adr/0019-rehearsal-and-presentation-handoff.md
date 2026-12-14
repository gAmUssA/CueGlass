# Rehearsal, ownership and leaving a presentation

Accepted for the TestFlight trial on 2026-12-14. This extends [0001](0001-native-document-and-immutable-take.md) and [0005](0005-native-surfaces-commands-and-timing.md). It supersedes the automatic return and first-use disclosure provisions of [0012](0012-camera-dock-placement.md).

## Why

An operator needs to prepare another script without disturbing a recording. The words on the guide should survive a change of screen. A command named Stop Presenting must never reopen a previous display or start motion. The [operator audit](../design/macos-ux-audit.md) reproduced all three failures.

## Decisions

- A new document is blank. The sample is an explicit, undoable insertion. Editing drives a disposable preview and a temporary rehearsal mark. Play takes the current revision, guide anchor and direction. Source changes invalidate the mark when the text it refers to changes. Find and free browsing remain available while editing is locked.
- From preparation until Stop Take or close, one document owns the session. This includes countdown, a prepared timer, Follow Voice, a paused rehearsal and a hidden operator. Using a display for a calibration pattern also reserves it. An empty or unavailable script cannot acquire a take. Failed initial preparation releases ownership. A second request names the owner and offers to show its window. A running take continues. A start still queued behind layout is canceled to avoid delayed motion. Stop Take releases editing and ownership.
- The first Camera Dock request explains full-screen sharing and recording before any prompt can appear. Cancel leaves the current surface untouched. Opening the Dock stages the same take paused. The operator keeps a visible reminder. Click-through applies only to a playing Floating Window.
- Stop Presenting, Escape and the close button remove the live surface, keeping the same take paused in Local Preview at the current guide position. Only an explicit return from Camera Dock can restore the prior surface and its previous play state. The command names the destination and whether it will resume. If that display has gone away, keep the local preview paused. Stop Take always discards return intent.
- Transport verbs, countdown digits, timing state and microphone status follow the underlying session. A failed timer must leave a first rehearsal editable and preserve any pre-existing take. An explicit successful change of mode retains the microphone safeguards in [0013](0013-microphone-continuity-and-catch-up.md).

## Consequences

The document format is unchanged. Rehearsal position, return intent, temporary contrast changes and microphone state stay out of the script. Screen sharing, keyboard access, speech hardware and optical alignment still require manual checks on the intended equipment.
