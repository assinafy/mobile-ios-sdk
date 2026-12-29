import Foundation

// MARK: - TemplateRole

/// A named role defined within a document template.
@objcMembers
public final class TemplateRole: NSObject {
    public let id: String
    public let name: String
    public let assignmentType: String?
    public let createdAt: String?
    public let updatedAt: String?

    init(id: String, name: String, assignmentType: String? = nil, createdAt: String? = nil, updatedAt: String? = nil) {
        self.id = id
        self.name = name
        self.assignmentType = assignmentType
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension TemplateRole: @unchecked Sendable {}

extension TemplateRole: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, name
        case assignmentType = "assignment_type"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            assignmentType: try c.decodeIfPresent(String.self, forKey: .assignmentType),
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt)
        )
    }
}

// MARK: - TemplateFieldPlacement

/// Field placement configured on a template page.
@objcMembers
public final class TemplateFieldPlacement: NSObject {
    public let id: String
    public let fieldId: String
    public let roleId: String
    public let label: String?
    /// Lossless rendering metadata returned by the API.
    @nonobjc public let displaySettingsJSON: JSONValue?
    /// String compatibility view of ``displaySettingsJSON``.
    public let displaySettings: String?
    public let createdAt: String?
    public let updatedAt: String?

    init(
        id: String, fieldId: String, roleId: String, label: String? = nil,
        displaySettingsJSON: JSONValue? = nil, displaySettings: String? = nil,
        createdAt: String? = nil, updatedAt: String? = nil
    ) {
        self.id = id
        self.fieldId = fieldId
        self.roleId = roleId
        self.label = label
        self.displaySettingsJSON = displaySettingsJSON
        self.displaySettings = displaySettings
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension TemplateFieldPlacement: @unchecked Sendable {}

extension TemplateFieldPlacement: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, label
        case fieldId = "field_id"
        case roleId = "role_id"
        case displaySettings = "display_settings"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let displaySettingsJSON = try decodeJSONValue(from: c, forKey: .displaySettings)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            fieldId: try c.decode(String.self, forKey: .fieldId),
            roleId: try c.decode(String.self, forKey: .roleId),
            label: try c.decodeIfPresent(String.self, forKey: .label),
            displaySettingsJSON: displaySettingsJSON,
            displaySettings: displaySettingsJSON?.stringValue,
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt)
        )
    }
}

// MARK: - TemplatePage

/// Rendered page metadata for a template.
@objcMembers
public final class TemplatePage: NSObject {
    public let id: String
    public let number: Int
    public let height: Int
    public let width: Int
    public let downloadUrl: String
    public let fields: [TemplateFieldPlacement]

    init(
        id: String, number: Int, height: Int, width: Int,
        downloadUrl: String, fields: [TemplateFieldPlacement] = []
    ) {
        self.id = id
        self.number = number
        self.height = height
        self.width = width
        self.downloadUrl = downloadUrl
        self.fields = fields
    }
}

extension TemplatePage: @unchecked Sendable {}

extension TemplatePage: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, number, height, width, fields
        case downloadUrl = "download_url"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            number: try c.decode(Int.self, forKey: .number),
            height: try c.decode(Int.self, forKey: .height),
            width: try c.decode(Int.self, forKey: .width),
            downloadUrl: try c.decode(String.self, forKey: .downloadUrl),
            fields: try c.decodeIfPresent([TemplateFieldPlacement].self, forKey: .fields) ?? []
        )
    }
}

// MARK: - TemplateListItem

/// A template summary item in a paginated list response.
@objcMembers
public final class TemplateListItem: NSObject {
    /// Resource discriminator returned by the API when present.
    public let resource: String?
    public let id: String
    public let name: String
    /// Uploaded file name. New documents default to the template name.
    public let documentName: String?
    /// Default invitation message attached to documents instantiated from this template.
    public let message: String?
    public let status: String
    public let accountId: String?
    public let teamId: String?
    public let createdAt: String
    public let updatedAt: String?
    public let pages: [TemplatePage]
    public let roles: [TemplateRole]
    public let tags: [Tag]
    /// Tags applied to documents instantiated from this template.
    public let defaultDocumentTags: [Tag]

