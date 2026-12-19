import Accelerate
import Foundation

struct Note: Codable, Hashable {
  let name: String
  let text: String
}
struct Passage: Codable, Hashable, Identifiable {
  let file: String
  let start: Int
  let end: Int
  let text: String
  var id: String { "\(file):\(start)-\(end)" }
  var citation: String { "\(file) · lines \(start)–\(end)" }
}
private let stop = Set(
  "a an the of in on with by at for to and but from as is or this that i my your you are was be how do does can could would should it what when where which who about into these those have has had its me we our us they them their tell show find please response prompt"
    .split(separator: " ").map(String.init))
func terms(_ s: String) -> [String] {
  s.precomposedStringWithCompatibilityMapping.lowercased().split { !$0.isLetter && !$0.isNumber }
    .map(String.init).filter { $0.count <= 64 && !stop.contains($0) }
}
private func counts(_ s: String) -> [String: Int] {
  terms(s).reduce(into: [:]) { $0[$1, default: 0] += 1 }
}
private func unit(_ x: [Float]) -> [Float] {
  vDSP.divide(x, max(1e-9, sqrt(vDSP.dot(x, x))))
}
struct Index {
  var rows = [Passage]()
  var tf = [[String: Int]](), titles = [String: Set<String>]()
  var idf = [String: Float](), vectors = [[Float]](), mean = [Float](repeating: 0, count: 768)
  var lengths = [Float](), avg: Float = 1
  private var embeddings = [String: [Float]]()
  private let tok: Tokenizer
  private let model: OpaquePointer

