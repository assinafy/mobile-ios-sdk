import Foundation

// MARK: - Signer

/// A signer registered in a workspace.
@objcMembers
public final class Signer: NSObject {
    /// Resource discriminator returned by the API.
    public let resource: String?
    public let id: String
    public let fullName: String
    public let email: String?
    public let whatsappPhoneNumber: String?
    /// Signing page and email language. Nil until the signer chooses one.
    public let language: String?
    public let hasAcceptedTerms: Bool
    public let verificationMethod: String?
    public let notificationMethods: [String]
    /// The signing step (1-based) in an ordered assignment, when present.
    public let step: Int
    /// Whether an assignment notification has been sent, or `nil` when not reported.
    public let notified: NSNumber?
    public let completed: Bool
    public let notificationHistory: [SignerNotificationHistory]
    /// CPF the signer reported, when the API returns it.
    public let governmentId: String?
    /// Provider identity verification state for this assignment, when reported.
    public let identityVerificationStatus: String?
    /// `approver` when the current signer reviews the document instead of signing it.
    public private(set) var role: String?
    /// Whether the current signer may transfer the request, when reported.
    public private(set) var allowHandoff: NSNumber?

    init(
        id: String, fullName: String, email: String,
        whatsappPhoneNumber: String? = nil, hasAcceptedTerms: Bool = false
    ) {
        self.resource = nil
        self.id = id
        self.fullName = fullName
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.hasAcceptedTerms = hasAcceptedTerms
        self.language = nil
        self.verificationMethod = nil
        self.notificationMethods = []
        self.step = 0
        self.notified = nil
        self.completed = false
        self.notificationHistory = []
        self.governmentId = nil
        self.identityVerificationStatus = nil
    }

    init(
        resource: String? = nil,
        id: String,
        fullName: String,
        email: String?,
        whatsappPhoneNumber: String? = nil,
        language: String? = nil,
        hasAcceptedTerms: Bool = false,
        verificationMethod: String? = nil,
        notificationMethods: [String] = [],
        step: Int = 0,
        notified: NSNumber? = nil,
        completed: Bool = false,
        notificationHistory: [SignerNotificationHistory] = [],
        governmentId: String? = nil,
        identityVerificationStatus: String? = nil
    ) {
        self.identityVerificationStatus = identityVerificationStatus
        self.governmentId = governmentId
        self.resource = resource
        self.id = id
        self.fullName = fullName
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.hasAcceptedTerms = hasAcceptedTerms
        self.language = language
        self.verificationMethod = verificationMethod
        self.notificationMethods = notificationMethods
        self.step = step
        self.notified = notified
        self.completed = completed
        self.notificationHistory = notificationHistory
    }

    public override var description: String {
        "Signer(id: \(id))"
    }
}

extension Signer: @unchecked Sendable {}

extension Signer: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, language, email, step, notified, completed, role
        case allowHandoff = "allow_handoff"
        case fullName = "full_name"
        case whatsappPhoneNumber = "whatsapp_phone_number"
        case hasAcceptedTerms = "has_accepted_terms"
        case verificationMethod = "verification_method"
        case notificationMethods = "notification_methods"
        case notificationHistory = "notification_history"
        case governmentId = "government_id"
        case identityVerificationStatus = "identity_verification_status"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            fullName: try c.decode(String.self, forKey: .fullName),
            email: try c.decodeIfPresent(String.self, forKey: .email),
            whatsappPhoneNumber: try c.decodeIfPresent(String.self, forKey: .whatsappPhoneNumber),
            language: try c.decodeIfPresent(String.self, forKey: .language),
            hasAcceptedTerms: try c.decodeIfPresent(Bool.self, forKey: .hasAcceptedTerms) ?? false,
            verificationMethod: try c.decodeIfPresent(String.self, forKey: .verificationMethod),
            notificationMethods: try c.decodeIfPresent([String].self, forKey: .notificationMethods) ?? [],
            step: try c.decodeIfPresent(Int.self, forKey: .step) ?? 0,
            notified: try c.decodeIfPresent(Bool.self, forKey: .notified).map { NSNumber(value: $0) },
            completed: try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false,
            notificationHistory: try c.decodeIfPresent([SignerNotificationHistory].self, forKey: .notificationHistory)
                ?? [],
            governmentId: try c.decodeIfPresent(String.self, forKey: .governmentId),
            identityVerificationStatus: try c.decodeIfPresent(String.self, forKey: .identityVerificationStatus)
        )
        role = try c.decodeIfPresent(String.self, forKey: .role)
        allowHandoff = try c.decodeIfPresent(Bool.self, forKey: .allowHandoff).map(NSNumber.init(value:))
    }
}

