import Foundation

/// Splits the powermetrics stream into plist documents as they complete.
struct PlistStream {
  private var buffer = Data()
  private let terminator = Data("</plist>".utf8)

  private static let separators: Set<UInt8> = [
    0,
    UInt8(ascii: "\n"),
    UInt8(ascii: "\r"),
    UInt8(ascii: " "),
  ]

  mutating func append(_ chunk: Data) -> [Data] {
    buffer.append(chunk)
    var documents: [Data] = []
    while let end = buffer.range(of: terminator) {
      var document = buffer.subdata(in: buffer.startIndex..<end.upperBound)
      buffer.removeSubrange(buffer.startIndex..<end.upperBound)
      // Documents are separated by NUL bytes and newlines.
      while let first = document.first, PlistStream.separators.contains(first) {
        document.removeFirst()
      }
      if !document.isEmpty { documents.append(document) }
    }
    return documents
  }
}
