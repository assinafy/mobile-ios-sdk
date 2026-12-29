import Foundation

// MARK: - Tag

/// Workspace-scoped label that can be attached to documents and templates.
///
/// Full tag responses include timestamps. Inline tag responses embedded in
/// document and template payloads usually include only `id`, `name`, and
/// `color`.
@objcMembers
public final class Tag: NSObject {
    public private(set) var inUse: NSNumber?
    public private(set) var defaultForTemplatesCount: NSNumber?
    public private(set) var templatesCount: NSNumber?
    public private(set) var documentsCount: NSNumber?
    /// Resource discriminator returned by the API when present.
    public let resource: String?
    public let id: String
    public let name: String
    public let color: String?
    public let createdAt: String?
    public let updatedAt: String?

    init(
        resource: String? = nil, id: String, name: String, color: String? = nil,
        createdAt: String? = nil, updatedAt: String? = nil
    ) {
        self.resource = resource
        self.id = id
        self.name = name
        self.color = color
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension Tag: @unchecked Sendable {}

extension Tag: Decodable {
    enum CodingKeys: String, CodingKey {
        case inUse = "in_use"
        case defaultForTemplatesCount = "default_for_templates_count"
        case templatesCount = "templates_count"
        case documentsCount = "documents_count"
        case resource, id, name, color
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public convenience init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            resource: try c.decodeIfPresent(String.self, forKey: .resource),
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            color: try c.decodeIfPresent(String.self, forKey: .color),
            createdAt: try decodeFlexibleOptionalString(from: c, forKey: .createdAt),
            updatedAt: try decodeFlexibleOptionalString(from: c, forKey: .updatedAt)
        )
        documentsCount = try c.decodeIfPresent(Int.self, forKey: .documentsCount).map { NSNumber(value: $0) }
        templatesCount = try c.decodeIfPresent(Int.self, forKey: .templatesCount).map { NSNumber(value: $0) }
        defaultForTemplatesCount = try c.decodeIfPresent(Int.self, forKey: .defaultForTemplatesCount).map {
            NSNumber(value: $0)
        }
        inUse = try c.decodeIfPresent(Bool.self, forKey: .inUse).map { NSNumber(value: $0) }
    }
}

// MARK: - Tag Payloads

/// Query parameters for listing workspace tags.
@objcMembers
public final class TagListParams: NSObject {
    public var search: String?
    /// Optional usage flags and counts. These require visibility across all teams.
    public var expand: [String] = []
    /// `name`, `created_at` or `updated_at`; prefix with a minus for descending order.
    public var sort: String?
    /// One-based page number; zero uses the server default.
    public var page = 0
    /// Page size, at most 50; zero uses the server default of 20.
    public var perPage = 0

    /// Creates an optional free-text tag search.
    @objc public init(search: String? = nil) {
        self.search = search
    }

    func toQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let search, !search.isEmpty {
            items.append(.init(name: "search", value: search))
        }
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        if let sort, !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if page > 0 { items.append(.init(name: "page", value: "\(page)")) }
        if perPage > 0 { items.append(.init(name: "per-page", value: "\(perPage)")) }
        return items
    }
}

extension TagListParams: @unchecked Sendable {}

/// Payload for `POST /accounts/{account_id}/tags`.
@objcMembers
public final class CreateTagPayload: NSObject, Encodable {
    public let name: String
    public let color: String?
    /// Send a new value for each tag, and the same value when retrying after a lost response.
    public var idempotencyKey: String?

    enum CodingKeys: String, CodingKey { case name, color }

    /// Creates a tag with an optional color value.
    @objc public init(name: String, color: String? = nil) {
        self.name = name
        self.color = color
    }
}

extension CreateTagPayload: @unchecked Sendable {}

/// Payload for `PUT /accounts/{account_id}/tags/{tag_id}`.
@objcMembers
public final class UpdateTagPayload: NSObject, Encodable {
    public let name: String?
    public let color: String?
    public let clearsColor: Bool

    /// Creates a tag update payload.
    ///
    /// - Parameters:
    ///   - name: New tag name, or `nil` to leave unchanged.
    ///   - color: New 6-character hex color, with or without `#`.
    ///   - clearsColor: Encodes `color: null` when `true`.
    @objc public init(name: String? = nil, color: String? = nil, clearsColor: Bool = false) {
        self.name = name
        self.color = color
        self.clearsColor = clearsColor
    }

    enum CodingKeys: String, CodingKey {
        case name, color
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        if clearsColor {
            try c.encodeNil(forKey: .color)
        } else {
            try c.encodeIfPresent(color, forKey: .color)
        }
    }
}

extension UpdateTagPayload: @unchecked Sendable {}

struct TagNamesPayload: Encodable {
    let tags: [String]
}

/// A `2xx` without the flag still means the operation succeeded.
struct TagDeleteResponse: Decodable {
    let deleted: Bool
    init(from decoder: Decoder) throws {
        deleted = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Bool.self, forKey: .deleted) ?? true
    }
    enum CodingKeys: String, CodingKey { case deleted }
}

struct TagDetachResponse: Decodable {
    let detached: Bool
    init(from decoder: Decoder) throws {
        detached = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(Bool.self, forKey: .detached) ?? true
    }
    enum CodingKeys: String, CodingKey { case detached }
}
