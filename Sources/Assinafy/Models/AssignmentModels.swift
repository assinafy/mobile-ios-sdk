import Foundation

// MARK: - AssignmentMethod

/// The signing method for an assignment.
@objc public enum AssignmentMethod: Int, Sendable {
    /// Remote electronic signature via email or WhatsApp link.
    case virtual = 0
    /// In-person field-based signature collection.
    case collect = 1
}

extension AssignmentMethod {
    public var stringValue: String {
        switch self {
        case .virtual: return "virtual"
        case .collect: return "collect"
        }
    }

    /// Creates a signing method from its API string, defaulting unknown values to ``virtual``.
    public init(string: String) {
        self = string == "collect" ? .collect : .virtual
    }
}

// MARK: - AssignmentSummary

/// Aggregate signing progress for an assignment.
@objcMembers
public final class AssignmentSummary: NSObject {
    public let signerCount: Int
    public let completedCount: Int
    public let signers: [Signer]

    init(signerCount: Int, completedCount: Int, signers: [Signer] = []) {
        self.signerCount = signerCount
        self.completedCount = completedCount
        self.signers = signers
    }
}

extension AssignmentSummary: @unchecked Sendable {}

extension AssignmentSummary: Decodable {
    enum CodingKeys: String, CodingKey {
        case signerCount = "signer_count"
        case completedCount = "completed_count"
        case signers
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            signerCount: try c.decode(Int.self, forKey: .signerCount),
            completedCount: try c.decode(Int.self, forKey: .completedCount),
            signers: try c.decodeIfPresent([Signer].self, forKey: .signers) ?? []
        )
    }
}

// MARK: - DisplaySettings

/// Placement and presentation settings for a collect-assignment field.
///
/// Geometry is measured in Assinafy's 150-DPI page-image pixels from the
/// upper-left corner. Width, height, and font size must be greater than zero.
@objcMembers
public final class DisplaySettings: NSObject, Codable {
    /// Horizontal distance from the page's left edge.
    public let left: Double
    /// Vertical distance from the page's top edge.
    public let top: Double
    /// Placement rectangle width.
    public let width: Double
    /// Placement rectangle height.
    public let height: Double
    /// Optional CSS font-family metadata.
    public let fontFamily: String?
    /// Font size in page-image pixels.
    public let fontSize: Double
    /// Optional CSS-compatible background color.
    public let backgroundColor: String?

    /// Creates field placement geometry and presentation metadata.
    /// - Parameters:
    ///   - left: Horizontal offset in page-image pixels.
    ///   - top: Vertical offset in page-image pixels.
    ///   - width: Rectangle width in page-image pixels.
    ///   - height: Rectangle height in page-image pixels.
    ///   - fontFamily: Optional CSS font family.
    ///   - fontSize: Font size in page-image pixels.
    ///   - backgroundColor: Optional CSS-compatible background color.
    public init(
        left: Double,
        top: Double,
        width: Double,
        height: Double,
        fontFamily: String? = nil,
        fontSize: Double,
        backgroundColor: String? = nil
    ) {
        self.left = left
        self.top = top
        self.width = width
        self.height = height
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.backgroundColor = backgroundColor
    }

    /// Stored geometry comes back as text when it was sent as text.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys) throws -> Double {
            if let text = try? c.decode(String.self, forKey: key), let value = Double(text) { return value }
            return try c.decode(Double.self, forKey: key)
        }
        left = try number(.left)
        top = try number(.top)
        width = try number(.width)
        height = try number(.height)
        fontFamily = try c.decodeIfPresent(String.self, forKey: .fontFamily)
        fontSize = try number(.fontSize)
        backgroundColor = try c.decodeIfPresent(String.self, forKey: .backgroundColor)
    }
}

extension DisplaySettings: @unchecked Sendable {}

// MARK: - AssignmentItem

/// One field item that a signer must complete in a collect assignment.
@objcMembers
public final class AssignmentItem: NSObject {
    public let id: String
    public let page: DocumentPage?
    public let signer: Signer?
    public let field: FieldDefinition?
    /// This document's own name for the field; nil when it uses the field definition's name.
    public let fieldName: String?
    /// Typed placement settings returned for collect-assignment items.
    public let displaySettingsObject: DisplaySettings?
    private let legacyDisplaySettings: String?
    /// JSON compatibility view of ``displaySettingsObject``.
    @available(*, deprecated, renamed: "displaySettingsObject")
    public var displaySettings: String? { legacyDisplaySettings }
    /// Lossless JSON value captured for this item.
    @nonobjc public let valueJSON: JSONValue?
    /// String compatibility view of ``valueJSON``.
    public let value: String?
    public let completed: Bool

    init(
        id: String, page: DocumentPage? = nil, signer: Signer? = nil,
        field: FieldDefinition? = nil, displaySettingsObject: DisplaySettings? = nil,
        displaySettings: String? = nil,
        valueJSON: JSONValue? = nil, value: String? = nil, completed: Bool = false, fieldName: String? = nil
    ) {
        self.fieldName = fieldName
        self.id = id
        self.page = page
        self.signer = signer
        self.field = field
        self.displaySettingsObject = displaySettingsObject
        self.legacyDisplaySettings = displaySettings
        self.valueJSON = valueJSON
        self.value = value
        self.completed = completed
    }
}

extension AssignmentItem: @unchecked Sendable {}

