import Foundation

struct RecognizedPrice: Identifiable {
    let id = UUID()
    var value: Decimal
}

enum PriceRecognition {
    private static let currencyCodes = Set(Currency.all.map(\.code))
    // Require price context. Bare integers could be product IDs, quantities or dates.
    // Do not guess digits from letters such as O, I, S or B.
    static func read(_ text: String, currency: Currency, includeUnmarked: Bool = false) -> [RecognizedPrice] {
        let text = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let excluded = #"(?i)(商品番号|品番|型番|電話|SKU|ISBN|product\s*(?:no|number|id)|item\s*(?:no|number|id)|model|order\s*(?:no|number|id)|phone)"#
        let symbols = currency.code == "JPY" ? [currency.symbol, "¥", "円"] : [currency.symbol]
        let markers = Array(Set(symbols + [currency.code])).filter { !$0.isEmpty }
            .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let number = #"([0-9][0-9.,]*[0-9]|[0-9])"#
        let patterns = [
            "(?i)(?<![\\p{L}\\p{N}])(?:" + markers + ")\\s*" + number + "(?![\\p{L}\\p{N}.,])",
            "(?i)(?<![\\p{L}\\p{N}.,])" + number + "\\s*(?:" + markers + ")(?![\\p{L}\\p{N}])",
            "(?i)(?:price|total|amount|価格|税込|合計)\\s*[:：]?\\s*" + number + "(?![\\p{L}\\p{N}.,])"
        ]
        let expressions = patterns.compactMap { try? NSRegularExpression(pattern: $0) }
        let precision = currency.fractionDigits
        var output: [RecognizedPrice] = []
        for line in text.components(separatedBy: .newlines) {
            guard line.range(of: excluded, options: .regularExpression) == nil else { continue }
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if includeUnmarked, let value = parseNumber(trimmed, fractionDigits: precision) {
                output.append(RecognizedPrice(value: value))
                continue
            }
            var matches: [(NSRange, Decimal)] = []
            var rejectedNumbers = Set<Int>()
            for regex in expressions {
                for match in regex.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    guard let fullRange = Range(match.range, in: line),
                          let range = Range(match.range(at: 1), in: line),
                          !rejectedNumbers.contains(match.range(at: 1).location),
                          let value = parseNumber(String(line[range]), fractionDigits: precision),
                          !matches.contains(where: { NSIntersectionRange($0.0, match.range).length > 0 }) else { continue }
                    let sign = line[..<fullRange.lowerBound].last(where: { !$0.isWhitespace })
                    // Refunds and discounts must never become positive purchase prices.
                    if sign == "-" || sign == "−" {
                        // A suffix match must not re-admit the number in e.g. "-$5 USD".
                        rejectedNumbers.insert(match.range(at: 1).location)
                        continue
                    }
                    // Reject contradictory labels on either side, but keep both
                    // amounts on a line like "$12 €13" independent.
                    let trailing = line[range.upperBound...].drop(while: { $0.isWhitespace })
                    if conflictingMarker(trailing, beforeNumber: false, currency: currency, symbols: symbols) { continue }
                    if range.lowerBound == fullRange.lowerBound {
                        let leading = line[..<range.lowerBound].reversed().drop(while: { $0.isWhitespace })
                        if conflictingMarker(leading, beforeNumber: true, currency: currency, symbols: symbols) { continue }
                    }
                    matches.append((match.range, value))
                }
            }
            output += matches.sorted { $0.0.location < $1.0.location }.map { RecognizedPrice(value: $0.1) }
        }
        return output
    }

    private static func conflictingMarker<C: Collection>(_ text: C, beforeNumber: Bool,
                                                         currency: Currency, symbols: [String]) -> Bool where C.Element == Character {
        guard let first = text.first else { return false }
        let length: Int
        if first.isLetter {
            // Match uppercase ISO codes, not words such as "all" and "try".
            let letters = text.prefix(4).prefix(while: { $0.isLetter })
            guard letters.count == 3 else { return false }
            let code = beforeNumber ? String(letters.reversed()) : String(letters)
            guard code != currency.code, currencyCodes.contains(code) else { return false }
            length = 3
        } else {
            guard "$€£¥₩₹".contains(first), !symbols.contains(where: { $0.contains(first) }) else { return false }
            length = 1
        }
        return text.dropFirst(length).first(where: { !$0.isWhitespace })?.isNumber != true
    }

    static func correcting(_ prices: [RecognizedPrice], id: UUID, text: String, locale: Locale = .current) -> [RecognizedPrice]? {
        guard let value = Amount.parse(text, locale: locale), let index = prices.firstIndex(where: { $0.id == id }) else { return nil }
        var next = prices
        next[index].value = value
        return next
    }

    static func parseNumber(_ text: String, fractionDigits: Int = 2) -> Decimal? {
        guard text.utf8.count <= 32 else { return nil }
        // For three-decimal currencies, prioritize the currency's minor units
        // over a thousands grouping when one separator precedes three digits.
        if fractionDigits == 3 {
            for (pattern, grouping, decimal) in [
                (#"^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)\.[0-9]{3}$"#, ",", "."),
                (#"^(?:[0-9]+|[0-9]{1,3}(?:\.[0-9]{3})+),[0-9]{3}$"#, ".", ",")
            ] where text.range(of: pattern, options: .regularExpression) != nil {
                let value = text.replacingOccurrences(of: grouping, with: "").replacingOccurrences(of: decimal, with: ".")
                return Amount.parse(value, locale: Locale(identifier: "en_US_POSIX"))
            }
        }
        let patterns = [
            (#"^[0-9]+(?:\.[0-9]{1,2})?$"#, ",", "."),
            (#"^[0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?$"#, ",", "."),
            (#"^[0-9]+,[0-9]{1,2}$"#, ".", ","),
            (#"^[0-9]{1,3}(?:\.[0-9]{3})+(?:,[0-9]{1,2})?$"#, ".", ",")
        ]
        for (pattern, grouping, decimal) in patterns where text.range(of: pattern, options: .regularExpression) != nil {
            let normalized = text.replacingOccurrences(of: grouping, with: "").replacingOccurrences(of: decimal, with: ".")
            return Amount.parse(normalized, locale: Locale(identifier: "en_US_POSIX"))
        }
        return nil
    }
}