// MARK: - SignerNotificationHistory

/// Notification delivery status for a signer inside an assignment response.
@objcMembers
public final class SignerNotificationHistory: NSObject {
    public let event: String
    public let status: String
    public let errorCode: String?
    public let errorMessage: String?
    public let sentAt: String?
    public let failedAt: String?
    /// First delivery time, reported by the document notification-history route.
    public let deliveredAt: String?
    /// First open/read time; a hint, not proof that a person read the notification.
    public let openedAt: String?

    init(
        event: String, status: String, errorCode: String? = nil, errorMessage: String? = nil,
        sentAt: String? = nil, failedAt: String? = nil,
        deliveredAt: String? = nil, openedAt: String? = nil
    ) {
        self.event = event
        self.status = status
        self.errorCode = errorCode
        self.errorMessage = errorMessage
        self.sentAt = sentAt
        self.failedAt = failedAt
        self.deliveredAt = deliveredAt
        self.openedAt = openedAt
    }
}

extension SignerNotificationHistory: @unchecked Sendable {}

extension SignerNotificationHistory: Decodable {
    enum CodingKeys: String, CodingKey {
        case event, status
        case errorCode = "error_code"
        case errorMessage = "error_message"
        case sentAt = "sent_at"
        case failedAt = "failed_at"
        case deliveredAt = "delivered_at"
        case openedAt = "opened_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            event: try c.decodeIfPresent(String.self, forKey: .event) ?? "",
            status: try c.decodeIfPresent(String.self, forKey: .status) ?? "",
            errorCode: try decodeFlexibleOptionalString(from: c, forKey: .errorCode),
            errorMessage: try c.decodeIfPresent(String.self, forKey: .errorMessage),
            sentAt: try decodeFlexibleOptionalString(from: c, forKey: .sentAt),
            failedAt: try decodeFlexibleOptionalString(from: c, forKey: .failedAt),
            deliveredAt: try c.decodeIfPresent(String.self, forKey: .deliveredAt),
            openedAt: try c.decodeIfPresent(String.self, forKey: .openedAt)
        )
    }
}

/// A document signer's delivery history, including delivery and open times when available.
@objcMembers
public final class DocumentNotificationHistory: NSObject, Decodable {
    /// Contact ID of the recipient.
    public let signerId: String
    /// Notifications in the order returned by the API.
    public let notificationHistory: [SignerNotificationHistory]

    enum CodingKeys: String, CodingKey {
        case signerId = "signer_id"
        case notificationHistory = "notification_history"
    }
}

extension DocumentNotificationHistory: @unchecked Sendable {}

/// The sender's statement of the capacity in which a signer signs a document.
@objcMembers
public final class SignerCapacity: NSObject, Decodable {
    /// Contact ID of the signer.
    public let signerId: String
    /// Exact capacity code, such as Sign, Witness or LegalRepresentative.
    public let signAs: String

    enum CodingKeys: String, CodingKey {
        case signerId = "signer_id"
        case signAs = "sign_as"
    }
}

extension SignerCapacity: @unchecked Sendable {}

// MARK: - CreateSignerPayload

/// Payload for creating a new signer in the workspace.
///
/// ``SignerResource/create(_:accountId:)`` is idempotent by email — if a signer with
/// the given address already exists, the SDK returns the existing record.
///
/// ## Example
/// ```swift
/// let payload = CreateSignerPayload(
///     fullName: "John Doe",
///     email: "john@example.invalid",
///     whatsappPhoneNumber: "+5548999990000"
/// )
/// let signer = try await client.signers.create(payload)
/// ```
@objcMembers
public final class CreateSignerPayload: NSObject, Encodable {
    /// The signer's full display name.
    public let fullName: String
    /// The signer's email address. Required for email-based flows.
    public let email: String?
    /// The signer's WhatsApp-enabled phone number in E.164 format.
    public let whatsappPhoneNumber: String?
    /// CPF or CNPJ required by the chosen verification method.
    public private(set) var governmentId: String?
    /// Send a new value for each signer, and the same value when retrying after a lost response.
    public var idempotencyKey: String?

