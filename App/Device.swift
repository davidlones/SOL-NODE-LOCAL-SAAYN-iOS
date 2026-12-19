import AVFoundation
import AudioToolbox
import CoreLocation
import CoreMotion
import MediaPlayer
import SwiftUI
import UserNotifications

extension Store {
  func sample(_ op: Op) async -> Sample {
    let d = UIDevice.current
    func result(_ v: Reading, _ src: String) -> Sample {
      #if targetEnvironment(simulator)
        return Sample(value: v, source: src, simulated: true)
      #else
        return Sample(value: v, source: src)
      #endif
    }
    switch op {
    case .list: return result(.failure(.denied), "Registry")
    case .battery:
      let states: [UIDevice.BatteryState: String] = [
        .charging: "charging", .full: "full", .unplugged: "unplugged",
      ]
      return result(
        .battery(Double(d.batteryLevel), states[d.batteryState] ?? "charging state unknown"),
        "UIDevice")
    case .storage:
      guard let a = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
        let n = a[.systemFreeSize] as? NSNumber
      else { return result(.failure(.unavailable), "FileManager") }
      return result(.bytes(n.int64Value), "FileManager · app volume")
    case .network:
      return result(
        networkTime == nil ? .failure(.unknown) : .text(network), "NWPathMonitor · current path")
    case .status:
      return result(
        .text(
          "\(d.model) · \(d.systemName) \(d.systemVersion) · \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "Low Power Mode":"standard power") · \(network)"
        ), "UIDevice / ProcessInfo / NWPathMonitor")
    case .display:
      guard
        let screen = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
          .first?.screen
      else { return result(.failure(.absent), "UIScreen") }
      return result(
        .text(
          "\(Int(screen.nativeBounds.width)) × \(Int(screen.nativeBounds.height)) pixels · brightness \(Int(screen.brightness*100))%"
        ), "UIScreen")
    case .model:
      return result(
        .text(
          engine == nil
            ? "SAAYN unavailable or loading"
            : "SAAYN · \(mode.label) · \(working && !pending.isEmpty ? "busy":"loaded")"),
        "Local engine")
    case .app:
      return result(
        .text(
          "Sol "
            + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
              ?? "?")), "Bundle")
    case .last:
      return result(
        turns.last.map { .text("\($0.reason) · \($0.id)") } ?? .failure(.absent),
        "Active conversation")
    case .features:
      return result(
        .text(
          "Camera \(UIImagePickerController.isSourceTypeAvailable(.camera)) · torch \(AVCaptureDevice.default(for:.video)?.hasTorch == true)"
        ), "AVFoundation")
    case .sensors:
      let m = CMMotionManager()
      return result(
        .text(
          "Accelerometer \(m.isAccelerometerAvailable) · gyro \(m.isGyroAvailable) · magnetometer \(m.isMagnetometerAvailable)"
        ), "Core Motion")
    case .location, .permissions:
      let settings = await UNUserNotificationCenter.current().notificationSettings()
      return result(
        .text(
          "Location \(String(describing:CLLocationManager().authorizationStatus)) · camera \(String(describing:AVCaptureDevice.authorizationStatus(for:.video))) · alerts \(String(describing:settings.authorizationStatus))"
        ), "System permissions")
    case .speech:
      return result(
        .text(
          "\(AVSpeechSynthesisVoice.speechVoices().count) voices · speaking \(services.voice.isSpeaking)"
        ), "AVSpeechSynthesizer")
    case .audio, .loud:
      let level = AVAudioSession.sharedInstance().outputVolume
      return result(
        .text(op == .loud ? "At least 90% · \(level>=0.9)" : "Output \(Int(level*100))%"),
        "AVAudioSession")
    }
  }
}
struct DevicePanel: View {
  @EnvironmentObject var s: Store
  @State private var values = [Op: String]()
  var body: some View {
    ForEach([Op.battery, .storage, .network], id: \.self) { op in
      Text(values[op] ?? "Reading…").font(.callout)
    }
    .task {
      while !Task.isCancelled {
        for op in [Op.battery, .storage, .network] {
          values[op] = try? await s.coordinator.run(op.rawValue, .read(op), provider: s).answer
        }
        try? await Task.sleep(for: .seconds(15))
      }
    }
    NavigationLink("Inspect local capabilities") {
      List(Access().visible, id: \.self) { op in
        Button(op.rawValue) {
          Task {
            do {
              values[op] = try await s.coordinator.run(op.rawValue, .read(op), provider: s).answer
            } catch { s.problem = error.localizedDescription }
          }
        }
        if let v = values[op] { Text(v).font(.footnote).textSelection(.enabled) }
      }.navigationTitle("Local reads")
    }
  }
}
@MainActor
final class Services: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
  let voice = AVSpeechSynthesizer()
  let gps = CLLocationManager()
  let motion = CMMotionManager()
  @Published var fix = "Idle"
  @Published var acceleration = "Idle"
  @Published var torch = false
  var request: UUID?
  func locate() {
    guard request == nil else { return }
    let id = UUID()
    request = id
    gps.delegate = self
    fix = "Waiting · \(id)"
    gps.desiredAccuracy = kCLLocationAccuracyHundredMeters
    if gps.authorizationStatus == .notDetermined {
      gps.requestWhenInUseAuthorization()
    } else {
      begin()
    }
    Task {
      try? await Task.sleep(for: .seconds(20))
      if request == id { finish("Timed out") }
    }
  }
  func begin() {
    guard request != nil else { return }
    if [.authorizedWhenInUse, .authorizedAlways].contains(gps.authorizationStatus) {
      gps.requestLocation()
    } else {
      finish("Location unavailable or denied")
    }
  }
  func finish(_ text: String) {
    gps.stopUpdatingLocation()
    request = nil
    fix = text
  }
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager.authorizationStatus != .notDetermined { begin() }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    if request != nil { finish(error.localizedDescription) }
  }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard request != nil, let p = locations.last else { return }
    guard p.horizontalAccuracy >= 0, abs(p.timestamp.timeIntervalSinceNow) < 30 else {
      finish("Stale or invalid fix")
      return
    }
    finish(
      "\(p.coordinate.latitude), \(p.coordinate.longitude) ± \(Int(p.horizontalAccuracy)) m · \(p.timestamp.formatted())"
    )
  }
  func measure() async {
    guard motion.isAccelerometerAvailable else {
      acceleration = "Unavailable"
      return
    }
    motion.startAccelerometerUpdates()
    defer { motion.stopAccelerometerUpdates() }
    try? await Task.sleep(for: .milliseconds(400))
    guard let a = motion.accelerometerData, !Task.isCancelled else {
      acceleration = "No sample"
      return
    }
    acceleration = String(
      format: "X %.3f · Y %.3f · Z %.3f g (includes gravity)", a.acceleration.x, a.acceleration.y,
      a.acceleration.z)
  }
  func light(_ on: Bool) throws {
    guard let d = AVCaptureDevice.default(for: .video), d.isTorchAvailable else {
      throw SolError("Torch unavailable")
    }
    try d.lockForConfiguration()
    defer { d.unlockForConfiguration() }
    d.torchMode = on ? .on : .off
    torch = on
  }
}
struct Volume: UIViewRepresentable {
  func makeUIView(context: Context) -> MPVolumeView { MPVolumeView() }
  func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
struct ServicePanel: View {
  @ObservedObject var device: Services
  @Environment(\.scenePhase) var phase
  @State var words = "Hello from Sol."
  @State var error = ""
  @AppStorage("alertsEnabled") var audible = true
  var body: some View {
    Form {
      Section("Local audio") {
        Volume().frame(height: 40)
        TextField("Text to speak", text: $words, axis: .vertical)
        Button("Speak") { device.voice.speak(AVSpeechUtterance(string: String(words.prefix(500)))) }
        Toggle("SOL alert sound", isOn: $audible)
        Button("Play one chime") { AudioServicesPlaySystemSound(1007) }.disabled(!audible)
        Button("Stop speech") { device.voice.stopSpeaking(at: .immediate) }
      }
      Section("This phone only") {
        Button("Get one location fix") { device.locate() }.disabled(device.request != nil)
        Text(device.fix)
        Button("Clear location") { device.finish("Idle") }
        Button("Sample accelerometer") { Task { await device.measure() } }
        Text(device.acceleration)
        Button(device.torch ? "Turn torch off" : "Turn torch on") {
          do { try device.light(!device.torch) } catch { self.error = error.localizedDescription }
        }
        Text(error)
      }
    }.navigationTitle("Services").onDisappear { stop() }.onChange(of: phase) { _, p in
      if p == .background { stop() }
    }
  }
  func stop() {
    if device.torch { try? device.light(false) }
    device.finish("Idle")
    device.voice.stopSpeaking(at: .immediate)
  }
}