    init(
        resource: String? = nil, id: String, name: String,
        documentName: String? = nil, message: String? = nil,
        status: String, accountId: String? = nil, teamId: String? = nil,
        createdAt: String, updatedAt: String? = nil,
        pages: [TemplatePage] = [], roles: [TemplateRole] = [], tags: [Tag] = [], defaultDocumentTags: [Tag] = []
    ) {
        self.resource = resource
        self.id = id
        self.name = name
        self.documentName = documentName
        self.message = message
        self.status = status
        self.accountId = accountId
        self.teamId = teamId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.defaultDocumentTags = defaultDocumentTags
        self.pages = pages
        self.roles = roles
        self.tags = tags
    }
}

extension TemplateListItem: @unchecked Sendable {}

extension TemplateListItem: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, name, message, status, pages, roles, tags
        case defaultDocumentTags = "default_document_tags"
        case documentName = "document_name"
        case accountId = "account_id"
        case teamId = "team_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            documentName: try c.decodeIfPresent(String.self, forKey: .documentName),
            message: try c.decodeIfPresent(String.self, forKey: .message),
            status: try c.decode(String.self, forKey: .status),
            accountId: try c.decodeIfPresent(String.self, forKey: .accountId),
            teamId: try c.decodeIfPresent(String.self, forKey: .teamId),
            createdAt: try decodeFlexibleString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt),
            pages: try c.decodeIfPresent([TemplatePage].self, forKey: .pages) ?? [],
            roles: try c.decodeIfPresent([TemplateRole].self, forKey: .roles) ?? [],
            tags: try c.decodeIfPresent([Tag].self, forKey: .tags) ?? [],
            defaultDocumentTags: try c.decodeIfPresent([Tag].self, forKey: .defaultDocumentTags) ?? []
        )
    }
}

// MARK: - TemplateDetails

/// Full template details, including role definitions.
@objcMembers
public final class TemplateDetails: NSObject {
    /// Resource discriminator returned by the API.
    public let resource: String?
    public let id: String
    public let name: String
    public let status: String
    public let accountId: String?
    public let teamId: String?
    /// Uploaded file name. New documents default to the template name.
    public let documentName: String?
    /// Default invitation message attached to documents instantiated from this template.
    public let message: String?
    public let roles: [TemplateRole]?
    public let pages: [TemplatePage]
    public let tags: [Tag]
    public let defaultDocumentTags: [Tag]
    public let createdAt: String
    public let updatedAt: String?

    init(
        resource: String? = nil, id: String, name: String, status: String, accountId: String? = nil,
        teamId: String? = nil,
        documentName: String? = nil, message: String? = nil,
        roles: [TemplateRole]? = nil, pages: [TemplatePage] = [], tags: [Tag] = [],
        defaultDocumentTags: [Tag] = [], createdAt: String, updatedAt: String? = nil
    ) {
        self.resource = resource
        self.id = id
        self.name = name
        self.status = status
        self.accountId = accountId
        self.teamId = teamId
        self.documentName = documentName
        self.message = message
        self.roles = roles
        self.pages = pages
        self.tags = tags
        self.defaultDocumentTags = defaultDocumentTags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension TemplateDetails: @unchecked Sendable {}

extension TemplateDetails: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, name, status, roles, message, pages, tags
        case accountId = "account_id"
        case teamId = "team_id"
        case documentName = "document_name"
        case defaultDocumentTags = "default_document_tags"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            status: try c.decode(String.self, forKey: .status),
            accountId: try c.decodeIfPresent(String.self, forKey: .accountId),
            teamId: try c.decodeIfPresent(String.self, forKey: .teamId),
            documentName: try c.decodeIfPresent(String.self, forKey: .documentName),
            message: try c.decodeIfPresent(String.self, forKey: .message),
            roles: try c.decodeIfPresent([TemplateRole].self, forKey: .roles),
            pages: try c.decodeIfPresent([TemplatePage].self, forKey: .pages) ?? [],
            tags: try c.decodeIfPresent([Tag].self, forKey: .tags) ?? [],
            defaultDocumentTags: try c.decodeIfPresent([Tag].self, forKey: .defaultDocumentTags) ?? [],
            createdAt: try decodeFlexibleString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt)
        )
    }
}