extension AssignmentItem: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, page, signer, field, value, completed
        case fieldName = "field_name"
        case displaySettings = "display_settings"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let displaySettingsObject = try? c.decode(DisplaySettings.self, forKey: .displaySettings)
        let valueJSON = try decodeJSONValue(from: c, forKey: .value)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            page: try c.decodeIfPresent(DocumentPage.self, forKey: .page),
            signer: try c.decodeIfPresent(Signer.self, forKey: .signer),
            field: try c.decodeIfPresent(FieldDefinition.self, forKey: .field),
            displaySettingsObject: displaySettingsObject,
            displaySettings: try decodeFlexibleOptionalString(from: c, forKey: .displaySettings),
            valueJSON: valueJSON,
            value: valueJSON?.stringValue,
            completed: try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false,
            fieldName: try c.decodeIfPresent(String.self, forKey: .fieldName)
        )
    }
}

// MARK: - AssignmentSigningURL

/// Direct signing URL generated for a signer.
@objcMembers
public final class AssignmentSigningURL: NSObject {
    public let signerId: String
    /// Compatibility value; empty when the API withholds the link. Prefer signingURL.
    public let url: String
    /// Nil for WhatsApp-only and embedded signers. Email links request a new invitation.
    public var signingURL: String? { url.isEmpty ? nil : url }
    /// Open a newly minted embed session when true.
    public let embedded: Bool

    init(signerId: String, url: String, embedded: Bool = false) {
        self.signerId = signerId
        self.url = url
        self.embedded = embedded
    }
}

extension AssignmentSigningURL: @unchecked Sendable {}

extension AssignmentSigningURL: Decodable {
    enum CodingKeys: String, CodingKey {
        case signerId = "signer_id"
        case url, embedded
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            signerId: try c.decode(String.self, forKey: .signerId),
            url: try c.decodeIfPresent(String.self, forKey: .url) ?? "",
            embedded: try c.decodeIfPresent(Bool.self, forKey: .embedded) ?? false
        )
    }
}

// MARK: - Assignment

/// A signing assignment linking a document to one or more signers.
@objcMembers
public final class Assignment: NSObject {
    /// Resource discriminator returned by the API.
    public let resource: String?
    public let id: String
    /// The assigned document, or nil after its deletion.
    public let documentId: String?
    /// ISO-8601 assignment creation time.
    public let createdAt: String?
    public let senderEmail: String?
    public let method: AssignmentMethod
    /// Raw API method string (e.g. `"virtual"`).
    public let methodString: String
    public let expiresAt: String?
    public let message: String?
    public let signers: [Signer]
    /// Signers configured as copy receivers on this assignment.
    ///
    /// The API responds with full signer objects. When creating an
    /// assignment, pass signer IDs in
    /// ``CreateAssignmentPayload/copyReceivers``.
    public let copyReceivers: [Signer]
    /// Field items associated with this assignment.
    public let items: [AssignmentItem]
    public let summary: AssignmentSummary?
    /// Direct signing URLs generated by the API for each signer.
    public let signingUrls: [AssignmentSigningURL]
    /// Signers cannot see each other. Reads with a signer access code then list only that signer.
    public let hideSigners: Bool
    /// Signers are not told how many they are. A signer's summary then counts only that signer.
    public let hideSignerCount: Bool

    init(
        resource: String? = nil, id: String, senderEmail: String? = nil,
        method: AssignmentMethod, methodString: String,
        expiresAt: String? = nil, message: String? = nil, signers: [Signer] = [],
        copyReceivers: [Signer] = [], items: [AssignmentItem] = [],
        summary: AssignmentSummary? = nil, signingUrls: [AssignmentSigningURL] = [],
        documentId: String? = nil, createdAt: String? = nil, hideSigners: Bool = false, hideSignerCount: Bool = false
    ) {
        self.hideSigners = hideSigners
        self.hideSignerCount = hideSignerCount
        self.documentId = documentId
        self.createdAt = createdAt
        self.resource = resource
        self.id = id
        self.senderEmail = senderEmail
        self.method = method
        self.methodString = methodString
        self.expiresAt = expiresAt
        self.message = message
        self.signers = signers
        self.copyReceivers = copyReceivers
        self.items = items
        self.summary = summary
        self.signingUrls = signingUrls
    }
}

extension Assignment: @unchecked Sendable {}

extension Assignment: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, method, message, signers, items, summary
        case documentId = "document_id"
        case createdAt = "created_at"
        case senderEmail = "sender_email"
        case expiresAt = "expires_at"
        case expiration
        case copyReceivers = "copy_receivers"
        case signingUrls = "signing_urls"
        case hideSigners = "hide_signers"
        case hideSignerCount = "hide_signer_count"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Older hosts can omit the method; `virtual` is the documented default.
        let methodString = (try c.decodeIfPresent(String.self, forKey: .method)) ?? "virtual"
        // Assignment payloads may use `expires_at` or `expiration`.
        let expiresAt =
            try decodeFlexibleOptionalString(from: c, forKey: .expiresAt)
            ?? decodeFlexibleOptionalString(from: c, forKey: .expiration)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            senderEmail: try c.decodeIfPresent(String.self, forKey: .senderEmail),
            method: AssignmentMethod(string: methodString),
            methodString: methodString,
            expiresAt: expiresAt,
            message: try c.decodeIfPresent(String.self, forKey: .message),
            signers: try c.decodeIfPresent([Signer].self, forKey: .signers) ?? [],
            copyReceivers: try c.decodeIfPresent([Signer].self, forKey: .copyReceivers) ?? [],
            items: try c.decodeIfPresent([AssignmentItem].self, forKey: .items) ?? [],
            summary: try c.decodeIfPresent(AssignmentSummary.self, forKey: .summary),
            signingUrls: try c.decodeIfPresent([AssignmentSigningURL].self, forKey: .signingUrls) ?? [],
            documentId: try c.decodeIfPresent(String.self, forKey: .documentId),
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            hideSigners: try c.decodeIfPresent(Bool.self, forKey: .hideSigners) ?? false,
            hideSignerCount: try c.decodeIfPresent(Bool.self, forKey: .hideSignerCount) ?? false
        )
    }
}

