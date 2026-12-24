import Cocoa
import IOKit.hid

/// I tre gesti della manopola, con i codici usati nei profili (vedi knobKeys in Flutter).
/// La manopola manda "volume +", "volume −" e "muto": Tocco li ferma e fa altro.
enum Knob {
  static let left: Int64 = 1001
  static let right: Int64 = 1000
  static let press: Int64 = 1007

  /// NX_KEYTYPE_* (evento di sistema del Mac) → gesto
  static func code(mediaKey: Int) -> Int64? {
    [0: right, 1: left, 7: press][mediaKey]
  }

  /// Codice HID (pagina 0x0C) → gesto
  static func code(usage: Int) -> Int64? {
    [0xE9: right, 0xEA: left, 0xE2: press][usage]
  }
}

/// Dice se un comando volume arriva da una tastiera con la manopola o da un'altra
/// (i tasti volume del MacBook devono restare normali).
///
/// Ascolta su un thread suo: così vede il comando anche mentre il motore,
/// sul thread principale, sta decidendo cosa farne.
final class KnobWatcher {
  private let lock = NSLock()
  private var seen: [Int64: (device: String, time: TimeInterval)] = [:]
  private var manager: IOHIDManager?

  func start() {
    guard manager == nil else { return }
    let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    manager = m
    IOHIDManagerSetDeviceMatching(
      m,
      [kIOHIDDeviceUsagePageKey: kHIDPage_Consumer, kIOHIDDeviceUsageKey: kHIDUsage_Csmr_ConsumerControl]
        as CFDictionary)
    IOHIDManagerSetInputValueMatching(m, [kIOHIDElementUsagePageKey: kHIDPage_Consumer] as CFDictionary)
    IOHIDManagerRegisterInputValueCallback(
      m,
      { ctx, _, _, value in
        guard let ctx else { return }
        Unmanaged<KnobWatcher>.fromOpaque(ctx).takeUnretainedValue().record(value)
      }, Unmanaged.passUnretained(self).toOpaque())
    let thread = Thread {
      IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
      while true { CFRunLoopRunInMode(.defaultMode, 3600, false) }
    }
    thread.name = "tocco.knob"
    thread.qualityOfService = .userInteractive
    thread.start()
  }

  private func record(_ value: IOHIDValue) {
    let raw = IOHIDValueGetIntegerValue(value)
    guard raw != 0 else { return }  // solo le pressioni
    let element = IOHIDValueGetElement(value)
    // Alcune tastiere mandano il codice come valore e non come elemento.
    guard let code = Knob.code(usage: Int(IOHIDElementGetUsage(element))) ?? Knob.code(usage: raw) else { return }
    let device = IOHIDElementGetDevice(element)
    let vendor = (IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? NSNumber)?.intValue ?? 0
    let product = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? NSNumber)?.intValue ?? 0
    lock.lock()
    seen[code] = (KeyEngine.deviceId(vendor, product), ProcessInfo.processInfo.systemUptime)
    lock.unlock()
  }

  /// Da quale dispositivo è appena arrivato questo gesto. Se non si sa ancora,
  /// aspetta qualche millesimo: di solito il driver HID arriva prima, ma non sempre.
  func source(_ code: Int64) -> String? {
    let deadline = ProcessInfo.processInfo.systemUptime + 0.008
    while true {
      lock.lock()
      let s = seen[code]
      lock.unlock()
      let now = ProcessInfo.processInfo.systemUptime
      if let s, now - s.time < 0.25 { return s.device }
      if now >= deadline { return nil }
      usleep(1000)
    }
  }
}

/// Quale sito c'è nel browser in primo piano, per i profili legati a un sito.
/// Chiede al browser l'indirizzo della scheda aperta e ne tiene solo il dominio:
/// non lo salva e non lo manda da nessuna parte.
final class SiteWatcher {
  /// (dominio, macOS ha negato il permesso Automazione)
  var onChange: ((String?, Bool) -> Void)?

  private(set) var host: String?
  private var denied = false
  private var bundle: String?
  private var enabled = false
  private var timer: Timer?
  private var busy = false
  private let queue = DispatchQueue(label: "tocco.site", qos: .userInitiated)

  private static let safari: Set<String> = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
  private static let chromium: Set<String> = [
    "com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi",
    "company.thebrowser.Browser",
  ]

  /// Da chiamare quando cambia l'app in primo piano o la configurazione.
  func update(bundle: String?, enabled: Bool) {
    if bundle != self.bundle { set(nil, denied: denied) }
    self.bundle = bundle
    self.enabled = enabled
    timer?.invalidate()
    timer = nil
    guard enabled, script != nil else {
      set(nil, denied: false)
      return
    }
    refresh()
    let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
      guard let self, !self.denied else { return }  // negato: riprovo quando torni sul browser
      self.refresh()
    }
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }

  private var script: String? {
    guard let bundle else { return nil }
    if Self.safari.contains(bundle) {
      return "tell application id \"\(bundle)\" to return URL of current tab of front window"
    }
    if Self.chromium.contains(bundle) {
      return "tell application id \"\(bundle)\" to return URL of active tab of front window"
    }
    return nil
  }

  private func refresh() {
    // Mentre sei in Tocco resta valido l'ultimo sito visto.
    guard !busy, let script, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundle else { return }
    busy = true
    let asked = bundle
    queue.async { [weak self] in
      let task = Process()
      let out = Pipe()
      let err = Pipe()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
      task.arguments = ["-e", script]
      task.standardOutput = out
      task.standardError = err
      var url = ""
      var error = ""
      do {
        try task.run()
        url = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        error = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
      } catch {}
      let host = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased()
      DispatchQueue.main.async {
        guard let self else { return }
        self.busy = false
        guard asked == self.bundle, self.enabled else { return }
        self.set(host, denied: error.contains("-1743"))
      }
    }
  }

  private func set(_ host: String?, denied: Bool) {
    guard host != self.host || denied != self.denied else { return }
    self.host = host
    self.denied = denied
    onChange?(host, denied)
  }
}