// MARK: - TemplateSigner

/// Maps a signer to a template role when creating a document from a template.
@objcMembers
public final class TemplateSigner: NSObject, Encodable {
    /// Requires the Embed feature; mint a session instead of using a signing link.
    public var embedded: Bool = false
    /// The capacity printed on the certificate for this role.
    public var signAs: String?
    public let roleId: String
    public let id: String?
    /// Reuses or creates a signer by email when no ID is supplied.
    public let email: String?
    /// Full name for a signer created from email.
    public let name: String?
    /// WhatsApp number for a signer created from email.
    public let whatsappPhoneNumber: String?
    public let verificationMethod: String?
    public let notificationMethods: [String]?
    public let step: NSNumber?

    /// Creates a signer-to-role mapping for template document creation.
    /// - Parameters:
    ///   - roleId: Template role ID.
    ///   - id: Signer ID; required when creating a document.
    ///   - verificationMethod: Optional verification method.
    ///   - notificationMethods: Optional notification channels.
    ///   - step: Optional one-based signing order.
    @objc public init(
        roleId: String,
        id: String? = nil,
        verificationMethod: String? = nil,
        notificationMethods: [String]? = nil,
        step: NSNumber? = nil
    ) {
        self.email = nil
        self.name = nil
        self.whatsappPhoneNumber = nil
        self.roleId = roleId
        self.id = id
        self.verificationMethod = verificationMethod
        self.notificationMethods = notificationMethods
        self.step = step
    }

    /// Maps a template role to an existing or new signer by email.
    /// The server reuses a matching signer; name and phone apply only to a newly created signer.
    @objc(initWithRoleId:email:name:whatsappPhoneNumber:verificationMethod:notificationMethods:step:)
    public init(
        roleId: String,
        email: String,
        name: String? = nil,
        whatsappPhoneNumber: String? = nil,
        verificationMethod: String? = nil,
        notificationMethods: [String]? = nil,
        step: NSNumber? = nil
    ) {
        self.roleId = roleId
        self.id = nil
        self.email = email
        self.name = name
        self.whatsappPhoneNumber = whatsappPhoneNumber
        self.verificationMethod = verificationMethod
        self.notificationMethods = notificationMethods
        self.step = step
    }

    /// Creates a signer-to-role mapping with typed verification and
    /// notification methods.
    ///
    /// Prefer this over the raw-string initializer: the API matches these
    /// values exactly, so a typo is only caught by the server.
    ///
    /// - Parameters:
    ///   - roleId: Template role ID.
    ///   - id: Signer ID; required when creating a document.
    ///   - verification: Inferred from the notification channel. Both default to email. A digital-certificate signer
    ///     requires a template with no placed signer fields.
    ///   - notifications: One matching channel. Omit or pass an empty list to infer it.
    ///   - step: Optional one-based signing order. A
    ///     ``SignerVerificationMethod/digitalCertificate`` signer must be alone
    ///     in their step.
    public convenience init(
        roleId: String,
        id: String? = nil,
        verification: SignerVerificationMethod?,
        notifications: [SignerNotificationMethod]? = nil,
        step: Int? = nil
    ) {
        self.init(
            roleId: roleId,
            id: id,
            verificationMethod: verification?.rawValue,
            notificationMethods: notifications?.map(\.rawValue),
            step: step.map(NSNumber.init(value:))
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, email, name, embedded
        case whatsappPhoneNumber = "whatsapp_phone_number"
        case roleId = "role_id"
        case signAs = "sign_as"
        case verificationMethod = "verification_method"
        case notificationMethods = "notification_methods"
        case step
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(roleId, forKey: .roleId)
        try c.encodeIfPresent(signAs, forKey: .signAs)
        if embedded { try c.encode(true, forKey: .embedded) }
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(email, forKey: .email)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(whatsappPhoneNumber, forKey: .whatsappPhoneNumber)
        try c.encodeIfPresent(verificationMethod, forKey: .verificationMethod)
        try c.encodeIfPresent(notificationMethods, forKey: .notificationMethods)
        if let step { try c.encode(step.intValue, forKey: .step) }
    }
}

extension TemplateSigner: @unchecked Sendable {}

extension TemplateSigner {
    /// Validates the fields required when actually creating a document.
    func validateForDocumentCreation() throws {
        try validateRoleId()
        try validateSignerDelivery(
            verificationMethod: verificationMethod,
            notificationMethods: notificationMethods
        )
        if let step, step != NSNumber(value: step.intValue) {
            throw ValidationError("Signing steps must be integers")
        }
        if embedded,
            let verificationMethod,
            verificationMethod != SignerVerificationMethod.email.rawValue,
            verificationMethod != SignerVerificationMethod.whatsapp.rawValue
        {
            throw ValidationError("Embedded signers require Email or Whatsapp verification")
        }
        if let id {
            guard !id.isBlank else { throw ValidationError("Signer ID cannot be empty") }
        } else if let email {
            try validateEmail(email)
        } else {
            throw ValidationError("Signer ID or email is required for template document creation")
        }
    }

