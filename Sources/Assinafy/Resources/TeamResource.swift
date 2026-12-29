import Foundation

/// Workspace teams. Owners manage membership and visibility through AssinafyClient.teams.
@objcMembers
public final class TeamResource: BaseResource, @unchecked Sendable {
    private func path(_ accountId: String?, _ teamId: String) throws -> String {
        "/accounts/\(try self.accountId(accountId))/teams/\(try requireId(teamId, name: "Team ID"))"
    }

    private func fields(_ name: String?, _ visibility: String?) throws -> [String: String] {
        if let name, name.isBlank || name.unicodeScalars.count > 64 {
            throw ValidationError("Team name must contain 1–64 characters")
        }
        if let visibility, visibility != "team" && visibility != "sender" {
            throw ValidationError("Visibility must be team or sender")
        }
        guard name != nil || visibility != nil else { throw ValidationError("Provide a name or visibility") }
        return ["name": name, "visibility": visibility].compactMapValues { $0 }
    }

    /// Mirrors `GET /accounts/{accountId}/teams`. Requires teams:read.
    public func list(accountId: String? = nil) async throws -> [Team] {
        try await call("Failed to list teams", request: .get("/accounts/\(self.accountId(accountId))/teams"))
    }

    /// Delivers the result on the main queue.
    public func list(
        accountId: String?,
        completion: @escaping ([Team]?, Error?) -> Void
    ) {
        withCompletion({ try await self.list(accountId: accountId) }, completion: completion)
    }

    /// Mirrors `POST /accounts/{accountId}/teams`. Visibility defaults to team.
    public func create(name: String, visibility: String? = nil, accountId: String? = nil) async throws -> Team {
        try await create(name: name, visibility: visibility, idempotencyKey: nil, accountId: accountId)
    }

    /// Creates a team. Reuse the idempotency key when retrying after a lost response.
    public func create(
        name: String, visibility: String? = nil, idempotencyKey: String?, accountId: String? = nil
    ) async throws -> Team {
        try await call(
            "Failed to create team",
            request: .post(
                "/accounts/\(self.accountId(accountId))/teams",
                body: fields(name, visibility)
            ).withIdempotencyKey(idempotencyKey))
    }