    /// Creates a new signer payload.
    ///
    /// - Parameters:
    ///   - fullName: The signer's full display name.
    ///   - email: A valid email address.
    ///   - whatsappPhoneNumber: E.164 phone number for WhatsApp notifications.
    @objc public init(
        fullName: String,
        email: String? = nil,
        whatsappPhoneNumber: String? = nil
    ) {
        self.fullName = fullName
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.governmentId = nil
    }

    /// Creates a signer with the identifier used by certificate or biometric verification.
    @objc(initWithFullName:email:whatsappPhoneNumber:governmentId:)
    public convenience init(
        fullName: String, email: String? = nil,
        whatsappPhoneNumber: String? = nil, governmentId: String
    ) {
        self.init(fullName: fullName, email: email, whatsappPhoneNumber: whatsappPhoneNumber)
        self.governmentId = governmentId
    }

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case email
        case governmentId = "government_id"
        case whatsappPhoneNumber = "whatsapp_phone_number"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(fullName, forKey: .fullName)
        try c.encodeIfPresent(email, forKey: .email)
        try c.encodeIfPresent(governmentId, forKey: .governmentId)
        try c.encodeIfPresent(whatsappPhoneNumber, forKey: .whatsappPhoneNumber)
    }
}

extension CreateSignerPayload: @unchecked Sendable {}

// MARK: - UpdateSignerPayload

/// Payload for updating an existing signer's details.
///
/// Only provide fields you wish to change; omitted fields are left unchanged.
@objcMembers
public final class UpdateSignerPayload: NSObject, Encodable {
    public let fullName: String?
    public let email: String?
    public let whatsappPhoneNumber: String?
    public private(set) var governmentId: String?
    /// Replace links already sent through a changed email or WhatsApp contact when they open without a
    /// code (certificate and biometric verification). Nothing is sent; resend to deliver the new link.
    public var cancelPreviousLinks = false

    /// Creates a partial signer update; omitted values remain unchanged.
    @objc public init(
        fullName: String? = nil,
        email: String? = nil,
        whatsappPhoneNumber: String? = nil
    ) {
        self.fullName = fullName
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.governmentId = nil
    }

    /// Creates a signer update that can include the documented CPF/CNPJ field.
    @objc(initWithFullName:email:whatsappPhoneNumber:governmentId:)
    public convenience init(
        fullName: String? = nil,
        email: String? = nil,
        whatsappPhoneNumber: String? = nil,
        governmentId: String
    ) {
        self.init(fullName: fullName, email: email, whatsappPhoneNumber: whatsappPhoneNumber)
        self.governmentId = governmentId
    }

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case email
        case whatsappPhoneNumber = "whatsapp_phone_number"
        case governmentId = "government_id"
        case cancelPreviousLinks = "cancel_previous_links"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(fullName, forKey: .fullName)
        try c.encodeIfPresent(email, forKey: .email)
        try c.encodeIfPresent(whatsappPhoneNumber, forKey: .whatsappPhoneNumber)
        try c.encodeIfPresent(governmentId, forKey: .governmentId)
        if cancelPreviousLinks { try c.encode(true, forKey: .cancelPreviousLinks) }
    }
}

extension UpdateSignerPayload: @unchecked Sendable {}

// MARK: - SignerSelfInfo

/// Signer information returned by the self-service endpoint.
///
/// Includes additional fields beyond the base ``Signer`` model.
@objcMembers
public final class SignerSelfInfo: NSObject {
    /// Resource discriminator returned by the API.
    public let resource: String?
    public let id: String
    public let fullName: String
    public let email: String?
    public let whatsappPhoneNumber: String?
    /// Signing page and email language. Nil until the signer chooses one.
    public let language: String?
    public let hasAcceptedTerms: Bool
    public let hasSignature: Bool
    public let hasInitial: Bool
    public let isSignatureReusable: Bool
    /// CPF the signer reported, when the API returns it.
    public let governmentId: String?
    /// Verification method selected on this signature request.
    public let verificationMethod: String?

