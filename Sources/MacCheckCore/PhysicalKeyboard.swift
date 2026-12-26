import Foundation

/// Approximate physical positions on compact Mac keyboards. Labels are a reference,
/// independent of the user's input source. Key codes follow HIToolbox Events.h.
public struct KeyPosition: Identifiable, Sendable {
    public let id: UInt16
    public let name: String
    public let units: CGFloat

    fileprivate init(_ code: UInt16, _ name: String, _ units: CGFloat = 1) {
        self.id = code
        self.name = name
        self.units = units
    }
}

public enum PhysicalKeyboardLayout: String, CaseIterable, Sendable {
    case ansi = "ANSI", iso = "ISO", jis = "JIS"

    public var rows: [[KeyPosition]] {
        switch self {
        case .ansi:
            return [Self.functions, Self.numberRow, Self.top, Self.home, Self.bottom, Self.modifiers]
        case .iso:
            return [Self.functions, Self.numberRow, Self.isoTop, Self.isoHome, Self.isoBottom, Self.modifiers]
        case .jis:
            return [Self.functions, Self.jisNumbers, Self.jisTop, Self.jisHome, Self.jisBottom, Self.jisModifiers]
        }
    }

    private typealias Key = KeyPosition

    private static let functions: [Key] = [
        .init(53, "esc", 1.3), .init(122, "F1"), .init(120, "F2"), .init(99, "F3"), .init(118, "F4"),
        .init(96, "F5"), .init(97, "F6"), .init(98, "F7"), .init(100, "F8"), .init(101, "F9"),
        .init(109, "F10"), .init(103, "F11"), .init(111, "F12")
    ]

    private static let digits: [Key] = [
        .init(18, "1"), .init(19, "2"), .init(20, "3"), .init(21, "4"), .init(23, "5"),
        .init(22, "6"), .init(26, "7"), .init(28, "8"), .init(25, "9"), .init(29, "0"), .init(27, "−")
    ]
    private static let numberRow: [Key] = [.init(50, "~")] + digits + [.init(24, "="), .init(51, "delete", 1.7)]
    private static let jisNumbers: [Key] = digits + [.init(24, "^"), .init(93, "¥"), .init(51, "delete", 1.7)]

    private static let qwerty: [Key] = [
        .init(48, "tab", 1.45), .init(12, "Q"), .init(13, "W"), .init(14, "E"), .init(15, "R"),
        .init(17, "T"), .init(16, "Y"), .init(32, "U"), .init(34, "I"), .init(31, "O"), .init(35, "P")
    ]
    private static let isoTop: [Key] = qwerty + [.init(33, "["), .init(30, "]")]
    private static let top: [Key] = isoTop + [.init(42, "\\", 1.25)]
    private static let jisTop: [Key] = qwerty + [.init(33, "@"), .init(30, "[")]

    private static let asdf: [Key] = [
        .init(0, "A"), .init(1, "S"), .init(2, "D"), .init(3, "F"), .init(5, "G"),
        .init(4, "H"), .init(38, "J"), .init(40, "K"), .init(37, "L"), .init(41, ";")
    ]
    private static let home: [Key] = [.init(57, "caps", 1.85)] + asdf + [.init(39, "'"), .init(36, "return", 1.85)]
    private static let isoHome: [Key] = [.init(57, "caps", 1.6)] + asdf + [
        .init(39, "'"), .init(42, "#"), .init(36, "return", 1.5)
    ]
    private static let jisHome: [Key] = [.init(59, "⌃", 1.6)] + asdf + [
        .init(39, ":"), .init(42, "]"), .init(36, "return", 1.5)
    ]

    private static let zxcv: [Key] = [
        .init(6, "Z"), .init(7, "X"), .init(8, "C"), .init(9, "V"), .init(11, "B"),
        .init(45, "N"), .init(46, "M"), .init(43, ","), .init(47, "."), .init(44, "/")
    ]
    private static let bottom: [Key] = [.init(56, "shift", 2.35)] + zxcv + [.init(60, "shift", 2.35)]
    private static let isoBottom: [Key] = [.init(56, "shift", 1.35), .init(10, "§")] + zxcv + [.init(60, "shift", 2.35)]
    private static let jisBottom: [Key] = [.init(56, "shift", 2)] + zxcv + [.init(94, "_"), .init(60, "shift", 1.7)]

    private static let arrows: [Key] = [.init(123, "←"), .init(126, "↑"), .init(125, "↓"), .init(124, "→")]
    private static let modifiers: [Key] = [
        .init(63, "fn"), .init(59, "⌃"), .init(58, "⌥"), .init(55, "⌘", 1.25), .init(49, "space", 5.2),
        .init(54, "⌘", 1.25), .init(61, "⌥")
    ] + arrows
    private static let jisModifiers: [Key] = [
        .init(63, "fn"), .init(57, "caps"), .init(58, "⌥"), .init(55, "⌘"), .init(102, "英数"),
        .init(49, "space", 3.2), .init(104, "かな"), .init(54, "⌘"), .init(61, "⌥")
    ] + arrows
}
