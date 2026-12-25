import Foundation

/// Why a line of an imported file is not a hike.
public enum HikeImportError: Error, Equatable {
    case wrongFieldCount(line: Int)
    case invalidField(name: String, line: Int)
}

/// Reads hikes from the CSV files that other hiking apps export.
public enum HikeImporter {
    /// The hikes in `text`: a header line, then `name,date,meters,seconds` lines.
    public static func hikes(fromCSV text: String) throws -> [Hike] {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        return try lines.enumerated().dropFirst().map { offset, line in
            try hike(from: line, number: offset + 1)
        }
    }

    static func hike(from line: String, number: Int, allowsEmptyName: Bool = false) throws -> Hike {
        let fields = splitFields(line)
        guard fields.count == 4 else {
            throw HikeImportError.wrongFieldCount(line: number)
        }
        if fields[0].isEmpty && !allowsEmptyName {
            throw HikeImportError.invalidField(name: "name", line: number)
        }
        guard let date = try? Date(fields[1], strategy: .iso8601) else {
            throw HikeImportError.invalidField(name: "date", line: number)
        }
        guard let distance = Double(fields[2]) else {
            throw HikeImportError.invalidField(name: "meters", line: number)
        }
        guard let duration = Double(fields[3]) else {
            throw HikeImportError.invalidField(name: "seconds", line: number)
        }
        return Hike(name: fields[0], date: date, distance: distance, duration: duration)
    }

    private static func splitFields(_ line: String) -> [String] {
        let characters = Array(line)
        var result: [String] = []
        var current: [Character] = []
        var insideQuotes = false
        var position = 0
        while position < characters.count {
            if characters[position] == "\"" {
                if insideQuotes && position + 1 < characters.count && characters[position + 1] == "\"" {
                    current.append("\"")
                    position += 1
                } else {
                    insideQuotes = !insideQuotes
                }
            } else if characters[position] == "," && !insideQuotes {
                result.append(String(current))
                current = []
            } else {
                current.append(characters[position])
            }
            position += 1
        }
        result.append(String(current))
        return result
    }
}
