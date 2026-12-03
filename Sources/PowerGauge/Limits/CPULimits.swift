// What is holding the CPU back, sorted by what it means for someone looking for why the Mac is
// slow. Each platform works out the limits from its own readings (`Platform.limits`).

import Foundation

struct Limit: Equatable {
  let name: String
  let kind: LimitKind
}

/// What a sample says about the CPU's limits.
struct CPULimits: Equatable {
  /// macOS's first, then the processor's, in the order of their bits.
  var limits: [Limit] = []
  /// Whether the processor's limits now could be read: its bits were in the sample.
  var known = true
  /// The integrated GPU's own limits now, which do not limit the CPU.
  var gpu: [String] = []

  var worst: LimitKind? { limits.map { $0.kind }.max() }

  var names: [String] { limits.map { $0.name } }

  /// What the CPU's state is called: by the worst kind of limit there is, and with none,
  /// whether the processor said so or said nothing.
  var headline: String {
    switch worst {
    case .prochot?: return "PROCHOT throttling"
    case .macOS?: return "Throttled by macOS"
    case .thermal?: return "Thermal throttling"
    case .power?: return "Power limited"
    default: return known ? "No throttling" : "Limits unknown"
    }
  }

  /// The same as a word for the recording.
  var word: String {
    switch worst {
    case .prochot?: return "prochot"
    case .macOS?: return "macOS"
    case .thermal?: return "thermal"
    case .power?: return "power"
    default: return known ? "none" : "unknown"
    }
  }

  /// Whether it calls for a warning: heat, macOS capping the CPU, or PROCHOT.
  ///
  /// Power limits are what a laptop's processor runs into under heavy load by design, so they are
  /// marked, not warned of.
  var warns: Bool { (worst ?? .normal) >= .thermal }

  /// Which band marks it behind the frequency plot: 0 none, 1 power, 2 a warning.
  var band: Int { warns ? 2 : worst == .power ? 1 : 0 }

  /// What each limit means, a line each, for the tooltip on the list of them.
  var explanation: String { limits.map { "\($0.name): \($0.meaning)" }.joined(separator: "\n") }

  /// The limits as one line: "Thermal throttling: THERMAL, PROCHOT", or "No throttling" with
  /// any limits that are part of normal turbo after it in brackets.
  var summary: String {
    guard !names.isEmpty else { return headline }
    let list = names.joined(separator: ", ")
    return (worst ?? .normal) >= .power ? headline + ": " + list : headline + " (limits: \(list))"
  }
}
