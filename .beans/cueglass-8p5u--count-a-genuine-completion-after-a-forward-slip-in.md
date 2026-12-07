---
# cueglass-8p5u
title: Count a genuine completion after a forward slip in the voice evaluator
status: todo
type: bug
created_at: 2026-12-07T20:16:58Z
updated_at: 2026-12-07T20:16:58Z
---

Test-support only (VoiceFollowEvaluationSupport.swift, awaitingEarlierReading). A reading ahead of the target that never contained it suppresses a real completion: [.read(0..<20), .read(30..<32), .read(20..<22), .silence(1), .read(22..<39)] gives [375, nil, nil, 395], expected [375, nil, 465, 395]. Related limit: a backward dip inside the window can credit one arrival to two readings. Operator reclassified this as advisory on 2026-12-07.
