# External speech models for Follow Voice

OBSERVED — Research read date: **2026-12-06 (America/New_York)**. Repository
baseline: `team/whisper-research-dev`; task bean `cueglass-srpv`. This document
changes no recognition behavior and reports no locally executed model benchmark.
**OBSERVED** means read in the cited source, including authors' reported results,
not independently reproduced. **UNVERIFIED** marks proposals, estimates, and gaps.
Each paragraph or table-cell label applies to all its statements.

## Summary

- **UNVERIFIED — recommendation:** spike **WhisperKit with Whisper `base.en`**,
  in-process, English only, before offering a second recognizer setting. Keep
  Apple as the shipping baseline. The hypothesis is that a small native model
  plus CueGlass's known-script matcher can meet live following needs; it is not
  a claim that base.en beats Apple in recognition accuracy.
- **OBSERVED:** the existing boundary is named `VoiceCaptureSource`, not
  `VoiceSource`. It needs timed, revisable hypotheses and lifecycle/model/device
  operations; replacing a file-transcription call is insufficient (R1–R4 below).
- **OBSERVED:** WhisperKit provides Swift/Core ML integration and a microphone
  streaming helper, but that helper waits for over one second of new audio and
  keeps two unconfirmed segments by default [S3, S4]. **UNVERIFIED:** suitable
  word latency and safe finalization need an adapter and measured acceptance.
- **OBSERVED:** CueGlass's App Store entitlement input has no network client
  entitlement; the public privacy page explicitly promises no sandbox network
  access [R7, S23]. **UNVERIFIED:** downloading models in-app requires a new
  entitlement/privacy decision; bundling one model avoids that particular change.

## What the follower actually needs

