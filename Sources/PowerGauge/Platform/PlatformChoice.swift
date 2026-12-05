// Choosing the platform the app runs with: the one place in the code that every family shares
// that names each family.

import Foundation

/// The choice of the platform the app runs with, from this Mac or the command line.
enum PlatformChoice {
  /// The option that names the platform for samples read from `--stream`.
  static let flag = "--platform"

  /// The names `--platform` takes, and the platform each stands for.
  static let named: [(name: String, make: () -> Platform)] = [
    ("intel", { IntelPlatform() }),
    ("apple-silicon", { AppleSiliconPlatform() }),
  ]

  /// Returns this Mac's platform.
  ///
  /// A Mac has Apple Silicon wherever `hw.optional.arm64` reads 1. It reads 1 under Rosetta too,
  /// where powermetrics is still Apple Silicon's, so the platform follows the Mac and not the
  /// slice of the app that runs.
  static func thisMac() -> Platform {
    Sysctl.int("hw.optional.arm64") == 1 ? AppleSiliconPlatform() : IntelPlatform()
  }

  /// Returns the platform the app runs with: the one `--platform` names, or this Mac's.
  ///
  /// `--platform` goes with `--stream` only, since powermetrics run live gives this Mac's samples.
  /// A name it doesn't know, or the option without `--stream`, ends the app with an error.
  static func fromCommandLine() -> Platform {
    guard CommandLine.arguments.contains(flag) else { return thisMac() }
    let names = named.map { $0.name }.joined(separator: " or ")
    guard CommandLine.value(after: "--stream") != nil else {
      fail("\(flag) goes with --stream only")
    }
    guard let name = CommandLine.value(after: flag),
      let platform = named.first(where: { $0.name == name })
    else { fail("\(flag) takes \(names)") }
    return platform.make()
  }

  private static func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data("Power Gauge: \(text)\n".utf8))
    exit(2)
  }
}