    init(
        resource: String? = nil, id: String, fullName: String, email: String?, whatsappPhoneNumber: String? = nil,
        language: String? = nil, hasAcceptedTerms: Bool, hasSignature: Bool, hasInitial: Bool,
        isSignatureReusable: Bool = false, governmentId: String? = nil, verificationMethod: String? = nil
    ) {
        self.language = language
        self.verificationMethod = verificationMethod
        self.governmentId = governmentId
        self.resource = resource
        self.id = id
        self.fullName = fullName
        self.email = email
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.hasAcceptedTerms = hasAcceptedTerms
        self.hasSignature = hasSignature
        self.hasInitial = hasInitial
        self.isSignatureReusable = isSignatureReusable
    }
}

extension SignerSelfInfo: @unchecked Sendable {}

extension SignerSelfInfo: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, language, email
        case fullName = "full_name"
        case whatsappPhoneNumber = "whatsapp_phone_number"
        case hasAcceptedTerms = "has_accepted_terms"
        case hasSignature = "has_signature"
        case hasInitial = "has_initial"
        case isSignatureReusable = "is_signature_reusable"
        case governmentId = "government_id"
        case verificationMethod = "verification_method"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            fullName: try c.decode(String.self, forKey: .fullName),
            email: try c.decodeIfPresent(String.self, forKey: .email),
            whatsappPhoneNumber: try c.decodeIfPresent(String.self, forKey: .whatsappPhoneNumber),
            language: try c.decodeIfPresent(String.self, forKey: .language),
            hasAcceptedTerms: try c.decodeIfPresent(Bool.self, forKey: .hasAcceptedTerms) ?? false,
            hasSignature: try c.decodeIfPresent(Bool.self, forKey: .hasSignature) ?? false,
            hasInitial: try c.decodeIfPresent(Bool.self, forKey: .hasInitial) ?? false,
            isSignatureReusable: try c.decodeIfPresent(Bool.self, forKey: .isSignatureReusable) ?? false,
            governmentId: try c.decodeIfPresent(String.self, forKey: .governmentId),
            verificationMethod: try c.decodeIfPresent(String.self, forKey: .verificationMethod)
        )
    }
}

// MARK: - AcceptTermsResponse

/// Response returned after a signer accepts terms of use.
@objcMembers
public final class AcceptTermsResponse: NSObject {
    public let fullName: String
    public let email: String
    public let hasAcceptedTerms: Bool

    init(fullName: String, email: String, hasAcceptedTerms: Bool) {
        self.fullName = fullName
        self.email = email
        self.hasAcceptedTerms = hasAcceptedTerms
    }
}

extension AcceptTermsResponse: @unchecked Sendable {}

extension AcceptTermsResponse: Decodable {
    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case email
        case hasAcceptedTerms = "has_accepted_terms"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            fullName: try c.decodeIfPresent(String.self, forKey: .fullName) ?? "",
            email: try c.decodeIfPresent(String.self, forKey: .email) ?? "",
            hasAcceptedTerms: try c.decodeIfPresent(Bool.self, forKey: .hasAcceptedTerms) ?? true
        )
    }
}

// MARK: - VerifyEmailPayload

/// Payload for email verification.
@objcMembers
public final class VerifyEmailPayload: NSObject, Encodable {
    public let verificationCode: String
    public let signerAccessCode: String

    /// Creates an email-verification request.
    /// - Parameters:
    ///   - verificationCode: One-time code received by email.
    ///   - signerAccessCode: Signer access code sent as a query parameter.
    @objc public init(verificationCode: String, signerAccessCode: String) {
        self.verificationCode = verificationCode
        self.signerAccessCode = signerAccessCode
    }

    enum CodingKeys: String, CodingKey {
        case verificationCode = "verification-code"
        case signerAccessCode = "signer-access-code"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(verificationCode, forKey: .verificationCode)
    }
}

extension VerifyEmailPayload: @unchecked Sendable {}