| Evidence | Observed contract and consequence |
|---|---|
| R1 | **OBSERVED:** [VoiceFollowCoordinator.swift:45](../../CueFlow/Voice/VoiceFollowCoordinator.swift#L45) defines locale discovery, readiness, explicit install/progress/cancel, start/stop, input selection/observation and captured-audio clock. `start` yields `AsyncThrowingStream<TranscriptEvent, Error>`. |
| R2 | **OBSERVED:** [SpeechVoiceSource.swift:438](../../CueFlow/Voice/SpeechVoiceSource.swift#L438) requests volatile, fast and alternative results plus audio ranges/confidence. Lines 446–480 convert script and command results separately, with `availableAt`, replacement range, `isFinal`, and `finalizedThrough`. |
| R3 | **OBSERVED:** [VoiceTranscript.swift:53](../../Packages/CueFlowCore/Sources/CueFlowCore/VoiceTranscript.swift#L53) keeps finalized words immutable; a volatile update replaces the tail from its range start. Each final/volatile list is capped at 96 words. Overlapping windows must deduplicate against a stable audio timeline. |
| R4 | **OBSERVED:** [VoiceFollowCoordinator.swift:130](../../CueFlow/Voice/VoiceFollowCoordinator.swift#L130) allows discontinuities only when volatile words are absent and derives pace from finalized speech. [Line 681](../../CueFlow/Voice/VoiceFollowCoordinator.swift#L681) processes commands first, excludes command-only events, and suppresses alignment during pending commands/spoken pause. |
| R5 | **OBSERVED:** [VoiceFollowPolicy.swift:3](../../Packages/CueFlowCore/Sources/CueFlowCore/VoiceFollowPolicy.swift#L3) uses an eight-word tail, a local window of three words back/16 forward, two adjacent matches to advance, stronger evidence for jumps, confidence threshold 0.3, and a 1.2 s silence hold. Negative confidence means unavailable, not certainty. |
| R6 | **OBSERVED:** [SpeechVoiceSource.swift:72](../../CueFlow/Voice/SpeechVoiceSource.swift#L72) discovers supported locales at runtime; [line 424](../../CueFlow/Voice/SpeechVoiceSource.swift#L424) enables the contextual DictationTranscriber only for English. [VoiceTransportCommand.swift:51](../../Packages/CueFlowCore/Sources/CueFlowCore/VoiceTransportCommand.swift#L51) uses a 0.75 s stability interval; the coordinator polls every 200 ms (line 709). |
| R7 | **OBSERVED:** [App Store entitlements](../../CueFlow/Resources/CueFlow-AppStore.entitlements) include sandbox, selected-file read/write, audio-input and proposed iCloud keys, but neither `network.client` nor `network.server`. [ADR 0015](../adr/0015-mac-app-sandbox-entitlements.md) leaves the additional microphone key unsettled; [ADR 0016](../adr/0016-app-store-signing-and-fastlane.md) describes the provisional signing path. |

**OBSERVED:** [ADRs 0007–0011](../adr/README.md) require one shared timeline,
manual priority, transient audio/transcripts, exact English wake phrases, and
independent command-channel finalization. [ADR 0013](../adr/0013-microphone-continuity-and-catch-up.md)
supersedes fatal handling of ordinary route changes: preserve the recognizer and
take while rebuilding one audio tap, with confirmed-speech catch-up targeted at
0.7 s subject to the configured maximum. The router owns that tap
([VoiceCaptureRouter.swift:102](../../CueFlow/Voice/VoiceCaptureRouter.swift#L102)).

**OBSERVED:** [Implementation status](../IMPLEMENTATION_STATUS.md) and the
[manual test plan](../MANUAL_TEST_PLAN.md) distinguish historical failures from
later owner-confirmed human Follow Voice acceptance. Hot-plug, some picker
recovery and catch-up observations remain open. Those records validate neither
an external model nor its behavior in a signed App Store build.

**UNVERIFIED — proposed latency budget:** measure word acoustic end → first
usable hypothesis, stable word, alignment decision, and visible guide separately.
Aim for p95 usable-hypothesis delay ≤750 ms during continuous speech and stable
word delay ≤1.2 s; report command confirmation separately. These are spike gates,
not existing product guarantees. The 0.7 s catch-up is downstream motion, not an
ASR allowance. Waiting for sentence-end or multi-second chunks risks repeated
silence holds even if file throughput is faster than real time (R4–R6).

**UNVERIFIED — locale scope:** the first spike should validate `en-US` only.
A model's language list does not establish tokenization, accent quality, command
support, or live following for every locale. Broader coverage needs human tests;
non-space-delimited scripts especially need the existing tokenizer reviewed.

## Candidate comparison

**OBSERVED:** Whisper's current README lists tiny/base/small/medium/large/turbo
at 39/74/244/769/1550/809 million parameters. The first four have `.en` variants;
the current tokenizer lists 100 languages, but support depends on checkpoint
and quality varies substantially [S1]. Its advertised relative speeds use an
NVIDIA A100, not a Mac. Runtime packaging, quantization and checkpoint must be
specified independently; parameter counts are not RAM requirements.

| Option | License, size, languages | Live hypotheses and Mac integration | Reported Apple-silicon performance / fit |
|---|---|---|---|
| Apple SpeechAnalyzer baseline | **OBSERVED:** proprietary system framework/model; OS-managed assets, runtime locale query; CueGlass gates it to macOS 26+. **UNVERIFIED:** fixed model parameter count/download size and a current exhaustive locale list. | **OBSERVED:** native Swift streaming with volatile/final results and timestamps [S2, R2]; already integrated with a separate contextual command module. | **OBSERVED:** Argmax reports 70× audio/wall-time, 14.0% WER on its English Earnings22 subset, M4 Mac mini/macOS 26 beta seed 1 [S5]. **UNVERIFIED:** current-OS p95 live latency. |
| Whisper via whisper.cpp | **OBSERVED:** MIT runtime; MIT Whisper weights. GGML disk sizes tiny→large: 75/142/466 MiB, 1.5/2.9 GiB; reported RAM ~273/388/852 MB, 2.1/3.9 GB. Whisper languages above [S1, S6]. | **OBSERVED:** C/C++, Swift binding/XCFramework; Metal GPU and optional Core ML encoder on ANE. Example re-decodes every 500 ms over 5 s; VAD alternative waits for silence [S6, S7]. **UNVERIFIED:** a CueGlass C adapter with word timestamps, overlap reconciliation and cancellation. | **OBSERVED:** M1 Ultra/64 GB/macOS 26.2 report at `f53dc74`, eight threads, Core ML+Metal, flash attention off: base encoder 34.28 ms, decoder benchmark 2.11 ms [S8]. These are component microbenchmarks, not live word delay. |
| WhisperKit | **OBSERVED:** MIT Swift library, MIT Whisper weights; macOS 14+ prerequisite. Model catalog includes tiny through large-v3-turbo, compressed turbo labeled 626 MB [S3, S9]. Base.en tree totals 146,707,731 bytes/19 files at read time [S10]; language coverage follows checkpoint. | **OBSERVED:** SPM/Core ML, microphone streaming helper, word timestamps [S3, S5]. Helper's >1 s new-audio threshold and two-segment confirmation are explicit [S4]. **UNVERIFIED:** safe bounded partial/final mapping; library helper is not a drop-in capture owner. | **OBSERVED:** same M4 comparison reports base.en 111× /15.2% WER, small.en 35× /12.8% WER [S5]. **UNVERIFIED:** selected model's live latency on an entry-level Mac. Best integration candidate for a spike, not an accuracy winner. |
| MLX Whisper | **OBSERVED:** MIT mlx-examples; Whisper weights separately MIT. Python package, converted models and four-bit conversion; family/languages above [S1, S11]. **UNVERIFIED:** exact shipped quantized size/RAM. | **OBSERVED:** file/array transcription and word timestamps; automatic Hub download when given a repository [S11]. **UNVERIFIED:** rolling-window adapter plus embedded Python or a separately validated Swift port. MLX support in Swift does not itself make this Python implementation a Swift package. | **OBSERVED:** one author reports 60 s Hebrew audio in 2.02 s (29.6×), M5 Max/36 GB, versus CPU faster-whisper below [S12]. Single sample, fine-tuned model, no reproducible stock-model live p95 established. |
| faster-whisper | **OBSERVED:** MIT library on CTranslate2; Whisper model family/languages; INT8 options [S13]. **UNVERIFIED:** selected converted artifact footprint. | **OBSERVED:** Python integration, VAD/word timing, streaming wrappers linked upstream [S13]. Current CTranslate2 docs now describe experimental MPS on Apple silicon, explicit `device="mps"`; auto still selects CPU [S14]. **UNVERIFIED:** end-to-end faster-whisper MPS support/performance for the pinned combination; no native Swift adapter verified. | **OBSERVED:** S12 reports CPU INT8/14 threads, 60 s in 11.77 s (5.1×) on M5 Max. Upstream S13 headline benchmarks use RTX 3070 Ti or Intel CPU, not Apple GPU. **UNVERIFIED:** Mac MPS benchmark and App Store Python packaging. |
| distil-whisper (`distil-large-v3`) | **OBSERVED:** MIT; 756M parameters, English; model card reports 6.3× versus large-v3 [S15]. **UNVERIFIED:** exact converted size; ~1.51 GB FP16 weight-only arithmetic excludes metadata/runtime. | **OBSERVED:** distilled Whisper checkpoint, not a new streaming runtime; sequential/chunked long-form transcription [S15]. **UNVERIFIED:** use via a verified compatible converter/runtime, rather than importing the model card's Python stack into Swift. | **UNVERIFIED:** no Apple-silicon benchmark for this exact checkpoint/runtime verified here. The card's relative speed is not a Mac live-latency result. |
| Whisper large-v3-turbo | **OBSERVED:** MIT; 809M, multilingual, four decoder layers replacing 32 [S16]; 1.6 GB FP16 /~0.6 GB compressed variants in Argmax's study [S17]. | **OBSERVED:** 30 s receptive field, chunk-and-stitch for long files; usable through Whisper runtimes above [S16]. **UNVERIFIED:** turbo is not inherently streaming, nor automatically preferable for following. | **OBSERVED:** optimized WhisperKit study reports ~0.45–0.46 s mean hypothesis latency but ~1.7 s confirmed latency, M3 Max ANE/TIMIT [S17]. **UNVERIFIED:** reproduction with the public package/artifact; do not assign this result to every turbo conversion. |
| Parakeet TDT v3 via FluidAudio | **OBSERVED:** NVIDIA 0.6B model, CC-BY-4.0, 25 European languages; FluidAudio runtime Apache-2.0 [S18, S19]. Converted v3 download reported ~480 MB [S20]. | **OBSERVED:** Swift/Core ML; TDT v3 uses sliding windows. FluidAudio separately lists 120M English Parakeet EOU for true streaming [S19]; these are different checkpoints. **UNVERIFIED:** EOU license/artifact validation and CueGlass event mapping. | **OBSERVED:** v3 FLEURS English: 207.4×, 5.4% WER, M4 Pro/48 GB/macOS 26 [S20]. File throughput, not partial latency; cannot compare WER directly to S5's Earnings22. |
| Moonshine Voice | **OBSERVED:** current streaming models MIT: 34M tiny, 123M small, 245M medium; English plus Arabic, German, Japanese, Mandarin, Spanish, Tagalog, Vietnamese by variant. English legacy 26M/58M MIT; listed legacy non-English models use separate Community terms [S21]. **UNVERIFIED:** exact distribution bytes/RAM. | **OBSERVED:** streaming-native models with periodic updates; Swift binding README says macOS needs a built framework/dylib, while its XCFramework contains iOS slices [S22]. **UNVERIFIED:** current release packaging parity; app must embed its library, not require a shared `/usr/local/lib` install. | **OBSERVED:** maintainer benchmark notes Medium Streaming on a Mac varied 56–83 ms across three runs, measured after VAD endpoint detection [S22]. **UNVERIFIED:** chip specification for those values and word-to-partial p95; not comparable to continuous-speech latency. |
| Vosk | **OBSERVED:** Apache-2.0 API; model licenses vary. English small-en-us-0.15 is 40 MB/Apache-2.0; typical small runtime ~300 MB. Language-specific models include English, Chinese, Russian and many others; some models AGPL/LGPL [S24]. | **OBSERVED:** continuous streaming/partial results, reconfigurable vocabulary, C API [S24]. **UNVERIFIED:** a maintained native Swift distribution and signed arm64/x86_64 app integration; C bridge is a plausible path. | **UNVERIFIED:** no controlled Apple-silicon speed benchmark verified. Upstream's zero-latency marketing is not a measured zero end-to-end delay. Smaller footprint is documented; teleprompter accuracy is not. |

**OBSERVED:** the WhisperKit repository now redirects to `argmax-oss-swift` and
distinguishes its MIT library from the Pro SDK [S3]. CTranslate2's current MPS
documentation also differs from older CPU-only Mac guidance [S14].
**UNVERIFIED:** pin a release, transitive dependency set, model revision and
checksums before prototyping; neither brand names nor latest-branch documentation
establish an identical deployable configuration.

## Whisper in a teleprompter

**OBSERVED:** Whisper is an encoder-decoder sequence model, not an inherently
incremental recognizer; OpenAI's implementation uses sliding 30-second windows
[S1]. Streaming wrappers repeatedly decode recent audio and decide which text
to keep. Whisper-Streaming reports local agreement across consecutive hypotheses
and 3.3 s latency on its long-form test; that number is not a CueGlass target [S25].

**UNVERIFIED — proposed adapter:** retain a bounded 4 s PCM window, decode every
250–500 ms after speech begins, and compare a 0.5–1 s overlap with the previous
decode. Keep the changing suffix volatile; commit only a matching prefix seen
in successive decodes with consistent word times. Preserve absolute audio time
when dropping buffers. Shorter windows reduce waiting but lose context; overlap
reduces boundary losses at extra compute cost. Test both revisions and omissions;
never advance a finalization watermark merely because wall time elapsed (R3–R4).

**OBSERVED:** OpenAI documents hallucinated/repeated text; its transcription code
has no-speech and hallucination/silence thresholds. WhisperX documents VAD as a
hallucination reduction and uses separate phoneme alignment [S26, S27].
**UNVERIFIED:** suppress decode/advancement during silence using VAD, retain
short pre-roll so word onsets survive, and cap decoder work. VAD can miss quiet
speech or mistake noise for speech; no-speech scores are not guarantees. Script
bias makes a hallucinated on-script phrase particularly dangerous.

**OBSERVED:** OpenAI exposes `initial_prompt` for contextual text [S26]; CueGlass
already aligns recognized words to an immutable known script (R4–R5).
**UNVERIFIED:** compare unprompted decoding with a short local script/vocabulary
prompt. Do not feed the entire script, treat generated script words as proof of
speech, or put transport phrases into the script prompt. The known script can
reduce ambiguity, but aggressive bias can fabricate progress over silence/ad-libs.

**OBSERVED:** WhisperX supplies word times through an additional language-specific
alignment model; some out-of-vocabulary forms cannot be aligned [S27].
**UNVERIFIED:** forced alignment against a small expected script window might
improve timing, but is not proof that every supplied word was spoken. Skips,
rereads and ad-libs require rejection/reacquisition. Keep this out of the first
spike: start with CueGlass's existing text matcher and acoustic word timestamps.

## Sandboxed, paid distribution and privacy

**OBSERVED:** Apple documents dynamic Core ML downloads/compilation and storing
reusable compiled models in Application Support; cache/tmp models are purgeable
and permanent model files can be excluded from backup [S28]. Mac App Store rules
require sandboxed, self-contained installation and forbid downloading code or
resources that materially change reviewed functionality [S29].
**UNVERIFIED:** reviewed ASR model data for an already disclosed feature is a
plausible distribution design, not guaranteed review approval.

**UNVERIFIED — storage proposal:** use Foundation's container-resolved Application
Support directory, conceptually
`~/Library/Containers/io.gamov.cueglass/Data/Library/Application Support/CueGlass/Models/`.
Keep weights out of documents/iCloud and never write into the signed app bundle.
Track model revision, license, hash and actual bytes; stage downloads atomically,
handle cancel/offline/low-disk/corruption, and offer removal. Allow for download,
unpacked model and Core ML compilation cache simultaneously. Quantized payload
size is not peak resident memory.

**OBSERVED:** Apple's current upload table permits **200 GB uncompressed for
macOS**, not the 4 GB iOS limit; the macOS storefront displays universal install
size [S30]. **UNVERIFIED:** acceptable user download size is much smaller than
that ceiling. Bundling the ~147 MB base.en payload (S10) is plausible; installed
size, compile time and memory still need measurement. The 626 MB label for turbo
does not establish total installed footprint.

**OBSERVED:** Apple's client entitlement governs outgoing connections, including
to a server on the same machine [S31]. Current Apple asset installation calls
`AssetInventory` rather than app-owned networking
([SpeechVoiceSource.swift:120](../../CueFlow/Voice/SpeechVoiceSource.swift#L120)).
ADR 0015 does not establish which process downloads those bytes. It requires a
new/amended decision for additional entitlements; ADR 0018 has since proposed
iCloud keys, while network client remains absent (R7).

**UNVERIFIED — network choice:** bundle the spike's one model and disable SDK
automatic download. A later consented HTTPS downloader needs `network.client`,
an ADR and explicit size/progress/cancel UI. A localhost Python service also
adds networking/lifecycle complexity; avoid it for this candidate. No server
entitlement is needed for in-process inference.

**OBSERVED:** Apple TN2206 describes signing nested frameworks/helpers before
the containing app and sealing resources [S32]. ADR 0016 records manual App Store
export; it does not validate any third-party speech library.
**UNVERIFIED — packaging proposal:** embed/build libraries through Xcode/SPM,
sign nested code with the app's distribution identity, validate architecture
slices and library validation, and ship model data as resources. Do not download
executable libraries, invoke Homebrew/pip on users' Macs, or assume a library
requires JIT/unsigned-code entitlements. Signed archive/export validation is a
separate gate; App Store distribution does not add a Developer ID notarization step.

**OBSERVED:** MIT permits commercial distribution with retained notices [S9];
Apache-2.0 and CC-BY-4.0 have their own redistribution/attribution obligations.
CC-BY also prohibits additional legal or effective technical restrictions [S33].
CueGlass source is MIT and the site plans a $4.99 app [S23].
**UNVERIFIED — licensing assessment:** the recommended MIT runtime plus MIT
weights is compatible in principle with that paid distribution; retain both
notices and audit transitive artifacts. Apache/CC-BY components need their own
notices, attribution/change statements as applicable, not relicensing as MIT;
review App Store terms/packaging against CC-BY's restrictions before shipping weights.
Do not blanket-approve Vosk models or Moonshine legacy Community weights from
their runtime's license; resolve the exact model terms before selection.

**OBSERVED:** the live site/privacy page says no accounts, analytics or trackers,
no sandbox network access, on-Mac speech processing and no retained audio or
transcripts [S23]. **UNVERIFIED:** local inference can preserve speech privacy,
but model hosts still see download requests/IP addresses. An in-app downloader
would make the no-network statement false even without audio upload. Audit SDK
logs, caches, telemetry and crash attachments; disable transcript/audio persistence.
Cloud ASR would require a different consent/privacy/product decision and is not
this recommendation. No site wording was changed by this research.

## Smallest useful spike — proposed, not implemented

**UNVERIFIED — scope:** a separately built sandboxed harness under
`Experiments/ExternalSpeech/`, using WhisperKit **base.en only**, a local pinned
model, one microphone owner and the existing CueFlowCore accumulator/policy.
Measure Apple sequentially on the same macOS 26+ machine for a baseline.
Do not start WhisperKit's independent microphone capture alongside the router.
First establish timed event mapping; no production setting, document-schema
change, additional model family or automatic download belongs in this spike.

**UNVERIFIED — future files:** proposed `Package.swift`,
`Sources/ExternalSpeechProbe/main.swift`, `WhisperTranscriptAdapter.swift`,
`ProbeMetrics.swift`, `Tests/TranscriptAdapterTests.swift`, and a harness README
with exact versions and a standalone sandbox-build recipe. Reuse
`VoiceCaptureRouter.swift`/`AudioInputDevices.swift` by target membership rather
than forking routing. Any Xcode harness specification/entitlements and dependency
addition belong to the separately authorized spike, not this research change.

**UNVERIFIED — acceptance gates:**

1. Human speech: three speakers, quiet and fan/room noise, built-in and Bluetooth
   microphone; continuous reading, proper nouns, pause, ad-lib, skip and reread.
   Include 30 s silence and script text resembling wake commands. No audio or
   transcript logs; retain only timings, token-index error counts and run metadata.
2. On an entry-level M1-class 8 GB Mac and a newer Mac, report p50/p95 partial and
   stable delay, wrong advances/jumps, startup and model-load time, peak memory,
   sustained CPU/GPU/thermal load. Pass the proposed 750 ms/1.2 s gates above,
   with zero false advances in silence/ad-lib cases and no wrong discontinuities.
   Measure both acoustic and delivery timestamps; decoder timestamps alone are
   insufficient ground truth. Human marking or consented public timed fixtures
   can supply reference timing; synthetic fixtures test plumbing only.
3. Run 20 minutes: bounded audio/transcript memory, no accumulating decode queue,
   no display stalls attributable to inference; stop/cancel/close/sleep and manual
   override discard pending results. Device changes preserve monotonic audio
   time and one tap; unavailable/refused routes report truthfully (ADR 0013).
4. Exercise range replacement/finality/overlap with deterministic event tests.
   A low-confidence or unknown-confidence word must not become fabricated 1.0
   confidence. Inject late revisions and empty/finalization-only events.
5. Command boundary: test exact phrases and short-stop delay without script
   prompt bias. The current coordinator also checks ordinary events for commands
   (R4), so omitting `commandAlternatives` alone does not disable commands.
   Demonstrate zero false commands; measure spoken pause/resume and manual
   priority. A script-only harness result is not full Follow Voice parity.
6. Sandbox: offline cold/warm model load, no network attempts, no transcript/audio
   files, app closure clears capture, corrupt/missing model fails visibly.
   Later signed-app validation and permission hardware rows remain separate.

**UNVERIFIED — integration only after passing:** add an optional
`WhisperVoiceSource: VoiceCaptureSource` selected at source construction, retaining
Apple as default. Reuse capture routing and alignment, not a second playback
timeline. A composite source could feed the same PCM into Whisper for script
and Apple's English DictationTranscriber for commands, preserving channel-specific
watermarks; it must first pass combined resource/command tests and would still
require macOS 26 for that command path. Pre-26 support is a separate UI/availability
decision, not an automatic benefit of linking a macOS 14-compatible library.

**UNVERIFIED — what would change the recommendation:** failure of base.en on
names/noise, p95 delay/finality, or false progress under script prompting ends this
candidate rather than relaxing safety gates. A reproducible streaming-native
model with lower word delay and equal false-advance resistance on the same
hardware/corpus would justify reopening selection. A non-negotiable multilingual
or Intel requirement would also require a new comparison. No runner-up is
approved here; model conversion fidelity, licensing audit, sustained power,
App Review and signed microphone behavior remain unresolved.

## External source register

OBSERVED — All sources below were read **2026-12-06 America/New_York**
(2026-12-07 UTC). URLs identify the consulted pages; mutable branches are not
version locks. Benchmark statements above are attributed reports, not our runs.

- S1: [OpenAI Whisper README](https://github.com/openai/whisper), [tokenizer](https://github.com/openai/whisper/blob/main/whisper/tokenizer.py).
- S2: [Apple WWDC25 SpeechAnalyzer](https://developer.apple.com/videos/play/wwdc2025/277/).
- S3: [Argmax OSS Swift / WhisperKit README](https://github.com/argmaxinc/argmax-oss-swift).
- S4: [WhisperKit AudioStreamTranscriber source](https://github.com/argmaxinc/argmax-oss-swift/blob/main/Sources/WhisperKit/Core/Audio/AudioStreamTranscriber.swift).
- S5: [Argmax Apple/WhisperKit benchmark, June 2025](https://www.argmaxinc.com/blog/apple-and-argmax).
- S6: [whisper.cpp README](https://github.com/ggml-org/whisper.cpp).
- S7: [whisper.cpp streaming example](https://github.com/ggml-org/whisper.cpp/tree/master/examples/stream).
- S8: [whisper.cpp benchmark issue #89, M1 Ultra report](https://github.com/ggml-org/whisper.cpp/issues/89).
- S9: [WhisperKit MIT license](https://github.com/argmaxinc/argmax-oss-swift/blob/main/LICENSE).
- S10: [base.en artifact tree](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-base.en), [file-size API](https://huggingface.co/api/models/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-base.en?recursive=true&limit=1000).
- S11: [MLX Whisper README](https://github.com/ml-explore/mlx-examples/tree/main/whisper), [MIT license](https://github.com/ml-explore/mlx-examples/blob/main/LICENSE).
- S12: [Shahar Polak's M5 Max comparison](https://www.shaharpolak.com/en/blog/mlx-apple-silicon-whisper).
- S13: [faster-whisper README/license and benchmarks](https://github.com/SYSTRAN/faster-whisper).
- S14: [CTranslate2 current hardware support](https://opennmt.net/CTranslate2/hardware_support.html).
- S15: [distil-large-v3 model card](https://huggingface.co/distil-whisper/distil-large-v3).
- S16: [OpenAI large-v3-turbo model card](https://huggingface.co/openai/whisper-large-v3-turbo).
- S17: [WhisperKit paper, July 2025, methods/results](https://arxiv.org/html/2507.10860v1).
- S18: [NVIDIA Parakeet TDT v3 model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3).
- S19: [FluidAudio README/license](https://github.com/FluidInference/FluidAudio).
- S20: [FluidAudio benchmark hardware, corpus and results](https://github.com/FluidInference/FluidAudio/blob/main/Documentation/Benchmarks.md).
- S21: [Moonshine model catalog](https://github.com/moonshine-ai/moonshine/blob/main/docs/models/available-models.md), [model/code license terms](https://github.com/moonshine-ai/moonshine/blob/main/LICENSE).
- S22: [Moonshine benchmark method/variation](https://github.com/moonshine-ai/moonshine/blob/main/docs/using/benchmarks.md), [Swift/macOS packaging](https://github.com/moonshine-ai/moonshine/blob/main/language-bindings/swift/README.md).
- S23: [CueGlass product/pricing](https://gamov.io/cueglass), [privacy policy](https://gamov.io/cueglass/privacy).
- S24: [Vosk API](https://github.com/alphacep/vosk-api), [model sizes/languages/licenses](https://alphacephei.com/vosk/models).
- S25: [Whisper-Streaming local agreement and latency](https://github.com/ufal/whisper_streaming).
- S26: [OpenAI model limitations](https://github.com/openai/whisper/blob/main/model-card.md), [prompt/silence options](https://github.com/openai/whisper/blob/main/whisper/transcribe.py).
- S27: [WhisperX alignment/VAD documentation](https://github.com/m-bain/whisperX).
- S28: [Apple model downloading, compilation and storage](https://developer.apple.com/documentation/coreml/downloading-and-compiling-a-model-on-the-user-s-device.md).
- S29: [App Review Guidelines 2.4.5 and 2.5](https://developer.apple.com/app-store/review/guidelines/).
- S30: [Apple maximum build sizes](https://developer.apple.com/help/app-store-connect/reference/app-uploads/maximum-build-file-sizes).
- S31: [Apple network-client entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.network.client.md).
- S32: [Apple TN2206 code signing/nested code](https://developer.apple.com/library/archive/technotes/tn2206/_index.html).
- S33: [Apache-2.0 terms](https://www.apache.org/licenses/LICENSE-2.0), [CC-BY-4.0 terms](https://creativecommons.org/licenses/by/4.0/).
