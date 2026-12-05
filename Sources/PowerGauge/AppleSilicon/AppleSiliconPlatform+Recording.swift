import Foundation

extension AppleSiliconPlatform {
  /// The recording's columns for a CPU sample from a Mac with Apple Silicon, in the order
  /// `recordingCells` fills them.
  ///
  /// They don't depend on the chip, as the header is written before the first sample arrives; each
  /// CPU's clock, its cluster's, is in the per-CPU columns that follow. The core temperature is
  /// the hottest core's, and the fan the fastest fan's, both from the SMC.
  private static let columns = [
    "Combined (W)",
    "CPU (W)",
    "GPU (W)",
    "ANE (W)",
    "Core max (GHz)",
    "Core avg (GHz)",
    "Core min (GHz)",
    "GPU clock (MHz)",
    "GPU active (%)",
    "Thermal pressure",
    "Core temp max (C)",
    "Fan (rpm)",
    "Low Power Mode",
    "CPU utilization (%)",
    "Memory used (GB)",
    "Memory compressed (GB)",
    "Swap (GB)",
    "Throttling",
    "CPU readings from",
  ]

  var recordingColumns: [String] { AppleSiliconPlatform.columns }

  func recordingCells(_ readings: Recorder.CPUReadings) -> [String] {
    func ghz(_ mhz: Double?) -> Double? { mhz.map { $0 / Units.mhzPerGHz } }
    let sample = readings.sample
    let chip = sample.appleSilicon
    return [
      CSVCell.number(chip.combinedWatts, places: 2),
      CSVCell.number(chip.cpuWatts, places: 2),
      CSVCell.number(chip.gpuWatts, places: 2),
      CSVCell.number(chip.aneWatts, places: 2),
      CSVCell.number(ghz(sample.peakMHz), places: 3),
      CSVCell.number(ghz(sample.systemMHz), places: 3),
      CSVCell.number(ghz(sample.lowMHz), places: 3),
      CSVCell.number(chip.gpuMHz, places: 0),
      CSVCell.number(chip.gpuActive.map { $0 * 100 }, places: 1),
      chip.thermalPressure ?? "",
      CSVCell.number(chip.cpuTempC, places: 1),
      CSVCell.number(chip.fanRPM, places: 0),
      readings.power.map { CSVCell.flag($0.lowPowerMode) } ?? "",
      CSVCell.number(readings.utilization, places: 1),
      CSVCell.number(sample.memory?.used, places: 3),
      CSVCell.number(sample.memory?.compressed, places: 3),
      CSVCell.number(sample.memory?.swap ?? nil, places: 3),
      readings.limits.word,
      sample.source.rawValue,
    ]
  }
}
