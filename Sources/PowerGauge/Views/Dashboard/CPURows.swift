import Cocoa

/// The CPU card's rows, as far as they differ from one processor family to another.
///
/// The power and temperature rows are the family's own, and so are the notes beside the frequency
/// and temperature rows and the reasons a row's line can be empty. The frequency, utilization and
/// memory rows are the dashboard's. Each dashboard gets its own from its platform
/// (`Platform.makeCPURows`), and uses it from the main thread only.
protocol CPURows: AnyObject {
  /// The power row.
  var power: ChartPanel { get }

  /// The temperature row.
  var temperature: ChartPanel { get }

  /// Sets up the frequency row before the first sample, such as with stand-ins for the notes the
  /// first sample brings, so that the row's header doesn't change size when it arrives.
  ///
  /// - Parameter frequency: The frequency row.
  func setUp(frequency: ChartPanel)

  /// Plots a sample in the power and temperature rows, and gives the frequency and temperature
  /// rows their notes.
  ///
  /// - Parameters:
  ///   - sample: The sample.
  ///   - macOS: macOS's limits on the CPU in that second, if they could be read.
  ///   - peakMHz: The fastest core's frequency in that second.
  ///   - frequency: The frequency row.
  /// - Returns: The integrated GPU's clock and power in the sample, which its driver doesn't give.
  func plot(
    _ sample: Sample,
    macOS: CPUPowerStatus?,
    peakMHz: Double,
    frequency: ChartPanel
  ) -> (mhz: Double?, watts: Double?)

  /// Gives the power and temperature rows the reasons each of their lines can be empty.
  ///
  /// - Parameter fromKernel: Whether the readings come from the kernel rather than powermetrics.
  func describe(fromKernel: Bool)
}
