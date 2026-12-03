import Foundation

/// Writes the readings to a CSV file that a spreadsheet can open: a header row, then one row for
/// each CPU sample, from the kernel or powermetrics, while monitoring runs, or for each GPU reading
/// while it does not.
///
/// A reading with no value leaves its cell empty. Numbers have a full stop for their decimal point
/// whatever the language, and times are ISO 8601 with their offset from UTC. The file is plain
/// ASCII, so that a spreadsheet reads it right whatever encoding it guesses: Excel takes a file
/// with no byte-order mark for its legacy encoding, where "°C" is "Â°C".
///
/// Each row is forced onto the disk itself (`F_FULLFSYNC`) before the next, so that a recording
/// keeps everything up to the moment of a kernel panic or a power cut: written and left to
/// macOS, a row can wait some seconds in its cache, and those are the seconds a recording is
/// often for. That takes milliseconds, or seconds on a network share or an external disk that
/// has gone to sleep, so rows are written on a queue of their own and the window never waits.
/// Rows written to standard output (`--print-csv`) go straight to whatever reads it instead.
final class Recorder {
  let url: URL
  // What is written to, and how, belongs to the queue once the header is written.
  private let queue = DispatchQueue(label: "PowerGauge.Recorder")
  private let handle: FileHandle
  /// Whether each row is forced onto the disk, which a pipe or terminal has no use for.
  private let syncs: Bool
  private let gpuCount: Int
  /// The processor family whose CPU samples are recorded, which gives their columns.
  private let platform: Platform
  private let cpus: Int
  private let started: Date
  private let time = ISO8601DateFormatter()
  /// The first write that failed, after which nothing more is written.
  private var failure: Error?
  /// Called on the main thread when a write fails.
  ///
  /// Recording is over by then: the rows already written are kept, and no more are written.
  var onError: ((Error) -> Void)?

  /// The columns for each GPU's reading, in the order `row(cpu:gpu:at:)` fills them; a CPU
  /// sample's come from the platform (`Platform.recordingColumns`).
  private static let gpuColumns = [
    "utilization (%)",
    "power (W)",
    "temperature (C)",
    "core clock (MHz)",
    "memory clock (MHz)",
    "memory (GB)",
    "powered down",
  ]

  /// A CPU sample with what goes with it.
  struct CPUReadings {
    let sample: Sample
    let utilization: Double?
    let power: CPUPowerStatus?
    let limits: CPULimits
  }

