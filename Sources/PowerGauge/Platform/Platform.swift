// What differs from one processor family to another, behind one protocol, so that the code the
// families share never asks which one it is on.

import Foundation

/// The processor family whose readings the app shows, and everything about them that depends on
/// it.
///
/// Code that every family shares asks its platform for anything that differs, and never checks
/// which family it is on. Each family's code lives in a folder of its own, such as `Intel/`, and
/// doesn't use another family's. The app builds as one module, so that is a convention the
/// compiler doesn't enforce.
///
/// The app has one platform, chosen when it starts (`AppDelegate.platform`) and handed to each part
/// that needs it. Test modes hand over the one they check.
///
/// A platform is used from more than one thread, as each requirement says, so it holds no state
/// that changes.
protocol Platform {
  /// The sets of powermetrics arguments to try, the most readings first.
  ///
  /// The root script tries each set in turn until powermetrics accepts one (see
  /// `RootScript.text`). Each set goes between double quotes in that script, so none may contain
  /// one.
  var powermetricsArguments: [String] { get }

  /// The CSV recording's columns for a CPU sample, which follow its time columns.
  var recordingColumns: [String] { get }

  /// Reads one powermetrics plist document as a sample.
  ///
  /// Called on the thread that reads powermetrics' stream.
  ///
  /// - Parameter document: One plist document, as powermetrics wrote it.
  /// - Returns: The sample, or nil if the document can't be read.
  func parse(_ document: Data) -> Sample?

  /// Reads macOS's limits on the CPU now.
  ///
  /// Called beside each sample, on the thread that read it.
  func macOSLimits() -> CPUPowerStatus

  /// Adds the readings taken beside each sample on the main thread, such as the SMC's.
  ///
  /// - Parameter sample: The sample to add them to.
  func addSensorReadings(to sample: inout Sample)

  /// The SMC keys of the integrated GPU's temperature, of which the hottest is its reading.
  ///
  /// Read with the GPUs' readings, on the main thread. Empty where it has none of its own.
  var integratedGPUTemperatureKeys: [String] { get }

  /// Works out what is limiting the CPU from a sample and macOS's limits.
  ///
  /// - Parameters:
  ///   - sample: The sample.
  ///   - macOS: macOS's limits on the CPU in that second, if they could be read.
  /// - Returns: The limits.
  func limits(of sample: Sample, macOS: CPUPowerStatus?) -> CPULimits

  /// Makes the CPU card's rows that differ by family, for one dashboard.
  ///
  /// Called on the main thread, as the rows are used.
  ///
  /// - Parameters:
  ///   - machine: The processor's name, base frequency and memory.
  ///   - gpus: The Mac's GPUs.
  /// - Returns: The rows.
  func makeCPURows(machine: MachineInfo, gpus: [GPU]) -> CPURows

  /// Formats a CPU sample as CSV cells, in the order of `recordingColumns`.
  ///
  /// Called on the recorder's queue.
  ///
  /// - Parameter readings: The sample and what goes with it.
  /// - Returns: One cell for each column.
  func recordingCells(_ readings: Recorder.CPUReadings) -> [String]

  /// Describes the CPU in the menu bar menu's lines while monitoring runs.
  ///
  /// - Parameters:
  ///   - sample: The latest sample, if one has arrived.
  ///   - limits: What is limiting the CPU.
  /// - Returns: The lines, in the order the menu shows them.
  func statusLines(_ sample: Sample?, limits: CPULimits) -> [String]

  /// Returns the diagnostic report's lines about the processor's power management, which follow
  /// macOS's limits.
  func reportPowerManagementLines() -> [String]

  /// Returns the diagnostic report's lines about the CPU's readings, which follow where they come
  /// from.
  ///
  /// - Parameters:
  ///   - source: Where the CPU's readings come from, if that is known.
  ///   - kernelProblem: Why the kernel's statistics are not read, if they aren't.
  func reportReadingsLines(source: ReadingsSource?, kernelProblem: String?) -> [String]
}