// MARK: - ConfirmSignerDataPayload

/// Payload for `PUT /documents/{id}/signers/confirm-data`.
///
/// The API reads email, whatsapp_phone_number and has_accepted_terms. Legacy
/// full_name and government_id are forwarded for compatibility but ignored;
/// update the workspace contact before creating the assignment to change them.
@objcMembers
public final class ConfirmSignerDataPayload: NSObject, Encodable {
    public let fullName: String?
    public let email: String?
    /// Legacy field ignored by confirmation; set the government ID on the workspace contact.
    public let governmentId: String?
    public let whatsappPhoneNumber: String?
    public let hasAcceptedTerms: Bool

    /// Creates signer data to confirm before virtual signing.
    @objc public init(
        fullName: String? = nil,
        email: String? = nil,
        governmentId: String? = nil,
        whatsappPhoneNumber: String? = nil,
        hasAcceptedTerms: Bool = false
    ) {
        self.fullName = fullName
        self.email = email
        self.governmentId = governmentId
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.hasAcceptedTerms = hasAcceptedTerms
    }

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case email
        case governmentId = "government_id"
        case whatsappPhoneNumber = "whatsapp_phone_number"
        case hasAcceptedTerms = "has_accepted_terms"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(fullName, forKey: .fullName)
        try c.encodeIfPresent(email, forKey: .email)
        try c.encodeIfPresent(governmentId, forKey: .governmentId)
        try c.encodeIfPresent(whatsappPhoneNumber, forKey: .whatsappPhoneNumber)
        if hasAcceptedTerms {
            try c.encode(true, forKey: .hasAcceptedTerms)
        }
    }
}

extension ConfirmSignerDataPayload: @unchecked Sendable {}

// MARK: - SignatureType

/// The type of signature image.
@objc public enum SignatureType: Int, Sendable {
    case signature = 0
    case initial = 1

    var stringValue: String {
        switch self {
        case .signature: return "signature"
        case .initial: return "initial"
        }
    }
}

// MARK: - Signer-facing document filtering

/// Filters shared by the signer document list and search operations.
@objcMembers
public final class SignerDocumentListParams: NSObject {
    /// One document status, or several separated by commas.
    public var status: String?
    /// `virtual` or `collect`.
    public var method: String?
    /// Part of the document's or signer's name or email, or a signer's whole CPF or CNPJ.
    public var search: String?
    /// `name` or `updated_at`; prefix with a minus for descending order.
    public var sort: String?
    /// Only the documents of this envelope.
    public var envelopeId: String?
    /// Documents must carry every listed tag. The API ignores this with a signer access code.
    public var tagIds: [String] = []
    public var page: Int
    public var perPage: Int

    /// Creates signer-document filters.
    @objc public init(
        status: String? = nil,
        method: String? = nil,
        search: String? = nil,
        sort: String? = nil
    ) {
        self.status = status
        self.method = method
        self.search = search
        self.sort = sort
        self.page = 0
        self.perPage = 0
    }

    /// Creates the documented pagination parameters.
    @objc(initWithPage:perPage:)
    public convenience init(page: Int, perPage: Int) {
        self.init()
        self.page = page
        self.perPage = perPage
    }

    func toQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if page > 0 { items.append(.init(name: "page", value: "\(page)")) }
        if perPage > 0 { items.append(.init(name: "per-page", value: "\(perPage)")) }
        if let status, !status.isEmpty { items.append(.init(name: "status", value: status)) }
        if let method, !method.isEmpty { items.append(.init(name: "method", value: method)) }
        if let search, !search.isEmpty { items.append(.init(name: "search", value: search)) }
        if let sort, !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if let envelopeId, !envelopeId.isEmpty { items.append(.init(name: "envelope_id", value: envelopeId)) }
        if !tagIds.isEmpty { items.append(.init(name: "tags", value: tagIds.joined(separator: ","))) }
        return items
    }
}

extension SignerDocumentListParams: @unchecked Sendable {}

// MARK: - SignMultipleDocumentsPayload

/// Payload for `PUT /signers/documents/sign-multiple`.
@objcMembers
public final class SignMultipleDocumentsPayload: NSObject, Encodable {
    public let documentIds: [String]