// MARK: - SignerReference

/// A reference to a signer within an assignment payload.
///
/// Use ``id(_:)`` for a simple signer ID reference, or
/// ``descriptor(id:verificationMethod:notificationMethods:step:)``
/// when you need to specify delivery channels or build cost-estimation payloads.
public enum SignerReference: Sendable {
    /// A signer identified solely by their ID.
    case id(String)
    /// A signer identified by ID and/or method descriptors for cost estimation.
    ///
    /// - Parameter step: The 1-based signing order for ordered (sequential)
    ///   assignments. Leave `nil` for parallel signing.
    case descriptor(
        id: String? = nil,
        verificationMethod: String? = nil,
        notificationMethods: [String]? = nil,
        step: Int? = nil
    )

    /// A signer with typed verification and notification methods.
    ///
    /// Prefer this over ``descriptor(id:verificationMethod:notificationMethods:step:)``:
    /// the API matches these values exactly, so a typo in a raw string is only
    /// caught by the server.
    ///
    /// ```swift
    /// let payload = CreateAssignmentPayload(
    ///     method: .virtual,
    ///     signers: [
    ///         .signer(id: firstSigner.id, verification: .email, step: 1),
    ///         .signer(id: secondSigner.id, verification: .digitalCertificate, step: 2),
    ///     ]
    /// )
    /// ```
    ///
    /// - Parameters:
    ///   - id: The signer's ID.
    ///   - verification: Inferred from the notification channel. Both default to email.
    ///   - notifications: One matching channel. Omit or pass an empty list to infer it.
    ///   - step: The 1-based signing order for sequential assignments; `nil`
    ///     for parallel signing. A ``SignerVerificationMethod/digitalCertificate``
    ///     signer must be alone in their step.
    public static func signer(
        id: String,
        verification: SignerVerificationMethod? = nil,
        notifications: [SignerNotificationMethod]? = nil,
        step: Int? = nil
    ) -> SignerReference {
        .descriptor(
            id: id,
            verificationMethod: verification?.rawValue,
            notificationMethods: notifications?.map(\.rawValue),
            step: step
        )
    }
}

// MARK: - AssignmentField

/// A field placement used by collect assignments.
public struct AssignmentField: Sendable {
    public var signerId: String
    public var fieldId: String
    /// For a contact signing in two capacities, identify which capacity owns this field.
    public var signAs: String?
    /// Name shown to the signer on this document. Nil keeps the field definition's name.
    /// The API ignores it for signature, initial and signatureDate fields.
    public var fieldName: String?
    /// Whether this document needs a value. Nil keeps the field definition's setting.
    /// The API always requires signature, initial and signatureDate fields.
    public var fieldRequired: Bool?
    /// Typed placement settings encoded as the API's `display_settings` object.
    public var displaySettingsObject: DisplaySettings?
    private var legacyDisplaySettings: String?
    /// Legacy JSON representation of `display_settings`.
    @available(*, deprecated, renamed: "displaySettingsObject")
    public var displaySettings: String? {
        get { legacyDisplaySettings }
        set { legacyDisplaySettings = newValue }
    }

    var legacyDisplaySettingsValue: String? { legacyDisplaySettings }

    /// Creates a field placement without display settings.
    public init(signerId: String, fieldId: String) {
        self.signerId = signerId
        self.fieldId = fieldId
        self.displaySettingsObject = nil
        self.legacyDisplaySettings = nil
    }

    /// Creates a field placement with typed display settings.
    public init(signerId: String, fieldId: String, displaySettings: DisplaySettings) {
        self.signerId = signerId
        self.fieldId = fieldId
        self.displaySettingsObject = displaySettings
        self.legacyDisplaySettings = nil
    }

    /// Creates a field placement from a legacy JSON settings string.
    @available(*, deprecated, message: "Pass a DisplaySettings value instead of a JSON string.")
    public init(signerId: String, fieldId: String, displaySettings: String? = nil) {
        self.signerId = signerId
        self.fieldId = fieldId
        self.displaySettingsObject = nil
        self.legacyDisplaySettings = displaySettings
    }
}

// MARK: - AssignmentEntry

/// A page entry containing fields for collect assignments.
public struct AssignmentEntry: Sendable {
    public var pageId: String
    public var fields: [AssignmentField]

    /// Creates a collect-assignment entry for one document page.
    /// - Parameters:
    ///   - pageId: Target document page ID.
    ///   - fields: Field placements on the page.
    public init(pageId: String, fields: [AssignmentField]) {
        self.pageId = pageId
        self.fields = fields
    }
}

// MARK: - CreateAssignmentPayload

