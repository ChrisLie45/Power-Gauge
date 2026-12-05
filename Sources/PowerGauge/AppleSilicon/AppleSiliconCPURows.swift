import Cocoa

/// A Mac with Apple Silicon's power and temperature rows, which have nothing to plot yet.
final class AppleSiliconCPURows: CPURows {
  /// The CPU's power.
  let power = ChartPanel(
    title: "Power",
    unit: "W",
    series: [Series(name: "CPU", color: .systemBlue, format: "%.1f")],
    minTop: 20,
    step: 20
  )

  /// The CPU's temperature.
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
    power.push([nil])
    temperature.push([nil])
    return (nil, nil)
  }

  func describe(fromKernel: Bool) {
    power.reasons = [0: "Power Gauge doesn't read the CPU's power on a Mac with Apple Silicon yet."]
    temperature.reasons = [
      0: "Power Gauge doesn't read the CPU's temperature on a Mac with Apple Silicon yet."
    ]
  }
}
