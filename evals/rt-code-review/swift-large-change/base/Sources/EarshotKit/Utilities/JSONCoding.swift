import Foundation

/// The JSON settings of the app. Both kinds write dates as ISO 8601.
enum JSONCoding {
    /// For the server, whose keys are snake_case on the wire.
    static func serverDecoder() -> JSONDecoder {
        let decoder = fileDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func serverEncoder() -> JSONEncoder {
        let encoder = fileEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }

    /// For files on the device, which keep the Swift property names.
    static func fileDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func fileEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
