import Foundation

/// What a person types to add a hike by hand.
public struct HikeForm: Sendable {
    public var name = ""
    /// In kilometers.
    public var distance = 0.0
    /// In minutes.
    public var duration = 0.0

    public init() {}

    /// What stops the form from being saved, or nil when it is ready.
    public var problem: String? {
        var message: String?
        var isValid = false
        if !name.isEmpty {
            if distance > 0 {
                if distance <= 200 {
                    if duration > 0 {
                        isValid = true
                    } else {
                        message = "Enter how long the hike took."
                    }
                } else {
                    message = "A hike can be up to 200 km."
                }
            } else {
                message = "Enter the distance."
            }
        } else {
            message = "Enter a name."
        }
        if isValid {
            return nil
        }
        return message
    }
}
