import Foundation

// MARK: - WebhookEventType

/// Known webhook event type strings emitted by the Assinafy platform.
@objcMembers
public final class WebhookEventType: NSObject {
    @objc public static let documentUploaded = "document_uploaded"
    @objc public static let documentMetadataReady = "document_metadata_ready"
    @objc public static let documentPrepared = "document_prepared"
    @objc public static let assignmentCreated = "assignment_created"
    @objc public static let documentReady = "document_ready"
    @objc public static let signatureRequested = "signature_requested"
    @objc public static let signatureReminderSent = "signature_reminder_sent"
    @objc public static let signatureRequestDeliveryFailed = "signature_request_delivery_failed"
    @objc public static let signatureRequestDelivered = "signature_request_delivered"
    @objc public static let signatureRequestOpened = "signature_request_opened"
    @objc public static let documentExpiring = "document_expiring"
    @objc public static let documentExpired = "document_expired"
    @objc public static let documentApproved = "document_approved"
    @objc public static let approvalRejected = "approval_rejected"
    @objc public static let signerHandoff = "signer_handoff"
    @objc public static let signerReplaced = "signer_replaced"
    @objc public static let signerCreated = "signer_created"
    @objc public static let signerEmailVerified = "signer_email_verified"
    @objc public static let signerWhatsappVerified = "signer_whatsapp_verified"
    @objc public static let signerIdentityVerified = "signer_identity_verified"
    @objc public static let signerIdentityVerificationFailed = "signer_identity_verification_failed"
    @objc public static let signerIdentityReviewRequired = "signer_identity_review_required"
    @objc public static let signerIdentityReviewApproved = "signer_identity_review_approved"
    @objc public static let signerIdentityReviewRejected = "signer_identity_review_rejected"
    @objc public static let signerDataConfirmed = "signer_data_confirmed"
    @objc public static let signerViewedDocument = "signer_viewed_document"
    @objc public static let signerSignedDocument = "signer_signed_document"
    @objc public static let signerRejectedDocument = "signer_rejected_document"
    @objc public static let userRejectedDocument = "user_rejected_document"
    @objc public static let documentProcessingFailed = "document_processing_failed"
    @objc public static let templateCreated = "template_created"
    @objc public static let templateProcessed = "template_processed"
    @objc public static let templateProcessingFailed = "template_processing_failed"
    @objc public static let documentContractUpdated = "document_contract_updated"
    @objc public static let documentContractRenewalNotice = "document_contract_renewal_notice"
    @objc public static let documentContractExpiring = "document_contract_expiring"
    @objc public static let documentContractExpired = "document_contract_expired"
    @objc public static let documentContractRenewed = "document_contract_renewed"
    @objc public static let documentContractTerminated = "document_contract_terminated"
    @objc public static let documentContractAmended = "document_contract_amended"
    @objc public static let documentContractAmendmentUpdated = "document_contract_amendment_updated"

    /// The default set of events registered when none are specified.
    @objc public static let defaultEvents: [String] = [
        documentReady,
        documentPrepared,
        signerSignedDocument,
        signerRejectedDocument,
        documentProcessingFailed,
    ]
}

extension WebhookEventType: @unchecked Sendable {}

// MARK: - WebhookRegisterPayload

/// Payload for registering or updating a webhook subscription.
@objcMembers
public final class WebhookRegisterPayload: NSObject, Encodable {
    public let url: String
    public let email: String
    public let events: [String]
    public let isActive: Bool

    /// Creates a webhook registration payload.
    ///
    /// - Parameters:
    ///   - url: Delivery endpoint. New or changed URLs must use HTTPS and resolve to a public address.
    ///   - email: Contact email for delivery failure notifications.
    ///   - events: Specific event types to subscribe to. Defaults to ``WebhookEventType/defaultEvents``.
    ///   - isActive: Whether the subscription is active. Defaults to `true`.
    @objc public init(url: String, email: String, events: [String]? = nil, isActive: Bool = true) {
        self.url = url
        self.email = email
        self.events = events ?? WebhookEventType.defaultEvents
        self.isActive = isActive
    }

    enum CodingKeys: String, CodingKey {
        case url, email, events
        case isActive = "is_active"
    }
}

