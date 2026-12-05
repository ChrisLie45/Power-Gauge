// What an Intel Mac's readings say in the menu bar menu and the diagnostic report.

import Foundation

extension IntelPlatform {
  func statusLines(_ sample: Sample?, limits: CPULimits) -> [String] {
    var lines: [String] = []
    if let sample = sample, let average = sample.systemMHz {
      let fastest = sample.peakMHz ?? average
      lines.append(
        String(
          format: "Fastest core %.2f GHz, average %.2f GHz",
          fastest / Units.mhzPerGHz,
          average / Units.mhzPerGHz
        )
      )
      var heat: [String] = []
      if let celsius = sample.intel.cpuTempC {
        heat.append(String(format: "CPU die %.0f °C", celsius))
      }
      if let fan = sample.intel.fanRPM { heat.append(String(format: "fan %.0f rpm", fan)) }
      if !heat.isEmpty { lines.append(heat.joined(separator: ", ")) }
      if let watts = sample.intel.packageWatts {
        lines.append(String(format: "Package %.1f W", watts))
      }
    }
    lines.append(limits.summary)
    if !limits.gpu.isEmpty {
      lines.append("Intel GPU limited: " + limits.gpu.joined(separator: ", "))
    }
    return lines
  }

  /// Returns the kernel's power management settings, which are undocumented (`machdep.xcpm`).
  func reportPowerManagementLines() -> [String] {
    let xcpm = [
      "hard_plimit_max_100mhz_ratio",
      "soft_plimit_max_100mhz_ratio",
      "lpm_plimit_max_100mhz_ratio",
      "cpu_thermal_level",
      "gpu_thermal_level",
      "lpm_enabled",
    ]
    let line: String =
      "Kernel power management: "
      + xcpm.map { "\($0) \(Sysctl.int("machdep.xcpm." + $0).map(String.init) ?? "?")" }.joined(
        separator: ", "
      )
    return [line]
  }

  /// Returns whether the kernel's power statistics are read, and what they would read with: the
  /// base clock, and the SMC keys for the CPU's temperature and the fan.
  func reportReadingsLines(source: ReadingsSource?, kernelProblem: String?) -> [String] {
    let used: String =
      kernelProblem.map { "not used, because \($0)" }
      ?? (source == .kernel ? "in use" : "not tried yet")
    let base: String = KernelStats.baseMHz.map { String(format: "%.0f MHz", $0) } ?? "unknown"
    let temperature: String =
      KernelStats.temperatureKeys.first { SMC.shared.value($0) != nil }.map { "from \($0)" }
      ?? "under none of \(KernelStats.temperatureKeys.joined(separator: ", "))"
    let fan: String =
      KernelStats.fanKeys.first { SMC.shared.value($0) != nil }.map { "from \($0)" }
      ?? "under neither of \(KernelStats.fanKeys.joined(separator: ", "))"
    return [
      "Kernel's power statistics: \(used); base clock \(base); SMC CPU temperature "
        + "\(temperature), fan \(fan)"
    ]
  }
}
