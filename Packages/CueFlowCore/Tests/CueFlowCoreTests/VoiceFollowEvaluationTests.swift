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
    let evaluation = evaluate([(0, -1), (2, 1), (4, 1), (4.25, 0), (6, 3)], segments: segments)
    #expect(evaluation.segmentEndLatencies == [nil, 0])
    let stalled = evaluate([(0, -1), (2, 1), (4, 1), (6, 3)], segments: segments)
    #expect(stalled.segmentEndLatencies == [nil, 0])
  }

  @Test func recoveryRemainsBoundedForLastSegment() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 1),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 6, scriptLast: 7),
    ]
    let late = evaluate([(0, -1), (4, 1), (6, 1), (7.25, 7)], segments: segments)
    #expect(
      late.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: nil, words: nil)])

    let exact = evaluate([(0, -1), (4, 1), (6, 7)], segments: segments)
    #expect(exact.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 2, words: 2)])
    let during = evaluate([(0, -1), (4, 1), (5, 6)], segments: segments)
    #expect(during.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 1, words: 1)])
  }

  @Test func delayedCompletionBelongsToEarlierReadingUntilRereadReturns() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 3),
      TruthSegment(kind: .speech, start: 2, end: 4, scriptFirst: 0, scriptLast: 3),
    ]
    let held = evaluate([(0, -1), (2, 2), (2.5, 3), (4, 3)], segments: segments)
    #expect(held.segmentEndLatencies == [0.5, nil])
    let earlyReturn = evaluate([(0, -1), (2, 3), (2.5, 1), (3, 3)], segments: segments)
    #expect(earlyReturn.segmentEndLatencies == [0, -1])
    let returned = evaluate(
      [(0, -1), (2, 2), (2.5, 3), (3, 1), (4.25, 3)], segments: segments)
    #expect(returned.segmentEndLatencies == [0.5, 0.25])
    let returnedAtStart = evaluate(
      [(0, -1), (1.75, 3), (2, 1), (4.25, 3)], segments: segments)
    #expect(returnedAtStart.segmentEndLatencies == [-0.25, 0.25])
    let tooLate = evaluate([(0, -1), (2, 2), (4, 2), (5.25, 3)], segments: segments)
    #expect(tooLate.segmentEndLatencies == [nil, nil])
    let delayedPrevious = evaluate([(0, -1), (2, 2), (2.75, 3), (4, 3)], segments: segments)
    #expect(delayedPrevious.segmentEndLatencies == [0.75, nil])
    let afterPreviousWindow = evaluate([(0, -1), (2, 2), (3.25, 3), (4, 3)], segments: segments)
    #expect(afterPreviousWindow.segmentEndLatencies == [nil, -0.75])
    let oneWordReread = [
      segments[0], TruthSegment(kind: .speech, start: 2, end: 3, scriptFirst: 3, scriptLast: 3),
    ]
    let oneWordHeld = evaluate([(0, -1), (2, 2), (2.5, 3)], segments: oneWordReread)
    #expect(oneWordHeld.segmentEndLatencies == [0.5, nil])
    let oneWordReturned = evaluate(
      [(0, -1), (2, 2), (2.5, 3), (2.75, 2), (3.25, 3)], segments: oneWordReread)
    #expect(oneWordReturned.segmentEndLatencies == [0.5, 0.25])
  }

  @Test func delayedCrossingCannotBeBorrowedAcrossAnInterveningReading() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 3),
      TruthSegment(kind: .speech, start: 2, end: 2.5, scriptFirst: 0, scriptLast: 0),
      TruthSegment(kind: .speech, start: 2.5, end: 4, scriptFirst: 3, scriptLast: 3),
    ]
    let evaluation = evaluate([(0, -1), (2, 2), (2.6, 2), (2.75, 3), (4, 3)], segments: segments)
    #expect(evaluation.segmentEndLatencies == [0.75, nil, nil])
  }

  @Test func recoveryAllowsRecognitionLagButStopsAtNewPassage() {
    let segments = [
      TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 1),
      TruthSegment(kind: .speech, start: 4, end: 6, scriptFirst: 6, scriptLast: 7),
    ]
    let duringPause = evaluate([(0, -1), (4, 1), (6.25, 7)], segments: segments)
    #expect(
      duringPause.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 2.25, words: 2)]
    )
    let boundary = evaluate([(0, -1), (4, 1), (6.5, 7)], segments: segments)
    #expect(
      boundary.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 2.5, words: 2)])
    let finalResult = evaluate([(0, -1), (4, 1), (7, 7)], segments: segments)
    #expect(finalResult.recoveries[0].seconds == 3)
    #expect(finalResult.recoveries[0].words == 2)
    let finalBoundary = evaluate([(0, -1), (4, 1), (7.1, 7)], segments: segments)
    #expect(finalBoundary.recoveries[0].seconds.map { ($0 * 1_000).rounded() } == 3100)
    #expect(finalBoundary.recoveries[0].words == 2)
    let afterBoundary = evaluate([(0, -1), (4, 1), (7.100001, 7)], segments: segments)
    #expect(
      afterBoundary.recoveries == [
        Recovery(at: 4, fromToken: 1, toToken: 6, seconds: nil, words: nil)
      ])
    let movedElsewhere = evaluate(
      [(0, -1), (4, 1), (6.25, 7)],
      segments: segments + [
        TruthSegment(kind: .speech, start: 6.25, end: 8.25, scriptFirst: 0, scriptLast: 1)
      ])
    #expect(movedElsewhere.recoveries[0].seconds == nil)
    #expect(movedElsewhere.recoveries[0].words == nil)
    let beforeNewPassage = evaluate(
      [(0, -1), (4, 1), (6.125, 7)],
      segments: segments + [
        TruthSegment(kind: .speech, start: 6.25, end: 8.25, scriptFirst: 0, scriptLast: 1)
      ])
    #expect(beforeNewPassage.recoveries[0].seconds == 2.125)
    #expect(beforeNewPassage.recoveries[0].words == 2)
  }

  @Test func completionRequiresAnApproachObservedInsideSegment() {
    let segments = [
      TruthSegment(kind: .speech, start: 2, end: 4, scriptFirst: 0, scriptLast: 3)
    ]
    let straddling = evaluate([(1.75, 2), (2.25, 3)], segments: segments)
    #expect(straddling.segmentEndLatencies == [nil])
    let inside = evaluate([(2, 2), (2.25, 3)], segments: segments)
    #expect(inside.segmentEndLatencies == [-1.75])
  }

  @Test func recoveryUsesCurrentTruthAcrossContiguousSegments() {
    let opening = TruthSegment(kind: .speech, start: 0, end: 2, scriptFirst: 0, scriptLast: 1)
    let positions: [(Double, Double)] = [(0, -1), (4, 1), (7, 8)]
    let unsplit = evaluate(
      positions,
      segments: [opening, .init(kind: .speech, start: 4, end: 8, scriptFirst: 6, scriptLast: 9)])
    let split = evaluate(
      positions,
      segments: [
        opening, .init(kind: .speech, start: 4, end: 6, scriptFirst: 6, scriptLast: 7),
        .init(kind: .speech, start: 6, end: 8, scriptFirst: 8, scriptLast: 9),
      ])
    #expect(unsplit.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 3, words: 3)])
    #expect(split.recoveries == [Recovery(at: 4, fromToken: 1, toToken: 6, seconds: 3, words: 3)])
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

@Suite struct VoiceFollowReplayEvaluationTests {
  private let script = ScriptIndex(text: DemoScript.text)

  private func paragraph(_ number: Int) -> Range<Int> {
    let indices = script.paragraphOfToken.indices.filter { script.paragraphOfToken[$0] == number }
    return indices.first!..<(indices.last! + 1)
  }

  private func run(_ steps: [ReadingStep], options: SyntheticOptions = SyntheticOptions())
    -> Evaluation
  {
    let take = Synthesizer.take(script: script, steps: steps, options: options)
    let replay = Replay.run(script: script, events: take.events, duration: take.duration)
    return Evaluator.evaluate(replay, truth: GroundTruth(script: script, segments: take.truth))
  }

  @Test func overlapRestartCompletesWithOrWithoutTruthSplit() {
    let p0 = paragraph(0)
    let p1 = paragraph(1)
    let merged = run([.read(p0), .read((p0.upperBound - 2)..<p1.upperBound)])
    let split = run([.read(p0), .read((p0.upperBound - 2)..<p0.upperBound), .read(p1)])
    #expect(milliseconds(merged.segmentEndLatencies) == [395, 370])
    #expect(milliseconds(split.segmentEndLatencies) == [395, nil, 370])
    #expect(merged.backwardMotions == 0)
    #expect(merged.jumps == 0)
    let fiveWordOverlap = run([.read(p0), .read((p0.upperBound - 5)..<p1.upperBound)])
    #expect(milliseconds(fiveWordOverlap.segmentEndLatencies) == [395, 390])
    let s3 = script.sentences[3]
    let s4 = script.sentences[4]
    let sentenceOverlap = run([
      .read(0..<s3.upperBound), .read((s3.upperBound - 3)..<s4.upperBound),
    ])
    #expect(milliseconds(sentenceOverlap.segmentEndLatencies) == [350, 370])
  }

  @Test func delayedCrossingIsNotCreditedAgainAfterAShortInterveningReading() {
    let p0 = paragraph(0)
    let delayed = run([
      .read(p0), .read(p0.lowerBound..<(p0.lowerBound + 1)),
      .read((p0.upperBound - 1)..<p0.upperBound),
    ])
    #expect(milliseconds(delayed.segmentEndLatencies) == [395, nil, nil])
    #expect(delayed.backwardMotions == 0)
    #expect(delayed.jumps == 0)
    var options = SyntheticOptions()
    options.revisedTokens = [p0.upperBound - 1]
    let revised = run(
      [
        .read(p0), .read(p0.lowerBound..<(p0.lowerBound + 2)),
        .read((p0.upperBound - 3)..<p0.upperBound),
      ], options: options)
    #expect(milliseconds(revised.segmentEndLatencies) == [1095, nil, nil])
    #expect(revised.backwardMotions == 0)
    #expect(revised.jumps == 0)
  }

  @Test func shortOverlapsIntoNewTextKeepTheirCompletion() {
    let p0 = paragraph(0)
    let oneNewWord = run([.read(p0), .read((p0.upperBound - 1)..<(p0.upperBound + 1))])
    #expect(milliseconds(oneNewWord.segmentEndLatencies) == [395, 395])
    let twoNewWords = run([.read(p0), .read((p0.upperBound - 1)..<(p0.upperBound + 2))])
    #expect(milliseconds(twoNewWords.segmentEndLatencies) == [395, 375])
  }

  @Test func revisedFinalWordsKeepFinalResultLatency() {
    var options = SyntheticOptions()
    options.revisedTokens = Set(stride(from: 3, to: 60, by: 4))
    let revised = run([.read(0..<60)], options: options)
    #expect(milliseconds(revised.segmentEndLatencies) == [1060])
    options.revisedTokens = [paragraph(0).upperBound - 1]
    let contiguous = run([.read(paragraph(0)), .read(paragraph(1))], options: options)
    #expect(milliseconds(contiguous.segmentEndLatencies) == [845, 360])
    let paused = run([.read(paragraph(0)), .silence(3), .read(paragraph(1))], options: options)
    #expect(milliseconds(paused.segmentEndLatencies) == [1095, 360])
  }

  // Milliseconds remove binary floating-point noise, without deriving expected values
  // from the synthesizer, replay, or evaluator under test.
  private func milliseconds(_ values: [Double?]) -> [Int?] {
    values.map { $0.map { Int(($0 * 1_000).rounded()) } }
  }

  @Test func skipKeepsCompletionDelayedIntoNextPassage() {
    let evaluation = run([.read(paragraph(0)), .read(paragraph(2))])
    #expect(milliseconds(evaluation.segmentEndLatencies) == [395, 355])
  }

  @Test func rereadCompletesOnlyAfterReturningToPassage() {
    let evaluation = run([.read(paragraph(0)), .read(paragraph(1)), .read(paragraph(1))])
    #expect(milliseconds(evaluation.segmentEndLatencies) == [395, 360, 375])
  }

  @Test func heldShortRepeatDoesNotBorrowEarlierCompletion() {
    let sentence = script.sentences[2]
    let evaluation = run([
      .read(0..<sentence.upperBound), .read((sentence.upperBound - 5)..<sentence.upperBound),
      .read(paragraph(1)),
    ])
    #expect(milliseconds(evaluation.segmentEndLatencies) == [395, nil, 390])
  }

  @Test func recoverySurvivesTruthSplittingAndRecognitionDuringPause() {
    let p0 = paragraph(0)
    let p2 = paragraph(2)
    let unsplit = run([.read(p0), .read(p2)])
    let split = run([
      .read(p0), .read(p2.lowerBound..<(p2.lowerBound + 4)),
      .read((p2.lowerBound + 4)..<p2.upperBound),
    ])
    let paused = run([
      .read(p0), .read(p2.lowerBound..<(p2.lowerBound + 6)), .silence(3),
      .read((p2.lowerBound + 6)..<p2.upperBound),
    ])
    #expect(unsplit.recoveries.map(\.words) == [6])
    #expect(split.recoveries.map(\.words) == [6])
    #expect(paused.recoveries.map(\.words) == [6])
    #expect(milliseconds(unsplit.recoveries.map(\.seconds)) == [1595])
    #expect(milliseconds(split.recoveries.map(\.seconds)) == [1595])
    #expect(milliseconds(paused.recoveries.map(\.seconds)) == [1595])
  }
}