extension WebhookRegisterPayload: @unchecked Sendable {}

// MARK: - WebhookSubscription

/// The current webhook subscription configuration for a workspace.
@objcMembers
public final class WebhookSubscription: NSObject {
    public let id: String?
    public let url: String?
    public let email: String?
    public let events: [String]
    public let isActive: Bool
    /// Whether deliveries are paused after repeated failures.
    public let isHeld: Bool
    /// Unix timestamp when the pause began; `nil` while deliveries run.
    public let heldSince: NSNumber?
    public let createdAt: String?
    public let updatedAt: String?

    init(
        id: String? = nil, url: String?, email: String?, events: [String],
        isActive: Bool, createdAt: String? = nil, updatedAt: String? = nil,
        isHeld: Bool = false, heldSince: NSNumber? = nil
    ) {
        self.id = id
        self.url = url
        self.email = email
        self.events = events
        self.isActive = isActive
        self.isHeld = isHeld
        self.heldSince = heldSince
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension WebhookSubscription: @unchecked Sendable {}

extension WebhookSubscription: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, url, email, events
        case isActive = "is_active"
        case isHeld = "is_held"
        case heldSince = "held_since"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decodeIfPresent(String.self, forKey: .id),
            url: try c.decodeIfPresent(String.self, forKey: .url),
            email: try c.decodeIfPresent(String.self, forKey: .email),
            events: try c.decodeIfPresent([String].self, forKey: .events) ?? [],
            isActive: try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? false,
            createdAt: try c.decodeIfPresent(String.self, forKey: .createdAt),
            updatedAt: try c.decodeIfPresent(String.self, forKey: .updatedAt),
            isHeld: try c.decodeIfPresent(Bool.self, forKey: .isHeld) ?? false,
            heldSince: try c.decodeIfPresent(Int.self, forKey: .heldSince).map(NSNumber.init(value:))
        )
    }
}

// MARK: - WebhookEventTypeInfo

/// Metadata for a single webhook event type returned by the platform.
@objcMembers
public final class WebhookEventTypeInfo: NSObject {
    public let id: String
    public let eventDescription: String

    init(id: String, eventDescription: String) {
        self.id = id
        self.eventDescription = eventDescription
    }
}

extension WebhookEventTypeInfo: @unchecked Sendable {}

extension WebhookEventTypeInfo: Decodable {
    enum CodingKeys: String, CodingKey {
        case id
        case eventDescription = "description"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            eventDescription: try c.decodeIfPresent(String.self, forKey: .eventDescription) ?? ""
        )
    }
}

// MARK: - WebhookDispatch

/// A single webhook delivery attempt record.
@objcMembers
public final class WebhookDispatch: NSObject {
    /// Resource discriminator returned for a single dispatch history entry.
    public let resource: String?
    public let id: String
    public let event: String
    public let activityId: Int
    public let endpoint: String?
    /// ID of the ``WebhookEndpoint`` that received the delivery.
    public let endpointId: String?
    /// Lossless JSON object delivered to the webhook endpoint.
    @nonobjc public let payloadJSON: JSONValue?
    /// JSON object delivered to the webhook endpoint, or `nil` when unavailable.
    public let payload: [String: Any]?
    public let delivered: Bool
    /// Stable `webhook-id` shared by every attempt of this event to this endpoint.
    public let webhookId: String?
    /// One-based attempt number, when returned by the server.
    public let attempt: NSNumber?
    /// Delivery kind: `scheduled`, `probe`, or `manual`.
    public let kind: String?
    /// Whether the server will make another attempt after this one.
    public let willRetry: Bool
    /// Delivery duration in milliseconds, or nil when the attempt has no timing.
    public let durationMilliseconds: NSNumber?
    /// HTTP status returned by the endpoint, or `nil` when the connection failed.
    public let httpStatusCode: NSNumber?
    /// Compatibility view of ``httpStatusCode``; connection failures map to `0`.
    @available(*, deprecated, message: "Use httpStatusCode to distinguish a missing status from HTTP 0.")
    public var httpStatus: Int { httpStatusCode?.intValue ?? 0 }
    public let responseBody: String?
    public let deliveryError: String?
    /// ISO-8601 timestamp of the first delivery attempt (e.g. `2026-07-20T19:03:13Z`).
    public let createdAt: String?
    /// ISO-8601 timestamp of the most recent delivery attempt.
    public let updatedAt: String?

