import AVKit
import SwiftUI
import UniformTypeIdentifiers

// Keep capture in the system foreground picker. No upload or photo library writes.
struct Capture: UIViewControllerRepresentable {
  let video: Bool
  let result: (UIImage?, URL?) -> Void
  class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let owner: Capture
    init(_ owner: Capture) { self.owner = owner }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      owner.result(nil, nil)
    }
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      owner.result(info[.originalImage] as? UIImage, info[.mediaURL] as? URL)
    }
  }
  func makeCoordinator() -> Delegate { Delegate(self) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.mediaTypes = [video ? UTType.movie.identifier : UTType.image.identifier]
    picker.videoMaximumDuration = 60
    picker.delegate = context.coordinator
    return picker
  }
  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
}
struct LocalMedia: View {
  @EnvironmentObject var s: Store
  @State var camera = false
  @State var movie = false
  @State var importing = false
  @State var little = false
  @State var clips = [URL]()
  @State var frames = [UIImage]()
  @State var started = Date()
  @Environment(\.scenePhase) var phase
  var directory: URL {
    URL.applicationSupportDirectory.appendingPathComponent("Sol/Captures", isDirectory: true)
  }
  var body: some View {
    Form {
      Section("Foreground camera · this iPhone") {
        Text(
          "Saved locally after confirmation. Video includes microphone audio. No remote viewer or motion detection."
        )
        Button("Take a photo") { start(false) }
        Button("Record up to one minute") { start(true) }
        ForEach(clips, id: \.self) { url in
          NavigationLink(url.lastPathComponent) {
            if url.pathExtension == "mov" {
              Clip(url: url)
            } else if let image = UIImage(contentsOfFile: url.path) {
              Image(uiImage: image).resizable().scaledToFit()
            }
          }
        }.onDelete { offsets in
          for i in offsets {
            do { try FileManager.default.removeItem(at: clips[i]) } catch {
              s.problem = error.localizedDescription
            }
          }
          refresh()
        }
      }
      Section("Display · local preview") {
        Toggle("Little-endian words", isOn: $little)
        Button("Choose RGB565 file") { importing = true }
        Text("160 × 80 · 1–120 raw frames · silent · 5 fps")
        if !frames.isEmpty {
          TimelineView(.periodic(from: started, by: 0.2)) { context in
            let n = max(0, Int(context.date.timeIntervalSince(started) * 5)) % frames.count
            Image(uiImage: frames[n]).resizable().interpolation(.none).scaledToFit()
          }
          Button("Clear preview") { frames = [] }
        }
      }
    }.navigationTitle("Camera and display").onAppear { refresh() }
      .fullScreenCover(isPresented: $camera) {
        Capture(video: movie) { image, url in
          camera = false
          guard image != nil || url != nil else { return }
          do {
            let dest = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(
              url == nil ? "jpg" : "mov")
            if let url {
              try FileManager.default.copyItem(at: url, to: dest)
              try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.complete], ofItemAtPath: dest.path)
            } else if let data = image?.jpegData(compressionQuality: 0.9) {
              try data.write(to: dest, options: [.atomic, .completeFileProtection])
            }
            refresh()
          } catch { s.problem = error.localizedDescription }
        }.ignoresSafeArea()
      }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
        do {
          let file = try result.get()
          let scoped = file.startAccessingSecurityScopedResource()
          defer { if scoped { file.stopAccessingSecurityScopedResource() } }
          let handle = try FileHandle(forReadingFrom: file)
          defer { try? handle.close() }
          let size = 160 * 80 * 2
          guard let data = try handle.read(upToCount: 120 * size + 1), data.count > 0,
            data.count % size == 0
          else { throw SolError("Expected 1 to 120 complete frames") }
          let order: PixelOrder = little ? .little : .big
          var images = [UIImage]()
          for offset in stride(from: 0, to: data.count, by: size) {
            let rgb = try decode565(Array(data[offset..<offset + size]), order: order)
            guard let provider = CGDataProvider(data: Data(rgb) as CFData),
              let image = CGImage(
                width: 160, height: 80, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: 480,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: [], provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { throw SolError("Cannot render frame") }
            images.append(UIImage(cgImage: image))
          }
          started = Date()
          frames = images
        } catch { s.problem = error.localizedDescription }
      }
  }
  func refresh() {
    do {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true,
        attributes: [.protectionKey: FileProtectionType.complete])
      clips = try FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: nil
      ).filter { ["jpg", "mov"].contains($0.pathExtension) }
    } catch { s.problem = error.localizedDescription }
  }
  func start(_ video: Bool) {
    guard
      UIImagePickerController.availableMediaTypes(for: .camera)?.contains(
        video ? UTType.movie.identifier : UTType.image.identifier) == true
    else {
      s.problem = "Camera unavailable"
      return
    }
    Task {
      guard await AVCaptureDevice.requestAccess(for: .video) else {
        s.problem = "Camera access denied"
        return
      }
      if video {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
          s.problem = "Microphone access denied"
          return
        }
      }
      guard phase == .active else { return }
      movie = video
      camera = true
    }
  }
}
struct Clip: View {
  let url: URL
  @State private var player = AVPlayer()
  var body: some View {
    VideoPlayer(player: player).onAppear { player.replaceCurrentItem(with: AVPlayerItem(url: url)) }
      .onDisappear { player.pause() }
  }
}
