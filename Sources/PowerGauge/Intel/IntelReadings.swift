import Foundation

/// An Intel Mac's readings in a sample, beside those every family reads.
struct IntelReadings: PlatformReadings {
  var packageWatts: Double?
  var cpuWatts: Double?
  /// The integrated GPU's power.
  var gpuWatts: Double?
  /// The integrated GPU's average frequency while active.
  var gpuMHz: Double?
  var dramWatts: Double?
  var cpuTempC: Double?
  /// Each core's temperature, from the SMC (`coreTemperatures`), read beside each sample.
  var coreTempsC: [Double] = []
  var fanRPM: Double?
  var prochots: Int?
  // The processor's limit reasons (see CPULimits): perf_limit_reasons, the names, which
  // powermetrics leaves out when there are none; and ia_frq_clipping_cause and
  // gt_frq_clipping_cause, the same as Intel's bits for the cores and the integrated GPU.
  var limits: [String] = []
  var cpuClipping: Int?
  var gpuClipping: Int?
  /// Whether the sample has the processor's package record, where they are given.
  var reportsLimits = false
}

extension Sample {
  /// An Intel Mac's readings in the sample, which are empty in one from another family.
  var intel: IntelReadings {
    get { details as? IntelReadings ?? IntelReadings() }
    set { details = newValue }
  }
}
