# CueGlass

CueGlass is a native macOS teleprompter for talks, presentations, and recordings. It keeps your script at eye level while you speak, with a clean presentation view and controls close at hand.

## What you can do

- Open and edit plain-text, RTF, and CueGlass documents.
- On first launch, a short tour points at the script, the pace control, Play, and Present. Replay it from Help ▸ Welcome Tour.
- Set your reading pace in lines per minute and adjust typography without replacing the document’s original formatting.
- Present full-screen on a selected display or use a floating prompter window.
- Opt into a compact Camera Dock: a black island anchored to the top of the display around the camera housing (the MacBook notch, or an emulated housing on other displays), with the prompt below the housing band and a plain-tray opt-out.
- Use a reading guide, optional mirrored text, countdowns, timed scrolling, and keyboard or clicker controls.

## Try CueGlass

CueGlass is open source under the MIT License, and the source is freely available here. The product page, privacy policy and support page are at [gamov.io/cueglass](https://gamov.io/cueglass/). GitHub does not publish CueGlass binaries. The signed build will be available on the Mac App Store, and a TestFlight invitation link will be added here once it is ready. Until then, build CueGlass from source, following the commands in [AGENTS.md](AGENTS.md). The universal app supports Apple silicon and Intel Macs. A local build is unsigned and has not been notarized, so macOS may prevent it from opening; this project does not provide instructions for bypassing Gatekeeper.

CueGlass needs macOS 14 or later; full runtime verification on macOS 14 is still pending. Follow Voice (voice-following scroll) needs macOS 26 or later and is hidden on earlier systems; the rest of the app is unaffected. The initial release is local-first: documents stay on your Mac, and iCloud synchronization is planned for a later milestone.

## Documents

Open `.txt`, `.rtf`, or `.cueflow` files from Finder or from the app. CueGlass preserves the imported source while applying presentation typography separately. Some advanced RTF elements may be simplified in the teleprompter view; the original source remains available in the document.

## For contributors

Build and test instructions, implementation notes, and agent guidance are in [AGENTS.md](AGENTS.md). Product architecture and current verification limits are in [Architecture](docs/ARCHITECTURE.md), [Implementation status](docs/IMPLEMENTATION_STATUS.md), and the [Manual test plan](docs/MANUAL_TEST_PLAN.md). Design research and recorded technical decisions are collected under [`docs/design`](docs/design/README.md) and [`docs/adr`](docs/adr/README.md).

## License

CueGlass is free software under the MIT License; see [LICENSE](LICENSE).
