import Cocoa
import FlutterMacOS
import IOKit.hid

/// Ponte tra Flutter e la AULA F75 Max: luci, colori, schermo, tasti e
/// impostazioni che stanno dentro la tastiera.
///
/// - "tocco/aula" (metodi): status, lighting, perKey, clock, pickImage, screen,
///   keymap, performance, gameMode, battery, factoryReset, liveStart, liveStop
/// - "tocco/aula/events" (eventi): progress, step, live
///
/// Ogni comando gira in fila su una coda sola: la tastiera ne accetta uno per volta.
final class AulaBridge: NSObject, FlutterStreamHandler {
  static let shared = AulaBridge()

  private let queue = DispatchQueue(label: "tocco.aula", qos: .userInitiated)
  private let scanQueue = DispatchQueue(label: "tocco.aula.scan", qos: .utility)
  private var sink: FlutterEventSink?
  /// Le luci dal vivo in corso (musica o CPU). Si tocca solo dal thread principale.
  private var live: LiveSession?

  func register(with messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "tocco/aula", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in self?.handle(call, result: result) }
    FlutterEventChannel(name: "tocco/aula/events", binaryMessenger: messenger).setStreamHandler(self)
    NotificationCenter.default.addObserver(
      self, selector: #selector(willQuit), name: NSApplication.willTerminateNotification, object: nil)
  }