    /// Delivers the result on the main queue.
    public func create(
        name: String, visibility: String?, idempotencyKey: String?, accountId: String?,
        completion: @escaping (Team?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.create(
                    name: name, visibility: visibility, idempotencyKey: idempotencyKey, accountId: accountId)
            }, completion: completion)
    }

    /// Delivers the result on the main queue.
    public func create(
        name: String, visibility: String?, accountId: String?,
        completion: @escaping (Team?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.create(name: name, visibility: visibility, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/teams/{teamId}`. Omitted values are unchanged.
    public func update(
        teamId: String, name: String? = nil, visibility: String? = nil,
        accountId: String? = nil
    ) async throws -> Team {
        try await call("Failed to update team", request: .put(path(accountId, teamId), body: fields(name, visibility)))
    }

    /// Delivers the result on the main queue.
    public func update(
        teamId: String, name: String?, visibility: String?, accountId: String?,
        completion: @escaping (Team?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.update(teamId: teamId, name: name, visibility: visibility, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `DELETE /accounts/{accountId}/teams/{teamId}`. Nil refuses a nonempty team.
    /// An empty destination explicitly makes the team's content visible to the whole workspace.
    public func delete(teamId: String, destinationTeamId: String? = nil, accountId: String? = nil) async throws {
        let query = try destinationTeamId.map { destination in
            [
                URLQueryItem(
                    name: "team_id", value: destination.isEmpty ? "" : try requireId(destination, name: "Team ID"))
            ]
        }
        try await callVoid("Failed to delete team", request: .delete(path(accountId, teamId), queryItems: query))
    }

    /// Delivers the result on the main queue.
    public func delete(
        teamId: String, destinationTeamId: String?, accountId: String?,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            { try await self.delete(teamId: teamId, destinationTeamId: destinationTeamId, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/teams/{teamId}/move`. Nil shares all contents workspace-wide.
    public func moveContents(teamId: String, destinationTeamId: String?, accountId: String? = nil) async throws
        -> TeamMoveResult
    {
        try await call(
            "Failed to move team contents",
            request: .put(
                path(accountId, teamId) + "/move",
                body: teamDestination(destinationTeamId)))
    }

    /// Delivers the result on the main queue.
    public func moveContents(
        teamId: String, destinationTeamId: String?, accountId: String?,
        completion: @escaping (TeamMoveResult?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.moveContents(teamId: teamId, destinationTeamId: destinationTeamId, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `POST /accounts/{accountId}/teams/{teamId}/members`. Use existing workspace member IDs.
    public func addMembers(teamId: String, userIds: [String], accountId: String? = nil) async throws -> TeamMembership {
        guard !userIds.isEmpty else { throw ValidationError("Provide at least one member ID") }
        let ids = try userIds.map { try requireId($0, name: "User ID") }
        return try await call(
            "Failed to add team members",
            request: .post(
                path(accountId, teamId) + "/members",
                body: ["user_ids": ids]))
    }

    /// Delivers the result on the main queue.
    public func addMembers(
        teamId: String, userIds: [String], accountId: String?,
        completion: @escaping (TeamMembership?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.addMembers(teamId: teamId, userIds: userIds, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `DELETE /accounts/{accountId}/teams/{teamId}/members/{userId}`. Returns the updated team.
    public func removeMember(teamId: String, userId: String, accountId: String? = nil) async throws -> Team {
        let id = try requireId(userId, name: "User ID")
        return try await call(
            "Failed to remove team member", request: .delete(path(accountId, teamId) + "/members/\(id)"))
    }

    /// Delivers the result on the main queue.
    public func removeMember(
        teamId: String, userId: String, accountId: String?,
        completion: @escaping (Team?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.removeMember(teamId: teamId, userId: userId, accountId: accountId) },
            completion: completion)
    }

    private func credentialsPath(_ accountId: String?, _ userId: String) throws -> String {
        "/accounts/\(try self.accountId(accountId))/members/\(try requireId(userId, name: "User ID"))/credentials"
    }

    /// Mirrors `GET /accounts/{accountId}/members/{userId}/credentials`. Owner access without OAuth.
    public func credentialReach(userId: String, accountId: String? = nil) async throws -> TeamCredentialReach {
        try await call("Failed to read team access", request: .get(credentialsPath(accountId, userId)))
    }

    /// Delivers the result on the main queue.
    public func credentialReach(
        userId: String, accountId: String?,
        completion: @escaping (TeamCredentialReach?, Error?) -> Void
    ) {
        withCompletion({ try await self.credentialReach(userId: userId, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/members/{userId}/credentials`. True grants access to all teams.
    public func updateCredentialReach(
        userId: String, apiKey: NSNumber? = nil, oauthGrants: [String: Bool]? = nil,
        accountId: String? = nil
    ) async throws -> TeamCredentialReach {
        guard apiKey != nil || oauthGrants?.isEmpty == false else { throw ValidationError("Provide an access setting") }
        if let apiKey, apiKey != 0 && apiKey != 1 {
            throw ValidationError("API key access must be a Boolean")
        }
        if let oauthGrants, oauthGrants.isEmpty || oauthGrants.keys.contains(where: { $0.isBlank }) {
            throw ValidationError("Provide the grant ID for each access setting")
        }
        struct Body: Encodable {
            let apiKey: Bool?
            let oauthGrants: [String: Bool]?
            enum CodingKeys: String, CodingKey {
                case apiKey = "api_key"
                case oauthGrants = "oauth_grants"
            }
        }
        let body = Body(apiKey: apiKey?.boolValue, oauthGrants: oauthGrants)
        return try await call(
            "Failed to update team access", request: .put(credentialsPath(accountId, userId), body: body))
    }

    /// Delivers the result on the main queue.
    public func updateCredentialReach(
        userId: String, apiKey: NSNumber?, oauthGrants: [String: Bool]?, accountId: String?,
        completion: @escaping (TeamCredentialReach?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.updateCredentialReach(
                    userId: userId, apiKey: apiKey, oauthGrants: oauthGrants, accountId: accountId)
            }, completion: completion)
    }
}
