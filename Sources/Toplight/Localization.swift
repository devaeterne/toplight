import Foundation

/// English text is the key; other languages live in Resources/<language>.lproj/Localizable.strings.
/// A test checks that every key used here has a translation.
func L(_ key: String.LocalizationValue) -> String { String(localized: key) }

private let language = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")

/// "46%" or "%46", following the interface language rather than the region.
func percent(_ fraction: Double) -> String {
    fraction.formatted(.percent.precision(.fractionLength(0)).locale(language))
}