    init(
        resource: String? = nil, id: String, event: String, activityId: Int,
        endpoint: String? = nil, endpointId: String? = nil,
        payloadJSON: JSONValue? = nil, payload: [String: Any]? = nil,
        delivered: Bool, httpStatusCode: NSNumber? = nil, responseBody: String? = nil,
        deliveryError: String? = nil, createdAt: String? = nil, updatedAt: String? = nil,
        webhookId: String? = nil, attempt: NSNumber? = nil, kind: String? = nil,
        willRetry: Bool = false, durationMilliseconds: NSNumber? = nil
    ) {
        self.durationMilliseconds = durationMilliseconds
        self.resource = resource
        self.id = id
        self.event = event
        self.activityId = activityId
        self.endpoint = endpoint
        self.endpointId = endpointId
        self.payloadJSON = payloadJSON
        self.payload = payload
        self.delivered = delivered
        self.webhookId = webhookId
        self.attempt = attempt
        self.kind = kind
        self.willRetry = willRetry
        self.httpStatusCode = httpStatusCode
        self.responseBody = responseBody
        self.deliveryError = deliveryError
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension WebhookDispatch: @unchecked Sendable {}

extension WebhookDispatch: Decodable {
    enum CodingKeys: String, CodingKey {
        case resource, id, event, endpoint, payload, delivered, attempt, kind
        case webhookId = "webhook_id"
        case willRetry = "will_retry"
        case durationMilliseconds = "duration_ms"
        case activityId = "activity_id"
        case endpointId = "endpoint_id"
        case httpStatus = "http_status"
        case responseBody = "response_body"
        case deliveryError = "error"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let payloadJSON = try decodeJSONValue(from: c, forKey: .payload)
        let payload = try Self.decodePayload(payloadJSON)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            // Null once the activity behind the delivery no longer exists.
            event: try c.decodeIfPresent(String.self, forKey: .event) ?? "",
            activityId: try c.decodeIfPresent(Int.self, forKey: .activityId) ?? 0,
            endpoint: try c.decodeIfPresent(String.self, forKey: .endpoint),
            endpointId: try c.decodeIfPresent(String.self, forKey: .endpointId),
            payloadJSON: payloadJSON,
            payload: payload,
            delivered: try c.decode(Bool.self, forKey: .delivered),
            httpStatusCode: try c.decodeIfPresent(Int.self, forKey: .httpStatus).map {
                NSNumber(value: $0)
            },
            responseBody: try c.decodeIfPresent(String.self, forKey: .responseBody),
            deliveryError: try c.decodeIfPresent(String.self, forKey: .deliveryError),
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt),
            webhookId: try c.decodeIfPresent(String.self, forKey: .webhookId),
            attempt: try c.decodeIfPresent(Int.self, forKey: .attempt).map(NSNumber.init(value:)),
            kind: try c.decodeIfPresent(String.self, forKey: .kind),
            willRetry: try c.decodeIfPresent(Bool.self, forKey: .willRetry) ?? false,
            durationMilliseconds: try c.decodeIfPresent(Int.self, forKey: .durationMilliseconds).map(
                NSNumber.init(value:))
        )
    }

    private static func decodePayload(_ value: JSONValue?) throws -> [String: Any]? {
        guard let value, case .object = value.storage else { return nil }
        let data = try JSONEncoder.assinafy.encode(value)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

}

// MARK: - WebhookDispatchListParams

/// Filter and pagination parameters for ``WebhookResource/listDispatches(params:accountId:)``.
@objcMembers
public final class WebhookDispatchListParams: NSObject {
    public var page: Int
    public var perPage: Int
    public var event: String?
    public var delivered: Bool
    public var hasDeliveredFilter: Bool
    public var from: Int
    public var to: Int
    public var hasTimeFilter: Bool
    /// Only deliveries to this ``WebhookEndpoint/id``.
    public var endpointId: String?
    /// `created_at` or `delivered`; prefix with a minus for descending order.
    public var sort: String?

