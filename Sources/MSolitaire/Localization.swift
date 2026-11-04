// Localization.swift — en/ko 리소스 로더. 시스템 언어를 기본으로 하고 설정에서 바꾼다.

import Foundation

final class L10n {
    static let shared = L10n()

    private(set) var code: String = "en"
    private var tables: [String: [String: String]] = [:]

    private init() {
        tables["en"] = Self.load("en")
        tables["ko"] = Self.load("ko")
    }

    private static func load(_ code: String) -> [String: String] {
        guard let path = Bundle.module.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path),
              let stringsPath = bundle.path(forResource: "Localizable", ofType: "strings"),
              let dict = NSDictionary(contentsOfFile: stringsPath) as? [String: String] else {
            return [:]
        }
        return dict
    }

    func set(code: String) {
        self.code = tables[code] == nil ? "en" : code
    }

    func t(_ key: String) -> String {
        if let value = tables[code]?[key] { return value }
        if let value = tables["en"]?[key] { return value }
        return key
    }

    func table(_ code: String) -> [String: String] {
        tables[code] ?? [:]
    }

    var languages: [String] { Array(tables.keys).sorted() }
}

/// 짧은 호출 도우미.
func L(_ key: String) -> String {
    L10n.shared.t(key)
}

func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: Locale.current, arguments: args)
}
