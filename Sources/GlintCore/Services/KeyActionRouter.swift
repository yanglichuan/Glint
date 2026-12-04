import Foundation

/// Normalized keyboard modifiers (explicitly ignoring macOS .numericPad and .function flags).
public struct KeyModifiers: OptionSet, Sendable, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let shift   = KeyModifiers(rawValue: 1 << 1)
    public static let option  = KeyModifiers(rawValue: 1 << 2)
    public static let control = KeyModifiers(rawValue: 1 << 3)
}

/// Pure semantic actions produced by keyboard shortcuts, independent of AppKit/SwiftUI.
public enum KeyAction: Equatable, Sendable {
    case previousItem
    case nextItem
    case gridRowUp
    case gridRowDown
    case scrollUp
    case scrollDown
    case firstItem
    case lastItem
    case jumpBackward
    case jumpForward
    case openSelectedFromGrid
    case smartEscape
    case toggleGrid
    case focusSearch
    case toggleInspector
    case toggleFilmstrip
    case toggleColorLoupe
    case toggleAlwaysOnTop
    case toggleSlideshow
    case toggleShortcutsHelp
    case cycleTheme
    case toggleFullscreen
    case filter(MediaFilterKind)
    case fitWindow
    case fitWidth
    case actualSize
    case zoom200
    case zoomIn
    case zoomOut
    case rotateCW
    case rotateCCW
    case flipHorizontal
    case flipVertical
    case togglePlayPause
    case stepFrameBack
    case stepFrameForward
    case seekBack
    case seekForward
    case toggleMute
    case copyPrimary
    case copyPath
    case copyFilename
    case revealInFinder
    case moveToTrash
}

/// Context needed to disambiguate context-sensitive keys (Space, Up/Down, Enter).
public struct KeyRoutingContext: Equatable, Sendable {
    public let isGridMode: Bool
    public let isPlayableMedia: Bool
    public let isScrollableImage: Bool

    public init(isGridMode: Bool, isPlayableMedia: Bool, isScrollableImage: Bool) {
        self.isGridMode = isGridMode
        self.isPlayableMedia = isPlayableMedia
        self.isScrollableImage = isScrollableImage
    }
}

/// Deterministic, unit-tested keyboard shortcut router for macOS keyCodes & characters.
public enum KeyActionRouter {
    // Hardware macOS virtual key codes
    public static let keyLeftArrow: UInt16 = 123
    public static let keyRightArrow: UInt16 = 124
    public static let keyDownArrow: UInt16 = 125
    public static let keyUpArrow: UInt16 = 126
    public static let keyReturn: UInt16 = 36
    public static let keyEnter: UInt16 = 76
    public static let keySpace: UInt16 = 49
    public static let keyDelete: UInt16 = 51
    public static let keyEscape: UInt16 = 53
    public static let keyHome: UInt16 = 115
    public static let keyPageUp: UInt16 = 116
    public static let keyEnd: UInt16 = 119
    public static let keyPageDown: UInt16 = 121

    public static func route(
        keyCode: UInt16,
        charactersIgnoringModifiers: String,
        rawCharacters: String,
        modifiers: KeyModifiers,
        context: KeyRoutingContext
    ) -> KeyAction? {
        let lower = charactersIgnoringModifiers.lowercased()

        if modifiers == .command {
            return routeCommand(keyCode: keyCode, lower: lower)
        }
        if modifiers == [.command, .shift], lower == "c" {
            return .copyPath
        }
        if modifiers == [.command, .option], lower == "c" {
            return .copyFilename
        }
        if modifiers == .option {
            return routeOption(lower: lower)
        }
        guard modifiers.isEmpty || modifiers == .shift else {
            return nil
        }

        if rawCharacters == "?" {
            return .toggleShortcutsHelp
        }

        if let special = routeSpecialKey(keyCode: keyCode, context: context) {
            return special
        }

        return routeLetter(lower: lower, isShift: modifiers == .shift)
    }

    private static func routeCommand(keyCode: UInt16, lower: String) -> KeyAction? {
        switch lower {
        case "c": return .copyPrimary
        case "f": return .focusSearch
        case "r": return .revealInFinder
        case "0": return .fitWindow
        case "1": return .actualSize
        case "2": return .zoom200
        case "=", "+": return .zoomIn
        case "-": return .zoomOut
        default:
            if keyCode == keyDelete { return .moveToTrash }
            if keyCode == keyReturn { return .toggleFullscreen }
            return nil
        }
    }

    private static func routeOption(lower: String) -> KeyAction? {
        switch lower {
        case "1": return .filter(.all)
        case "2": return .filter(.image)
        case "3": return .filter(.video)
        case "4": return .filter(.audio)
        default: return nil
        }
    }

    private static func routeSpecialKey(keyCode: UInt16, context: KeyRoutingContext) -> KeyAction? {
        switch keyCode {
        case keyLeftArrow:
            return .previousItem
        case keyRightArrow:
            return .nextItem
        case keyUpArrow:
            if context.isGridMode { return .gridRowUp }
            if context.isScrollableImage { return .scrollUp }
            return .previousItem
        case keyDownArrow:
            if context.isGridMode { return .gridRowDown }
            if context.isScrollableImage { return .scrollDown }
            return .nextItem
        case keyHome:
            return .firstItem
        case keyEnd:
            return .lastItem
        case keyPageUp:
            return context.isScrollableImage ? .scrollUp : .jumpBackward
        case keyPageDown:
            return context.isScrollableImage ? .scrollDown : .jumpForward
        case keyReturn, keyEnter:
            return context.isGridMode ? .openSelectedFromGrid : nil
        case keySpace:
            if context.isPlayableMedia { return .togglePlayPause }
            if context.isScrollableImage { return .scrollDown }
            return .toggleGrid
        case keyEscape:
            return .smartEscape
        default:
            return nil
        }
    }

    private static func routeLetter(lower: String, isShift: Bool) -> KeyAction? {
        switch lower {
        case "a": return .previousItem
        case "d": return .nextItem
        case "[": return .firstItem
        case "]": return .lastItem
        case "/": return .focusSearch
        case "c": return .cycleTheme
        case "g": return .toggleGrid
        case "i": return .toggleInspector
        case "f": return .toggleFilmstrip
        case "p": return .toggleColorLoupe
        case "t": return .toggleAlwaysOnTop
        case "s": return .toggleSlideshow
        case "w": return .fitWidth
        case "r": return isShift ? .rotateCCW : .rotateCW
        case "h": return .flipHorizontal
        case "v": return .flipVertical
        case "0": return .fitWindow
        case "1": return .actualSize
        case "2": return .zoom200
        case "=", "+": return .zoomIn
        case "-": return .zoomOut
        case ",": return .stepFrameBack
        case ".": return .stepFrameForward
        case "j": return .seekBack
        case "k": return .togglePlayPause
        case "l": return .seekForward
        case "m": return .toggleMute
        default: return nil
        }
    }
}