    /// Creates webhook-dispatch pagination and optional filters.
    /// - Parameters:
    ///   - page: One-based page number.
    ///   - perPage: Maximum dispatches per page.
    ///   - event: Optional webhook event name.
    ///   - delivered: Delivery state used when `hasDeliveredFilter` is `true`.
    ///   - hasDeliveredFilter: Whether to include the delivery-state filter.
    ///   - from: Inclusive Unix-time lower bound.
    ///   - to: Inclusive Unix-time upper bound.
    ///   - hasTimeFilter: Whether to include supplied time bounds.
    @objc public init(
        page: Int = 0,
        perPage: Int = 0,
        event: String? = nil,
        delivered: Bool = false,
        hasDeliveredFilter: Bool = false,
        from: Int = 0,
        to: Int = 0,
        hasTimeFilter: Bool = false
    ) {
        self.page = page
        self.perPage = perPage
        self.event = event
        self.delivered = delivered
        self.hasDeliveredFilter = hasDeliveredFilter
        self.from = from
        self.to = to
        self.hasTimeFilter = hasTimeFilter
    }

    func toQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if page > 0 { items.append(.init(name: "page", value: "\(page)")) }
        if perPage > 0 { items.append(.init(name: "per-page", value: "\(perPage)")) }
        if let e = event { items.append(.init(name: "event", value: e)) }
        if let endpointId { items.append(.init(name: "endpoint_id", value: endpointId)) }
        if let sort, !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if hasDeliveredFilter {
            items.append(.init(name: "delivered", value: delivered ? "true" : "false"))
        }
        if hasTimeFilter {
            if from > 0 { items.append(.init(name: "from", value: "\(from)")) }
            if to > 0 { items.append(.init(name: "to", value: "\(to)")) }
        }
        return items
    }
}

extension WebhookDispatchListParams: @unchecked Sendable {}

// MARK: - WebhookEndpoint

/// A URL that receives the workspace's webhook events.
///
/// A workspace has one endpoint, or up to three on paid plans. Every active
/// endpoint subscribed to an event receives it.
@objcMembers
public final class WebhookEndpoint: NSObject {
    public let id: String
    /// Returned when creation or an update generates a signing secret. Save on your webhook server.
    public let secret: String?
    /// Label that tells endpoints apart.
    public let name: String?
    public let url: String
    /// Contact email for delivery-failure notices.
    public let email: String
    public let events: [String]
    public let isActive: Bool
    /// Whether deliveries carry a `webhook-signature` header (see ``WebhookSignature``).
    public let signingEnabled: Bool
    /// Whether deliveries are paused after repeated failures.
    public let isHeld: Bool
    /// Unix timestamp when the pause began; `nil` while deliveries run.
    public let heldSince: NSNumber?
    public let createdAt: String?
    public let updatedAt: String?

    init(
        id: String, name: String?, url: String, email: String, events: [String],
        isActive: Bool, signingEnabled: Bool, createdAt: String?, updatedAt: String?, secret: String? = nil,
        isHeld: Bool = false, heldSince: NSNumber? = nil
    ) {
        self.secret = secret
        self.id = id
        self.name = name
        self.url = url
        self.email = email
        self.events = events
        self.isActive = isActive
        self.signingEnabled = signingEnabled
        self.isHeld = isHeld
        self.heldSince = heldSince
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension WebhookEndpoint: @unchecked Sendable {}

extension WebhookEndpoint: Decodable {
    enum CodingKeys: String, CodingKey {
        case id, name, url, email, events, secret
        case isActive = "is_active"
        case signingEnabled = "signing_enabled"
        case isHeld = "is_held"
        case heldSince = "held_since"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: try c.decodeIfPresent(String.self, forKey: .name),
            url: try c.decodeIfPresent(String.self, forKey: .url) ?? "",
            email: try c.decodeIfPresent(String.self, forKey: .email) ?? "",
            events: try c.decodeIfPresent([String].self, forKey: .events) ?? [],
            isActive: try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? false,
            signingEnabled: try c.decodeIfPresent(Bool.self, forKey: .signingEnabled) ?? false,
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt),
            secret: try c.decodeIfPresent(String.self, forKey: .secret),
            isHeld: try c.decodeIfPresent(Bool.self, forKey: .isHeld) ?? false,
            heldSince: try c.decodeIfPresent(Int.self, forKey: .heldSince).map(NSNumber.init(value:))
        )
    }
}

