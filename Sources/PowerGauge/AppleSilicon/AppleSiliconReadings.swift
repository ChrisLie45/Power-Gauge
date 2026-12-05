import Foundation

/// A Mac with Apple Silicon's readings in a sample, beside those every family reads.
struct AppleSiliconReadings: PlatformReadings {
  /// A cluster of CPUs, which share one clock.
  struct Cluster {
    /// powermetrics' name for it, such as "E-Cluster" or "P0-Cluster".
    var name: String
    /// Its average clock over the whole sample, idle time included.
    var mhz: Double?
    /// The part of the sample it was active, from 0 to 1.
    var active: Double?
    /// The CPUs in it.
    var cpus: [Int]
  }

  /// The CPU clusters, in the order powermetrics lists them.
  var clusters: [Cluster] = []
  /// Each CPU's own clock while active, in the order of the CPUs, which reads as the clock it asked
  /// for rather than its cluster's (see `AppleSiliconPowermetrics.parse`).
  var requestedMHz: [Double] = []
  /// The CPUs' power.
  var cpuWatts: Double?
  /// The GPU's power.
  var gpuWatts: Double?
  /// The Neural Engine's power.
  var aneWatts: Double?
  /// The power of the CPUs, GPU and Neural Engine together.
  var combinedWatts: Double?
  /// The GPU's average clock while active.
  var gpuMHz: Double?
  /// The part of the sample the GPU was active, from 0 to 1.
  var gpuActive: Double?
  /// macOS's thermal pressure, as powermetrics names it, such as "Nominal".
  var thermalPressure: String?
  /// The hottest CPU core's temperature, from the SMC (`AppleSiliconSensors`), read beside each
  /// sample.
  var cpuTempC: Double?
  /// The fastest fan's speed, from the SMC, read beside each sample; nil on a Mac with no fans.
  var fanRPM: Double?
}

extension Sample {
  /// A Mac with Apple Silicon's readings in the sample, which are empty in one from another
  /// family.
  var appleSilicon: AppleSiliconReadings {
    get { details as? AppleSiliconReadings ?? AppleSiliconReadings() }
    set { details = newValue }
  }
}
