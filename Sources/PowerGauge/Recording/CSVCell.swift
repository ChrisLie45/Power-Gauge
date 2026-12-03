import Foundation

/// How a recording writes a reading in a cell.
///
/// A reading with no value leaves its cell empty, and numbers have a full stop for their decimal
/// point whatever the language.
enum CSVCell {
  /// Returns a number with this many decimal places, or an empty cell for no value.
  static func number(_ value: Double?, places: Int) -> String {
    value.map { String(format: "%.\(places)f", $0) } ?? ""
  }

  /// Returns a whole number, or an empty cell for no value.
  static func whole(_ value: Int?) -> String { value.map(String.init) ?? "" }

  /// Returns 1 for on and 0 for off.
  static func flag(_ on: Bool) -> String { on ? "1" : "0" }
}
