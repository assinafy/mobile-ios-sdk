import Foundation

/// Manages workspace (account) objects.
///
/// Access this resource through ``AssinafyClient/workspaces``.
///
/// ## Example
/// ```swift
/// let workspace = try await client.workspaces.create(
///     CreateWorkspacePayload(name: "Acme Corp")
/// )
/// ```
@objcMembers
public final class WorkspaceResource: BaseResource, @unchecked Sendable {

    private func retentionPath(_ accountId: String?) throws -> String {
        "/accounts/\(try self.accountId(accountId))/document-retention"
    }

    /// Mirrors `GET /accounts/{accountId}/document-retention`. Requires an owner credential.
    public func documentRetention(accountId: String? = nil) async throws -> DocumentRetentionSetting {
        try await call("Failed to read document retention", request: .get(retentionPath(accountId)))
    }

    /// Delivers the result on the main queue.
    public func documentRetention(accountId: String?, completion: @escaping (DocumentRetentionSetting?, Error?) -> Void)
    {
        withCompletion({ try await self.documentRetention(accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/document-retention`. Nil stops new hidings but does not restore hidden files.
    public func updateDocumentRetention(period: String?, accountId: String? = nil) async throws
        -> DocumentRetentionSetting
    {
        if let period, !["P3M", "P6M", "P12M", "P24M", "P60M"].contains(period) {
            throw ValidationError("Use P3M, P6M, P12M, P24M, P60M or nil for document retention")
        }
        return try await call(
            "Failed to update document retention", request: .put(retentionPath(accountId), body: ["period": period]))
    }

    /// Delivers the result on the main queue.
    public func updateDocumentRetention(
        period: String?, accountId: String?, completion: @escaping (DocumentRetentionSetting?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.updateDocumentRetention(period: period, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/document-retention/hidden`. Most recently hidden first.
    public func hiddenDocuments(page: Int = 0, perPage: Int = 0, accountId: String? = nil) async throws
        -> PaginatedResult<HiddenDocument>
    {
        guard page >= 0, (0...100).contains(perPage) else {
            throw ValidationError("Use positive page numbers and at most 100 items per page, or zero for defaults")
        }
        let query = ListParams(page: page, perPage: perPage).toQueryItems()
        return try await callList(
            "Failed to list hidden documents",
            request: .get(retentionPath(accountId) + "/hidden", queryItems: query.isEmpty ? nil : query))
    }

    /// Delivers the result on the main queue.
    public func hiddenDocuments(
        page: Int, perPage: Int, accountId: String?, completion: @escaping ([HiddenDocument]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.hiddenDocuments(page: page, perPage: perPage, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/document-retention/hidden/{documentId}/restore`. Erasure cannot be undone.
    public func restoreHiddenDocument(documentId: String, accountId: String? = nil) async throws -> DocumentRetention {
        let id = try requireId(documentId, name: "Document ID")
        return try await call(
            "Failed to restore document", request: .put(retentionPath(accountId) + "/hidden/\(id)/restore"))
    }

    /// Delivers the result on the main queue.
    public func restoreHiddenDocument(
        documentId: String, accountId: String?, completion: @escaping (DocumentRetention?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.restoreHiddenDocument(documentId: documentId, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/customer`. Only the owner can read the workspace identity.
    public func identity(accountId: String? = nil) async throws -> AccountIdentity {
        try await call(
            "Failed to read account identity", request: .get("/accounts/\(self.accountId(accountId))/customer"))
    }

    /// Delivers the result on the main queue.
    public func identity(
        accountId: String?,
        completion: @escaping (AccountIdentity?, Error?) -> Void
    ) {
        withCompletion({ try await self.identity(accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/customer`. After initial setup only changed fields are required.
    public func updateIdentity(payload: UpdateAccountIdentityPayload, accountId: String? = nil) async throws
        -> AccountIdentity
    {
        try await call(
            "Failed to update account identity",
            request: .put("/accounts/\(self.accountId(accountId))/customer", body: payload))
    }

    /// Delivers the result on the main queue.
    public func updateIdentity(
        payload: UpdateAccountIdentityPayload, accountId: String?,
        completion: @escaping (AccountIdentity?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.updateIdentity(payload: payload, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/notification-policy`. Workspace notification rules.
    public func notificationPolicy(accountId: String? = nil) async throws -> NotificationPolicy {
        try await call(
            "Failed to fetch notification policy",
            request: .get("/accounts/\(self.accountId(accountId))/notification-policy"))
    }

    /// Delivers the result on the main queue.
    public func notificationPolicy(accountId: String?, completion: @escaping (NotificationPolicy?, Error?) -> Void) {
        withCompletion({ try await self.notificationPolicy(accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/notification-policy`. Owners only; merges supplied settings.
    public func updateNotificationPolicy(payload: UpdateNotificationPolicyPayload, accountId: String? = nil)
        async throws -> NotificationPolicy
    {
        try await call(
            "Failed to update notification policy",
            request: .put("/accounts/\(self.accountId(accountId))/notification-policy", body: payload))
    }

    /// Delivers the result on the main queue.
    public func updateNotificationPolicy(
        payload: UpdateNotificationPolicyPayload, accountId: String?,
        completion: @escaping (NotificationPolicy?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.updateNotificationPolicy(payload: payload, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/embed-origins`. Requires the Embed feature and a direct workspace credential.
    public func listEmbedOrigins(accountId: String? = nil) async throws -> [EmbedOrigin] {
        try await call(
            "Failed to list embed origins", request: .get("/accounts/\(self.accountId(accountId))/embed-origins"))
    }

    /// Delivers the result on the main queue.
    public func listEmbedOrigins(accountId: String?, completion: @escaping ([EmbedOrigin]?, Error?) -> Void) {
        withCompletion({ try await self.listEmbedOrigins(accountId: accountId) }, completion: completion)
    }

    /// Mirrors `POST /accounts/{accountId}/embed-origins`. Exact HTTPS origin; localhost also accepts HTTP. Maximum ten.
    public func addEmbedOrigin(origin: String, accountId: String? = nil) async throws -> EmbedOrigin {
        try validateEmbedOrigin(origin)
        return try await call(
            "Failed to add embed origin",
            request: .post("/accounts/\(self.accountId(accountId))/embed-origins", body: ["origin": origin]))
    }

    /// Delivers the result on the main queue.
    public func addEmbedOrigin(origin: String, accountId: String?, completion: @escaping (EmbedOrigin?, Error?) -> Void)
    {
        withCompletion({ try await self.addEmbedOrigin(origin: origin, accountId: accountId) }, completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/embed-origins/{originId}`. Replaces an allowed origin.
    public func updateEmbedOrigin(originId: String, origin: String, accountId: String? = nil) async throws
        -> EmbedOrigin
    {
        let id = try requireId(originId, name: "Origin ID")
        try validateEmbedOrigin(origin)
        return try await call(
            "Failed to update embed origin",
            request: .put("/accounts/\(self.accountId(accountId))/embed-origins/\(id)", body: ["origin": origin]))
    }

    /// Delivers the result on the main queue.
    public func updateEmbedOrigin(
        originId: String, origin: String, accountId: String?, completion: @escaping (EmbedOrigin?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.updateEmbedOrigin(originId: originId, origin: origin, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `DELETE /accounts/{accountId}/embed-origins/{originId}`. Removing the last disables new sessions.
    public func deleteEmbedOrigin(originId: String, accountId: String? = nil) async throws {
        let id = try requireId(originId, name: "Origin ID")
        try await callVoid(
            "Failed to delete embed origin",
            request: .delete("/accounts/\(self.accountId(accountId))/embed-origins/\(id)"))
    }

    /// Delivers the result on the main queue.
    public func deleteEmbedOrigin(originId: String, accountId: String?, completion: @escaping (Error?) -> Void) {
        withVoidCompletion(
            { try await self.deleteEmbedOrigin(originId: originId, accountId: accountId) }, completion: completion)
    }

    private func validateEmbedOrigin(_ origin: String) throws {
        guard let components = URLComponents(string: origin),
            let scheme = components.scheme?.lowercased(),
            let host = components.host?.lowercased(),
            !host.isEmpty,
            !host.contains("*"),
            components.user == nil,
            components.password == nil,
            components.query == nil,
            components.fragment == nil,
            components.path.isEmpty || components.path == "/",
            components.port.map({ (1...65_535).contains($0) }) ?? true,
            scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
        else {
            throw ValidationError("Embed origin must be an exact HTTPS origin; HTTP is limited to localhost")
        }
    }

    /// Mirrors `GET /accounts/{accountId}` with expansion. Request signing_features to inspect allowed verification methods.
    public func get(workspaceId: String, expand: [String]) async throws -> WorkspaceResponse {
        let id = try requireId(workspaceId, name: "Workspace ID")
        return try await call(
            "Failed to fetch workspace",
            request: .get(
                "/accounts/\(id)", queryItems: [URLQueryItem(name: "expand", value: expand.joined(separator: ","))]))
    }

    /// Delivers the result on the main queue.
    public func get(workspaceId: String, expand: [String], completion: @escaping (WorkspaceResponse?, Error?) -> Void) {
        withCompletion({ try await self.get(workspaceId: workspaceId, expand: expand) }, completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/usage`. Plan and remaining allowances; unavailable to third-party OAuth apps.
    public func usage(accountId: String? = nil) async throws -> WorkspaceUsage {
        try await call("Failed to fetch workspace usage", request: .get("/accounts/\(self.accountId(accountId))/usage"))
    }

    /// Delivers workspace usage on the main queue.
    public func usage(accountId: String?, completion: @escaping (WorkspaceUsage?, Error?) -> Void) {
        withCompletion({ try await self.usage(accountId: accountId) }, completion: completion)
    }

    // MARK: - Swift async API

    /// Creates a new workspace.
    ///
    /// Mirrors `POST /accounts`.
    ///
    /// - Parameter payload: Name, notification sender type and branding colors.
    /// - Returns: The created ``WorkspaceResponse``.
    public func create(_ payload: CreateWorkspacePayload) async throws -> WorkspaceResponse {
        try await call(
            "Failed to create workspace",
            request: .post("/accounts", body: payload).withIdempotencyKey(payload.idempotencyKey))
    }

    /// Lists all workspaces accessible to the authenticated user.
    ///
    /// The current API accepts no query parameters. `params` remains in the
    /// signature for source compatibility and is not sent.
    ///
    /// - Parameter params: Retained for source compatibility.
    /// - Returns: A ``PaginatedResult`` of ``WorkspaceListItem`` objects.
    public func list(params: ListParams = ListParams()) async throws -> PaginatedResult<WorkspaceListItem> {
        _ = params
        return try await callList("Failed to list workspaces", request: .get("/accounts"))
    }

    /// Fetches a workspace by its ID.
    ///
    /// - Parameter workspaceId: The workspace identifier.
    /// - Returns: The matching ``WorkspaceResponse``.
    public func get(workspaceId: String) async throws -> WorkspaceResponse {
        let wid = try requireId(workspaceId, name: "Workspace ID")
        return try await call("Failed to fetch workspace", request: .get("/accounts/\(wid)"))
    }

    /// Updates workspace settings, including the member MFA requirement.
    ///
    /// - Parameters:
    ///   - workspaceId: The workspace identifier.
    ///   - payload: Fields to change.
    /// - Returns: The updated ``WorkspaceResponse``.
    public func update(
        workspaceId: String,
        payload: UpdateWorkspacePayload
    ) async throws -> WorkspaceResponse {
        let wid = try requireId(workspaceId, name: "Workspace ID")
        let request = try APIRequest.put("/accounts/\(wid)", body: payload)
        return try await call("Failed to update workspace", request: request)
    }

    /// Deletes a workspace permanently.
    ///
    /// > Warning: This action is irreversible. All documents, signers, and assignments
    /// > within the workspace are also deleted.
    ///
    /// - Parameters:
    ///   - workspaceId: The workspace identifier.
    ///   - force: When `true`, forces deletion even when the workspace still has
    ///     dependent resources. Sent as the `{ "force": true }` request body.
    public func delete(workspaceId: String, force: Bool = false) async throws {
        let wid = try requireId(workspaceId, name: "Workspace ID")
        let request = try APIRequest.delete("/accounts/\(wid)", body: ["force": force])
        try await callVoid("Failed to delete workspace", request: request)
    }

    /// Fetches the account's branding theme (name, colours, and logo URL).
    ///
    /// This is the canonical source of an account's branding colours.
    ///
    /// - Parameter accountId: Override the client's default account ID.
    /// - Returns: The account's ``AccountTheme``.
    public func theme(accountId: String? = nil) async throws -> AccountTheme {
        let id = try self.accountId(accountId)
        return try await call("Failed to fetch account theme", request: .get("/accounts/\(id)/theme"))
    }

    /// Fetches precomputed per-account document-funnel KPIs.
    ///
    /// - Note: The sandbox host currently returns `404` for this endpoint.
    ///
    /// - Parameters:
    ///   - params: Granularity (`monthly`/`daily`) and month filter.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A zero-filled series of ``DocumentStatsRow`` values, most recent first.
    public func stats(
        params: AccountStatsParams = AccountStatsParams(),
        accountId: String? = nil
    ) async throws -> [DocumentStatsRow] {
        let id = try self.accountId(accountId)
        let items = params.toQueryItems()
        let result: PaginatedResult<DocumentStatsRow> = try await callList(
            "Failed to fetch account stats",
            request: .get("/accounts/\(id)/stats", queryItems: items.isEmpty ? nil : items)
        )
        return result.data
    }

    /// Downloads the account logo image bytes.
    ///
    /// - Parameter accountId: Override the client's default account ID.
    /// - Returns: The raw image data (throws ``APIError`` with status `404` when no logo is set).
    public func downloadLogo(accountId: String? = nil) async throws -> Data {
        let id = try self.accountId(accountId)
        return try await callData("Failed to download account logo", request: .get("/accounts/\(id)/logo"))
    }

    /// Uploads (replaces) the account logo image.
    ///
    /// - Parameters:
    ///   - imageData: The raw image bytes.
    ///   - filename: The filename sent in the multipart part. Defaults to `logo.png`.
    ///   - contentType: The image MIME type. Defaults to `image/png`.
    ///   - accountId: Override the client's default account ID.
    public func uploadLogo(
        _ imageData: Data,
        filename: String = "logo.png",
        contentType: String = "image/png",
        accountId: String? = nil
    ) async throws {
        let id = try self.accountId(accountId)
        var form = MultipartFormData()
        form.addFile(name: "file", filename: filename, contentType: contentType, data: imageData)
        let request = APIRequest(
            method: .post,
            path: "/accounts/\(id)/logo",
            body: form.finalized(),
            contentType: form.contentType
        )
        try await callVoid("Failed to upload account logo", request: request)
    }

    /// Deletes the account logo.
    ///
    /// - Parameter accountId: Override the client's default account ID.
    public func deleteLogo(accountId: String? = nil) async throws {
        let id = try self.accountId(accountId)
        try await callVoid("Failed to delete account logo", request: .delete("/accounts/\(id)/logo"))
    }

    // MARK: - Objective-C / completion-handler API

    /// Creates a workspace and delivers the result on the **main queue**.
    @objc(createWorkspace:completion:)
    public func create(
        _ payload: CreateWorkspacePayload,
        completion: @escaping (WorkspaceResponse?, Error?) -> Void
    ) {
        withCompletion({ try await self.create(payload) }, completion: completion)
    }

    /// Lists workspaces and delivers the result on the **main queue**.
    @objc(listWorkspacesWithCompletion:)
    public func list(completion: @escaping ([WorkspaceListItem]?, Error?) -> Void) {
        withListCompletion({ try await self.list() }, completion: completion)
    }

    /// Fetches a workspace by ID and delivers the result on the **main queue**.
    @objc(getWorkspaceWithId:completion:)
    public func get(
        workspaceId: String,
        completion: @escaping (WorkspaceResponse?, Error?) -> Void
    ) {
        withCompletion({ try await self.get(workspaceId: workspaceId) }, completion: completion)
    }

    /// Updates a workspace and delivers the result on the **main queue**.
    @objc(updateWorkspaceWithId:payload:completion:)
    public func update(
        workspaceId: String,
        payload: UpdateWorkspacePayload,
        completion: @escaping (WorkspaceResponse?, Error?) -> Void
    ) {
        withCompletion({ try await self.update(workspaceId: workspaceId, payload: payload) }, completion: completion)
    }

    /// Deletes a workspace and notifies the **main queue** upon completion.
    @objc(deleteWorkspaceWithId:force:completion:)
    public func delete(
        workspaceId: String,
        force: Bool,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.delete(workspaceId: workspaceId, force: force) }, completion: completion)
    }

    /// Fetches the account theme and delivers the result on the **main queue**.
    @objc(themeWithAccountId:completion:)
    public func theme(
        accountId: String?,
        completion: @escaping (AccountTheme?, Error?) -> Void
    ) {
        withCompletion({ try await self.theme(accountId: accountId) }, completion: completion)
    }

    /// Fetches account KPIs and delivers the result on the **main queue**.
    @objc(statsWithParams:accountId:completion:)
    public func stats(
        params: AccountStatsParams,
        accountId: String?,
        completion: @escaping ([DocumentStatsRow]?, Error?) -> Void
    ) {
        withCompletion({ try await self.stats(params: params, accountId: accountId) }, completion: completion)
    }

    /// Downloads the account logo and delivers the bytes on the **main queue**.
    @objc(downloadLogoWithAccountId:completion:)
    public func downloadLogo(
        accountId: String?,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion({ try await self.downloadLogo(accountId: accountId) }, completion: completion)
    }

    /// Uploads the account logo and notifies the **main queue** upon completion.
    @objc(uploadLogo:filename:contentType:accountId:completion:)
    public func uploadLogo(
        _ imageData: Data,
        filename: String,
        contentType: String,
        accountId: String?,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.uploadLogo(imageData, filename: filename, contentType: contentType, accountId: accountId)
            }, completion: completion)
    }

    /// Deletes the account logo and notifies the **main queue** upon completion.
    @objc(deleteLogoWithAccountId:completion:)
    public func deleteLogo(
        accountId: String?,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.deleteLogo(accountId: accountId) }, completion: completion)
    }

    /// Completion form of `list`; delivers the result on the main queue.
    @nonobjc
    public func list(
        params: ListParams,
        completion: @escaping ([WorkspaceListItem]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: params) }, completion: completion)
    }

    /// Accepts wire query names and delivers list items on the main queue.
    /// Workspace listing does not send query parameters to the API.
    @objc(listWithQuery:completion:)
    public func list(
        query: [String: String],
        completion: @escaping ([WorkspaceListItem]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: ListParams(extra: query)) }, completion: completion)
    }

}