  /// Creates the file, replacing one already there, and writes the header row.
  ///
  /// - Parameters:
  ///   - url: Where the file goes.
  ///   - gpus: The GPUs to have columns for.
  ///   - platform: The processor family whose CPU samples are recorded.
  ///   - cpus: How many per-CPU frequency columns to have, which are last.
  ///   - timeZone: The time zone the rows' times are written in.
  ///   - started: When recording started, which each row's elapsed seconds count from.
  /// - Throws: The error from creating or writing the file.
  convenience init(
    url: URL,
    gpus: [GPU],
    platform: Platform,
    cpus: Int = ThisMac.cpuCount,
    timeZone: TimeZone = .current,
    started: Date = Date()
  ) throws {
    guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
      throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
    }
    try self.init(
      url: url,
      handle: FileHandle(forWritingTo: url),
      syncs: true,
      gpus: gpus,
      platform: platform,
      cpus: cpus,
      timeZone: timeZone,
      started: started
    )
  }

  /// Writes the header row to standard output, where the rows will follow.
  ///
  /// - Parameters:
  ///   - gpus: The GPUs to have columns for.
  ///   - platform: The processor family whose CPU samples are recorded.
  /// - Throws: The error from writing the header.
  convenience init(standardOutputFor gpus: [GPU], platform: Platform) throws {
    try self.init(
      url: URL(fileURLWithPath: "/dev/stdout"),
      handle: .standardOutput,
      syncs: false,
      gpus: gpus,
      platform: platform,
      cpus: ThisMac.cpuCount,
      timeZone: .current,
      started: Date()
    )
  }

  private init(
    url: URL,
    handle: FileHandle,
    syncs: Bool,
    gpus: [GPU],
    platform: Platform,
    cpus: Int,
    timeZone: TimeZone,
    started: Date
  ) throws {
    self.url = url
    self.handle = handle
    self.syncs = syncs
    self.gpuCount = gpus.count
    self.platform = platform
    self.cpus = cpus
    self.started = started
    time.timeZone = timeZone
    var columns = ["Time", "Elapsed (s)"] + platform.recordingColumns
    for gpu in gpus { columns += Recorder.gpuColumns.map { "\(gpu.short) \($0)" } }
    columns += (0..<cpus).map { "CPU \($0) (MHz)" }
    try append(columns)
  }

  /// Adds a row, in the background: the CPU's readings, if there is a sample, and each GPU's, if
  /// they are fresh.
  ///
  /// - Parameters:
  ///   - cpu: The CPU's readings, or nil without a sample.
  ///   - gpu: Each GPU's readings, or nil if they are not fresh.
  ///   - date: When they were read.
  func write(cpu: CPUReadings?, gpu: [GPUReading]?, at date: Date = Date()) {
    queue.async { [self] in
      guard failure == nil else { return }
      do {
        try append(row(cpu: cpu, gpu: gpu, at: date))
      } catch {
        failure = error
        DispatchQueue.main.async { self.onError?(error) }
      }
    }
  }

  /// Closes the file once the rows already given are written, without waiting for that.
  func close() {
    queue.async { [self] in try? handle.close() }
  }

  /// Waits for the rows already given to be written, then closes the file, as when the app quits.
  ///
  /// Returns the first write that failed, if one did.
  @discardableResult
  func closeAndWait() -> Error? {
    queue.sync {
      try? handle.close()
      return failure
    }
  }

  private func row(cpu: CPUReadings?, gpu: [GPUReading]?, at date: Date) -> [String] {
    var cells = [
      time.string(from: date), CSVCell.number(date.timeIntervalSince(started), places: 1),
    ]
    if let cpu = cpu {
      cells += platform.recordingCells(cpu)
    } else {
      cells += Array(repeating: "", count: platform.recordingColumns.count)
    }
    for index in 0..<gpuCount {
      guard let reading = gpu.flatMap({ index < $0.count ? $0[index] : nil }) else {
        cells += Array(repeating: "", count: Recorder.gpuColumns.count)
        continue
      }
      cells += [
        CSVCell.number(reading.utilization, places: 1),
        CSVCell.number(reading.watts, places: 2),
        CSVCell.number(reading.tempC, places: 1),
        CSVCell.number(reading.coreMHz, places: 0),
        CSVCell.number(reading.memoryMHz, places: 0),
        CSVCell.number(reading.memoryGB, places: 3),
        CSVCell.flag(reading.poweredDown),
      ]
    }
    let perCPU = cpu?.sample.coreMHz ?? []
    cells += (0..<cpus).map { $0 < perCPU.count ? CSVCell.number(perCPU[$0], places: 0) : "" }
    return cells
  }

  /// Writes a line and, unless it goes to standard output, forces it onto the disk.
  ///
  /// A cell with a comma, quote or line break in it goes between quotes, its quotes doubled. Where
  /// the file system cannot force the disk's own cache to empty (`F_FULLFSYNC`), as on some network
  /// shares, the line is at least handed to the disk (fsync).
  private func append(_ cells: [String]) throws {
    let line =
      cells.map { cell in
        cell.contains { ",\"\n\r".contains($0) }
          ? "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : cell
      }.joined(separator: ",") + "\n"
    try handle.write(contentsOf: Data(line.utf8))
    guard syncs else { return }
    let descriptor = handle.fileDescriptor
    if fcntl(descriptor, F_FULLFSYNC) == -1, fsync(descriptor) == -1 {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}
