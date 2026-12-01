import Foundation

/// The sentence a screen shows for an error.
enum UserMessage {
    static func text(for error: any Error) -> String {
        switch error {
        case APIError.offline, DownloadError.interrupted:
            return "You're offline. Try again when you're connected."
        case APIError.unauthorized:
            return "Your session ended. Sign in again."
        case APIError.status(404), APIError.status(410):
            return "The server could not find this podcast."
        case APIError.status, APIError.invalidResponse, DownloadError.httpStatus:
            return "The server had a problem. Try again later."
        case DownloadError.resumeRejected:
            return "The episode's file changed on the server."
        case DownloadError.notEnoughSpace:
            return "Your device is out of space."
        case let error as LocalizedError:
            return error.errorDescription ?? "Something went wrong."
        default:
            return "Something went wrong."
        }
    }

    static func text(for failure: RefreshFailure) -> String {
        switch failure.reason {
        case .offline: return "Couldn't update: you're offline."
        case .feedNotFound: return "Couldn't update: the feed is gone."
        case .server: return "Couldn't update: the server had a problem."
        case .invalidFeed: return "Couldn't update: the feed is not valid."
        case .other: return "Couldn't update."
        }
    }

    static func text(for reason: DownloadFailure.Reason) -> String {
        switch reason {
        case .offline: return "Download stopped: you're offline."
        case .storageFull: return "Not enough space under your storage limit."
        case .fileChanged: return "Download failed: the file changed."
        case .server: return "Download failed: server error."
        case .other: return "Download failed."
        }
    }
}