/// Automatic email reminder interval. Omit for no automatic reminders.
public enum AutomaticReminder: String, Codable, Sendable {
    case daily, weekly
}

/// Payload for creating a signing assignment.
///
/// Use ``withSignerIds(_:method:message:expiresAt:copyReceivers:)`` for the
/// common case where you already have signer ID strings.
public struct CreateAssignmentPayload: Sendable {
    public var method: AssignmentMethod
    public var signers: [SignerReference]
    public var entries: [AssignmentEntry]?
    public var message: String?
    public var expiresAt: String?
    public var copyReceivers: [String]?
    /// All listed contacts must approve before the first signing step.
    public var approvers: [AssignmentApprover]?
    /// Permit eligible verified signers to transfer their pending documents once.
    public var allowHandoff: Bool?
    /// Email reminders start with each signer's invitation.
    public var reminder: AutomaticReminder?
    /// Require each signer to reach the end of the document before signing.
    public var requireScrollToEnd: Bool?
    /// Require a saved signature image for virtual signing. Certificate signers are exempt.
    public var requireSignatureImage: Bool?
    /// Hide the signers from each other in reads, messages and certified copies. Requires a paid plan;
    /// certificate signers are not supported.
    public var hideSigners: Bool?
    /// Also hide how many signers there are. Requires ``hideSigners``.
    public var hideSignerCount: Bool?
    /// Signer IDs that must use an embed session; requires the workspace Embed feature.
    public var embeddedSignerIds: [String] = []
    /// Signer ID to exact sign_as code. Omitted signers use Sign; capacities print only on the certificate.
    /// Read them back with DocumentResource.signerCapacities(documentId:).
    public var signerCapacities: [String: String] = [:]
    /// A second, distinct capacity for an existing signer. Both share one invitation and verification.
    public var secondSignerCapacities: [String: String] = [:]
    /// Optional spending ceiling in credits; nil leaves the server price uncapped.
    public var maxTotalCredits: Decimal?
    /// Send a new value for each assignment, and the same value when retrying after a lost response.
    public var idempotencyKey: String?

    /// Creates an assignment request payload.
    /// - Parameters:
    ///   - method: Virtual or collect signing method. Digital-certificate
    ///     signers require ``AssignmentMethod/virtual``.
    ///   - signers: Signers participating in the assignment.
    ///   - entries: Page field placements required for collect assignments.
    ///   - message: Optional invitation message.
    ///   - expiresAt: Optional ISO-8601 expiration time.
    ///   - copyReceivers: Signer IDs that receive a completed copy only.
    public init(
        method: AssignmentMethod = .virtual,
        signers: [SignerReference],
        entries: [AssignmentEntry]? = nil,
        message: String? = nil,
        expiresAt: String? = nil,
        copyReceivers: [String]? = nil
    ) {
        self.method = method
        self.signers = signers
        self.entries = entries
        self.message = message
        self.expiresAt = expiresAt
        self.copyReceivers = copyReceivers
    }

    /// Decodes the JSON request shape used by assignment creation.
    ///
    /// This lets Objective-C callers supply descriptor signers and collect-field
    /// placements through the resource's `payloadJSON` completion methods.
    /// Encoding and request validation still use the same Swift implementation.
    ///
    /// - Parameter jsonData: A JSON object using the assignment creation wire keys.
    /// - Throws: `DecodingError` for malformed JSON or incompatible field types,
    ///   or `ValidationError` for an unsupported signing method.
    public init(jsonData: Data) throws {
        let body = try JSONDecoder.assinafy.decode(AssignmentPayloadBody.self, from: jsonData)
        let method = body.method ?? "virtual"
        guard method == "virtual" || method == "collect" else {
            throw ValidationError("Assignment method must be virtual or collect")
        }
        if let ids = body.copyReceivers, let legacy = body.legacyCopyReceivers, ids != legacy {
            throw ValidationError("Conflicting copy receiver IDs")
        }
        let listed = body.signers ?? []
        let signers =
            !listed.isEmpty
            ? listed
            : (body.signerIds ?? []).map {
                AssignmentSignerBody(id: $0, verificationMethod: nil, notificationMethods: nil, step: nil)
            }
        self.init(
            method: AssignmentMethod(string: method),
            signers: [],
            entries: body.entries?.map(\.entry),
            message: body.message, expiresAt: body.expiresAt?.value,
            copyReceivers: body.copyReceivers ?? body.legacyCopyReceivers
        )
        approvers = body.approvers
        allowHandoff = body.allowHandoff
        reminder = body.reminder
        requireScrollToEnd = body.requireScrollToEnd
        requireSignatureImage = body.requireSignatureImage
        hideSigners = body.hideSigners
        hideSignerCount = body.hideSignerCount
        embeddedSignerIds = signers.filter { $0.embedded == true }.compactMap(\.id)
        var seen: [String: AssignmentSignerBody] = [:]
        for signer in signers {
            if let id = signer.id, let first = seen[id] {
                guard let primary = first.signAs, let second = signer.signAs, primary != second,
                    secondSignerCapacities[id] == nil, first.verificationMethod == signer.verificationMethod,
                    first.notificationMethods == signer.notificationMethods, first.step == signer.step,
                    (first.embedded ?? false) == (signer.embedded ?? false)
                else { throw ValidationError("Two capacities require distinct codes and identical signer settings") }
                secondSignerCapacities[id] = second
                continue
            }
            self.signers.append(signer.reference)
            if let id = signer.id, !id.isBlank {
                seen[id] = signer
                signerCapacities[id] = signer.signAs
            } else if signer.signAs != nil {
                throw ValidationError("A signer capacity requires a signer ID")
            }
        }
        maxTotalCredits = body.maxTotalCredits
    }

