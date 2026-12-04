import Foundation

public struct VirtualKeySpec: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let shiftedLabel: String?
    public let keyCode: MacKeyCode
    public let extraModifiers: ModifierFlags
    public let widthWeight: CGFloat

    public init(
        id: String? = nil,
        label: String,
        shiftedLabel: String? = nil,
        keyCode: MacKeyCode,
        extraModifiers: ModifierFlags = [],
        widthWeight: CGFloat = 1.0
    ) {
        self.id = id ?? "\(label)-\(keyCode.rawValue)-\(extraModifiers.rawValue)"
        self.label = label
        self.shiftedLabel = shiftedLabel
        self.keyCode = keyCode
        self.extraModifiers = extraModifiers
        self.widthWeight = widthWeight
    }
}

public struct QuickShortcutSpec: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let keyCode: MacKeyCode
    public let modifiers: ModifierFlags

    public init(label: String, keyCode: MacKeyCode, modifiers: ModifierFlags) {
        self.id = label
        self.label = label
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public enum KeyboardLayoutCatalog {
    public static func numberRow(for layout: KeyboardLayoutOption) -> [VirtualKeySpec] {
        switch layout {
        case .italian:
            return [
                .init(label: "1", shiftedLabel: "!", keyCode: .num1),
                .init(label: "2", shiftedLabel: "\"", keyCode: .num2),
                .init(label: "3", shiftedLabel: "£", keyCode: .num3),
                .init(label: "4", shiftedLabel: "$", keyCode: .num4),
                .init(label: "5", shiftedLabel: "%", keyCode: .num5),
                .init(label: "6", shiftedLabel: "&", keyCode: .num6),
                .init(label: "7", shiftedLabel: "/", keyCode: .num7),
                .init(label: "8", shiftedLabel: "(", keyCode: .num8),
                .init(label: "9", shiftedLabel: ")", keyCode: .num9),
                .init(label: "0", shiftedLabel: "=", keyCode: .num0),
                .init(label: "'", shiftedLabel: "?", keyCode: .minus),
                .init(label: "ì", shiftedLabel: "^", keyCode: .equal)
            ]
        case .qwerty, .azerty, .qwertz:
            return numberRow
        }
    }

    public static let numberRow: [VirtualKeySpec] = [
        .init(label: "1", shiftedLabel: "!", keyCode: .num1),
        .init(label: "2", shiftedLabel: "@", keyCode: .num2),
        .init(label: "3", shiftedLabel: "#", keyCode: .num3),
        .init(label: "4", shiftedLabel: "$", keyCode: .num4),
        .init(label: "5", shiftedLabel: "%", keyCode: .num5),
        .init(label: "6", shiftedLabel: "^", keyCode: .num6),
        .init(label: "7", shiftedLabel: "&", keyCode: .num7),
        .init(label: "8", shiftedLabel: "*", keyCode: .num8),
        .init(label: "9", shiftedLabel: "(", keyCode: .num9),
        .init(label: "0", shiftedLabel: ")", keyCode: .num0)
    ]

    public static func letterRows(for layout: KeyboardLayoutOption) -> [[VirtualKeySpec]] {
        switch layout {
        case .qwerty:
            return [
                [
                    .init(label: "q", shiftedLabel: "Q", keyCode: .q),
                    .init(label: "w", shiftedLabel: "W", keyCode: .w),
                    .init(label: "e", shiftedLabel: "E", keyCode: .e),
                    .init(label: "r", shiftedLabel: "R", keyCode: .r),
                    .init(label: "t", shiftedLabel: "T", keyCode: .t),
                    .init(label: "y", shiftedLabel: "Y", keyCode: .y),
                    .init(label: "u", shiftedLabel: "U", keyCode: .u),
                    .init(label: "i", shiftedLabel: "I", keyCode: .i),
                    .init(label: "o", shiftedLabel: "O", keyCode: .o),
                    .init(label: "p", shiftedLabel: "P", keyCode: .p)
                ],
                [
                    .init(label: "a", shiftedLabel: "A", keyCode: .a),
                    .init(label: "s", shiftedLabel: "S", keyCode: .s),
                    .init(label: "d", shiftedLabel: "D", keyCode: .d),
                    .init(label: "f", shiftedLabel: "F", keyCode: .f),
                    .init(label: "g", shiftedLabel: "G", keyCode: .g),
                    .init(label: "h", shiftedLabel: "H", keyCode: .h),
                    .init(label: "j", shiftedLabel: "J", keyCode: .j),
                    .init(label: "k", shiftedLabel: "K", keyCode: .k),
                    .init(label: "l", shiftedLabel: "L", keyCode: .l)
                ],
                [
                    .init(label: "z", shiftedLabel: "Z", keyCode: .z),
                    .init(label: "x", shiftedLabel: "X", keyCode: .x),
                    .init(label: "c", shiftedLabel: "C", keyCode: .c),
                    .init(label: "v", shiftedLabel: "V", keyCode: .v),
                    .init(label: "b", shiftedLabel: "B", keyCode: .b),
                    .init(label: "n", shiftedLabel: "N", keyCode: .n),
                    .init(label: "m", shiftedLabel: "M", keyCode: .m)
                ]
            ]

        case .italian:
            return [
                [
                    .init(label: "q", shiftedLabel: "Q", keyCode: .q),
                    .init(label: "w", shiftedLabel: "W", keyCode: .w),
                    .init(label: "e", shiftedLabel: "E", keyCode: .e),
                    .init(label: "r", shiftedLabel: "R", keyCode: .r),
                    .init(label: "t", shiftedLabel: "T", keyCode: .t),
                    .init(label: "y", shiftedLabel: "Y", keyCode: .y),
                    .init(label: "u", shiftedLabel: "U", keyCode: .u),
                    .init(label: "i", shiftedLabel: "I", keyCode: .i),
                    .init(label: "o", shiftedLabel: "O", keyCode: .o),
                    .init(label: "p", shiftedLabel: "P", keyCode: .p),
                    .init(label: "è", shiftedLabel: "é", keyCode: .leftBracket)
                ],
                [
                    .init(label: "a", shiftedLabel: "A", keyCode: .a),
                    .init(label: "s", shiftedLabel: "S", keyCode: .s),
                    .init(label: "d", shiftedLabel: "D", keyCode: .d),
                    .init(label: "f", shiftedLabel: "F", keyCode: .f),
                    .init(label: "g", shiftedLabel: "G", keyCode: .g),
                    .init(label: "h", shiftedLabel: "H", keyCode: .h),
                    .init(label: "j", shiftedLabel: "J", keyCode: .j),
                    .init(label: "k", shiftedLabel: "K", keyCode: .k),
                    .init(label: "l", shiftedLabel: "L", keyCode: .l),
                    .init(label: "ò", shiftedLabel: "ç", keyCode: .semicolon),
                    .init(label: "à", shiftedLabel: "°", keyCode: .quote)
                ],
                [
                    .init(label: "z", shiftedLabel: "Z", keyCode: .z),
                    .init(label: "x", shiftedLabel: "X", keyCode: .x),
                    .init(label: "c", shiftedLabel: "C", keyCode: .c),
                    .init(label: "v", shiftedLabel: "V", keyCode: .v),
                    .init(label: "b", shiftedLabel: "B", keyCode: .b),
                    .init(label: "n", shiftedLabel: "N", keyCode: .n),
                    .init(label: "m", shiftedLabel: "M", keyCode: .m),
                    .init(label: "ù", shiftedLabel: "§", keyCode: .backslash)
                ]
            ]

        case .qwertz:
            return [
                [
                    .init(label: "q", shiftedLabel: "Q", keyCode: .q),
                    .init(label: "w", shiftedLabel: "W", keyCode: .w),
                    .init(label: "e", shiftedLabel: "E", keyCode: .e),
                    .init(label: "r", shiftedLabel: "R", keyCode: .r),
                    .init(label: "t", shiftedLabel: "T", keyCode: .t),
                    .init(label: "z", shiftedLabel: "Z", keyCode: .y),
                    .init(label: "u", shiftedLabel: "U", keyCode: .u),
                    .init(label: "i", shiftedLabel: "I", keyCode: .i),
                    .init(label: "o", shiftedLabel: "O", keyCode: .o),
                    .init(label: "p", shiftedLabel: "P", keyCode: .p)
                ],
                [
                    .init(label: "a", shiftedLabel: "A", keyCode: .a),
                    .init(label: "s", shiftedLabel: "S", keyCode: .s),
                    .init(label: "d", shiftedLabel: "D", keyCode: .d),
                    .init(label: "f", shiftedLabel: "F", keyCode: .f),
                    .init(label: "g", shiftedLabel: "G", keyCode: .g),
                    .init(label: "h", shiftedLabel: "H", keyCode: .h),
                    .init(label: "j", shiftedLabel: "J", keyCode: .j),
                    .init(label: "k", shiftedLabel: "K", keyCode: .k),
                    .init(label: "l", shiftedLabel: "L", keyCode: .l)
                ],
                [
                    .init(label: "y", shiftedLabel: "Y", keyCode: .z),
                    .init(label: "x", shiftedLabel: "X", keyCode: .x),
                    .init(label: "c", shiftedLabel: "C", keyCode: .c),
                    .init(label: "v", shiftedLabel: "V", keyCode: .v),
                    .init(label: "b", shiftedLabel: "B", keyCode: .b),
                    .init(label: "n", shiftedLabel: "N", keyCode: .n),
                    .init(label: "m", shiftedLabel: "M", keyCode: .m)
                ]
            ]

        case .azerty:
            return [
                [
                    .init(label: "a", shiftedLabel: "A", keyCode: .q),
                    .init(label: "z", shiftedLabel: "Z", keyCode: .w),
                    .init(label: "e", shiftedLabel: "E", keyCode: .e),
                    .init(label: "r", shiftedLabel: "R", keyCode: .r),
                    .init(label: "t", shiftedLabel: "T", keyCode: .t),
                    .init(label: "y", shiftedLabel: "Y", keyCode: .y),
                    .init(label: "u", shiftedLabel: "U", keyCode: .u),
                    .init(label: "i", shiftedLabel: "I", keyCode: .i),
                    .init(label: "o", shiftedLabel: "O", keyCode: .o),
                    .init(label: "p", shiftedLabel: "P", keyCode: .p)
                ],
                [
                    .init(label: "q", shiftedLabel: "Q", keyCode: .a),
                    .init(label: "s", shiftedLabel: "S", keyCode: .s),
                    .init(label: "d", shiftedLabel: "D", keyCode: .d),
                    .init(label: "f", shiftedLabel: "F", keyCode: .f),
                    .init(label: "g", shiftedLabel: "G", keyCode: .g),
                    .init(label: "h", shiftedLabel: "H", keyCode: .h),
                    .init(label: "j", shiftedLabel: "J", keyCode: .j),
                    .init(label: "k", shiftedLabel: "K", keyCode: .k),
                    .init(label: "l", shiftedLabel: "L", keyCode: .l),
                    .init(label: "m", shiftedLabel: "M", keyCode: .semicolon)
                ],
                [
                    .init(label: "w", shiftedLabel: "W", keyCode: .z),
                    .init(label: "x", shiftedLabel: "X", keyCode: .x),
                    .init(label: "c", shiftedLabel: "C", keyCode: .c),
                    .init(label: "v", shiftedLabel: "V", keyCode: .v),
                    .init(label: "b", shiftedLabel: "B", keyCode: .b),
                    .init(label: "n", shiftedLabel: "N", keyCode: .n)
                ]
            ]
        }
    }

    public static func symbolRows(for layout: KeyboardLayoutOption) -> [[VirtualKeySpec]] {
        switch layout {
        case .italian:
            return [
                [
                    .init(label: "'", keyCode: .minus),
                    .init(label: "?", keyCode: .minus, extraModifiers: .shift),
                    .init(label: "+", keyCode: .rightBracket),
                    .init(label: "*", keyCode: .rightBracket, extraModifiers: .shift),
                    .init(label: "-", keyCode: .slash),
                    .init(label: "_", keyCode: .slash, extraModifiers: .shift),
                    .init(label: ",", keyCode: .comma),
                    .init(label: ";", keyCode: .comma, extraModifiers: .shift),
                    .init(label: ".", keyCode: .period),
                    .init(label: ":", keyCode: .period, extraModifiers: .shift)
                ],
                [
                    .init(label: "!", keyCode: .num1, extraModifiers: .shift),
                    .init(label: "\"", keyCode: .num2, extraModifiers: .shift),
                    .init(label: "£", keyCode: .num3, extraModifiers: .shift),
                    .init(label: "$", keyCode: .num4, extraModifiers: .shift),
                    .init(label: "%", keyCode: .num5, extraModifiers: .shift),
                    .init(label: "&", keyCode: .num6, extraModifiers: .shift),
                    .init(label: "/", keyCode: .num7, extraModifiers: .shift),
                    .init(label: "(", keyCode: .num8, extraModifiers: .shift),
                    .init(label: ")", keyCode: .num9, extraModifiers: .shift),
                    .init(label: "=", keyCode: .num0, extraModifiers: .shift)
                ],
                [
                    .init(label: "@", keyCode: .semicolon, extraModifiers: .option),
                    .init(label: "#", keyCode: .quote, extraModifiers: .option),
                    .init(label: "[", keyCode: .leftBracket, extraModifiers: .option),
                    .init(label: "]", keyCode: .rightBracket, extraModifiers: .option),
                    .init(label: "{", keyCode: .leftBracket, extraModifiers: [.option, .shift]),
                    .init(label: "}", keyCode: .rightBracket, extraModifiers: [.option, .shift]),
                    .init(label: "<", keyCode: .isoSection),
                    .init(label: ">", keyCode: .isoSection, extraModifiers: .shift),
                    .init(label: "\\", keyCode: .grave),
                    .init(label: "|", keyCode: .grave, extraModifiers: .shift)
                ]
            ]
        case .qwerty, .azerty, .qwertz:
            return symbolRows
        }
    }

    public static let symbolRows: [[VirtualKeySpec]] = [
        [
            .init(label: "-", keyCode: .minus),
            .init(label: "=", keyCode: .equal),
            .init(label: "[", keyCode: .leftBracket),
            .init(label: "]", keyCode: .rightBracket),
            .init(label: "\\", keyCode: .backslash),
            .init(label: ";", keyCode: .semicolon),
            .init(label: "'", keyCode: .quote),
            .init(label: ",", keyCode: .comma),
            .init(label: ".", keyCode: .period),
            .init(label: "/", keyCode: .slash)
        ],
        [
            .init(label: "!", keyCode: .num1, extraModifiers: .shift),
            .init(label: "@", keyCode: .num2, extraModifiers: .shift),
            .init(label: "#", keyCode: .num3, extraModifiers: .shift),
            .init(label: "$", keyCode: .num4, extraModifiers: .shift),
            .init(label: "%", keyCode: .num5, extraModifiers: .shift),
            .init(label: "^", keyCode: .num6, extraModifiers: .shift),
            .init(label: "&", keyCode: .num7, extraModifiers: .shift),
            .init(label: "*", keyCode: .num8, extraModifiers: .shift),
            .init(label: "(", keyCode: .num9, extraModifiers: .shift),
            .init(label: ")", keyCode: .num0, extraModifiers: .shift)
        ],
        [
            .init(label: "`", keyCode: .grave),
            .init(label: "~", keyCode: .grave, extraModifiers: .shift),
            .init(label: "_", keyCode: .minus, extraModifiers: .shift),
            .init(label: "+", keyCode: .equal, extraModifiers: .shift),
            .init(label: "{", keyCode: .leftBracket, extraModifiers: .shift),
            .init(label: "}", keyCode: .rightBracket, extraModifiers: .shift),
            .init(label: ":", keyCode: .semicolon, extraModifiers: .shift),
            .init(label: "\"", keyCode: .quote, extraModifiers: .shift),
            .init(label: "?", keyCode: .slash, extraModifiers: .shift)
        ]
    ]

    public static let functionKeys: [VirtualKeySpec] = [
        .init(label: "Esc", keyCode: .escape),
        .init(label: "F1", keyCode: .f1),
        .init(label: "F2", keyCode: .f2),
        .init(label: "F3", keyCode: .f3),
        .init(label: "F4", keyCode: .f4),
        .init(label: "F5", keyCode: .f5),
        .init(label: "F6", keyCode: .f6),
        .init(label: "F7", keyCode: .f7),
        .init(label: "F8", keyCode: .f8),
        .init(label: "F9", keyCode: .f9),
        .init(label: "F10", keyCode: .f10),
        .init(label: "F11", keyCode: .f11),
        .init(label: "F12", keyCode: .f12)
    ]

    public static let navigationKeys: [VirtualKeySpec] = [
        .init(label: "Esc", keyCode: .escape),
        .init(label: "Tab", keyCode: .tab),
        .init(label: "Home", keyCode: .home),
        .init(label: "End", keyCode: .end),
        .init(label: "PgUp", keyCode: .pageUp),
        .init(label: "PgDn", keyCode: .pageDown),
        .init(label: "Fwd⌫", keyCode: .forwardDelete)
    ]

    public static let quickShortcuts: [QuickShortcutSpec] = [
        .init(label: "Esc", keyCode: .escape, modifiers: []),
        .init(label: "Tab", keyCode: .tab, modifiers: []),
        .init(label: "⌘Space", keyCode: .space, modifiers: [.command]),
        .init(label: "⌘Tab", keyCode: .tab, modifiers: [.command]),
        .init(label: "⌘C", keyCode: .c, modifiers: [.command]),
        .init(label: "⌘V", keyCode: .v, modifiers: [.command]),
        .init(label: "⌘X", keyCode: .x, modifiers: [.command]),
        .init(label: "⌘Z", keyCode: .z, modifiers: [.command]),
        .init(label: "⌘A", keyCode: .a, modifiers: [.command]),
        .init(label: "⌃C", keyCode: .c, modifiers: [.control]),
        .init(label: "⌥⌘Esc", keyCode: .escape, modifiers: [.option, .command])
    ]
}
