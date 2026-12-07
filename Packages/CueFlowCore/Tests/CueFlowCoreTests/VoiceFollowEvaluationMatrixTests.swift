import CueFlowCore
import Testing

@Suite struct VoiceFollowEvaluationMatrixTests {
  @Test func realTakesKeepCommonEndpointsWhenOnlyTruthIsSplit() {
    let script = ScriptIndex(text: DemoScript.text)
    func paragraph(_ number: Int) -> Range<Int> {
      let indices = script.paragraphOfToken.indices.filter { script.paragraphOfToken[$0] == number }
      return indices.first!..<(indices.last! + 1)
    }
    func milliseconds(_ values: [Double?]) -> [Int?] {
      values.map { $0.map { Int(($0 * 1_000).rounded()) } }
    }
    let p0 = paragraph(0)
    let p1 = paragraph(1)
    let p2 = paragraph(2)
    let defaults = SyntheticOptions()
    var revised = defaults
    revised.revisedTokens = Set(stride(from: 3, to: 60, by: 4))
    var revisedLast = defaults
    revisedLast.revisedTokens = [p0.upperBound - 1]
    var revisedReread = defaults
    revisedReread.revisedTokens = [p1.upperBound - 1]
    let cases: [(String, [ReadingStep], SyntheticOptions)] = [
      ("skip", [.read(p0), .read(p2)], defaults),
      ("reread", [.read(p0), .read(p1), .read(p1)], defaults),
      ("overlap merged", [.read(p0), .read((p0.upperBound - 2)..<p1.upperBound)], defaults),
      (
        "overlap split", [.read(p0), .read((p0.upperBound - 2)..<p0.upperBound), .read(p1)],
        defaults
      ),
      (
        "short repeat", [.read(p0), .read((p0.upperBound - 5)..<p0.upperBound), .read(p1)], defaults
      ),
      ("short overlap merged", [.read(p0), .read((p0.upperBound - 5)..<p1.upperBound)], defaults),
      ("pause", [.read(p0), .silence(3), .read(p1)], defaults),
      ("adlib", [.read(p0), .adlib("um sorry"), .read(p1)], defaults),
      ("revised partials including final", [.read(0..<60)], revised),
      ("revised final contiguous", [.read(p0), .read(p1)], revisedLast),
      ("revised final pause", [.read(p0), .silence(3), .read(p1)], revisedLast),
      ("revised reread finals", [.read(p0), .read(p1), .read(p1)], revisedReread),
      (
        "skip then adlib tail",
        [.read(p0), .read(p2.lowerBound..<(p2.lowerBound + 4)), .adlib("um sorry")], defaults
      ),
      (
        "deferred three-word pause",
        [
          .read(p0), .read(p2.lowerBound..<(p2.lowerBound + 3)), .silence(1),
          .read((p2.lowerBound + 3)..<p2.upperBound),
        ], defaults
      ),
      (
        "deferred four-word pause",
        [
          .read(p0), .read(p2.lowerBound..<(p2.lowerBound + 4)), .silence(1),
          .read((p2.lowerBound + 4)..<p2.upperBound),
        ], defaults
      ),
      (
        "deferred four-word adlib",
        [
          .read(p0), .read(p2.lowerBound..<(p2.lowerBound + 4)), .adlib("um sorry"),
          .read((p2.lowerBound + 4)..<p2.upperBound),
        ], defaults
      ),
    ]
    for (name, steps, options) in cases {
      let take = Synthesizer.take(script: script, steps: steps, options: options)
      let replay = Replay.run(script: script, events: take.events, duration: take.duration)
      let original = Evaluator.evaluate(
        replay, truth: GroundTruth(script: script, segments: take.truth))
      // Keep the actual replay fixed. Re-synthesizing each word would change when final
      // transcript events arrive; that would test a different recognizer, not annotation invariance.
      var split: [TruthSegment] = []
      var endpoints: [Int] = []
      var speechCount = 0
      for segment in take.truth {
        guard segment.kind == .speech, let first = segment.scriptFirst else {
          split.append(segment)
          continue
        }
        let final = take.events.first { $0.isFinal && $0.rangeStart == segment.start }!
        for (offset, word) in final.words.enumerated() {
          split.append(
            TruthSegment(
              kind: .speech, start: word.start, end: word.end, scriptFirst: first + offset,
              scriptLast: first + offset))
          speechCount += 1
        }
        endpoints.append(speechCount - 1)
      }
      let partitioned = Evaluator.evaluate(
        replay, truth: GroundTruth(script: script, segments: split))
      let originalTimes = milliseconds(original.segmentEndLatencies)
      let splitTimes = milliseconds(endpoints.map { partitioned.segmentEndLatencies[$0] })
      #expect(originalTimes == splitTimes, "Completion depends on truth partition: \(name)")
      #expect(
        original.recoveries == partitioned.recoveries,
        "Recovery depends on truth partition: \(name)")
      if name.hasPrefix("deferred") {
        #expect(original.recoveries.map(\.words) == [nil])
        #expect(original.recoveries.map(\.seconds) == [nil])
      }
      if name == "revised reread finals" {
        #expect(originalTimes == [395, 1060, 1075])
      }
      if name == "skip then adlib tail" {
        #expect(originalTimes == [395, 505])
        #expect(original.recoveries.map(\.words) == [4])
        #expect(milliseconds(original.recoveries.map(\.seconds)) == [1495])
      }
    }
  }
}