    /// Builds the narrower signer object accepted by the cost-estimate endpoint.
    /// Signer identity is omitted from this payload.
    func costEstimatePayload() throws -> TemplateSignerCostEstimatePayload {
        try validateRoleId()
        try validateSignerDelivery(
            verificationMethod: verificationMethod,
            notificationMethods: notificationMethods
        )
        return TemplateSignerCostEstimatePayload(
            roleId: roleId, signAs: signAs,
            verificationMethod: verificationMethod,
            notificationMethods: notificationMethods,
            step: step?.intValue, embedded: embedded ? true : nil
        )
    }

    private func validateRoleId() throws {
        if signAs?.isBlank == true { throw ValidationError("Signing capacity cannot be blank") }
        guard !roleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Template role ID is required")
        }
    }
}

/// Internal request shape for template cost estimates.
struct TemplateSignerCostEstimatePayload: Encodable, Sendable {
    let roleId: String
    let signAs: String?
    let verificationMethod: String?
    let notificationMethods: [String]?
    let step: Int?
    let embedded: Bool?

    enum CodingKeys: String, CodingKey {
        case step, embedded
        case roleId = "role_id"
        case signAs = "sign_as"
        case verificationMethod = "verification_method"
        case notificationMethods = "notification_methods"
    }
}

// MARK: - UpdateTemplatePayload

/// Payload for `PUT /accounts/{accountId}/templates/{templateId}`.
///
/// Only provide the fields you wish to change; omitted fields are left
/// unchanged on the server.
@objcMembers
public final class UpdateTemplatePayload: NSObject, Encodable {
    /// Template display name.
    public let name: String?
    /// Uploaded file name. The template name supplies the default for new documents.
    public let documentName: String?
    /// Default invitation message sent with documents created from this template.
    public let message: String?

    /// Creates a partial template update; omitted values remain unchanged.
    @objc public init(
        name: String? = nil,
        documentName: String? = nil,
        message: String? = nil
    ) {
        self.name = name
        self.documentName = documentName
        self.message = message
    }

    enum CodingKeys: String, CodingKey {
        case name, message
        case documentName = "document_name"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(documentName, forKey: .documentName)
        try c.encodeIfPresent(message, forKey: .message)
    }
}

extension UpdateTemplatePayload: @unchecked Sendable {}

// MARK: - CreateDocumentFromTemplateOptions

/// Options when creating a document from a template.
@objcMembers
public final class CreateDocumentFromTemplateOptions: NSObject {
    /// A filed template supplies its own team. Otherwise nil shares the new document workspace-wide.
    public var teamId: String?
    /// Reuse this key after an uncertain creation result; never reuse it for another document.
    public var idempotencyKey: String?
    /// Optional non-negative credit ceiling.
    public var maxTotalCredits: NSDecimalNumber?
    /// Require a saved signature image on the created assignment. Nil omits the setting.
    public var requireSignatureImage: NSNumber?
    /// Hide the signers from each other. Requires a paid plan and no certificate signers. Nil omits the setting.
    public var hideSigners: NSNumber?
    /// Also hide how many signers there are. Requires ``hideSigners``. Nil omits the setting.
    public var hideSignerCount: NSNumber?
    public var name: String?
    public var message: String?
    public var expiresAt: String?
    public var editorFields: [TemplateEditorField]
    public var tags: [String]

