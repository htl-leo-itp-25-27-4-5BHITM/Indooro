import Foundation

/// Totale Umwandlungen `Double` -> Ganzzahl (fix-layout-decoding-number-overflow D1).
///
/// `Int(Double)` und `Int64(Double)` brechen den Prozess ab, wenn der Wert ausserhalb des Bereichs liegt oder
/// nicht endlich ist. Diese Funktionen liefern stattdessen `nil` bzw. einen gesaettigten Wert und sind fuer jede
/// Eingabe definiert. Daten aus einem Decoder werden nur ueber sie in Ganzzahlen gewandelt.
public enum NumericConversion {
    /// `nil`, wenn `value` NaN oder unendlich ist oder der abgeschnittene Wert ausserhalb von `Int` liegt.
    public static func int(truncating value: Double) -> Int? {
        Int(exactly: value.rounded(.towardZero))
    }

    /// Wie `int(truncating:)`, aber auf die naechste ganze Zahl gerundet.
    public static func int(rounding value: Double) -> Int? {
        Int(exactly: value.rounded())
    }

    /// `nil`, wenn `value` NaN oder unendlich ist oder der abgeschnittene Wert ausserhalb von `Int64` liegt.
    public static func int64(truncating value: Double) -> Int64? {
        Int64(exactly: value.rounded(.towardZero))
    }

    /// Saettigend: NaN ergibt 0, +unendlich und zu grosse Werte `Int.max`, -unendlich und zu kleine `Int.min`.
    public static func clampedInt(_ value: Double) -> Int {
        if value.isNaN { return 0 }
        return int(truncating: value) ?? (value > 0 ? Int.max : Int.min)
    }

    /// Rasterseite aus einem `Double`: NaN ergibt 0, sonst abgeschnitten und auf `0...GridSize.maxGridDimension`
    /// begrenzt (EP-113). Fuer jede Eingabe definiert; dieselbe Grenze wie beim Dekodieren von `GridSize`.
    public static func gridDimension(_ value: Double) -> Int {
        min(max(clampedInt(value), 0), Int(GridSize.maxGridDimension))
    }
}
