import Foundation

/// Intel Macs: powermetrics' Intel samples, the kernel's power statistics, the SMC's per-core
/// temperatures, and the processor's limit bits.
///
/// Its recording is in `IntelPlatform+Recording.swift`, and what it says in the menu bar menu and
/// the diagnostic report in `IntelPlatform+Descriptions.swift`.
struct IntelPlatform: Platform {
  /// How the processor lays out its limit bits.
  let layout: LimitBits.Layout

  /// Creates the platform for a processor's limit bit layout.
  ///
  /// - Parameter layout: The layout, which is this Mac's unless a test mode fixes one so that its
  ///   output doesn't depend on the Mac.
  init(layout: LimitBits.Layout = LimitBits.current) {
    self.layout = layout
  }

  /// The sets of powermetrics arguments, each plainer than the one before.
  ///
  /// powermetrics is asked for as much as it may give and as little as it must: `gpu_power` adds
  /// the integrated GPU, smc adds temperature and fan speed, `--show-extra-power-info` splits the
  /// package's power into cores, graphics and memory, and `--hide-cpu-duty-cycle` leaves out
  /// per-CPU tables this app never reads, which are most of each sample. The GPU sampler goes
  /// before the two options, and those before the temperature sampler.
  private static let argumentSets = [
    "cpu_power,gpu_power,smc --show-extra-power-info --hide-cpu-duty-cycle",
    "cpu_power,gpu_power,smc --hide-cpu-duty-cycle",
    "cpu_power,smc --show-extra-power-info --hide-cpu-duty-cycle",
    "cpu_power,smc --hide-cpu-duty-cycle",
    "cpu_power,smc",
    "cpu_power",
  ]

  var powermetricsArguments: [String] { IntelPlatform.argumentSets }

  func parse(_ document: Data) -> Sample? { IntelPowermetrics.parse(document) }

  func macOSLimits() -> CPUPowerStatus { CPUPowerStatus.read() }

  /// Adds each core's temperature from the SMC, which is used from the main thread only.
  ///
  /// - Parameter sample: The sample to add them to.
  func addSensorReadings(to sample: inout Sample) {
    sample.intel.coreTempsC = SMC.shared.coreTemperatures()
  }

  /// No keys, since the integrated GPU has no temperature sensor of its own: its temperature is
  /// the CPU die's.
  var integratedGPUTemperatureKeys: [String] { [] }

  func limits(of sample: Sample, macOS: CPUPowerStatus?) -> CPULimits {
    CPULimits(sample: sample, power: macOS, layout: layout)
  }

  func makeCPURows(machine: MachineInfo, gpus: [GPU]) -> CPURows {
    IntelCPURows(machine: machine, gpus: gpus)
  }
}