    /// Creates options for a document instantiated from a template.
    @objc public init(
        name: String? = nil,
        message: String? = nil,
        expiresAt: String? = nil,
        editorFields: [TemplateEditorField] = [],
        tags: [String] = []
    ) {
        self.name = name
        self.message = message
        self.expiresAt = expiresAt
        self.editorFields = editorFields
        self.tags = tags
    }
}

extension CreateDocumentFromTemplateOptions: @unchecked Sendable {}

extension CreateDocumentFromTemplateOptions {
    func validatePrivacy(for signers: [TemplateSigner]) throws {
        try validateSignerPrivacy(
            hideSigners: hideSigners?.boolValue, hideSignerCount: hideSignerCount?.boolValue,
            verificationMethods: signers.map(\.verificationMethod))
    }
}

// MARK: - TemplateListParams

/// Query parameters for `GET /accounts/{account_id}/templates`.
@objcMembers
public final class TemplateListParams: NSObject {
    /// Comma-separated statuses, such as Ready or Processing.
    public var status: String?
    public var search: String?
    /// The template must carry every listed tag.
    public var tagIds: [String]
    /// Sort by name or updated_at. Prefix with a minus for descending order.
    public var sort: String?
    public var page: Int
    public var perPage: Int
    /// `default_document_tags` adds those tags to each template.
    public var expand: [String] = []

    /// Creates filters with server pagination defaults.
    @objc public init(
        status: String? = nil,
        search: String? = nil,
        tagIds: [String] = [],
        sort: String? = nil
    ) {
        self.status = status
        self.search = search
        self.tagIds = tagIds
        self.sort = sort
        self.page = 0
        self.perPage = 0
    }

    /// Creates filters with explicit pagination.
    @objc(initWithStatus:search:tagIds:sort:page:perPage:)
    public init(
        status: String? = nil,
        search: String? = nil,
        tagIds: [String] = [],
        sort: String? = nil,
        page: Int,
        perPage: Int
    ) {
        self.status = status
        self.search = search
        self.tagIds = tagIds
        self.sort = sort
        self.page = page
        self.perPage = perPage
    }

    func toQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let status, !status.isEmpty { items.append(.init(name: "status", value: status)) }
        if let search, !search.isEmpty { items.append(.init(name: "search", value: search)) }
        if !tagIds.isEmpty { items.append(.init(name: "tags", value: tagIds.joined(separator: ","))) }
        if let sort, !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if page > 0 { items.append(.init(name: "page", value: "\(page)")) }
        if perPage > 0 { items.append(.init(name: "per-page", value: "\(perPage)")) }
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        return items
    }
}

extension TemplateListParams: @unchecked Sendable {}

// MARK: - TemplateEditorField

/// Editor-field value supplied when creating a document from a template.
@objcMembers
public final class TemplateEditorField: NSObject, Encodable {
    public let fieldId: String
    public let value: String
    private let number: NSNumber?

    /// Creates one template editor-field value.
    @objc public init(fieldId: String, value: String) {
        self.fieldId = fieldId
        self.value = value
        number = nil
    }

    /// Creates a number, or a checked checkbox from a Boolean `true`. Omit an unchecked checkbox.
    @objc public init(fieldId: String, number: NSNumber) {
        self.fieldId = fieldId
        value = number.stringValue
        self.number = number
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(fieldId, forKey: .fieldId)
        guard let number else { return try c.encode(value, forKey: .value) }
        guard CFGetTypeID(number) == CFBooleanGetTypeID() else {
            return try c.encode(number.decimalValue, forKey: .value)
        }
        guard number.boolValue else { throw ValidationError("Omit the editor field of an unchecked checkbox") }
        try c.encode(true, forKey: .value)
    }

    enum CodingKeys: String, CodingKey {
        case fieldId = "field_id"
        case value
    }
}

extension TemplateEditorField: @unchecked Sendable {}
