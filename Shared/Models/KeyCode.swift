import Foundation

/// Standard macOS virtual key codes matching Carbon HIToolbox (`Events.h`).
public enum MacKeyCode: UInt16, Codable, Sendable, CaseIterable {
    // Letters (ANSI layout physical positions)
    case a = 0x00
    case s = 0x01
    case d = 0x02
    case f = 0x03
    case h = 0x04
    case g = 0x05
    case z = 0x06
    case x = 0x07
    case c = 0x08
    case v = 0x09
    case b = 0x0B
    case q = 0x0C
    case w = 0x0D
    case e = 0x0E
    case r = 0x0F
    case y = 0x10
    case t = 0x11
    case o = 0x1F
    case u = 0x20
    case i = 0x22
    case p = 0x23
    case l = 0x25
    case j = 0x26
    case k = 0x28
    case n = 0x2D
    case m = 0x2E

    // Numbers & punctuation
    case num1 = 0x12
    case num2 = 0x13
    case num3 = 0x14
    case num4 = 0x15
    case num6 = 0x16
    case num5 = 0x17
    case equal = 0x18
    case num9 = 0x19
    case num7 = 0x1A
    case minus = 0x1B
    case num8 = 0x1C
    case num0 = 0x1D
    case rightBracket = 0x1E
    case leftBracket = 0x21
    case quote = 0x27
    case semicolon = 0x29
    case backslash = 0x2A
    case comma = 0x2B
    case slash = 0x2C
    case period = 0x2F
    case grave = 0x32
    case isoSection = 0x0A   // ISO extra key next to Left Shift (< > on Italian Mac keyboards)

    // Control & editing keys
    case returnKey = 0x24
    case tab = 0x30
    case space = 0x31
    case delete = 0x33       // Backspace
    case escape = 0x35
    case forwardDelete = 0x75

    // Modifiers
    case command = 0x37
    case shift = 0x38
    case capsLock = 0x39
    case option = 0x3A
    case control = 0x3B
    case rightCommand = 0x36
    case rightShift = 0x3C
    case rightOption = 0x3D
    case rightControl = 0x3E
    case function = 0x3F

    // Navigation
    case home = 0x73
    case pageUp = 0x74
    case end = 0x77
    case pageDown = 0x79
    case leftArrow = 0x7B
    case rightArrow = 0x7C
    case downArrow = 0x7D
    case upArrow = 0x7E

    // Function keys
    case f1 = 0x7A
    case f2 = 0x78
    case f3 = 0x63
    case f4 = 0x76
    case f5 = 0x60
    case f6 = 0x61
    case f7 = 0x62
    case f8 = 0x64
    case f9 = 0x65
    case f10 = 0x6D
    case f11 = 0x67
    case f12 = 0x6F

    public var isModifier: Bool {
        switch self {
        case .command, .rightCommand, .shift, .rightShift,
             .option, .rightOption, .control, .rightControl,
             .capsLock, .function:
            return true
        default:
            return false
        }
    }

    public var modifierFlag: ModifierFlags? {
        switch self {
        case .command, .rightCommand: return .command
        case .shift, .rightShift: return .shift
        case .option, .rightOption: return .option
        case .control, .rightControl: return .control
        case .function: return .function
        case .capsLock: return .capsLock
        default: return nil
        }
    }
}

/// Bitmask of keyboard modifier flags serialized over the wire.
public struct ModifierFlags: OptionSet, Codable, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let shift    = ModifierFlags(rawValue: 1 << 0)
    public static let control  = ModifierFlags(rawValue: 1 << 1)
    public static let option   = ModifierFlags(rawValue: 1 << 2)
    public static let command  = ModifierFlags(rawValue: 1 << 3)
    public static let function = ModifierFlags(rawValue: 1 << 4)
    public static let capsLock = ModifierFlags(rawValue: 1 << 5)

    public static let primaryModifiers: [ModifierFlags] = [.control, .option, .command, .shift]

    public var keyCode: MacKeyCode? {
        if self == .shift { return .shift }
        if self == .control { return .control }
        if self == .option { return .option }
        if self == .command { return .command }
        if self == .function { return .function }
        if self == .capsLock { return .capsLock }
        return nil
    }

    public var symbolsDescription: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        if contains(.function) { result += "fn" }
        return result
    }
}
