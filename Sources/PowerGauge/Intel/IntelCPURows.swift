import Cocoa

/// An Intel Mac's power and temperature rows, and the notes beside its frequency and temperature
/// rows.
final class IntelCPURows: CPURows {
  /// The package's power and its parts': the cores, the integrated GPU and the memory.
  let power = ChartPanel(
    title: "Power",
    unit: "W",
    series: [
      Series(name: "Package", color: .systemBlue, format: "%.1f"),
      Series(name: "IA cores", color: .systemIndigo, format: "%.1f"),
      Series(name: "GT", color: .systemPink, format: "%.1f"),
      Series(name: "DRAM", color: .systemBrown, format: "%.1f"),
    ],
    minTop: 20,
    step: 20
  )

  /// The CPU die's temperature, from powermetrics, and the hottest, average and coolest core's,
  /// from the SMC's sensor in each core.
  let temperature = ChartPanel(
    title: "Temperature",
    unit: "°C",
    series: [
      Series(name: "CPU die", color: .systemRed, format: "%.0f"),
      Series(name: "Core max", color: .systemOrange, format: "%.0f"),
      Series(name: "Core avg", color: .systemGreen, format: "%.0f"),
      Series(name: "Core min", color: .systemTeal, format: "%.0f"),
    ],
    minTop: 100,
    step: 20
  )

  // The places of the rows' series, in the order they are listed and pushed.
  enum PowerSeries { static let package = 0, cores = 1, graphics = 2, memory = 3 }

  enum TemperatureSeries { static let die = 0, hottestCore = 1, averageCore = 2, coolestCore = 3 }

  /// Turbo is active when the fastest core is over the base clock by more than 2 %.
  static let turboAbove = 1.02

  /// The processor's name, base frequency and memory.
  private let machine: MachineInfo
  /// The frequency row's note of the base clock, which doesn't change.
  private let baseNote: Note
  /// The SMC's prochot count in the sample before.
  private var lastProchots: Int?

  /// Creates the rows for an Intel Mac.
  ///
  /// - Parameters:
  ///   - machine: The processor's name, base frequency and memory.
  ///   - gpus: The Mac's GPUs.
  init(machine: MachineInfo, gpus: [GPU]) {
    self.machine = machine
    baseNote = Note(
      name: "Base",
      value: machine.baseMHz.map { String(format: "%.2f", $0 / Units.mhzPerGHz) }
        ?? ChartPanel.noValue,
      color: machine.baseMHz == nil ? .secondaryLabelColor : .labelColor,
      dashed: machine.baseMHz != nil
    )
    // A processor without an integrated GPU, such as a Xeon, has no graphics power to list.
    if !gpus.contains(where: { $0.integrated }) { power.hiddenSeries = [PowerSeries.graphics] }
  }

  func setUp(frequency: ChartPanel) {
    frequency.notes = [
      baseNote,
      Note(name: "Ceiling", value: "5.00"),
      Note(name: "Turbo", value: "Active"),
    ]
  }

  func plot(
    _ sample: Sample,
    macOS powerStatus: CPUPowerStatus?,
    peakMHz peak: Double,
    frequency: ChartPanel
  ) -> (mhz: Double?, watts: Double?) {
    power.push([
      sample.intel.packageWatts, sample.intel.cpuWatts, sample.intel.gpuWatts,
      sample.intel.dramWatts,
    ])
    let cores = sample.intel.coreTempsC
    temperature.push([
      sample.intel.cpuTempC,
      cores.max(),
      cores.isEmpty ? nil : cores.reduce(0, +) / Double(cores.count),
      cores.min(),
    ])

    // Notes are in plain text unless they report something wrong, which is in red.
    let turbo = machine.baseMHz.map { peak > $0 * IntelCPURows.turboAbove }
    // The ceiling is the kernel's: the highest frequency its power management now allows,
    // which is macOS's speed limit as a frequency, and red while that is below 100 %.
    let capped = (powerStatus?.speedLimit ?? CPUPowerStatus.unlimited) < CPUPowerStatus.unlimited
    frequency.notes =
      [baseNote]
      + (powerStatus?.ceilingMHz.map {
        [
          Note(
            name: "Ceiling",
            value: String(format: "%.2f", $0 / Units.mhzPerGHz),
            color: capped ? .systemRed : .labelColor
          )
        ]
      } ?? [])
      + [
        Note(
          name: "Turbo",
          value: turbo.map { $0 ? "Active" : "Off" } ?? ChartPanel.noValue,
          color: turbo == true ? .labelColor : .secondaryLabelColor
        )
      ]
    var thermal: [Note] = []
    if let fan = sample.intel.fanRPM {
      thermal.append(Note(name: "Fan", value: String(format: "%.0f rpm", fan)))
    }
    // macOS's speed limit isn't repeated here: the Frequency row's Ceiling is the same limit
    // as a frequency, red while it is below 100%, and the card's header names it then.
    // The SMC's count of prochots, which powermetrics does not document: whether per sample
    // or a running total is not known, so it is red only when it has gone up, and it is not
    // the processor's PROCHOT limit reason.
    if let prochots = sample.intel.prochots {
      thermal.append(
        Note(
          name: "Prochots",
          value: "\(prochots)",
          color: prochots > (lastProchots ?? prochots) ? .systemRed : .labelColor
        )
      )
      lastProchots = prochots
    }
    temperature.notes = thermal
    return (sample.intel.gpuMHz, sample.intel.gpuWatts)
  }

  /// Gives the rows the reasons each of their lines can be empty.
  ///
  /// From powermetrics: it turned down the options the app asked for first, and fell back to fewer
  /// (see `IntelPlatform.powermetricsArguments`). From the kernel: the processor has no such
  /// counter, or the SMC no such key (see `KernelStats`).
  ///
  /// - Parameter kernel: Whether the readings come from the kernel rather than powermetrics.
  func describe(fromKernel kernel: Bool) {
    let keys = SMC.coreTemperatureKeys
    let noCores =
      "This Mac's SMC has no per-core temperature sensors (keys \(keys[0]) to "
      + "\(keys[keys.count - 1]))."
    let coreReasons = [
      TemperatureSeries.hottestCore: noCores,
      TemperatureSeries.averageCore: noCores,
      TemperatureSeries.coolestCore: noCores,
    ]
    if kernel {
      power.reasons = [
        PowerSeries.graphics: "This processor has no graphics energy counter.",
        PowerSeries.memory: KernelStats.memoryInPackageUnit
          ? "This processor has no memory energy counter."
          : "A Xeon counts its memory's energy in a unit of its own, which the kernel doesn't "
            + "give, so its memory power isn't shown.",
      ]
      temperature.reasons = [
        TemperatureSeries.die:
          "The SMC has none of the keys powermetrics takes the CPU's temperature from "
          + "(\(KernelStats.temperatureKeys.joined(separator: ", ")))."
      ]
      temperature.reasons.merge(coreReasons) { $1 }
    } else {
      let split =
        "powermetrics on this Mac turned down --show-extra-power-info, which it needs to "
        + "split the package's power into cores, graphics and memory."
      power.reasons = [
        PowerSeries.cores: split,
        PowerSeries.graphics: split,
        PowerSeries.memory: split,
      ]
      temperature.reasons = [
        TemperatureSeries.die:
          "powermetrics on this Mac turned down its smc sampler, which reads the CPU's "
          + "temperature and the fan."
      ]
      temperature.reasons.merge(coreReasons) { $1 }
    }
  }
}
