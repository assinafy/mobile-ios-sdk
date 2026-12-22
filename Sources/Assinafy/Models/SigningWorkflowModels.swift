import Foundation

/// A workspace contact who must approve the document before the first signing step.
public struct AssignmentApprover: Codable, Sendable {
    /// Must be different from every signer and other approver.
    public let id: String
    /// Email (default) or Whatsapp.
    public let verificationMethod: String?

    public init(id: String, verificationMethod: String? = nil) {
        self.id = id
        self.verificationMethod = verificationMethod
    }

    enum CodingKeys: String, CodingKey {
        case id
        case verificationMethod = "verification_method"
    }
}

/// Actions available to the current participant after verification.
@objcMembers
public final class SigningWorkflow: NSObject, Decodable, @unchecked Sendable {
    /// `signer` or `approver`. Only approvers can approve without signing.
    public let role: String
    /// Present only when this signer can transfer all remaining documents once.
    public let handoff: SignerReplacementPreview?
}

/// One pending document in the order required for a transfer.
@objcMembers
public final class PendingSignatureDocument: NSObject, Decodable, @unchecked Sendable {
    public let id: String
    public let name: String
}

/// The complete set of pending documents and the original invitation channels.
@objcMembers
public final class SignerReplacementPreview: NSObject, Decodable, @unchecked Sendable {
    public let documents: [PendingSignatureDocument]
    /// Pass these IDs unchanged after the participant confirms the list.
    public var documentIds: [String] { documents.map(\.id) }
    public let channels: [String]
    /// Immediate invitation cost for the sender. A future signing step costs zero now.
    public let credits: NSDecimalNumber

    enum CodingKeys: String, CodingKey { case documents, channels, credits }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        documents = try c.decode([PendingSignatureDocument].self, forKey: .documents)
        channels = try c.decode([String].self, forKey: .channels)
        credits = NSDecimalNumber(decimal: try c.decode(Decimal.self, forKey: .credits))
    }
}

/// A verified signer transfers all pending documents to a new contact on the original channel.
@objcMembers
public final class SignerHandoffPayload: NSObject, Encodable, @unchecked Sendable {
    public let documentIds: [String]
    public let fullName: String
    public let reason: String
    public let email: String?
    public let whatsappPhoneNumber: String?

    public init(
        documentIds: [String], fullName: String, reason: String, email: String? = nil,
        whatsappPhoneNumber: String? = nil
    ) {
        self.documentIds = documentIds
        self.fullName = fullName
        self.reason = reason
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
    }

    enum CodingKeys: String, CodingKey {
        case documentIds = "document_ids"
        case fullName = "full_name"
        case reason, email
        case whatsappPhoneNumber = "whatsapp_phone_number"
    }
}

/// A sender chooses an existing workspace contact for the previewed documents.
@objcMembers
public final class ReplaceSignerPayload: NSObject, Encodable, @unchecked Sendable {
    public let documentIds: [String]
    /// The new contact, distinct from the current signer in the route.
    public let signerId: String
    public let reason: String
    /// Nil omits the ceiling. Zero prevents credit spending.
    public let maxTotalCredits: NSDecimalNumber?

    public init(documentIds: [String], signerId: String, reason: String, maxTotalCredits: NSDecimalNumber? = nil) {
        self.documentIds = documentIds
        self.signerId = signerId
        self.reason = reason
        self.maxTotalCredits = maxTotalCredits
    }

    enum CodingKeys: String, CodingKey {
        case documentIds = "document_ids"
        case signerId = "signer_id"
        case reason
        case maxTotalCredits = "max_total_credits"
    }

    public func encode(to encoder: Encoder) throws {
        try validateCreditCeiling(maxTotalCredits?.decimalValue)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(documentIds, forKey: .documentIds)
        try c.encode(signerId, forKey: .signerId)
        try c.encode(reason, forKey: .reason)
        try c.encodeIfPresent(maxTotalCredits?.decimalValue, forKey: .maxTotalCredits)
    }
}

func validateTransfer(documentIds: [String], reason: String) throws {
    guard !documentIds.isEmpty, Set(documentIds).count == documentIds.count,
        !documentIds.contains(where: { $0.isBlank })
    else { throw ValidationError("Provide the distinct document IDs in preview order") }
    guard !reason.isBlank, reason.unicodeScalars.count <= 255 else {
        throw ValidationError("Provide a transfer reason of 1–255 characters")
    }
}
