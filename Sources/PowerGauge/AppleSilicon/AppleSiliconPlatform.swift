import Foundation

/// Macs with Apple Silicon: powermetrics' clusters and their clocks, the power of the CPUs, GPU
/// and Neural Engine, the GPU's clock and thermal pressure.
///
/// The SMC's temperatures aren't read yet. Nothing tells the app what limits these processors, so
/// it says the limits are unknown rather than guess. Its recording is in
/// `AppleSiliconPlatform+Recording.swift`.
struct AppleSiliconPlatform: Platform {
  /// The sets of powermetrics arguments, each plainer than the one before.
  ///
  /// The first is the set the app's Apple Silicon samples were recorded with: the CPUs' clusters
  /// and power, the GPU, the Neural Engine and thermal pressure. The last, the CPUs' sampler alone,
  /// is what every Mac's powermetrics accepts.
  private static let argumentSets = [
    "cpu_power,gpu_power,ane_power,thermal --show-extra-power-info",
    "cpu_power",
  ]

  var powermetricsArguments: [String] { AppleSiliconPlatform.argumentSets }

  func parse(_ document: Data) -> Sample? { AppleSiliconPowermetrics.parse(document) }

  /// Returns no limits from macOS, since it gives none of the limits it gives on an Intel Mac.
  func macOSLimits() -> CPUPowerStatus { CPUPowerStatus() }

  func addSensorReadings(to sample: inout Sample) {}

  func limits(of sample: Sample, macOS: CPUPowerStatus?) -> CPULimits {
    CPULimits(limits: [], known: false, gpu: [])
  }

  func makeCPURows(machine: MachineInfo, gpus: [GPU]) -> CPURows { AppleSiliconCPURows() }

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
