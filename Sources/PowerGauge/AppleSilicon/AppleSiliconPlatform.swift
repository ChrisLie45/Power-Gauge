import Foundation

/// Macs with Apple Silicon, as far as the app reads them so far: each CPU's clock from
/// powermetrics, with the limits on the CPU unknown.
///
/// That is what an Apple Silicon Mac gave the Intel readings under Rosetta. powermetrics has more
/// here (each cluster's clocks, the CPU's, GPU's and Neural Engine's power, thermal pressure), and
/// the SMC the cores' temperatures, which it doesn't read yet. Nothing tells it what limits these
/// processors, so it says the limits are unknown rather than guess.
struct AppleSiliconPlatform: Platform {
  /// The sets of powermetrics arguments: only the CPU's sampler, which every Mac's powermetrics
  /// accepts.
  private static let argumentSets = ["cpu_power"]

  var powermetricsArguments: [String] { AppleSiliconPlatform.argumentSets }

  var recordingColumns: [String] { [] }

  /// Reads each CPU's clock from one plist document of powermetrics' `cpu_power` sampler.
  ///
  /// It takes these keys:
  ///
  /// ```
  /// processor: clusters[]: cpus[]: cpu, freq_hz
  /// ```
  ///
  /// Each CPU's `freq_hz`, in hertz, is its average clock while it was active in the sample. The
  /// system's clock is their mean, as powermetrics gives none here.
  ///
  /// - Parameter document: One plist document, as powermetrics wrote it.
  /// - Returns: The sample, or nil if the document isn't a plist dictionary.
  func parse(_ document: Data) -> Sample? {
    guard
      let root = try? PropertyListSerialization.propertyList(from: document, format: nil)
        as? [String: Any]
    else { return nil }
    let processor = root["processor"] as? [String: Any]
    let clusters = processor?["clusters"] as? [[String: Any]] ?? []
    let cpus = clusters.flatMap { $0["cpus"] as? [[String: Any]] ?? [] }
    let clocks = cpus.compactMap { cpu -> (cpu: Int, mhz: Double)? in
      guard let number = cpu["cpu"] as? NSNumber, let hertz = cpu["freq_hz"] as? NSNumber,
        hertz.doubleValue.isFinite
      else { return nil }
      return (number.intValue, hertz.doubleValue / Units.hertzPerMHz)
    }
    var sample = Sample()
    sample.coreMHz = clocks.sorted { $0.cpu < $1.cpu }.map { $0.mhz }
    if !sample.coreMHz.isEmpty {
      sample.systemMHz = sample.coreMHz.reduce(0, +) / Double(sample.coreMHz.count)
    }
    return sample
  }

  /// Returns no limits from macOS, since it gives none of the limits it gives on an Intel Mac.
  func macOSLimits() -> CPUPowerStatus { CPUPowerStatus() }

  func addSensorReadings(to sample: inout Sample) {}

  func limits(of sample: Sample, macOS: CPUPowerStatus?) -> CPULimits {
    CPULimits(limits: [], known: false, gpu: [])
  }

  func makeCPURows(machine: MachineInfo, gpus: [GPU]) -> CPURows { AppleSiliconCPURows() }

  func recordingCells(_ readings: Recorder.CPUReadings) -> [String] { [] }

  func statusLines(_ sample: Sample?, limits: CPULimits) -> [String] {
    var lines: [String] = []
    if let sample = sample, let average = sample.systemMHz {
      lines.append(
        String(
          format: "Fastest core %.2f GHz, average %.2f GHz",
          (sample.peakMHz ?? average) / Units.mhzPerGHz,
          average / Units.mhzPerGHz
        )
      )
    }
    lines.append(limits.summary)
    return lines
  }

  func reportPowerManagementLines() -> [String] { [] }

  func reportReadingsLines(source: ReadingsSource?, kernelProblem: String?) -> [String] { [] }
}