    /// Convenience initialiser for the common case of passing signer ID strings.
    public static func withSignerIds(
        _ ids: [String],
        method: AssignmentMethod = .virtual,
        message: String? = nil,
        expiresAt: String? = nil,
        copyReceivers: [String]? = nil
    ) -> CreateAssignmentPayload {
        CreateAssignmentPayload(
            method: method,
            signers: ids.map { .id($0) },
            entries: nil,
            message: message,
            expiresAt: expiresAt,
            copyReceivers: copyReceivers
        )
    }
}

// MARK: - Internal body

struct AssignmentFieldBody: Codable {
    let signerId: String
    let fieldId: String
    let displaySettings: DisplaySettings?
    var signAs: String?
    var fieldName: String?
    var fieldRequired: Bool?

    enum CodingKeys: String, CodingKey {
        case fieldName = "field_name"
        case fieldRequired = "field_required"
        case signerId = "signer_id"
        case signAs = "sign_as"
        case fieldId = "field_id"
        case displaySettings = "display_settings"
    }
}

struct AssignmentEntryBody: Codable {
    let pageId: String
    let fields: [AssignmentFieldBody]

    var entry: AssignmentEntry {
        AssignmentEntry(
            pageId: pageId,
            fields: fields.map { field in
                var placement = AssignmentField(signerId: field.signerId, fieldId: field.fieldId)
                placement.displaySettingsObject = field.displaySettings
                placement.signAs = field.signAs
                placement.fieldName = field.fieldName
                placement.fieldRequired = field.fieldRequired
                return placement
            })
    }

    enum CodingKeys: String, CodingKey {
        case pageId = "page_id"
        case fields
    }
}

struct AssignmentSignerBody: Codable {
    var reference: SignerReference {
        .descriptor(
            id: id, verificationMethod: verificationMethod, notificationMethods: notificationMethods, step: step)
    }

    var id: String?
    let verificationMethod: String?
    let notificationMethods: [String]?
    let step: Int?
    var embedded: Bool?
    var signAs: String?

    enum CodingKeys: String, CodingKey {
        case id, step, embedded
        case verificationMethod = "verification_method"
        case notificationMethods = "notification_methods"
        case signAs = "sign_as"
    }
}

struct AssignmentPayloadBody: Codable {
    let method: String?
    var signerIds: [String]?
    let signers: [AssignmentSignerBody]?
    let entries: [AssignmentEntryBody]?
    var approvers: [AssignmentApprover]?
    var allowHandoff: Bool?
    var message: String?
    var expiresAt: FlexibleText?
    var copyReceivers: [String]?
    var legacyCopyReceivers: [String]?
    var requireScrollToEnd: Bool?
    var requireSignatureImage: Bool?
    var hideSigners: Bool?
    var hideSignerCount: Bool?
    var reminder: AutomaticReminder?
    var maxTotalCredits: Decimal?

    enum CodingKeys: String, CodingKey {
        case method, signers, entries, message, approvers
        case signerIds = "signer_ids"
        case allowHandoff = "allow_handoff"
        case expiresAt = "expires_at"
        case copyReceivers = "copy_receiver_ids"
        case legacyCopyReceivers = "copy_receivers"
        case requireScrollToEnd = "require_scroll_to_end"
        case requireSignatureImage = "require_signature_image"
        case hideSigners = "hide_signers"
        case hideSignerCount = "hide_signer_count"
        case reminder
        case maxTotalCredits = "max_total_credits"
    }
}

func validateSigningSteps(_ signers: [(step: Int?, verification: String?)]) throws {
    let groups = Dictionary(grouping: signers, by: { $0.step })
    let parallel = groups.count == 1 && groups[nil] != nil
    guard parallel || (0..<groups.count).allSatisfy({ groups[$0 + 1] != nil }) else {
        throw ValidationError("Signing steps must cover every signer and start at 1 without gaps")
    }
    for group in groups.values where group.count > 1 {
        if group.contains(where: { $0.verification == SignerVerificationMethod.digitalCertificate.rawValue }) {
            throw ValidationError("A certificate signer must be alone in their step")
        }
    }
}

func buildSignerBodies(
    _ signers: [SignerReference], embeddedSignerIds: [String], capacities: [String: String], estimating: Bool = false
) throws -> [AssignmentSignerBody] {
    var signerBodies = try signers.map { try buildSignerBody($0, estimating: estimating) }
    try applyCapacities(capacities, to: &signerBodies)
    let embeddedIds = Set(embeddedSignerIds)
    guard embeddedIds.isSubset(of: Set(signerBodies.compactMap(\.id))) else {
        throw ValidationError("Embedded signer IDs must belong to the assignment")
    }
    for index in signerBodies.indices where embeddedIds.contains(signerBodies[index].id ?? "") {
        if let method = signerBodies[index].verificationMethod,
            method != SignerVerificationMethod.email.rawValue,
            method != SignerVerificationMethod.whatsapp.rawValue
        {
            throw ValidationError("Embedded signers require Email or Whatsapp verification")
        }
        signerBodies[index].embedded = true
    }
    return signerBodies
}