  /// Chiudendo Tocco le luci dal vivo si fermano e tornano quelle di prima.
  @objc private func willQuit() {
    guard let live else { return }
    live.cancel()
    let done = DispatchSemaphore(value: 0)
    queue.async { done.signal() }
    _ = done.wait(timeout: .now() + 3)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func send(_ event: [String: Any]) {
    DispatchQueue.main.async { self.sink?(event) }
  }

  // MARK: Metodi

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let a = Args(call.arguments)
    switch call.method {
    case "status":
      scanQueue.async {
        let map = Endpoints.scan().map
        DispatchQueue.main.async { result(map) }
      }

    case "lighting":
      let settings = a.lighting
      run(result) {
        if Endpoints.scan().cable {
          try AulaDevice.connectForKeymap().restoreLighting(settings)
        } else {
          try WirelessAulaDevice.connectForConfiguration().applyRGB(
            mode: settings.mode, brightness: settings.brightness, speed: settings.speed,
            direction: settings.direction, colorful: settings.colorful, color: settings.rgbInteger)
        }
        return nil
      }

    case "perKey":
      let colors = a.ledColors
      let brightness = a.int("brightness", 5, in: 1...5)
      run(result) {
        if Endpoints.scan().cable {
          try AulaDevice.connectForKeymap().applyPerKeyLighting(colors, brightness: brightness)
        } else {
          try WirelessAulaDevice.connectForConfiguration().applyPerKeyColors(colors, brightness: brightness)
        }
        return nil
      }

    case "clock":
      run(result) {
        try AulaDevice.connect().syncTime()
        return nil
      }

    case "pickImage":
      pickImage(result)

    case "screen":
      // I pixel arrivano già pronti da Flutter: 256 byte di intestazione e fotogrammi RGB565.
      guard let data = (a.raw["data"] as? FlutterStandardTypedData)?.data, !data.isEmpty,
        data.count % AulaConstants.chunkLength == 0
      else {
        result(FlutterError(code: "aula", message: "Immagine non valida.", details: nil))
        return
      }
      let slot = a.int("slot", 1, in: 1...255)
      run(result) { [weak self] in
        try AulaDevice.connect().uploadDisplayStream(data, slot: slot) { p in
          self?.send(["type": "progress", "sent": p.sentChunks, "total": p.totalChunks])
        }
        return nil
      }

    case "keymap":
      do {
        let layer: KeymapLayer = a.raw["layer"] as? String == "fn" ? .fn : .base
        let macros = a.macros
        let slots = Dictionary(
          uniqueKeysWithValues: macros.prefix(F75MaxMacros.slotCount).enumerated().map { ($1.id, UInt8($0)) })
        let transaction = try F75MaxKeymap.transaction(for: layer, assignments: a.assignments, macroSlots: slots)
        let usesMacros = a.assignments.values.contains { if case .macro = $0 { return true } else { return false } }
        let payload = usesMacros ? try F75MaxMacros.payload(for: macros) : nil
        run(result) {
          if Endpoints.scan().cable {
            let device = try AulaDevice.connectForKeymap()
            if let payload { try device.uploadMacros(payload) }
            try device.applyKeymap(transaction)
          } else {
            try WirelessAulaDevice.connectForConfiguration()
              .applyKeymap(transaction, macros: usesMacros ? macros : nil)
          }
          return nil
        }
      } catch {
        result(Self.flutterError(error))
      }

    case "performance":
      let level = a.int("level", 1, in: 1...5)
      let sleep = a.int("sleep", 2, in: 0...3)
      run(result) {
        try WirelessAulaDevice.connectForConfiguration().applyPerformance(level: level, sleepTime: sleep)
        return nil
      }

    case "gameMode":
      let on = a.raw["enabled"] as? Bool ?? false
      let level = a.int("level", 1, in: 1...5)
      let sleep = a.int("sleep", 2, in: 0...3)
      run(result) {
        try WirelessAulaDevice.connectForConfiguration().setGameMode(enabled: on, level: level, sleepTime: sleep)
        return nil
      }

    case "battery":
      // Non ferma le luci dal vivo: se sono accese, la batteria si legge dopo.
      guard live == nil else {
        result(nil)
        return
      }
      run(result) { try WirelessAulaDevice.connectForConfiguration().queryBattery() }

    case "factoryReset":
      run(result) { [weak self] in
        try AulaDevice.connectForKeymap().factoryReset { self?.send(["type": "step", "text": $0]) }
        return nil
      }

    case "liveStart":
      startLive(a, result)

    case "liveStop":
      live?.cancel()
      // Risponde quando le luci di prima sono tornate.
      queue.async { DispatchQueue.main.async { result(nil) } }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Mette un comando in fila. Prima ferma le luci dal vivo, che tengono occupata la tastiera.
  private func run(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
    live?.cancel()
    queue.async {
      do {
        let value = try work()
        DispatchQueue.main.async { result(value) }
      } catch {
        DispatchQueue.main.async { result(Self.flutterError(error)) }
      }
    }
  }

  private static func flutterError(_ error: Error) -> FlutterError {
    FlutterError(code: "aula", message: error.localizedDescription, details: nil)
  }

  private func pickImage(_ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.title = "Immagine o GIF per lo schermo"
    panel.prompt = "Scegli"
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.allowedContentTypes = [.gif, .png, .jpeg, .webP, .bmp, .heic]
    let done: (NSApplication.ModalResponse) -> Void = { response in
      result(response == .OK ? panel.url?.path : nil)
    }
    if let window = NSApp.mainWindow {
      panel.beginSheetModal(for: window, completionHandler: done)
    } else {
      panel.begin(completionHandler: done)
    }
  }

  // MARK: Luci dal vivo

  private func startLive(_ a: Args, _ result: @escaping FlutterResult) {
    live?.cancel()
    let session = LiveSession(
      music: a.raw["mode"] as? String == "music",
      effect: MusicLightingEffect(rawValue: a.int("effect", 0, in: 0...5)) ?? .hybridBeatWave,
      brightness: a.int("brightness", 5, in: 1...5),
      restore: a.lighting(from: a.raw["restore"]),
      restorePerKey: a.raw["restorePerKey"] as? Bool ?? false)
    session.onSignal = { [weak self] on in self?.send(["type": "live", "running": true, "signal": on]) }
    live = session
    queue.async { [weak self] in
      var message: String?
      do {
        try session.run()
      } catch {
        message = error.localizedDescription
      }
      DispatchQueue.main.async {
        guard let self, self.live === session else { return }
        self.live = nil
        self.sink?(["type": "live", "running": false, "error": message ?? ""])
      }
    }
    result(nil)
  }
}

// MARK: - Cosa è collegato

private struct Endpoints {
  /// Cavo: canale dei comandi della F75 Max (layout US).
  var cable = false
  /// Cavo: canale dello schermo.
  var screen = false
  /// Ricevitore 2.4G.
  var receiver = false

  static func scan() -> Endpoints {
    var e = Endpoints()
    let wired = AulaDevice.scanEndpoints()
    e.cable =
      wired.filter {
        $0.usagePage == AulaConstants.wiredCommandUsagePage && $0.usage == 1 && $0.transport == "USB"
          && F75MaxKeymap.matchesProduct($0.product)
      }.count == 1
    e.screen = wired.contains { $0.usagePage == AulaConstants.wiredRawUsagePage }
    e.receiver =
      WirelessAulaDevice.scanEndpoints().filter {
        $0.usagePage == AulaConstants.wirelessRawUsagePage && $0.maxOutputReportSize == 32
      }.count == 1
    return e
  }

  var map: [String: Any] {
    var music = false
    if #available(macOS 14.2, *) { music = true }
    return ["cable": cable, "screen": screen, "receiver": receiver, "music": music]
  }
}

// MARK: - Argomenti da Flutter

private struct Args {
  let raw: [String: Any]

  init(_ any: Any?) { raw = any as? [String: Any] ?? [:] }

  func int(_ key: String, _ fallback: Int, in range: ClosedRange<Int>) -> Int {
    let v = (raw[key] as? NSNumber)?.intValue ?? fallback
    return min(max(v, range.lowerBound), range.upperBound)
  }

  var lighting: LightingSettings { lighting(from: raw) }

  func lighting(from any: Any?) -> LightingSettings {
    let a = Args(any)
    let color = a.int("color", 0xFFFFFF, in: 0...0xFFFFFF)
    return LightingSettings(
      mode: a.int("mode", 1, in: 0...19), brightness: a.int("brightness", 5, in: 1...5),
      speed: a.int("speed", 3, in: 1...5), direction: a.int("direction", 0, in: 0...3),
      colorful: a.raw["colorful"] as? Bool ?? false,
      red: (color >> 16) & 0xFF, green: (color >> 8) & 0xFF, blue: color & 0xFF)
  }

  /// Colori per nome del tasto ("Q", "Space"…) → indice del LED.
  var ledColors: [Int: UInt32] {
    var out: [Int: UInt32] = [:]
    for (key, value) in raw["colors"] as? [String: Any] ?? [:] {
      if let led = F75MaxLighting.ledIndex(for: key), let n = value as? NSNumber {
        out[led] = n.uint32Value & 0xFFFFFF
      }
    }
    return out
  }

  var assignments: [String: KeymapAction] {
    var out: [String: KeymapAction] = [:]
    for (key, value) in raw["keys"] as? [String: Any] ?? [:] {
      guard let v = value as? [String: Any] else { continue }
      let usage = (v["usage"] as? NSNumber)?.intValue ?? 0
      switch v["kind"] as? String {
      case "key": out[key] = .key(UInt8(clamping: usage))
      case "media": out[key] = .media(UInt16(clamping: usage))
      case "macro":
        if let id = (v["macro"] as? String).flatMap(UUID.init(uuidString:)) { out[key] = .macro(id) }
      default: break
      }
    }
    return out
  }

  var macros: [KeyboardMacro] {
    (raw["macros"] as? [[String: Any]] ?? []).compactMap { m in
      guard let id = (m["id"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
      let events = (m["events"] as? [[String: Any]] ?? []).map { e in
        KeyboardMacro.Event(
          usage: UInt8(clamping: (e["usage"] as? NSNumber)?.intValue ?? 0),
          pressed: e["down"] as? Bool ?? false,
          delayMilliseconds: UInt16(clamping: (e["ms"] as? NSNumber)?.intValue ?? 10))
      }
      return KeyboardMacro(id: id, name: m["name"] as? String ?? "", events: events)
    }
  }
}

// MARK: - Sessione dal vivo

/// Luci a tempo di musica o secondo il carico della CPU. Quando finisce rimette
/// le luci che c'erano prima.
private final class LiveSession {
  private let music: Bool
  private let effect: MusicLightingEffect
  private let brightness: Int
  private let restore: LightingSettings
  private let restorePerKey: Bool
  var onSignal: ((Bool) -> Void)?

  private let lock = NSLock()
  private var stopped = false

  init(music: Bool, effect: MusicLightingEffect, brightness: Int, restore: LightingSettings, restorePerKey: Bool) {
    self.music = music
    self.effect = effect
    self.brightness = brightness
    self.restore = restore
    self.restorePerKey = restorePerKey
  }

  func cancel() {
    lock.lock()
    stopped = true
    lock.unlock()
  }

  private var cancelled: Bool {
    lock.lock()
    defer { lock.unlock() }
    return stopped
  }

  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

  /// Blocca la coda finché non viene fermata.
  func run() throws {
    if cancelled { return }
    if Endpoints.scan().cable {
      try runCable()
    } else {
      guard !music else { throw LiveError.musicNeedsCable }
      try runReceiver()
    }
  }

  private func runCable() throws {
    let device = try AulaDevice.connectForKeymap()
    if music {
      guard #available(macOS 14.2, *) else { throw LiveError.musicNeedsSonoma }
      let capture = try SystemAudioCapture()
      try device.beginLiveLighting()
      defer { putBack(device) }
      try runMusic(device, capture)
    } else {
      try device.beginLiveLighting()
      defer { putBack(device) }
      try runCPU(device)
    }
  }

  private func putBack(_ device: AulaDevice) {
    do {
      if restorePerKey {
        try device.restorePerKeyLighting(brightness: restore.brightness)
      } else {
        try device.restoreLighting(restore)
      }
    } catch {
      NSLog("Tocco: luci di prima non ripristinate: \(error)")
    }
  }

  private func runMusic(_ device: AulaDevice, _ capture: SystemAudioCapture) throws {
    var lights = MusicLighting(sampleRate: capture.sampleRate, effect: effect)
    var hadSignal = false
    while !cancelled {
      let next = now + 0.05
      let frame = lights.frame(from: capture.pcm, at: now, brightness: Double(brightness) / 5)
      if frame.hasSignal != hadSignal {
        hadSignal = frame.hasSignal
        onSignal?(hadSignal)
      }
      try device.sendLiveFrame(F75MaxLighting.realtimeFrame(colors: frame.colors))
      Thread.sleep(forTimeInterval: max(0, next - now))
    }
  }

  private func runCPU(_ device: AulaDevice) throws {
    var sampler = CPULoadSampler()
    var lights = CPULighting()
    var nextSample = now
    while !cancelled {
      let start = now
      var load: Double?
      if start >= nextSample {
        load = sampler.sample()
        nextSample = start + 0.25
      }
      if let color = lights.nextColor(load: load, at: start) {
        try device.sendLiveFrame(F75MaxLighting.realtimeFrame(color: dimmed(color)))
      }
      Thread.sleep(forTimeInterval: max(0, start + 0.05 - now))
    }
  }

  private func dimmed(_ color: UInt32) -> UInt32 {
    let level = UInt32(brightness)
    return [16, 8, 0].reduce(UInt32(0)) { $0 | ((((color >> UInt32($1)) & 0xFF) * level / 5) << UInt32($1)) }
  }

  private func runReceiver() throws {
    var sampler = CPULoadSampler()
    var lights = WirelessCPULighting()
    let back =
      restorePerKey
      ? LightingSettings(
        mode: 0x80, brightness: restore.brightness, speed: 0, direction: 0, colorful: false, red: 0, green: 0, blue: 0)
      : restore
    try WirelessAulaDevice.connectForConfiguration().runCPULighting(restore: back, brightness: brightness) {
      while !self.cancelled {
        if let load = sampler.sample(), let color = lights.nextColor(load: load, at: self.now) { return color }
        Thread.sleep(forTimeInterval: 0.25)
      }
      return nil
    }
  }

  private enum LiveError: LocalizedError {
    case musicNeedsCable
    case musicNeedsSonoma

    var errorDescription: String? {
      switch self {
      case .musicNeedsCable: return "Le luci a tempo di musica funzionano solo con il cavo USB-C."
      case .musicNeedsSonoma: return "Per le luci a tempo di musica serve macOS 14.2 o più recente."
      }
    }
  }
}
