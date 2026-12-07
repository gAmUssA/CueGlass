import CueFlowCore
import Testing

@Suite struct VoiceFollowRevisedFinalMatrixTests {
  @Test func replayMatrixPreservesSafetyAndPinsCompletionLatencies() {
    let script = ScriptIndex(text: DemoScript.text)
    let defaults = SyntheticOptions()
    var cases: [(String, [ReadingStep], SyntheticOptions, [Int?], Int, Int)] = [
      ("verbatim", [.read(0..<150)], defaults, [390], 0, 0),
      ("skip", [.read(0..<39), .read(74..<111)], defaults, [395, 355], 0, 1),
      (
        "reread", [.read(0..<39), .read(39..<74), .read(39..<74)], defaults, [395, 360, 375], 1, 1
      ),
      (
        "short repeat", [.read(0..<39), .read(34..<39), .read(39..<74)], defaults, [395, nil, 390],
        0, 0
      ),
      ("adlib", [.read(0..<39), .adlib("um sorry"), .read(39..<74)], defaults, [395, 365], 0, 0),
      (
        "common word adlib",
        [
          .read(0..<51),
          .adlib(
            "and then she said the light and the lens and the glass were all fine for the night"),
          .read(51..<87),
        ], defaults, [385, 375], 0, 0
      ),
      ("silence", [.read(0..<39), .silence(3), .read(39..<74)], defaults, [395, 360], 0, 0),
    ]
    // All twelve sentence-final tokens, plus four interior revisions. Separate sentence
    // results exercise late finals interleaved with the next sentence's volatile results.
    let revisedPositions: [(Int, [Int?])] = [
      (3, [395, 395, 395, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (17, [395, 395, 395, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (40, [395, 395, 395, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (72, [395, 395, 395, 350, 380, 460, 370, 385, 370, 390, 355, 390]),
      (12, [995, 395, 395, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (24, [395, 845, 395, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (38, [395, 395, 845, 350, 380, 360, 370, 385, 370, 390, 355, 390]),
      (46, [395, 395, 395, 1050, 380, 360, 370, 385, 370, 390, 355, 390]),
      (58, [395, 395, 395, 350, 880, 360, 370, 385, 370, 390, 355, 390]),
      (73, [395, 395, 395, 350, 380, 860, 370, 385, 370, 390, 355, 390]),
      (86, [395, 395, 395, 350, 380, 360, 1020, 385, 370, 390, 355, 390]),
      (95, [395, 395, 395, 350, 380, 360, 370, 935, 370, 390, 355, 390]),
      (110, [395, 395, 395, 350, 380, 360, 370, 385, 820, 390, 355, 390]),
      (123, [395, 395, 395, 350, 380, 360, 370, 385, 370, 940, 355, 390]),
      (135, [395, 395, 395, 350, 380, 360, 370, 385, 370, 390, 955, 390]),
      (149, [395, 395, 395, 350, 380, 360, 370, 385, 370, 390, 355, 1090]),
    ]
    #expect(
      script.sentences.map { $0.upperBound - 1 } == [
        12, 24, 38, 46, 58, 73, 86, 95, 110, 123, 135, 149,
      ])
    for (index, latencies) in revisedPositions {
      var revised = defaults
      revised.revisedTokens = [index]
      cases.append(
        (
          "revised contiguous \(index)", [.read(0..<150)], revised, index == 149 ? [1090] : [390],
          0, 0
        ))
      cases.append(
        (
          "revised sentence steps \(index)", script.sentences.map { .read($0) }, revised, latencies,
          0, 0
        ))
    }
    var revised = defaults
    revised.revisedTokens = [73]
    cases.append(
      (
        "revised reread finals", [.read(0..<39), .read(39..<74), .read(39..<74)], revised,
        [395, 1060, 1075], 1, 1
      ))
    revised.revisedTokens = Set(stride(from: 3, to: 60, by: 4))
    cases.append(("revised partials", [.read(0..<60)], revised, [1060], 0, 0))
    #expect(cases.count == 41)
    for (name, steps, options, latencies, backward, jumps) in cases {
      let take = Synthesizer.take(script: script, steps: steps, options: options)
      let replay = Replay.run(script: script, events: take.events, duration: take.duration)
      let evaluation = Evaluator.evaluate(
        replay, truth: GroundTruth(script: script, segments: take.truth))
      #expect(evaluation.maxAheadOfFurthest == 0, "False forward progress: \(name)")
      #expect(evaluation.quietFalseMotion == 0, "False quiet motion: \(name)")
      #expect(evaluation.backwardMotions == backward, "Backward motion: \(name)")
      #expect(evaluation.jumps == jumps, "Jumps: \(name)")
      #expect(
        evaluation.segmentEndLatencies.map { $0.map { Int(($0 * 1_000).rounded()) } } == latencies,
        "Completion: \(name)")
    }
  }
}
