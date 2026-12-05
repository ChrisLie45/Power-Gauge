import Cocoa

/// A Mac with Apple Silicon's power and temperature rows: the CPUs' power, and the hottest core's
/// temperature with the fastest fan beside it.
final class AppleSiliconCPURows: CPURows {
  /// The CPU's power.
  let power = ChartPanel(
    title: "Power",
    unit: "W",
    series: [Series(name: "CPU", color: .systemBlue, format: "%.1f")],
    minTop: 20,
    step: 20
  )

  /// The hottest CPU core's temperature.
  let temperature = ChartPanel(
    title: "Temperature",
    unit: "°C",
    series: [Series(name: "CPU", color: .systemRed, format: "%.0f")],
    minTop: 100,
    step: 20
  )

  func setUp(frequency: ChartPanel) {}

  func plot(
    _ sample: Sample,
    macOS: CPUPowerStatus?,
    peakMHz: Double,
    frequency: ChartPanel
  ) -> (mhz: Double?, watts: Double?) {
    let chip = sample.appleSilicon
    power.push([chip.cpuWatts])
    temperature.push([chip.cpuTempC])
    temperature.notes =
      chip.fanRPM.map { [Note(name: "Fan", value: String(format: "%.0f rpm", $0))] } ?? []
    return (chip.gpuMHz, chip.gpuWatts)
  }

  func describe(fromKernel: Bool) {
    power.reasons = [
      0: "powermetrics on this Mac turned down the samplers the app asked for first, and its "
        + "cpu_power sampler gave no power."
    ]
    temperature.reasons = [
      0: AppleSiliconSensors.thisMac == nil
        ? "Power Gauge doesn't know where \(AppleSiliconSensors.thisChip ?? "this chip") keeps "
          + "its cores' temperatures."
        : "The SMC gave no reading for any of this chip's CPU cores."
    ]
  }
}