func buildAssignmentBody(_ payload: CreateAssignmentPayload) throws -> AssignmentPayloadBody {
    guard !payload.signers.isEmpty || payload.method == .collect else {
        throw ValidationError("At least one signer is required")
    }
    try validateCreditCeiling(payload.maxTotalCredits)
    var signerBodies = try buildSignerBodies(
        payload.signers, embeddedSignerIds: payload.embeddedSignerIds, capacities: payload.signerCapacities)
    try validateAssignmentParticipants(payload, signers: signerBodies)
    try validateSigningSteps(signerBodies.map { ($0.step, $0.verificationMethod) })
    if payload.copyReceivers?.contains(where: { $0.isBlank }) == true {
        throw ValidationError("Copy receiver IDs cannot be empty")
    }
    try addSecondCapacities(payload, to: &signerBodies)
    let entryBodies: [AssignmentEntryBody]? = try payload.entries?.map { try buildEntryBody($0) }
    if payload.method == .collect {
        guard let entryBodies, !entryBodies.isEmpty else {
            throw ValidationError("Collect assignments require at least one entry")
        }
        let owners = Set(entryBodies.flatMap { $0.fields.map(\.signerId) })
        guard Set(signerBodies.compactMap(\.id)).isSubset(of: owners) else {
            throw ValidationError("Each listed collect signer must have a field")
        }
    }
    return AssignmentPayloadBody(
        method: payload.method.stringValue,
        signers: signerBodies.isEmpty ? nil : signerBodies,
        entries: entryBodies,
        approvers: payload.approvers,
        allowHandoff: payload.allowHandoff,
        message: payload.message,
        expiresAt: FlexibleText(payload.expiresAt),
        copyReceivers: payload.copyReceivers,
        requireScrollToEnd: payload.requireScrollToEnd,
        requireSignatureImage: payload.requireSignatureImage,
        hideSigners: payload.hideSigners,
        hideSignerCount: payload.hideSignerCount,
        reminder: payload.reminder,
        maxTotalCredits: payload.maxTotalCredits
    )
}

func buildAssignmentEstimateBody(_ payload: CreateAssignmentPayload) throws -> AssignmentPayloadBody {
    // The contract marks `signers` required only for `virtual`, but the API prices per signer in
    // both modes and answers a signer-less body with
    // 400 "Pelo menos um signatários precisa ser informado."
    if payload.signers.isEmpty {
        throw ValidationError("Assignment estimates require at least one signer")
    }
    var signers = try buildSignerBodies(
        payload.signers, embeddedSignerIds: payload.embeddedSignerIds, capacities: payload.signerCapacities,
        estimating: true)
    try validateAssignmentParticipants(payload, signers: signers)
    try addSecondCapacities(payload, to: &signers)
    // Reviews require named signers. Two capacities share a single invitation.
    if payload.approvers?.isEmpty != false {
        for index in signers.indices where payload.secondSignerCapacities[signers[index].id ?? ""] == nil {
            signers[index].id = nil
        }
    }
    let entries = try payload.entries?.map(buildEntryBody)
    return AssignmentPayloadBody(
        method: payload.method.stringValue,
        signers: signers,
        entries: entries,
        approvers: payload.approvers,
        allowHandoff: payload.allowHandoff,
        hideSigners: payload.hideSigners,
        hideSignerCount: payload.hideSignerCount
    )
}

private func applyCapacities(_ capacities: [String: String], to signers: inout [AssignmentSignerBody]) throws {
    guard !capacities.isEmpty else { return }
    guard !capacities.keys.contains(where: { $0.isBlank }),
        Set(capacities.keys).isSubset(of: Set(signers.compactMap(\.id))),
        capacities.values.allSatisfy({ !$0.isBlank })
    else { throw ValidationError("Signing capacities must be nonblank and belong to signers") }
    for index in signers.indices {
        signers[index].signAs = signers[index].id.flatMap { capacities[$0] }
    }
}

private func addSecondCapacities(_ payload: CreateAssignmentPayload, to signers: inout [AssignmentSignerBody]) throws {
    for (id, second) in payload.secondSignerCapacities.sorted(by: { $0.key < $1.key }) {
        guard let first = payload.signerCapacities[id], !second.isBlank, second != first,
            var signer = signers.first(where: { $0.id == id })
        else { throw ValidationError("Provide two distinct capacities for an existing signer") }
        if payload.method == .collect {
            let fields = (payload.entries ?? []).flatMap(\.fields).filter { $0.signerId == id }
            guard Set(fields.map(\.signAs)) == [first, second] else {
                throw ValidationError("Assign every field to one of the two capacities and use both")
            }
        }
        signer.signAs = second
        signers.append(signer)
    }
}