// MARK: - CreateWebhookEndpointPayload

/// Payload for ``WebhookResource/createEndpoint(_:accountId:)``.
@objcMembers
public final class CreateWebhookEndpointPayload: NSObject, Encodable {
    public let url: String
    public let email: String
    public let events: [String]
    public let name: String?
    public let isActive: Bool
    public let signingEnabled: Bool

    /// Creates an endpoint registration.
    ///
    /// - Parameters:
    ///   - url: HTTPS URL resolving to a public address. Must differ from the workspace's other endpoints.
    ///   - email: Contact email for delivery-failure notices.
    ///   - events: Event types to deliver. Defaults to ``WebhookEventType/defaultEvents``.
    ///   - name: Optional label that tells endpoints apart.
    ///   - isActive: Whether events are delivered. Defaults to `true`.
    ///   - signingEnabled: Sign deliveries with a Standard Webhooks signature. Defaults to `false`.
    @objc public init(
        url: String, email: String, events: [String]? = nil, name: String? = nil,
        isActive: Bool = true, signingEnabled: Bool = false
    ) {
        self.url = url
        self.email = email
        self.events = events ?? WebhookEventType.defaultEvents
        self.name = name
        self.isActive = isActive
        self.signingEnabled = signingEnabled
    }

    enum CodingKeys: String, CodingKey {
        case url, email, events, name
        case isActive = "is_active"
        case signingEnabled = "signing_enabled"
    }
}

extension CreateWebhookEndpointPayload: @unchecked Sendable {}

// MARK: - UpdateWebhookEndpointPayload

/// Partial update for ``WebhookResource/updateEndpoint(id:_:accountId:)``; `nil` values are omitted.
///
/// Turning ``signingEnabled`` on generates a secret when the endpoint has none and
/// keeps the current one otherwise; turning it off discards the secret. An update
/// that turns signing on returns the new secret once in ``WebhookEndpoint/secret``.
@objcMembers
public final class UpdateWebhookEndpointPayload: NSObject, Encodable {
    public let url: String?
    public let email: String?
    public let events: [String]?
    public let name: String?
    public let isActive: NSNumber?
    public let signingEnabled: NSNumber?

    /// Creates a partial endpoint update; `nil` values are omitted.
    @objc public init(
        url: String? = nil, email: String? = nil, events: [String]? = nil,
        name: String? = nil, isActive: NSNumber? = nil, signingEnabled: NSNumber? = nil
    ) {
        self.url = url
        self.email = email
        self.events = events
        self.name = name
        self.isActive = isActive
        self.signingEnabled = signingEnabled
    }

    var isEmpty: Bool {
        url == nil && email == nil && events == nil && name == nil && isActive == nil && signingEnabled == nil
    }

    enum CodingKeys: String, CodingKey {
        case url, email, events, name
        case isActive = "is_active"
        case signingEnabled = "signing_enabled"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encodeIfPresent(email, forKey: .email)
        try c.encodeIfPresent(events, forKey: .events)
        try c.encodeIfPresent(name, forKey: .name)
        if let value = isActive { try c.encode(value.boolValue, forKey: .isActive) }
        if let value = signingEnabled { try c.encode(value.boolValue, forKey: .signingEnabled) }
    }
}

extension UpdateWebhookEndpointPayload: @unchecked Sendable {}

/// `{ "secret": "whsec_…" }` returned by the signing-secret routes.
struct WebhookSigningSecret: Decodable, Sendable {
    let secret: String
}

/// A rotated webhook signing secret and the optional overlap expiry for the replaced secret.
@objcMembers
public final class WebhookSigningSecretRotation: NSObject, Decodable {
    public let secret: String
    public let previousSecretExpiresAt: String?

    enum CodingKeys: String, CodingKey {
        case secret
        case previousSecretExpiresAt = "previous_secret_expires_at"
    }
}

extension WebhookSigningSecretRotation: @unchecked Sendable {}
