// The CPU's readings for one second, and where they come from.

import Foundation

/// Where the CPU's readings come from.
enum ReadingsSource: String {
  /// The kernel's power statistics and the SMC (`KernelStats`), with no password.
  case kernel
  /// powermetrics, run as root, which needs an administrator password.
  case powermetrics
}

/// Readings in a sample that only one processor family takes, and only that family's code reads.
///
/// Each family keeps them in a type of its own, and reads them through a property of `Sample`
/// that it adds in its own folder, such as `Sample.intel`.
protocol PlatformReadings {}

/// The CPU's readings for one second, from powermetrics or, read the same way, from the kernel.
///
/// What every family reads is here; the rest is in `details`.
struct Sample {
  var source = ReadingsSource.powermetrics
  var systemMHz: Double?
  /// Each CPU's average frequency while active.
  var coreMHz: [Double] = []
  /// The lowest and highest clock any CPU worked at in the second, from readings 10 ms apart,
  /// where the kernel's readings give them (`KernelStats.activeMHz`).
  var burstMHz: ClosedRange<Double>?
  /// The highest clock in the second: a CPU's fastest burst where known, otherwise the fastest
  /// CPU's average while active.
  var peakMHz: Double? { burstMHz?.upperBound ?? coreMHz.max() ?? systemMHz }
  /// The lowest clock in the second, chosen as `peakMHz` is.
  var lowMHz: Double? { burstMHz?.lowerBound ?? coreMHz.min() ?? systemMHz }
  /// The readings only the platform that made the sample reads (see `PlatformReadings`).
  var details: PlatformReadings?
  /// The Mac's, read beside each sample.
  var memory: (used: Double, compressed: Double, swap: Double?)?
  /// When it was read from the stream, in seconds of uptime, which only go forward.
  var arrived: TimeInterval?
}
