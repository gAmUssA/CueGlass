import CueFlowCore
import Testing

@Suite struct VoiceFollowRevisedFinalTests {
  @Test func alignerCanSelectSupportedEndpointWithoutChangingDefaultScoring() throws {
    let script = ScriptIndex(text: DemoScript.text)
    let query = ["wrote", "the", "weather", "in", "her", "notebook", "the", "lamp"].map {
      Optional($0)
    }
    let best = try #require(
      Aligner.align(query: query, script: script, window: 69..<89, preferEnd: 73))
    #expect(best.scriptEnd == 75)
    #expect(best.score == 11)
    #expect(best.endRun == 1)
    let supported = try #require(
      Aligner.align(query: query, script: script, window: 69..<89, preferEnd: 73, minimumEndRun: 2))
    #expect(supported.scriptEnd == 73)
    #expect(supported.score == 10)
    #expect(supported.matches == 5)
    #expect(supported.endRun == 5)
    #expect(supported.trailingUnmatched == 2)
  }

  @Test func correctedFinalAdvancesBeforeRereadReacquisition() {
    let script = ScriptIndex(text: DemoScript.text)
    var options = SyntheticOptions()
    options.revisedTokens = [73]
    let take = Synthesizer.take(
      script: script, steps: [.read(0..<39), .read(39..<74), .read(39..<74)], options: options)
    let replay = Replay.run(script: script, events: take.events, duration: take.duration)
    let evaluation = Evaluator.evaluate(
      replay, truth: GroundTruth(script: script, segments: take.truth))

    #expect(replay.decisions.contains { $0.time == 22.25 && $0.decision == .advance(to: 73) })
    #expect(replay.samples.first { abs($0.time - 22.30) < 0.001 }?.display == 73)
    #expect(
      replay.decisions.contains { $0.time == 23.25 && $0.decision == .jump(from: 73, to: 44) })
    #expect(
      evaluation.segmentEndLatencies.map { $0.map { Int(($0 * 1_000).rounded()) } }
        == [395, 1060, 1075])
  }

  @Test func isolatedHigherScoringEndpointDoesNotHideSupportedLocalAdvance() {
    let script = ScriptIndex(text: DemoScript.text)
    var policy = FollowPolicy(script: script)
    let words = ["wrote", "the", "weather", "in", "her", "zzrevised", "the", "lamp"]
      .enumerated().map { index, text in
        RecognizedWord(text: text, start: Double(index), end: Double(index + 1))
      }
    policy.resume(at: 72, now: 0)
    #expect(policy.update(hypothesis: words) == .none)
    #expect(policy.position == 72)

    var corrected = words
    corrected[5].text = "notebook"
    #expect(policy.update(hypothesis: corrected) == .advance(to: 73))
    #expect(policy.position == 73)
  }
}
