/// One line of a comma-separated file.
enum CSVLine {
    /// The fields of `line`. A quoted field may hold commas, and `""` in it is one quote.
    static func fields(of line: String) -> [String] {
        var fields: [String] = []
        var field = ""
        var isQuoted = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            let next = line.index(after: index)
            if character == "\"", isQuoted, next < line.endIndex, line[next] == "\"" {
                field.append("\"")
                index = line.index(after: next)
                continue
            }
            if character == "\"" {
                isQuoted.toggle()
            } else if character == ",", !isQuoted {
                fields.append(field)
                field = ""
            } else {
                field.append(character)
            }
            index = next
        }
        fields.append(field)
        return fields
    }
}
