import Foundation

/// A workspace team. Owners retain access under either visibility rule.
@objcMembers
public final class Team: NSObject, Decodable {
    public let id: String
    public let name: String
    /// "team" shares documents with members. "sender" limits members to their own sends.
    public let visibility: String
    public let memberIds: [String]
    public let createdAt: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, visibility
        case memberIds = "member_ids"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        visibility = try c.decode(String.self, forKey: .visibility)
        memberIds = try c.decodeIfPresent([String].self, forKey: .memberIds) ?? []
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

extension Team: @unchecked Sendable {}

/// Counts returned after moving all content out of one team.
@objcMembers
public final class TeamMoveResult: NSObject, Decodable {
    public let documents: Int
    public let envelopes: Int
    public let templates: Int

    enum CodingKeys: String, CodingKey { case documents, envelopes, templates }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        documents = try c.decode(Int.self, forKey: .documents)
        envelopes = try c.decode(Int.self, forKey: .envelopes)
        templates = try c.decodeIfPresent(Int.self, forKey: .templates) ?? 0
    }
}

extension TeamMoveResult: @unchecked Sendable {}

/// An integration grant and its visibility across teams.
@objcMembers
public final class TeamGrant: NSObject, Decodable {
    public let id: String
    public let client: String?
    public let workspaceWide: Bool

    enum CodingKeys: String, CodingKey {
        case id, client
        case workspaceWide = "workspace_wide"
    }
}

extension TeamGrant: @unchecked Sendable {}

/// Access flags only. True grants visibility across every team in the workspace.
@objcMembers
public final class TeamCredentialReach: NSObject, Decodable {
    /// Included when adding members.
    public let userId: String?
    public let apiKey: Bool
    public let oauthGrants: [TeamGrant]

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case apiKey = "api_key"
        case oauthGrants = "oauth_grants"
    }
}

extension TeamCredentialReach: @unchecked Sendable {}

/// The updated team and access flags for added members. OAuth callers receive an empty array.
@objcMembers
public final class TeamMembership: NSObject, Decodable {
    public let team: Team
    public let credentials: [TeamCredentialReach]
}

extension TeamMembership: @unchecked Sendable {}

/// Only an explicit nil destination may expose content to the whole workspace.
func teamDestination(_ teamId: String?) throws -> [String: String?] {
    ["team_id": try teamId.map { try AssinafyClientConfiguration.validateIdentifier($0, name: "Team ID") }]
}