  init(_ notes: [Note], _ tokenizer: Tokenizer, _ pointer: OpaquePointer) throws {
    tok = tokenizer
    model = pointer
    guard notes.count <= 500, Set(notes.map { $0.name }).count == notes.count,
      notes.reduce(0, { $0 + $1.text.utf8.count }) <= 5_000_000
    else {
      throw SolError("Use up to 500 uniquely named notes and 5 MB of text.")
    }
    for note in notes {
      try Task.checkCancellation()
      titles[note.name] = Set(terms((note.name as NSString).deletingPathExtension))
      var tokens = [(Int, Substring)]()
      let lines = note.text.split(
        omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
      for (i, line) in lines.enumerated() {
        if ["undefined", "## Prompt:", "## Response:"].contains(
          line.trimmingCharacters(in: .whitespaces))
        {
          continue
        }
        tokens += line.split(whereSeparator: { $0.isWhitespace }).map { (i + 1, $0) }
      }
      if tokens.isEmpty {
        rows.append(Passage(file: note.name, start: 1, end: max(1, lines.count), text: ""))
      }
      for i in stride(from: 0, to: tokens.count, by: 65) {
        let j = min(i + 90, tokens.count)
        let text = tokens[i..<j].map { $0.1 }.joined(separator: " ")
        rows.append(Passage(file: note.name, start: tokens[i].0, end: tokens[j - 1].0, text: text))
        if j == tokens.count { break }
      }
      guard rows.count <= 12000 else { throw SolError("This library exceeds 12,000 passages.") }
    }
    for r in rows {
      let c = counts(r.text)
      tf.append(c)
      lengths.append(Float(c.values.reduce(0, +)))
      for w in c.keys { idf[w, default: 0] += 1 }
    }
    guard idf.count <= 65000 else {
      throw SolError("Too many unique terms. Import a smaller collection.")
    }
    let size = Float(rows.count)
    idf = idf.mapValues { log((size + 1) / ($0 + 0.5)) }
    avg = max(1, lengths.reduce(0, +) / max(1, size))
    for i in rows.indices {
      if i % 32 == 0 { try Task.checkCancellation() }
      let v = vector(tf[i])
      vectors.append(v)
      mean = vDSP.add(mean, v)
    }
    if size > 1 { mean = vDSP.divide(mean, size) } else { mean = Array(repeating: 0, count: 768) }
    for i in vectors.indices { vectors[i] = unit(vDSP.subtract(vectors[i], mean)) }
    embeddings.removeAll()
  }
  private mutating func vector(_ c: [String: Int]) -> [Float] {
    var sum = [Float](repeating: 0, count: 768)
    for (w, n) in c {
      let ascii = clean(w)
      if ascii.isEmpty || ascii.allSatisfy({ $0.isNumber }) { continue }
      if embeddings[w] == nil {
        var v = [Float](repeating: 0, count: 768)
        for piece in tok.pieces(" " + ascii) {
          if let id = tok.vocab[piece] { sol_add_embedding(model, id, &v) }
        }
        embeddings[w] = unit(v)
      }
      let weight = sqrt(Float(n)) * pow(idf[w] ?? log(Float(2 * rows.count + 2)), 0.65)
      sum = vDSP.add(multiplication: (embeddings[w]!, weight), sum)
    }
    return unit(sum)
  }
  mutating func search(_ q: String, semantic: Bool, automatic: Bool = false) -> [Passage] {
    let c = counts(q)
    guard !c.isEmpty else { return [] }
    let query = vector(c)
    embeddings.removeAll()
    let vec = unit(vDSP.subtract(query, mean))
    let hasVector = vDSP.dot(query, query) > 0
    var lex = [Float](repeating: 0, count: rows.count)
    if !semantic {
      for i in rows.indices {
        let norm: Float = 1.2 * (0.25 + 0.75 * lengths[i] / avg)
        for term in c.keys {
          let f = Float(tf[i][term] ?? 0)
          lex[i] += (idf[term] ?? 0) * f * 2.2 / (f + norm)
        }
      }
    }
    let peak = lex.max() ?? 0
    let keys = Set(c.keys)
    var scores = [Float]()
    for (i, row) in rows.enumerated() {
      var s: Float = hasVector && !row.text.isEmpty ? vDSP.dot(vectors[i], vec) : 0
      if !semantic {
        if peak > 0 { s = 0.72 * s + 0.28 * lex[i] / peak }
        let title = titles[row.file] ?? []
        let overlap = Float(title.intersection(keys).count) / Float(keys.count)
        if row.text.isEmpty {
          s = overlap == 1 ? 0.6 : 0
        } else if title == keys && (i == 0 || rows[i - 1].file != row.file) {
          s += 0.65
        } else if s > 0.06 || row.start == 1 {
          s += 0.2 * overlap
        }
        if c.count > 1 && row.text.lowercased().contains(q.lowercased()) { s += 0.16 }
      }
      // A positive cosine alone is common, even for unrelated queries.
      if automatic && (row.text.isEmpty || (lex[i] == 0 && s < 0.32)) { s = 0 }
      scores.append(s)
    }
    var result = [Passage]()
    for i in rows.indices.sorted(by: { scores[$0] > scores[$1] }) where scores[i] > 0 {
      let r = rows[i]
      if !result.contains(where: { $0.file == r.file && $0.start <= r.end && $0.end >= r.start }) {
        result.append(r)
      }
      if result.count == 12 { break }
    }
    return result
  }
}
extension Engine {
  func rebuild(_ notes: [Note]) throws -> Int {
    index = try Index(notes, tok, pointer)
    return index?.rows.count ?? 0
  }
  func search(_ q: String, semantic: Bool = false) -> [Passage] {
    index?.search(q, semantic: semantic) ?? []
  }
}

func bundledNotes(in folder: URL) throws -> [Note] {
  let data = try Data(contentsOf: folder.appendingPathComponent("Sol-notes.json"))
  let notes = try JSONDecoder().decode([Note].self, from: data)
  guard !notes.isEmpty else { throw SolError("The bundled Sol library is empty.") }
  return notes
}

// Preserve different versions of the same note without indexing exact duplicates.
func combinedNotes(_ bundled: [Note], imports: [Note]) -> [Note] {
  var result = bundled
  let originals = Set(bundled)
  var names = Set(bundled.map(\.name))
  for note in imports where !originals.contains(note) {
    var name = note.name
    var n = 1
    while !names.insert(name).inserted {
      name = "Imported \(n)/" + note.name
      n += 1
    }
    result.append(Note(name: name, text: note.text))
  }
  return result
}

extension Engine {
  func chatInput(
    _ question: String, history: [Turn], pinned: Passage?, draft: Bool, automatic: Bool,
    semantic: Bool = false
  )
    throws -> (Input, Passage?)
  {
    if let pinned {
      return (try prepare(question, history: history, note: pinned.text, draft: draft), pinned)
    }
    let plain = try prepare(question, history: history, note: nil, draft: draft)
    let q = clean(question).lowercased()
    guard automatic, !draft, !terms(q).isEmpty,
      q.range(
        of:
          #"^(?:(?:hi|hello|hey|thanks|thank you|good morning|good evening)[!., ]*)?$|\b(?:my name is|what(?:'s| is) my name|call me|who am i)\b"#,
        options: .regularExpression) == nil
    else { return (plain, nil) }
    let matches = index?.search(q, semantic: semantic, automatic: !semantic) ?? []
    for hit in matches {
      if let input = try? prepare(question, history: history, note: hit.text, draft: false) {
        return (input, hit)
      }
    }
    return (plain, nil)
  }
}
