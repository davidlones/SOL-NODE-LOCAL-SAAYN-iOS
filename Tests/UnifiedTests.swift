import Foundation

actor Fixture: Provider {
  var values: [Sample], calls = [Op]()
  init(_ values: [Sample]) { self.values = values }
  func sample(_ op: Op) async -> Sample {
    calls.append(op)
    return values.isEmpty
      ? Sample(value: .failure(.absent), source: "fixture", simulated: true) : values.removeFirst()
  }
}
func check(_ ok: Bool, _ label: String) {
  if !ok { fatalError(label) }
  print("PASS", label)
}
@main struct Tests {
  static func main() async throws {
    setbuf(stdout, nil)
    let c = Coordinator()
    func ask(_ q: String, _ value: Reading = .battery(0.73, "charging")) async throws -> Turn {
      guard let intent = try Intent.parse(q, automatic: true) else { fatalError(q) }
      return try await c.run(
        q, intent, provider: Fixture([Sample(value: value, source: "fixture", simulated: true)]))
    }
    let guide = try await ask("Where can I see my battery level?")
    check(guide.observations?.isEmpty == true && guide.answer.contains("Open Node"), "guide only")
    let live = try await ask("How much battery do you have remaining?")
    check(
      live.answer.contains("73%") && live.answer.contains("Simulation") && live.source == nil,
      "live path with fixture")
    let both = try await ask(
      "How much battery do you have remaining, and where can I see that information?")
    print(both.question, both.answer, both.action ?? "", both.source ?? "")
    check(
      both.answer.contains("73%") && both.answer.contains("Open Node") && both.prompt.isEmpty,
      "combined controller")
    for q in [
      "What is the charge and where can I see it?",
      "How much battery is left and where is it displayed?",
    ] {
      let turn = try await ask(q, .failure(.denied))
      check(
        turn.answer.contains("denied") && !turn.answer.contains("%")
          && turn.answer.contains("Open Node"), "partial evidence")
    }
    for (q, a, b) in [
      ("Walk me through chat history and then file imports.", "Save conversation", "tap Import"),
      ("Show me search modes plus the battery display.", "Semantic compares", "Open Node"),
      ("Explain file imports and offline privacy.", "tap Import", "File providers may download"),
      ("Could you describe your search options?", "Hybrid combines", "Semantic compares"),
    ] {
      let turn = try await ask(q)
      check(
        turn.answer.range(of: a)!.lowerBound < turn.answer.range(of: b)!.lowerBound
          && turn.source!.contains(" L") && turn.observations!.isEmpty, q)
      if q.contains("privacy") {
        check(
          turn.action!.components(separatedBy: "guide(").count == 2
            && turn.answer.contains("readable copies"), "one operation covers two facts")
      }
    }
    for q in [
      "/readme(cache_only=true) battery", "/ask battery", "Hello and welcome",
      "What memory systems does Sol use?",
    ] {
      check(try Intent.parse(q, automatic: true) == nil, "preserve " + q)
    }
    check(try Intent.parse("Current battery?", automatic: false) == nil, "manual mode")
    for q in [
      "/android", "/android device.battery 0", "/battery peer", "/android ssh.start",
      "/android device.battery()",
    ] {
      do {
        _ = try Intent.parse(q, automatic: true)
        fatalError(q)
      } catch { print("PASS rejected", q) }
    }
    for q in [
      "/network", "/battery", "/storage", "/saayn", "/status", "/android device.status",
      "/capabilities",
    ] {
      check(try Intent.parse(q, automatic: false) != nil, "weight free " + q)
    }
    let f = Fixture([])
    for access in [
      Access(caller: .peer), Access(caller: .model), Access(target: "galaxy"),
      Access(consent: false), Access(allowed: []),
    ] {
      check(!access.visible.contains(.battery), "discovery")
      do {
        _ = try await c.run("", .read(.battery), provider: f, access: access)
        fatalError()
      } catch {}
    }
    check(await f.calls.isEmpty, "no unauthorized reads")
    let stale = Sample(
      value: .battery(0.6, "full"), source: "fixture", time: Date().addingTimeInterval(-45))
    let id = UUID()
    let read = try await c.run("", .read(.battery), provider: Fixture([stale]), id: id)
    check(read.observations?.first?.status == .stale && !read.answer.contains("60%"), "stale")
    do {
      _ = try await c.run("", .read(.battery), provider: f, id: id)
      fatalError()
    } catch {}
    do {
      _ = try await c.run("", .read(.battery), provider: f, deadline: .distantPast)
      fatalError()
    } catch {}
    let task = Task {
      try await Task.sleep(for: .milliseconds(30))
      return try await c.run("", .read(.battery), provider: f)
    }
    task.cancel()
    do {
      _ = try await task.value
      fatalError()
    } catch is CancellationError {}
    check(await f.calls.isEmpty, "duplicates deadline cancellation")
    let retry = Fixture([
      Sample(value: .failure(.unavailable), source: "a"), Sample(value: .bytes(2020), source: "b"),
    ])
    let retried = try await c.run("", .read(.storage), provider: retry)
    check(await retry.calls.count == 2 && retried.answer.contains("free"), "one retry")
    for name in ["blue", "red"] {
      let ref = UUID()
      var state = LookupState("flag")
      state.accept(.index("flag"), .reference(ref))
      check(state.next == .open(ref) && state.answer == nil, "next from observation")
      var missing = state
      var repeatRead = state
      var old = state
      var wrong = state
      let docs = [(UUID(), "irrelevant"), (ref, name)]
      for rows in [docs, Array(docs.reversed())] {
        var copy = state
        if case .open(let id) = copy.next, let d = rows.first(where: { $0.0 == id }) {
          copy.accept(.open(id), .body(id, d.1))
        }
        check(copy.answer == name && copy.next == nil, "ordered lookup " + name)
      }
      missing.accept(.open(ref), .missing)
      repeatRead.accept(.index("flag"), .reference(ref))
      old.accept(.open(ref), .stale)
      wrong.accept(.open(ref), .body(UUID(), "wrong"))
      check(
        [missing, repeatRead, old, wrong].allSatisfy { $0.answer == nil && $0.next == nil },
        "missing stale repeat mismatched")
    }
    let oldJSON =
      #"{"id":"8A416CFC-4CE4-474C-A62A-856D87D715CA","date":0,"mode":"Sol v6.1","turns":[{"id":"8A416CFC-4CE4-474C-A62A-856D87D715CB","question":"Hi","answer":"Hello","prompt":"Hi","reason":"End of text","draft":false,"tuned":true}]}"#
    let legacy = try JSONDecoder().decode(Saved.self, from: Data(oldJSON.utf8))
    check(Mode(rawValue: legacy.mode) == .legacy && Mode.legacy.usesProjection, "restore build 9 selector")
    check(Mode.allCases == [.tuned, .legacy, .base, .draft] && !Mode.base.usesProjection && !Mode.draft.usesProjection, "four independent mode choices")
    let restored = try JSONDecoder().decode(
      Active.self, from: JSONEncoder().encode(Active(version: 1, session: legacy)))
    check(
      restored.session.turns.first?.answer == "Hello" && restored.session.id == legacy.id,
      "additive snapshot")
    let iso = ISO8601DateFormatter()
    let anchor = iso.date(from: "2026-03-08T01:59:00-08:00")!
    var r = AlertRecord(
      date: iso.date(from: "2026-03-08T03:01:00-07:00")!, kind: "Custom", title: "Test")
    check(
      try r.delay(at: anchor, authorized: true) == 120
        && r.date == iso.date(from: "2026-03-08T10:01:00Z"), "fixed instant across DST and zones")
    do {
      _ = try r.delay(at: anchor, authorized: false)
      fatalError()
    } catch {}
    do {
      _ = try r.delay(at: r.date, authorized: true)
      fatalError()
    } catch {}
    check(
      r.conflicts(r) && r.reconciled(waiting: false, delivered: false) == "Unconfirmed",
      "duplicates blocked and missed delivery uncertain")
    r.state = "Acknowledged"
    check(r.reconciled(waiting: true, delivered: true) == "Acknowledged", "terminal acknowledgment")
    var lost = JobRecord()
    lost.reconcile()
    check(lost.phase == .uncertain, "interrupted job does not resubmit")
    let invalid = try await ask("/battery", .text("99%"))
    check(
      invalid.observations?.first?.status == .unknown && !invalid.answer.contains("99"),
      "reject wrong measurement type")
    let data = try CloudBody(
      message: "hello", session: UUID().uuidString, profile: "text_fast", persist: false
    ).encoded()
    var preview = Review(data: data)
    preview.end(.cancelled)
    do {
      _ = try preview.authorize(data)
      fatalError()
    } catch {}
    var job = Review(data: data)
    do {
      _ = try job.authorize(Data())
      fatalError()
    } catch {}
    _ = try job.authorize(data)
    do {
      _ = try job.authorize(data)
      fatalError()
    } catch {}
    job.end(.cancelled)
    job.end(.complete)
    check(
      job.phase == .cancelled && preview.phase == .cancelled,
      "review zero sends, duplicate blocked, terminal cancellation")
    var stream = StreamReader()
    for byte
      in "event: status\r\ndata: {\"state\":\"busy\"}\r\n\r\ndata: {\"type\":\"delta\",\"delta\":\"🌞\"}\n\n"
      .utf8
    { try stream.feed(byte) }
    do {
      try stream.finish()
      fatalError()
    } catch {}
    check(stream.answer == "🌞" && stream.state == "busy", "fragmented partial disconnect")
    for byte in "data: {\"type\":\"done\"}\n\n".utf8 { try stream.feed(byte) }
    try stream.finish()
    for text in [
      "data: {}\n\n", "data: {\"type\":\"error\"}\n\n", String(repeating: "x", count: 70000),
    ] {
      var r = StreamReader()
      do {
        for b in text.utf8 { try r.feed(b) }
        fatalError()
      } catch {}
    }
    check(stream.done, "stream complete and malformed rejected")
    let pixels = [UInt8](repeating: 0, count: 25598)
    check(try decode565([248, 0] + pixels, order: .big).prefix(3) == [255, 0, 0], "565 big")
    check(try decode565([31, 0] + pixels, order: .little).prefix(3) == [0, 0, 255], "565 little")
  }
}
