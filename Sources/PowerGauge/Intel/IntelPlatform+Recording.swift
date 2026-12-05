import Foundation

extension IntelPlatform {
  /// The recording's columns for an Intel CPU sample, in the order `recordingCells` fills them.
  private static let columns = [
    "Package (W)",
    "IA cores (W)",
    "GT (W)",
    "DRAM (W)",
    "Core max (GHz)",
    "Core avg (GHz)",
    "Core min (GHz)",
    "CPU die (C)",
    "Core temp max (C)",
    "Core temp avg (C)",
    "Core temp min (C)",
    "Fan (rpm)",
    "Prochots",
    "Speed limit (%)",
    "Scheduler limit (%)",
    "CPUs available",
    "Low Power Mode",
    "Frequency ceiling (GHz)",
    "CPU utilization (%)",
    "Memory used (GB)",
    "Memory compressed (GB)",
    "Swap (GB)",
    "Throttling",
    "Limits",
    "Integrated GPU limits",
    "CPU limit bits",
    "GPU limit bits",
    "CPU readings from",
  ]

  var recordingColumns: [String] { IntelPlatform.columns }

  func recordingCells(_ readings: Recorder.CPUReadings) -> [String] {
    func ghz(_ mhz: Double?) -> Double? { mhz.map { $0 / Units.mhzPerGHz } }
    let sample = readings.sample
    let power = readings.power
    let cores = sample.intel.coreTempsC
    return [
      CSVCell.number(sample.intel.packageWatts, places: 2),
      CSVCell.number(sample.intel.cpuWatts, places: 2),
      CSVCell.number(sample.intel.gpuWatts, places: 2),
      CSVCell.number(sample.intel.dramWatts, places: 2),
      CSVCell.number(ghz(sample.peakMHz), places: 3),
      CSVCell.number(ghz(sample.systemMHz), places: 3),
      CSVCell.number(ghz(sample.lowMHz), places: 3),
      CSVCell.number(sample.intel.cpuTempC, places: 1),
      CSVCell.number(cores.max(), places: 1),
      CSVCell.number(cores.isEmpty ? nil : cores.reduce(0, +) / Double(cores.count), places: 1),
      CSVCell.number(cores.min(), places: 1),
      CSVCell.number(sample.intel.fanRPM, places: 0),
      CSVCell.whole(sample.intel.prochots),
      CSVCell.whole(power?.speedLimit),
      CSVCell.whole(power?.schedulerLimit),
      CSVCell.whole(power?.availableCPUs),
      power.map { CSVCell.flag($0.lowPowerMode) } ?? "",
      CSVCell.number(ghz(power?.ceilingMHz), places: 1),
      CSVCell.number(readings.utilization, places: 1),
      CSVCell.number(sample.memory?.used, places: 3),
      CSVCell.number(sample.memory?.compressed, places: 3),
      CSVCell.number(sample.memory?.swap ?? nil, places: 3),
      readings.limits.word,
      readings.limits.names.joined(separator: "; "),
      readings.limits.gpu.joined(separator: "; "),
      IntelPlatform.bits(sample.intel.cpuClipping),
      IntelPlatform.bits(sample.intel.gpuClipping),
      sample.source.rawValue,
    ]
  }

  /// Returns a limit register as the recording writes it.
  ///
  /// That is its 32 bits in hex, "unreadable" for a register the processor doesn't have (which
  /// powermetrics gives as -1, and would otherwise read as every bit set), or empty for a sample
  /// with none.
  private static func bits(_ raw: Int?) -> String {
    raw.map { LimitBits.reading($0).map { String(format: "0x%08X", $0) } ?? "unreadable" } ?? ""
  }
}
