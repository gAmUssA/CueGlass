<p align="center"><img src="assets/branding/cueglass-icon-1024-v1.png" alt="CueGlass app icon" width="128" height="128"></p>

<h1 align="center">CueGlass</h1>

<p align="center"><strong>Your script, at eye level.</strong><br>A native macOS teleprompter for talks, presentations, and recordings.</p>

<p align="center">
  <a href="https://testflight.apple.com/join/hR1cah3r"><img alt="Join the public beta on TestFlight" src="https://img.shields.io/badge/TestFlight-join%20the%20public%20beta-9d7bff?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="https://gamov.io/cueglass/"><img alt="Website" src="https://img.shields.io/badge/website-gamov.io%2Fcueglass-14102b?style=for-the-badge"></a>
</p>

<p align="center">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-blue">
  <img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-lightgrey">
  <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-green">
  <img alt="No tracking" src="https://img.shields.io/badge/tracking-none-success">
</p>

CueGlass keeps your script at eye level while you speak, with a clean presentation view and controls close at hand. No account, no ads, no analytics.

## Get it

| Option | Status |
| --- | --- |
| **[TestFlight public beta](https://testflight.apple.com/join/hR1cah3r)** | Open now, free. Open the link on a Mac with macOS 14 or later and accept the invitation in TestFlight. |
| **Mac App Store** | Coming soon, planned at $4.99. |
| **Build from source** | Free under the MIT License; see [AGENTS.md](AGENTS.md). |

GitHub does not publish CueGlass binaries. A local build is unsigned and not notarized, so macOS may refuse to open it; this project does not provide instructions for bypassing Gatekeeper. The universal app supports Apple silicon and Intel Macs.

## Rehearse a script

1. Start with a blank script, choose **Try a Sample**, or drop one or more TXT or RTF files into the editor. Imports open as separate drafts. Save each as a `.cueflow` document.
2. Use **Find** (⌘F), click in the line you want, then choose **Start Here**. Use **Playback → Return to Rehearsal Mark** to practice that passage again.
3. Click **Play**. With the preview focused, Space pauses or resumes. Use ↑ and ↓ to change the pace in lines per minute. **Focus Mode** enlarges the preview. **Stop Take** returns you to editing.
4. Open **Present** to choose a display, Floating Window or Camera Dock. Camera Dock starts paused. Escape stops presenting and keeps your place in a paused local preview. Use the named **Return** command if you want to restore a previous destination from Camera Dock.

The inspector holds text, guide, countdown, timing and mirroring controls. **CueGlass → Settings…** (⌘,) holds keyboard and clicker shortcuts, pace steps and control visibility. **Help → Welcome Tour** replays the introduction.

For a one-minute test, try the [144-word ferry script](Fixtures/rehearsal.txt). Find “silver compass” to practice a pickup. Use sample text when checking screen sharing. Camera Dock and the floating window may be visible in a recording.

## Requirements and limits

- macOS 14 or later; full runtime verification on macOS 14 is still pending.
- Follow Voice (voice-following scroll) needs macOS 26 or later and is hidden on earlier systems. The rest of the app is unaffected.
- You can work with local documents offline. Cross-Mac iCloud syncing is still under test. Keep a local copy of important scripts.
- Some advanced RTF elements may be simplified in the teleprompter view; the original source remains in the document.

## Feedback

Send feedback through TestFlight, email [support@gamov.io](mailto:support@gamov.io) or open an [issue](https://github.com/gAmUssA/CueGlass/issues). Include your Mac model, macOS version, CueGlass build and the last action before the problem. Leave private script text out of screenshots. See also the [privacy policy](https://gamov.io/cueglass/privacy/) and [support page](https://gamov.io/cueglass/support/).

## For contributors

Build and test instructions, implementation notes, and agent guidance are in [AGENTS.md](AGENTS.md). Product architecture and current verification limits are in [Architecture](docs/ARCHITECTURE.md), [Implementation status](docs/IMPLEMENTATION_STATUS.md), and the [Manual test plan](docs/MANUAL_TEST_PLAN.md). Design research and recorded technical decisions are under [`docs/design`](docs/design/README.md) and [`docs/adr`](docs/adr/README.md).

## License

CueGlass is free software under the MIT License; see [LICENSE](LICENSE).
