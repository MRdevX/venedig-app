import Foundation

enum Versions {
    static func components(_ name: String) -> [Int] {
        name.split { !$0.isNumber }.compactMap { Int($0) }
    }

    static func newest(_ names: [String]) -> String? {
        names.max { components($0).lexicographicallyPrecedes(components($1)) }
    }
}
