import Foundation

/// The workspace retention period in ISO 8601 months. Null disables future hiding.
@objcMembers
public final class DocumentRetentionSetting: NSObject, Decodable {
    public let period: String?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        period = try c.decode(String?.self, forKey: .period)
    }

    enum CodingKeys: String, CodingKey { case period }
}

extension DocumentRetentionSetting: @unchecked Sendable {}

/// The announced hiding date, if any, and whether an owner exempted the document.
@objcMembers
public final class DocumentRetention: NSObject, Decodable {
    public let deletesOn: String?
    public let kept: Bool

    enum CodingKeys: String, CodingKey {
        case deletesOn = "deletes_on"
        case kept
    }
}

extension DocumentRetention: @unchecked Sendable {}

/// A document an owner can restore until erasure starts.
@objcMembers
public final class HiddenDocument: NSObject, Decodable {
    public let id: String
    public let name: String?
    public let hiddenOn: String
    public let erasesOn: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case hiddenOn = "hidden_on"
        case erasesOn = "erases_on"
    }
}

extension HiddenDocument: @unchecked Sendable {}
