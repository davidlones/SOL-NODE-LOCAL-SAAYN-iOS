import SwiftUI
import UniformTypeIdentifiers

// A foreground grant lasts only while an individual operation is in progress.
// Never resolve caller-supplied path strings. Only open listed regular children.
private struct Entry: Identifiable {
  let id: URL
  let size: Int
  let modified: Date?
}
struct DocumentsPanel: View {
  @State private var selecting = false
  @State private var directory: URL?
  @State private var items = [Entry]()
  @State private var excerpt = ""
  @State private var label = ""
  @State private var status = "Choose a folder for this view only."
  @State private var task: Task<Void, Never>?
  @State private var request = UUID()
  var body: some View {
    Form {
      Section("Temporary folder access") {
        Button("Choose folder") { selecting = true }
        if let directory {
          Text(directory.lastPathComponent)
          Button("Forget folder") { forget() }
        }
        Text(status).font(.footnote)
      }
      Section("UTF-8 · first 32 KiB") {
        ForEach(items) { item in
          Button {
            read(item)
          } label: {
            VStack(alignment: .leading) {
              Text(item.id.lastPathComponent)
              Text("\(item.size) bytes · \(item.modified?.formatted() ?? "unknown date")").font(
                .caption)
            }
          }
        }
      }
      Section("Local scratchpad") {
        Text(label).font(.caption)
        TextEditor(text: $excerpt).frame(minHeight: 180)
        PasteButton(payloadType: String.self) { strings in
          label = "User paste"
          excerpt = String((strings.first ?? "").prefix(32768))
        }
        Button("Copy text for two minutes") {
          UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: excerpt]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        }.disabled(excerpt.isEmpty)
      }
    }.navigationTitle("Files and clipboard")
      .fileImporter(isPresented: $selecting, allowedContentTypes: [.folder]) { selection in
        do {
          let url = try selection.get()
          forget()
          directory = url
          list(url)
        } catch { status = error.localizedDescription }
      }.onDisappear { forget() }
  }
  func forget() {
    task?.cancel()
    request = UUID()
    directory = nil
    items = []
    label = ""
    excerpt = ""
    status = "No folder selected."
  }
  private nonisolated static func valid(_ url: URL, root: URL) throws -> Entry? {
    guard ["md", "txt", "json"].contains(url.pathExtension.lowercased()),
      url.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path
        == root.resolvingSymlinksInPath().standardizedFileURL.path
    else { return nil }
    let meta = try url.resourceValues(forKeys: [
      .isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
    ])
    guard meta.isRegularFile == true, meta.isSymbolicLink != true, let n = meta.fileSize else {
      return nil
    }
    return Entry(id: url, size: n, modified: meta.contentModificationDate)
  }
  func list(_ root: URL) {
    status = "Reading directory…"
    let id = request
    task = Task {
      do {
        let result = try await Task.detached { () -> [Entry] in
          guard root.startAccessingSecurityScopedResource() else {
            throw SolError("No folder access")
          }
          defer { root.stopAccessingSecurityScopedResource() }
          guard
            let files = FileManager.default.enumerator(
              at: root, includingPropertiesForKeys: nil,
              options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants, .skipsPackageDescendants])
          else { throw SolError("Folder unavailable") }
          var rows = [Entry]()
          for case let file as URL in files.prefix(200) {
            if let entry = try Self.valid(file, root: root) { rows.append(entry) }
          }
          return rows.sorted { $0.id.lastPathComponent < $1.id.lastPathComponent }
        }.value
        guard request == id else { return }
        items = result
        status = "\(items.count) text files in first 200 entries · no subfolders."
      } catch { if request == id { status = error.localizedDescription } }
    }
  }
  private func read(_ item: Entry) {
    guard let root = directory else { return }
    task?.cancel()
    let id = UUID()
    request = id
    label = ""
    excerpt = ""
    status = "Reading selected file…"
    task = Task {
      do {
        let text = try await Task.detached { () -> String in
          guard root.startAccessingSecurityScopedResource() else {
            throw SolError("Access expired")
          }
          defer { root.stopAccessingSecurityScopedResource() }
          guard try Self.valid(item.id, root: root) != nil else { throw SolError("File unavailable") }
          let fd = open(item.id.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
          guard fd >= 0 else { throw SolError("Cannot open file") }
          let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
          defer { try? file.close() }
          var statInfo = stat()
          guard fstat(fd, &statInfo) == 0, statInfo.st_mode & S_IFMT == S_IFREG else {
            throw SolError("Expected a regular file")
          }
          var bytes = try file.read(upToCount: 32768) ?? Data()
          if bytes.count == 32768 {
            for _ in 0..<3 where String(data: bytes, encoding: .utf8) == nil { bytes.removeLast() }
          }
          guard let text = String(data: bytes, encoding: .utf8) else {
            throw SolError("Expected UTF-8 text")
          }
          return text
        }.value
        guard request == id else { return }
        label = item.id.lastPathComponent + " · beginning of file"
        excerpt = text
        status = "Loaded in scratchpad only."
      } catch { if request == id { status = error.localizedDescription } }
    }
  }
}