private func validateAssignmentParticipants(_ payload: CreateAssignmentPayload, signers: [AssignmentSignerBody]) throws
{
    if let approvers = payload.approvers, !approvers.isEmpty {
        guard signers.contains(where: { $0.id?.isBlank == false }) else {
            throw ValidationError("Approvals require a signer ID")
        }
        var ids = Set(signers.compactMap(\.id))
        for field in (payload.entries ?? []).flatMap(\.fields) { ids.insert(field.signerId) }
        for approver in approvers {
            guard !approver.id.isBlank, ids.insert(approver.id).inserted,
                SignerNotificationMethod(rawValue: approver.verificationMethod ?? "Email") != nil
            else { throw ValidationError("Use distinct approvers with Email or Whatsapp verification") }
        }
    }
    let hasDigitalCertificateSigner = signers.contains {
        $0.verificationMethod == SignerVerificationMethod.digitalCertificate.rawValue
    }
    guard payload.method == .virtual || !hasDigitalCertificateSigner else {
        throw ValidationError(
            "DigitalCertificate signers require a virtual assignment",
            errors: ["method": "digital_certificate_requires_virtual_assignment"]
        )
    }
    try validateSignerPrivacy(
        hideSigners: payload.hideSigners, hideSignerCount: payload.hideSignerCount,
        verificationMethods: signers.map(\.verificationMethod))
}

/// Certificate signatures share one file, so their signers cannot be hidden from each other.
func validateSignerPrivacy(hideSigners: Bool?, hideSignerCount: Bool?, verificationMethods: [String?]) throws {
    guard hideSigners == true || hideSignerCount != true else {
        throw ValidationError("hideSignerCount requires hideSigners")
    }
    guard hideSigners != true || !verificationMethods.contains(SignerVerificationMethod.digitalCertificate.rawValue)
    else { throw ValidationError("Certificate signers cannot be hidden from each other") }
}

private func buildSignerBody(_ ref: SignerReference, estimating: Bool) throws -> AssignmentSignerBody {
    switch ref {
    case .id(let id):
        guard estimating || !id.isBlank else { throw ValidationError("Signer ID cannot be empty") }
        return AssignmentSignerBody(id: id, verificationMethod: nil, notificationMethods: nil, step: nil)
    case .descriptor(let id, let vm, let nm, let step):
        let hasId = id?.isBlank == false
        guard estimating || hasId else { throw ValidationError("Signer ID is required when creating an assignment") }
        try validateSignerDelivery(verificationMethod: vm, notificationMethods: nm)
        return AssignmentSignerBody(
            id: hasId ? id : nil, verificationMethod: vm, notificationMethods: nm, step: step)
    }
}

func validateSignerDelivery(
    verificationMethod: String?, notificationMethods: [String]?
) throws {
    let supportedVerificationMethods = [
        SignerVerificationMethod.email.rawValue,
        SignerVerificationMethod.whatsapp.rawValue,
        SignerVerificationMethod.digitalCertificate.rawValue,
        "IdDocumentFaceMatchBasic",
    ]
    if let verificationMethod, !supportedVerificationMethods.contains(verificationMethod) {
        throw ValidationError("Unsupported signer verification method")
    }
    guard let notificationMethods, !notificationMethods.isEmpty else { return }
    guard notificationMethods.count == 1,
        let notification = notificationMethods.first.flatMap(SignerNotificationMethod.init(rawValue:))
    else {
        throw ValidationError("A signer must use exactly one Email or Whatsapp notification method")
    }
    if verificationMethod == SignerVerificationMethod.email.rawValue, notification != .email {
        throw ValidationError("Email verification requires Email notification")
    }
    if verificationMethod == SignerVerificationMethod.whatsapp.rawValue, notification != .whatsapp {
        throw ValidationError("Whatsapp verification requires Whatsapp notification")
    }
}

private func buildEntryBody(_ entry: AssignmentEntry) throws -> AssignmentEntryBody {
    guard !entry.pageId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw ValidationError("Entry page ID cannot be empty")
    }
    guard !entry.fields.isEmpty else { throw ValidationError("Entry must contain at least one field") }
    let fields = try entry.fields.map { field in
        guard !field.signerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Field signer ID cannot be empty")
        }
        guard !field.fieldId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Field ID cannot be empty")
        }
        let settings: DisplaySettings?
        if let typed = field.displaySettingsObject {
            settings = typed
        } else if let legacy = field.legacyDisplaySettingsValue {
            guard let data = legacy.data(using: .utf8),
                let decoded = try? JSONDecoder.assinafy.decode(DisplaySettings.self, from: data)
            else {
                throw ValidationError("Field display settings must be a valid DisplaySettings JSON object")
            }
            settings = decoded
        } else {
            settings = nil
        }
        if let settings {
            guard settings.left.isFinite, settings.left >= 0,
                settings.top.isFinite, settings.top >= 0,
                settings.width.isFinite, settings.width > 0,
                settings.height.isFinite, settings.height > 0,
                settings.fontSize.isFinite, settings.fontSize > 0
            else {
                throw ValidationError("Field display settings contain invalid geometry")
            }
        }
        return AssignmentFieldBody(
            signerId: field.signerId, fieldId: field.fieldId, displaySettings: settings, signAs: field.signAs,
            fieldName: field.fieldName, fieldRequired: field.fieldRequired)
    }
    return AssignmentEntryBody(pageId: entry.pageId, fields: fields)
}

// MARK: - SignAssignmentField

/// A single signed field placement payload sent by a signer.
@objcMembers
public final class SignAssignmentField: NSObject, Encodable {
    public let itemId: String
    public let fieldId: String
    public let pageId: String?
    /// Text representation for display. The request preserves the original scalar type.
    public let value: String
    private let wireValue: any Encodable & Sendable

    /// Creates a text or choice value for one assignment item.
    @objc public init(itemId: String, fieldId: String, pageId: String? = nil, value: String) {
        self.itemId = itemId
        self.fieldId = fieldId
        self.pageId = pageId
        self.value = value
        self.wireValue = value
    }

