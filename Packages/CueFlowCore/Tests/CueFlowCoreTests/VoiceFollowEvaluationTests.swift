import CueFlowCore
import Testing

@Suite struct VoiceFollowEvaluationTests {
  private let script = ScriptIndex(text: "aa bb cc dd ee ff gg hh ii jj")

  private func evaluate(
    _ positions: [(Double, Double)], segments: [TruthSegment],
    decisions: [DecisionRecord] = []
  ) -> Evaluation {
    let result = ReplayResult(
      samples: positions.map { time, display in
        ReplaySample(
          time: time, display: display, confidence: .locked, suspended: false,
          mode: .follow)
      }, decisions: decisions, revisions: 0, manualTimes: [])
    return Evaluator.evaluate(
      result, truth: GroundTruth(script: script, segments: segments), recoveryTolerance: 0)
  }

  @Test func completionRequiresFreshProgressOnReread() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 3),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 0, scriptLast: 3),
    ]
    let held = evaluate([(0, -1), (2, 3), (4, 3), (6, 3)], segments: segments)
    #expect(held.segmentEndLatencies == [0, nil])
    let staleAhead = evaluate([(0, -1), (2, 3), (4, 8), (6, 8)], segments: segments)
    #expect(staleAhead.segmentEndLatencies == [0, nil])

    let reread = evaluate(
      [(0, -1), (2, 3), (4, 3), (4.5, 0), (5.75, 3)], segments: segments)
    #expect(reread.segmentEndLatencies == [0, -0.25])
  }

  @Test func completionRejectsJumpPastPassageButKeepsGenuineArrivals() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 3)
    ]
    let skipped = evaluate(
      [(0, -1), (1.5, 1), (2.25, 8)], segments: segments,
      decisions: [DecisionRecord(time: 2.25, decision: .jump(from: 1, to: 8))])
    #expect(skipped.segmentEndLatencies == [nil])
    let nextToken = evaluate(
      [(0, -1), (1.5, 1), (2.25, 4)], segments: segments,
      decisions: [DecisionRecord(time: 2.25, decision: .jump(from: 1, to: 4))])
    #expect(nextToken.segmentEndLatencies == [nil])

    let early = evaluate([(0, -1), (1.5, 2), (1.75, 3)], segments: segments)
    #expect(early.segmentEndLatencies == [-0.25])
    let exact = evaluate([(0, -1), (1.5, 2), (2, 3)], segments: segments)
    #expect(exact.segmentEndLatencies == [0])
    let late = evaluate([(0, -1), (2, 2.5), (2.25, 3.25)], segments: segments)
    #expect(late.segmentEndLatencies == [0.25])
    let contiguous = evaluate(
      [(0, -1), (2, 2.5), (2.25, 3), (4, 5)],
      segments: segments + [
        TruthSegment(kind: .speech, start: 2, end: 4, scriptFirst: 4, scriptLast: 5)
      ])
    #expect(contiguous.segmentEndLatencies == [0.25, 0])
  }

  @Test func laterReadingCannotCompleteEarlierMissedPassage() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 3),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 0, scriptLast: 3),
    ]
    let evaluation = evaluate([(0, -1), (2, 1), (4, 1), (6, 3)], segments: segments)
    #expect(evaluation.segmentEndLatencies == [nil, 0])
  }

  @Test func recoveryEndsAtAudioBoundaryEvenForLastSegment() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 1),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 6, scriptLast: 7),
    ]
    let late = evaluate([(0, -1), (4, 1), (6, 1), (6.25, 7)], segments: segments)
    #expect(
      late.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: nil, words: nil)])

    let exact = evaluate([(0, -1), (4, 1), (6, 7)], segments: segments)
    #expect(exact.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 2, words: 2)])
    let during = evaluate([(0, -1), (4, 1), (5, 6)], segments: segments)
    #expect(during.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 1, words: 1)])
  }

  @Test func laterSpeechCannotSupplyRecoveryForAnEndedSegment() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 1),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 6, scriptLast: 7),
      TruthSegment(kind: .speech, start: 8, end: 10, scriptFirst: 8, scriptLast: 9),
    ]
    let late = evaluate([(0, -1), (4, 1), (6, 1), (8, 7)], segments: segments)
    #expect(
      late.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: nil, words: nil)])
    let exact = evaluate([(0, -1), (4, 1), (6, 7), (8, 7)], segments: segments)
    #expect(exact.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 2, words: 2)])
  }
}
