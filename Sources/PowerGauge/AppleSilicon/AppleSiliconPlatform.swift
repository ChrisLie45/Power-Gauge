import Foundation

/// Macs with Apple Silicon: powermetrics' clusters and their clocks, the power of the CPUs, GPU
/// and Neural Engine, the GPU's clock and thermal pressure, and the SMC's temperatures and fans
/// (`AppleSiliconSensors`).
///
/// Nothing tells the app what limits these processors, so it says the limits are unknown rather
/// than guess. Its recording is in `AppleSiliconPlatform+Recording.swift`.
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

  /// Returns whether Low Power Mode is on, which is all of macOS's limits it gives here: it has
  /// none of the speed and scheduler limits it gives on an Intel Mac.
  ///
  /// Low Power Mode is a reading only, not a limit: what limits these processors waits on a
  /// survey of one under load.
  func macOSLimits() -> CPUPowerStatus { CPUPowerStatus.read() }

  /// Adds the hottest CPU core's temperature and the fastest fan from the SMC, which is used from
  /// the main thread only.
  ///
  /// - Parameter sample: The sample to add them to.
  func addSensorReadings(to sample: inout Sample) {
    sample.appleSilicon.cpuTempC = AppleSiliconSensors.cpuTemperature()
    sample.appleSilicon.fanRPM = AppleSiliconSensors.fanRPM()
  }

  var integratedGPUTemperatureKeys: [String] { AppleSiliconSensors.thisMac?.gpu ?? [] }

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
      let chip = sample.appleSilicon
      var heat: [String] = []
      if let celsius = chip.cpuTempC {
        heat.append(String(format: "Hottest core %.0f °C", celsius))
      }
      if let fan = chip.fanRPM { heat.append(String(format: "fan %.0f rpm", fan)) }
      if !heat.isEmpty { lines.append(heat.joined(separator: ", ")) }
    }
    lines.append(limits.summary)
    return lines
  }

  func reportPowerManagementLines() -> [String] { [] }

  /// Returns the SMC's sensors: the chip, and what each of its keys and fans reads.
  func reportReadingsLines(source: ReadingsSource?, kernelProblem: String?) -> [String] {
    AppleSiliconSensors.reportLines()
  }
}