    /// Sends a JSON Boolean for a checkbox, including an explicit unchecked value.
    @objc public init(itemId: String, fieldId: String, pageId: String, checked: Bool) {
        self.itemId = itemId
        self.fieldId = fieldId
        self.pageId = pageId
        self.value = String(checked)
        self.wireValue = checked
    }

    /// Sends a decimal number, or explicit null to leave an optional item empty.
    @objc public init(itemId: String, fieldId: String, pageId: String, number: NSDecimalNumber?) {
        self.itemId = itemId
        self.fieldId = fieldId
        self.pageId = pageId
        self.value = number?.stringValue ?? ""
        self.wireValue = number?.decimalValue
    }

    enum CodingKeys: String, CodingKey { case itemId, fieldId, pageId, value }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(itemId, forKey: .itemId)
        try c.encode(fieldId, forKey: .fieldId)
        try c.encodeIfPresent(pageId, forKey: .pageId)
        try c.encode(wireValue, forKey: .value)
    }
}

extension SignAssignmentField: @unchecked Sendable {}

// MARK: - WhatsappNotification

/// A single WhatsApp notification record returned by
/// `GET /documents/{id}/assignments/{aid}/whatsapp-notifications`.
@objcMembers
public final class WhatsappNotification: NSObject {
    /// Unix seconds, derived from ``sentAtString``; zero when no timestamp is available.
    public let sentAt: Int
    /// The API's ISO-8601 send time, or a numeric string from older responses.
    public let sentAtString: String?
    /// Rendered header text.
    public let header: String?
    /// Rendered body text.
    public let body: String?
    /// Action buttons rendered in the message (only `text` is exposed).
    public let buttonTexts: [String]
    /// Recipient phone number (E.164).
    public let phoneNumber: String?
    /// ID of the signer that received the notification.
    public let signerId: String?

    init(
        sentAt: Int, header: String? = nil, body: String? = nil,
        buttonTexts: [String] = [], phoneNumber: String? = nil, signerId: String? = nil,
        sentAtString: String? = nil
    ) {
        self.sentAt = sentAt
        self.header = header
        self.body = body
        self.sentAtString = sentAtString
        self.buttonTexts = buttonTexts
        self.phoneNumber = phoneNumber
        self.signerId = signerId
    }
}

extension WhatsappNotification: @unchecked Sendable {}

extension WhatsappNotification: Decodable {
    enum CodingKeys: String, CodingKey {
        case sentAt = "sent_at"
        case header, body, buttons
        case phoneNumber = "phone_number"
        case signerId = "signer_id"
    }

    struct Button: Decodable { let text: String? }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let buttons = try c.decodeIfPresent([Button].self, forKey: .buttons) ?? []
        let sentAtString = try decodeFlexibleOptionalString(from: c, forKey: .sentAt)
        let formatter = ISO8601DateFormatter()
        let date = sentAtString.flatMap { value in
            if let date = formatter.date(from: value) { return date }
            formatter.formatOptions.insert(.withFractionalSeconds)
            return formatter.date(from: value)
        }
        self.init(
            sentAt: sentAtString.flatMap(Int.init) ?? date.map { Int($0.timeIntervalSince1970) } ?? 0,
            header: try c.decodeIfPresent(String.self, forKey: .header),
            body: try c.decodeIfPresent(String.self, forKey: .body),
            buttonTexts: buttons.compactMap(\.text),
            phoneNumber: try c.decodeIfPresent(String.self, forKey: .phoneNumber),
            signerId: try c.decodeIfPresent(String.self, forKey: .signerId),
            sentAtString: sentAtString
        )
    }
}

// MARK: - DeclineAssignmentPayload

/// Payload for `PUT /documents/{id}/assignments/{aid}/reject`.
@objcMembers
public final class DeclineAssignmentPayload: NSObject, Encodable {
    public let declineReason: String

    /// Creates a rejection payload with the signer's reason.
    @objc public init(declineReason: String) {
        self.declineReason = declineReason
    }

    enum CodingKeys: String, CodingKey { case declineReason = "decline_reason" }
}

extension DeclineAssignmentPayload: @unchecked Sendable {}

// MARK: - ResendNotificationResponse

/// Response returned when a signing notification is resent.
@objcMembers
public final class ResendNotificationResponse: NSObject {
    /// Present for an envelope reminder.
    public let envelopeId: String?
    public let isSent: Bool
    public let documentId: String?
    public let signerId: String?

    init(isSent: Bool, documentId: String? = nil, signerId: String? = nil, envelopeId: String? = nil) {
        self.envelopeId = envelopeId
        self.isSent = isSent
        self.documentId = documentId
        self.signerId = signerId
    }
}

extension ResendNotificationResponse: @unchecked Sendable {}

extension ResendNotificationResponse: Decodable {
    enum CodingKeys: String, CodingKey {
        case envelopeId = "envelope_id"
        case isSent = "is_sent"
        case documentId = "document_id"
        case signerId = "signer_id"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isSent: try c.decodeIfPresent(Bool.self, forKey: .isSent) ?? false,
            documentId: try c.decodeIfPresent(String.self, forKey: .documentId),
            signerId: try c.decodeIfPresent(String.self, forKey: .signerId),
            envelopeId: try c.decodeIfPresent(String.self, forKey: .envelopeId)
        )
    }
}