    /// Creates a batch-signing payload for the supplied document IDs.
    @objc public init(documentIds: [String]) {
        self.documentIds = documentIds
    }

    enum CodingKeys: String, CodingKey { case documentIds = "document_ids" }
}

extension SignMultipleDocumentsPayload: @unchecked Sendable {}

// MARK: - DeclineMultipleDocumentsPayload

/// Payload for `PUT /signers/documents/decline-multiple`.
@objcMembers
public final class DeclineMultipleDocumentsPayload: NSObject, Encodable {
    public let documentIds: [String]
    public let declineReason: String

    /// Creates a batch-decline payload and shared rejection reason.
    @objc public init(documentIds: [String], declineReason: String) {
        self.documentIds = documentIds
        self.declineReason = declineReason
    }

    enum CodingKeys: String, CodingKey {
        case documentIds = "document_ids"
        case declineReason = "decline_reason"
    }
}

extension DeclineMultipleDocumentsPayload: @unchecked Sendable {}

// MARK: - Verification and notification methods

/// How a signer proves who they are before the platform accepts their signature.
///
/// Set per signer when an assignment is created — see
/// ``SignerReference/signer(id:verification:notifications:step:)`` and
/// ``TemplateSigner/init(roleId:id:verification:notifications:step:)``.
/// When omitted, the API uses the notification channel or defaults to ``email``.
///
/// | Method | How it works | Cost per signer |
/// | --- | --- | --- |
/// | ``email`` | One-time code sent to the signer's email | Free |
/// | ``whatsapp`` | One-time code sent over WhatsApp | Verification free; notification cost depends on the plan |
/// | ``digitalCertificate`` | The signer signs with their own ICP-Brasil certificate | 0.45 credits plus notification |
public enum SignerVerificationMethod: String, Sendable, CaseIterable {
    /// A one-time code sent to the signer's email address. The default.
    case email = "Email"

    /// A one-time code sent over WhatsApp.
    ///
    /// The verification itself is not billed, but it requires the WhatsApp
    /// notification channel. Check the plan price with estimateCost. Available only
    /// on paid subscriptions.
    case whatsapp = "Whatsapp"

    /// The signer signs with their own **ICP-Brasil certificate (A1 or A3)**,
    /// producing a qualified PAdES signature.
    ///
    /// A1 certificates are software files held on the signer's machine; A3
    /// certificates live on a smart card or USB token. Both are presented
    /// through the Web PKI browser extension, so the choice between them is the
    /// signer's and needs nothing from the integration.
    ///
    /// Requires the Digital Certificate feature on the account, charges 0.45
    /// credits, and the signer must have a CPF or CNPJ in `government_id` and
    /// be **alone in their signing step**. The assignment method must be
    /// ``AssignmentMethod/virtual``. A CPF requires that person's
    /// certificate — an e-CPF, or an e-CNPJ naming them as legal
    /// representative; a CNPJ requires an e-CNPJ for that company, from any of
    /// its representatives.
    ///
    /// - Important: Certificate signing completes through a browser handshake
    ///   with the Web PKI extension, not through this SDK's native signing
    ///   calls. Send the signer to the web signing page instead.
    case digitalCertificate = "DigitalCertificate"
}

/// The channels used to tell a signer a document is waiting for them.
///
/// Omit or pass an empty list to infer the channel from the verification method.
public enum SignerNotificationMethod: String, Sendable, CaseIterable {
    /// Notify by email. The default, and always free.
    case email = "Email"

    /// Notify over WhatsApp.
    ///
    /// The price depends on the plan. Available only on paid
    /// subscriptions.
    case whatsapp = "Whatsapp"
}

extension Signer {
    /// ``verificationMethod`` as a typed value, or `nil` when the server sent
    /// nothing or a value this SDK release does not know.
    public var verification: SignerVerificationMethod? {
        verificationMethod.flatMap(SignerVerificationMethod.init(rawValue:))
    }

    /// ``notificationMethods`` as typed values, dropping any this SDK release
    /// does not know.
    public var notifications: [SignerNotificationMethod] {
        notificationMethods.compactMap(SignerNotificationMethod.init(rawValue:))
    }
}
