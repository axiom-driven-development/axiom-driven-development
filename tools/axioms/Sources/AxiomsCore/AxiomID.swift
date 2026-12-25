/// `A2`, or `A2-1` for one inserted after it. Numbers are compared as numbers of any length.
struct AxiomID: Comparable, Hashable, Sendable {
    let text: String
    private let letters: String
    private let number: String
    private let suffix: String

    init?(_ text: String) {
        let bytes = Array(text.utf8)
        var position = 0
        func take(_ accept: (UInt8) -> Bool) -> String {
            let start = position
            while position < bytes.count, accept(bytes[position]) { position += 1 }
            return String(decoding: bytes[start..<position], as: UTF8.self)
        }
        func takeNumber() -> String? {
            let digits = take { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
            return digits.isEmpty || digits.hasPrefix("0") ? nil : digits
        }

        letters = take { (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains($0) }
        guard !letters.isEmpty, let number = takeNumber() else { return nil }
        self.number = number
        if position < bytes.count {
            guard bytes[position] == UInt8(ascii: "-") else { return nil }
            position += 1
            guard let suffix = takeNumber(), position == bytes.count else { return nil }
            self.suffix = suffix
        } else {
            suffix = ""
        }
        self.text = text
    }

    static func < (left: AxiomID, right: AxiomID) -> Bool {
        if left.letters != right.letters { return left.letters < right.letters }
        if left.number != right.number { return isLess(left.number, right.number) }
        return isLess(left.suffix, right.suffix)
    }

    /// Digits without a leading zero: the shorter number is the smaller one.
    private static func isLess(_ left: String, _ right: String) -> Bool {
        left.utf8.count == right.utf8.count ? left < right : left.utf8.count < right.utf8.count
    }
}
