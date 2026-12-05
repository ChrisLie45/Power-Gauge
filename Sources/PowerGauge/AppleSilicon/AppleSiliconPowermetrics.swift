import Foundation

/// Reads powermetrics' plist samples on a Mac with Apple Silicon.
enum AppleSiliconPowermetrics {
  /// Reads one plist document from `powermetrics -f plist` on Apple Silicon, taking what is there.
  ///
  /// It takes these keys:
  ///
  /// ```
  /// processor: clusters[]: name, freq_hz, idle_ratio, cpus[]: cpu, freq_hz
  ///            cpu_power, gpu_power, ane_power, combined_power    (cpu_power sampler)
  /// gpu:       freq_hz, idle_ratio                                (gpu_power sampler)
  /// thermal_pressure                                              (thermal sampler)
  /// ```
  ///
  /// Each CPU's clock is its cluster's, since the CPUs in a cluster share one clock. powermetrics
  /// also gives each CPU a clock of its own, which reads as the one it asked for: on an M1 Max with
  /// every core busy, each P-core's table of states has it at 3228 MHz for 99% of the second, while
  /// its cluster's has the cluster at 3036 MHz for as long. A cluster's clock is an average over
  /// the whole second, idle time included, so it reads low while the cluster is mostly idle; under
  /// load, where throttling shows, it is the clock the cores ran at.
  ///
  /// The power is in milliwatts. The GPU's `freq_hz` is in megahertz, despite its name, and is its
  /// average while active; the CPUs' and clusters' are in hertz.
  ///
  /// - Parameter data: One plist document, as powermetrics wrote it.
  /// - Returns: The sample, or nil if the document isn't a plist dictionary.
  static func parse(_ data: Data) -> Sample? {
    guard
      let root = try? PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any]
    else { return nil }
    var readings = AppleSiliconReadings()
    let processor = root["processor"] as? [String: Any] ?? [:]
    var clusterMHz: [Int: Double] = [:]
    var requested: [(cpu: Int, mhz: Double)] = []
    for cluster in processor["clusters"] as? [[String: Any]] ?? [] {
      let mhz = number("freq_hz", in: cluster).map { $0 / Units.hertzPerMHz }
      var cpus: [Int] = []
      for cpu in cluster["cpus"] as? [[String: Any]] ?? [] {
        guard let index = (cpu["cpu"] as? NSNumber)?.intValue else { continue }
        cpus.append(index)
        clusterMHz[index] = mhz
        if let hertz = number("freq_hz", in: cpu) {
          requested.append((index, hertz / Units.hertzPerMHz))
        }
      }
      readings.clusters.append(
        AppleSiliconReadings.Cluster(
          name: cluster["name"] as? String ?? "",
          mhz: mhz,
          active: number("idle_ratio", in: cluster).map { 1 - $0 },
          cpus: cpus
        )
      )
    }
    readings.requestedMHz = requested.sorted { $0.cpu < $1.cpu }.map { $0.mhz }
    readings.cpuWatts = watts("cpu_power", in: processor)
    readings.gpuWatts = watts("gpu_power", in: processor)
    readings.aneWatts = watts("ane_power", in: processor)
    readings.combinedWatts = watts("combined_power", in: processor)
    let gpu = root["gpu"] as? [String: Any] ?? [:]
    readings.gpuActive = number("idle_ratio", in: gpu).map { 1 - $0 }
    // An idle GPU's clock while active is no clock, as on Intel, so it is left out rather than
    // plotted as 0 MHz.
    readings.gpuMHz = number("freq_hz", in: gpu).flatMap { $0 > 0 ? $0 : nil }
    readings.thermalPressure = root["thermal_pressure"] as? String

    var sample = Sample()
    sample.coreMHz = clusterMHz.keys.sorted().compactMap { clusterMHz[$0] }
    if !sample.coreMHz.isEmpty {
      sample.systemMHz = sample.coreMHz.reduce(0, +) / Double(sample.coreMHz.count)
    }
    sample.details = readings
    return sample
  }

  /// Returns the number under `key`, if it is a finite one.
  private static func number(_ key: String, in dictionary: [String: Any]) -> Double? {
    guard let value = (dictionary[key] as? NSNumber)?.doubleValue, value.isFinite else {
      return nil
    }
    return value
  }

  /// Returns the power under `key`, which powermetrics gives in milliwatts, in watts.
  private static func watts(_ key: String, in dictionary: [String: Any]) -> Double? {
    number(key, in: dictionary).map { $0 / Units.milliwattsPerWatt }
  }
}
