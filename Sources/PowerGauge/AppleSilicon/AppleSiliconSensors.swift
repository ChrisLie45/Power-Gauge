// The SMC's temperatures and fans on a Mac with Apple Silicon, which powermetrics doesn't give
// there.

import Foundation

/// The SMC's sensors on a Mac with Apple Silicon: the hottest CPU core, the hottest part of the
/// GPU, and the fastest fan.
///
/// Each chip keeps its temperatures under keys of its own, so they are looked up by the chip's name
/// in `machdep.cpu.brand_string`, never guessed from which keys a Mac has: the same key can be a
/// CPU core on one chip and something else on another (`Tp09` is an efficiency core on M1 and a
/// performance core on M2). A chip that isn't in the table gets no temperatures.
///
/// Like every use of the SMC, it is read from the main thread only.
enum AppleSiliconSensors {
  /// One chip's temperature keys.
  struct Keys: Equatable {
    /// The CPU cores'.
    var cpu: [String]
    /// The GPU's.
    var gpu: [String]
  }

  // Each chip's keys, from Stats' sensor table (exelban/stats, `Modules/Sensors/values.swift`
  // at commit 78482c8), in its order: efficiency cores then performance cores, or super cores then
  // performance cores, then the GPU. Stats gives one set for each generation, except that M4's
  // first two GPU keys differ between the M4 and the M4 Pro and Max.

  private static let m1 = Keys(
    cpu: ["Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"],
    gpu: ["Tg05", "Tg0D", "Tg0L", "Tg0T"]
  )
  private static let m2 = Keys(
    cpu: [
      "Tp1h", "Tp1t", "Tp1p", "Tp1l", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f",
      "Tp0j",
    ],
    gpu: ["Tg0f", "Tg0j"]
  )
  private static let m3 = Keys(
    cpu: [
      "Te05", "Te0L", "Te0P", "Te0S", "Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E", "Tf44",
      "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E",
    ],
    gpu: ["Tf14", "Tf18", "Tf19", "Tf1A", "Tf24", "Tf28", "Tf29", "Tf2A"]
  )
  private static let m4CPU = [
    "Te05", "Te0S", "Te09", "Te0H", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e",
  ]
  private static let m4GPU = ["Tg0K", "Tg0L", "Tg0d", "Tg0e", "Tg0j", "Tg0k"]
  private static let m4 = Keys(cpu: m4CPU, gpu: ["Tg0G", "Tg0H"] + m4GPU)
  private static let m4ProMax = Keys(cpu: m4CPU, gpu: ["Tg1U", "Tg1k"] + m4GPU)
  private static let m5 = Keys(
    cpu: [
      "Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X", "Tp0a",
      "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y",
    ],
    gpu: ["Tg0U", "Tg0X", "Tg0d", "Tg0g", "Tg0j", "Tg1Y", "Tg1c", "Tg1g"]
  )
  private static let m6 = Keys(
    cpu: [
      "Tp0j", "Tp0g", "Tp09", "Tp07", "Tp0m", "Tp0L", "Tp0I", "Tp0d", "Tp0E", "Tp0G", "Tp0b",
      "Tp05", "Te07", "Te08", "Te09", "Te0c", "Te0h", "Te0i",
    ],
    gpu: [
      "Tg1e", "Tg0d", "Tg0c", "Tg0b", "Tg1c", "Tg1d", "Tg07", "Tg1f", "Tg09", "Tg0a", "Tg1g",
      "Tg1h",
    ]
  )
  private static let a18Pro = Keys(
    cpu: ["Te05", "Te0S", "Tp05", "Tp0D"],
    gpu: ["Tg05", "Tg0D", "Tg0L", "Tg0e"]
  )

  /// The chips in the table, by name less `brandPrefix`.
  ///
  /// These are the chips Stats names; others, such as an M4 Ultra, have no entry.
  private static let chips: [String: Keys] = [
    "M1": m1, "M1 Pro": m1, "M1 Max": m1, "M1 Ultra": m1,
    "M2": m2, "M2 Pro": m2, "M2 Max": m2, "M2 Ultra": m2,
    "M3": m3, "M3 Pro": m3, "M3 Max": m3, "M3 Ultra": m3,
    "M4": m4, "M4 Pro": m4ProMax, "M4 Max": m4ProMax,
    "M5": m5, "M5 Pro": m5, "M5 Max": m5, "M5 Ultra": m5,
    "M6": m6, "M6 Pro": m6, "M6 Max": m6,
    "A18 Pro": a18Pro,
  ]

  /// The word `machdep.cpu.brand_string` puts before the chip's name, as in "Apple M1 Max".
  private static let brandPrefix = "Apple "

  /// Returns a chip's temperature keys.
  ///
  /// - Parameter brand: The chip's name as `machdep.cpu.brand_string` gives it, such as
  ///   "Apple M1 Max".
  /// - Returns: The keys, or nil for a chip that isn't in the table.
  static func keys(brand: String) -> Keys? {
    guard brand.hasPrefix(brandPrefix) else { return nil }
    return chips[String(brand.dropFirst(brandPrefix.count))]
  }

  /// This Mac's chip, as `machdep.cpu.brand_string` names it, which it does under Rosetta too.
  static let thisChip = Sysctl.string("machdep.cpu.brand_string")

  /// This Mac's temperature keys, or nil if its chip isn't in the table.
  static let thisMac = thisChip.flatMap { keys(brand: $0) }

  // The SMC's fan keys, as Stats reads them (`Modules/Sensors/readers.swift`, same commit): the
  // number of fans, then each fan's speed in rpm, numbered from 0.

  private static let fanCountKey = "FNum"
  private static func fanSpeedKey(_ fan: Int) -> String { "F\(fan)Ac" }

  /// The hottest CPU core's temperature, in °C, or nil if the chip isn't in the table or the SMC
  /// gave nothing.
  static func cpuTemperature() -> Double? { thisMac.flatMap { SMC.shared.hottest($0.cpu) } }

  /// Returns the diagnostic report's lines about the sensors: the chip, and what each of its keys
  /// and each fan reads, so that a chip missing from the table can be added from a report.
  static func reportLines() -> [String] {
    func show(_ key: String) -> String {
      SMC.shared.value(key).map { String(format: "%@ %.1f", key, $0) } ?? "\(key) none"
    }
    let chip = thisChip ?? "unknown"
    let fans = Int(SMC.shared.value(fanCountKey) ?? 0)
    let fanLine = "SMC fans: \(fans)" + (0..<fans).map { ", " + show(fanSpeedKey($0)) }.joined()
    guard let keys = thisMac else {
      return ["SMC temperatures: none, as \(chip) isn't in the table of chips' keys", fanLine]
    }
    return [
      "SMC temperatures for \(chip): CPU " + keys.cpu.map(show).joined(separator: ", "),
      "  GPU " + keys.gpu.map(show).joined(separator: ", "),
      fanLine,
    ]
  }

  /// The fastest fan's speed, in rpm, or nil on a Mac with no fans or without Apple Silicon.
  ///
  /// A fan that has stopped reads 0 rpm, which is a reading like any other. An Intel Mac reading a
  /// Mac with Apple Silicon's samples (`--platform apple-silicon`) has none, as it has no
  /// temperatures, so that its own fan isn't taken for that Mac's.
  static func fanRPM() -> Double? {
    guard thisChip?.hasPrefix(brandPrefix) == true else { return nil }
    let fans = Int(SMC.shared.value(fanCountKey) ?? 0)
    return (0..<fans).compactMap { SMC.shared.value(fanSpeedKey($0)) }.filter { $0 >= 0 }.max()
  }
}
