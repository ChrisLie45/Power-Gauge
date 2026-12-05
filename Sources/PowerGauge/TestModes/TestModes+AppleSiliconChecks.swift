// The reading checks for samples from a Mac with Apple Silicon, which `--parse` and `--csv-check`
// run with `--platform apple-silicon`.

import Foundation

extension TestModes {
  /// Whether a reading check is for samples from a Mac with Apple Silicon rather than an Intel one.
  static var checksAppleSilicon: Bool {
    CommandLine.value(after: PlatformChoice.flag) == "apple-silicon"
  }

  /// Prints what each document in a file of powermetrics plist documents from a Mac with Apple
  /// Silicon reads as.
  ///
  /// - Parameter documents: The documents, as the stream split them.
  static func appleSiliconParseMode(_ documents: [Data]) -> Never {
    func mhz(_ value: Double?) -> String { value.map { String(format: "%.0f", $0) } ?? "none" }
    func watts(_ value: Double?) -> String { value.map { String(format: "%.3f", $0) } ?? "none" }
    print("documents:", documents.count)
    for document in documents {
      guard let sample = AppleSiliconPowermetrics.parse(document) else {
        print("unparseable document")
        continue
      }
      let chip = sample.appleSilicon
      print("system MHz:", mhz(sample.systemMHz))
      print(
        "per-CPU MHz (\(sample.coreMHz.count)):",
        sample.coreMHz.map { mhz($0) }.joined(separator: " ")
      )
      print("requested MHz:", chip.requestedMHz.map { mhz($0) }.joined(separator: " "))
      for cluster in chip.clusters {
        print(
          "cluster \(cluster.name): \(mhz(cluster.mhz)) MHz, active",
          cluster.active.map { String(format: "%.3f", $0) } ?? "none",
          "CPUs",
          cluster.cpus.map(String.init).joined(separator: " ")
        )
      }
      print(
        "watts combined/cpu/gpu/ane:",
        watts(chip.combinedWatts),
        watts(chip.cpuWatts),
        watts(chip.gpuWatts),
        watts(chip.aneWatts)
      )
      print(
        "GPU MHz:",
        mhz(chip.gpuMHz),
        "active:",
        chip.gpuActive.map { String(format: "%.3f", $0) } ?? "none"
      )
      print("thermal pressure:", chip.thermalPressure ?? "none")
      print("read as:", AppleSiliconPlatform().limits(of: sample, macOS: nil).summary)
    }
    exit(0)
  }

  /// Prints the SMC temperature keys of each chip named, as `machdep.cpu.brand_string` names it, or
  /// that the chip isn't in the table.
  ///
  /// - Parameter brands: The chips' names, such as "Apple M1 Max".
  static func chipKeysMode(_ brands: [String]) -> Never {
    for brand in brands {
      guard let keys = AppleSiliconSensors.keys(brand: brand) else {
        print("\(brand): not in the table")
        continue
      }
      print(
        "\(brand): CPU \(keys.cpu.joined(separator: " ")); GPU \(keys.gpu.joined(separator: " "))"
      )
    }
    exit(0)
  }

  /// Records the samples from a Mac with Apple Silicon to a CSV file as the app would, with no GPUs
  /// of the app's own beside them, and prints the file.
  ///
  /// The times are made up, as in `csvCheckMode`, so that the output is the same on any Mac.
  ///
  /// - Parameter samples: The samples, as parsed.
  static func appleSiliconCSVCheckMode(_ samples: [Sample]) -> Never {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let out = FileManager.default.temporaryDirectory.appendingPathComponent(
      "powergauge-csv-check-\(getpid()).csv"
    )
    defer { try? FileManager.default.removeItem(at: out) }
    let platform = AppleSiliconPlatform()
    do {
      let recorder = try Recorder(
        url: out,
        gpus: [],
        platform: platform,
        cpus: 10,
        timeZone: TimeZone(identifier: "UTC")!,
        started: start
      )
      for (index, parsed) in samples.enumerated() {
        var sample = parsed
        sample.memory = (18.25, 2.5, index == 0 ? nil : 0.75)
        // The SMC's readings, which a sample gets on the Mac it is read on, made up; the first
        // sample has none, as on a chip the app has no keys for and a Mac with no fans.
        if index > 0 {
          sample.appleSilicon.cpuTempC = 57.5 + Double(index)
          sample.appleSilicon.fanRPM = index == 1 ? 0 : 2400
        }
        let cpu = Recorder.CPUReadings(
          sample: sample,
          utilization: index == 0 ? nil : 42.5,
          power: index == 0 ? nil : CPUPowerStatus(lowPowerMode: index == 2),
          limits: platform.limits(of: sample, macOS: nil)
        )
        recorder.write(cpu: cpu, gpu: nil, at: start.addingTimeInterval(Double(index) + 1))
      }
      if let failure = recorder.closeAndWait() { throw failure }
      print(try String(contentsOf: out, encoding: .utf8), terminator: "")
    } catch {
      print("error:", error)
      exit(1)
    }
    exit(0)
  }
}
