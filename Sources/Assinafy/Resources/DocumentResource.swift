import Foundation

/// Manages document uploads, status, artifact downloads, and lifecycle operations.
///
/// Access this resource through ``AssinafyClient/documents``.
///
/// ## Upload flow
/// 1. Upload a document with ``upload(_:options:)``
/// 2. Wait for processing with ``waitUntilReady(documentId:options:)``
/// 3. Create an assignment with ``AssinafyClient/assignments``
///
/// ## Example
/// ```swift
/// let doc = try await client.documents.upload(pdfData, options: DocumentUploadOptions(accountId: "acc"))
/// let ready = try await client.documents.waitUntilReady(documentId: doc.id)
/// ```
@objcMembers
public final class DocumentResource: BaseResource, @unchecked Sendable {

    /// Mirrors `GET /documents/{documentId}/retention`. Requires an owner credential.
    public func retention(documentId: String) async throws -> DocumentRetention {
        let id = try requireId(documentId, name: "Document ID")
        return try await call("Failed to read retention", request: .get("/documents/\(id)/retention"))
    }

    /// Delivers the result on the main queue.
    public func retention(documentId: String, completion: @escaping (DocumentRetention?, Error?) -> Void) {
        withCompletion({ try await self.retention(documentId: documentId) }, completion: completion)
    }

    /// Mirrors `PUT /documents/{documentId}/retention/keep`. Permanently exempts this document from retention.
    public func keep(documentId: String) async throws -> DocumentRetention {
        let id = try requireId(documentId, name: "Document ID")
        return try await call("Failed to keep document", request: .put("/documents/\(id)/retention/keep"))
    }

    /// Delivers the result on the main queue.
    public func keep(documentId: String, completion: @escaping (DocumentRetention?, Error?) -> Void) {
        withCompletion({ try await self.keep(documentId: documentId) }, completion: completion)
    }

    /// Mirrors `PUT /documents/{documentId}/team`. Nil makes the document visible workspace-wide.
    public func moveToTeam(documentId: String, teamId: String?) async throws -> DocumentDetails {
        let id = try requireId(documentId, name: "Document ID")
        return try await call(
            "Failed to move document", request: .put("/documents/\(id)/team", body: teamDestination(teamId)))
    }

    /// Delivers the result on the main queue.
    public func moveToTeam(
        documentId: String, teamId: String?,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion({ try await self.moveToTeam(documentId: documentId, teamId: teamId) }, completion: completion)
    }

    /// Mirrors `GET /documents/{documentId}/watchers`. Requires a direct workspace credential; OAuth is refused.
    public func watchers(documentId: String) async throws -> [Signer] {
        let id = try requireId(documentId, name: "Document ID")
        return try await call("Failed to fetch document watchers", request: .get("/documents/\(id)/watchers"))
    }

    /// Delivers the watchers on the main queue.
    public func watchers(documentId: String, completion: @escaping ([Signer]?, Error?) -> Void) {
        withCompletion({ try await self.watchers(documentId: documentId) }, completion: completion)
    }

    /// Mirrors `PUT /documents/{documentId}/watchers`. Replaces up to ten workspace contacts; [] clears them.
    /// Watchers need email and receive an outcome notice without a document link or file. OAuth is refused.
    public func setWatchers(documentId: String, watcherIds: [String]) async throws -> [Signer] {
        let id = try requireId(documentId, name: "Document ID")
        guard watcherIds.count <= 10 else { throw ValidationError("A document takes at most 10 watchers") }
        for watcherId in watcherIds { _ = try requireId(watcherId, name: "Watcher ID") }
        return try await call(
            "Failed to set document watchers",
            request: .put("/documents/\(id)/watchers", body: ["watcher_ids": watcherIds]))
    }

    /// Delivers the updated watchers on the main queue.
    public func setWatchers(documentId: String, watcherIds: [String], completion: @escaping ([Signer]?, Error?) -> Void)
    {
        withCompletion(
            { try await self.setWatchers(documentId: documentId, watcherIds: watcherIds) }, completion: completion)
    }

    /// Mirrors `GET /documents/{documentId}/signer-capacities`. Empty before assignment; OAuth needs documents:read.
    public func signerCapacities(documentId: String) async throws -> [SignerCapacity] {
        let id = try requireId(documentId, name: "Document ID")
        return try await call("Failed to fetch signer capacities", request: .get("/documents/\(id)/signer-capacities"))
    }

    /// Delivers the signer capacities on the main queue.
    public func signerCapacities(documentId: String, completion: @escaping ([SignerCapacity]?, Error?) -> Void) {
        withCompletion({ try await self.signerCapacities(documentId: documentId) }, completion: completion)
    }

    /// Mirrors `GET /documents/{documentId}/notification-history`. Includes delivery/open times; OAuth needs documents:read.
    public func notificationHistory(documentId: String) async throws -> [DocumentNotificationHistory] {
        let id = try requireId(documentId, name: "Document ID")
        return try await call(
            "Failed to fetch notification history", request: .get("/documents/\(id)/notification-history"))
    }

    /// Delivers the delivery history on the main queue.
    public func notificationHistory(
        documentId: String, completion: @escaping ([DocumentNotificationHistory]?, Error?) -> Void
    ) {
        withCompletion({ try await self.notificationHistory(documentId: documentId) }, completion: completion)
    }

    // MARK: - Swift async API

    /// Mirrors `POST /accounts/{accountId}/documents`. Upload up to 25 MB, then wait for processing.
    /// Set the source format in the options for DOC, DOCX or ODT. The server validates the converted document.
    public func upload(_ data: Data, options: DocumentUploadOptions? = nil) async throws -> DocumentUploadResponse {
        let file = try (options?.format ?? .pdf).fileInfo(for: data)
        let id = try self.accountId(options?.accountId)
        var form = MultipartFormData()
        if let teamId = options?.teamId {
            form.addField(name: "team_id", value: try requireId(teamId, name: "Team ID"))
        }
        form.addFile(name: "file", filename: file.named(options?.fileName), contentType: file.contentType, data: data)

        let request = try APIRequest(
            method: .post,
            path: "/accounts/\(id)/documents",
            body: form.finalized(),
            contentType: form.contentType
        ).withIdempotencyKey(options?.idempotencyKey)
        return try await call("Failed to upload document", request: request)
    }

    /// Lists documents in a workspace.
    ///
    /// - Parameters:
    ///   - params: Pagination and search options.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A ``PaginatedResult`` of ``DocumentListItem`` objects.
    public func list(
        params: ListParams = ListParams(),
        accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        let id = try self.accountId(accountId)
        let items = params.toQueryItems()
        return try await callList(
            "Failed to list documents",
            request: .get(
                "/accounts/\(id)/documents",
                queryItems: items.isEmpty ? nil : items))
    }

    /// Lists documents in a workspace using the documented document filters.
    ///
    /// Mirrors `GET /accounts/{account_id}/documents` with `status`,
    /// `method`, `search`, `tags`, and `sort` filters.
    public func list(
        params: DocumentListParams,
        accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        let id = try self.accountId(accountId)
        let items = params.toQueryItems()
        return try await callList(
            "Failed to list documents",
            request: .get(
                "/accounts/\(id)/documents",
                queryItems: items.isEmpty ? nil : items))
    }

    /// Searches documents in a workspace (lightweight).
    ///
    /// Mirrors `GET /accounts/{account_id}/documents/search`. Unlike
    /// ``list(params:accountId:)-(DocumentListParams,_)``,
    /// this returns a trimmed payload suited to autocomplete and quick lookups.
    ///
    /// - Parameters:
    ///   - search: Free-text search term.
    ///   - status: Optional status filter.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A ``PaginatedResult`` of ``DocumentListItem`` objects.
    public func search(
        search: String? = nil,
        status: String? = nil,
        accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        try await self.search(
            search: search,
            status: status,
            page: 0,
            perPage: 0,
            accountId: accountId
        )
    }

    /// Searches documents in a workspace with explicit pagination.
    ///
    /// - Parameters:
    ///   - search: Free-text search term.
    ///   - status: Optional status filter.
    ///   - page: One-based page number; values below `1` are omitted.
    ///   - perPage: Page size; values below `1` are omitted.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A ``PaginatedResult`` of ``DocumentListItem`` objects.
    public func search(
        search: String? = nil,
        status: String? = nil,
        page: Int,
        perPage: Int,
        accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        try await self.search(
            search: search, status: status, sort: nil,
            page: page, perPage: perPage, accountId: accountId)
    }

    /// Mirrors `GET /accounts/{accountId}/documents/search` with sorting and pagination.
    /// `sort` accepts `name` or `updated_at`, prefixed with `-` for descending order.
    public func search(
        search: String? = nil,
        status: String? = nil,
        sort: String?,
        page: Int = 0,
        perPage: Int = 0,
        accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        try await self.search(
            search: search, status: status, sort: sort, page: page, perPage: perPage, expand: [], accountId: accountId)
    }

    /// Mirrors `GET /accounts/{accountId}/documents/search`. Request awaiting_certification to distinguish pending certification.
    public func search(
        search: String? = nil, status: String? = nil, sort: String? = nil, page: Int = 0, perPage: Int = 0,
        expand: [String], accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        let id = try self.accountId(accountId)
        var items: [URLQueryItem] = []
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        if let sort, !sort.isEmpty { items.append(.init(name: "sort", value: sort)) }
        if let search { items.append(.init(name: "search", value: search)) }
        if let status { items.append(.init(name: "status", value: status)) }
        if page > 0 { items.append(.init(name: "page", value: "\(page)")) }
        if perPage > 0 { items.append(.init(name: "per-page", value: "\(perPage)")) }
        return try await callList(
            "Failed to search documents",
            request: .get(
                "/accounts/\(id)/documents/search",
                queryItems: items.isEmpty ? nil : items))
    }

    /// Searches documents with every list filter: method, tags and envelope as well as status and text.
    public func search(
        params: DocumentListParams, expand: [String] = [], accountId: String? = nil
    ) async throws -> PaginatedResult<DocumentListItem> {
        let id = try self.accountId(accountId)
        var items = params.toQueryItems()
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        return try await callList(
            "Failed to search documents", request: .get("/accounts/\(id)/documents/search", queryItems: items))
    }

    /// Fetches full details for a document including assignment and activities.
    ///
    /// - Parameters:
    ///   - documentId: The unique document identifier.
    /// - Returns: ``DocumentDetails`` containing the current state and metadata.
    public func get(documentId: String) async throws -> DocumentDetails {
        try await get(documentId: documentId, expand: [])
    }

    /// Mirrors `GET /documents/{documentId}` with envelope_id or envelope expansion.
    public func get(documentId: String, expand: [String]) async throws -> DocumentDetails {
        let did = try requireId(documentId, name: "Document ID")
        let items = expand.isEmpty ? nil : [URLQueryItem(name: "expand", value: expand.joined(separator: ","))]
        return try await call("Failed to fetch document", request: .get("/documents/\(did)", queryItems: items))
    }

    /// Mirrors the signer-scoped `GET /documents/{documentId}` operation.
    public func get(documentId: String, signerAccessCode: String) async throws -> DocumentDetails {
        let did = try requireId(documentId, name: "Document ID")
        let request = APIRequest.get(
            "/documents/\(did)", queryItems: try signingQuery(signerAccessCode)
        ).withoutWorkspaceCredential()
        return try await call("Failed to fetch document", request: request)
    }

    /// Delivers expanded document details on the main queue.
    @objc(getDocumentWithId:expand:completion:)
    public func get(documentId: String, expand: [String], completion: @escaping (DocumentDetails?, Error?) -> Void) {
        withCompletion({ try await self.get(documentId: documentId, expand: expand) }, completion: completion)
    }

    /// Renames a document.
    ///
    /// Mirrors `PATCH /documents/{id}` with body `{ "name": "..." }`.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    ///   - name: The new document name.
    /// - Returns: The updated ``DocumentDetails``.
    @discardableResult
    public func rename(documentId: String, name: String) async throws -> DocumentDetails {
        let did = try requireId(documentId, name: "Document ID")
        guard !name.isBlank else {
            throw ValidationError("Document name is required")
        }
        guard name.count <= 255 else {
            throw ValidationError("Document name must not exceed 255 characters")
        }
        let request = try APIRequest.patch("/documents/\(did)", body: ["name": name])
        return try await call("Failed to rename document", request: request)
    }

    /// Polls the API until a document reaches `metadataReady` status or times out.
    ///
    /// - Parameters:
    ///   - documentId: The document to wait for.
    ///   - options: Timeout and polling interval configuration.
    /// - Returns: The ``DocumentUploadResponse`` when the document is ready.
    /// - Throws: ``AssinafySDKError`` if the document doesn't become ready in time.
    public func waitUntilReady(
        documentId: String,
        options: WaitUntilReadyOptions = WaitUntilReadyOptions()
    ) async throws -> DocumentUploadResponse {
        let did = try requireId(documentId, name: "Document ID")
        let maxWaitSeconds = options.maxWaitSeconds
        let pollIntervalSeconds = options.pollIntervalSeconds
        let largestSleepSeconds = Double(UInt64.max) / 1_000_000_000
        guard maxWaitSeconds.isFinite,
            maxWaitSeconds > 0,
            maxWaitSeconds < largestSleepSeconds
        else {
            throw ValidationError("Maximum wait must be a finite positive interval")
        }
        guard pollIntervalSeconds.isFinite,
            pollIntervalSeconds > 0,
            pollIntervalSeconds < largestSleepSeconds
        else {
            throw ValidationError("Poll interval must be a finite positive interval")
        }
        let elapsed: @Sendable () -> TimeInterval
        if #available(iOS 16, macOS 13, *) {
            let clock = ContinuousClock()
            let startedAt = clock.now
            elapsed = {
                let components = startedAt.duration(to: clock.now).components
                return Double(components.seconds) + Double(components.attoseconds) / 1e18
            }
        } else {
            let startedAt = DispatchTime.now().uptimeNanoseconds
            elapsed = {
                Double(DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000_000
            }
        }
        while true {
            let doc: DocumentUploadResponse = try await call(
                "Failed to fetch document",
                request: .get("/documents/\(did)")
            )
            if doc.statusString == "pending_identity_review" { return doc }
            switch doc.status {
            case .metadataReady, .pendingSignature, .certificating, .certificated:
                return doc
            case .failed, .expired, .rejectedBySigner, .rejectedByUser:
                throw AssinafySDKError(
                    "Document reached terminal status \(doc.statusString)",
                    context: ["documentId": did, "status": doc.statusString])
            default:
                break
            }
            let remaining = maxWaitSeconds - elapsed()
            guard remaining > 0 else {
                throw AssinafySDKError(
                    "Document did not become ready within \(Int(maxWaitSeconds))s",
                    context: ["documentId": did, "status": doc.statusString]
                )
            }
            let interval = min(pollIntervalSeconds, remaining)
            try await Task.sleep(nanoseconds: max(1, UInt64(interval * 1_000_000_000)))
        }
    }

    /// Downloads a document artifact as raw `Data`.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    ///   - artifact: The artifact to download.
    /// - Returns: The raw binary content of the artifact.
    public func downloadArtifact(
        documentId: String,
        artifact: DocumentArtifactName
    ) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        return try await callData(
            "Failed to download artifact",
            request: .get("/documents/\(did)/download/\(artifact.pathValue)"))
    }

    /// Mirrors the signer-scoped `GET /documents/{documentId}/download/{artifactName}` operation.
    public func downloadArtifact(
        documentId: String,
        artifact: DocumentArtifactName,
        signerAccessCode: String
    ) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        let request = APIRequest.get(
            "/documents/\(did)/download/\(artifact.pathValue)",
            queryItems: try signingQuery(signerAccessCode)
        ).withoutWorkspaceCredential()
        return try await callData("Failed to download artifact", request: request)
    }

    /// Downloads the thumbnail image for a document.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    /// - Returns: The raw image data (typically JPEG or PNG).
    public func downloadThumbnail(documentId: String) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        return try await callData(
            "Failed to download thumbnail",
            request: .get("/documents/\(did)/thumbnail"))
    }

    /// Downloads the thumbnail rendered from the certificated document.
    public func downloadCertificatedThumbnail(documentId: String) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        return try await callData(
            "Failed to download certificated thumbnail",
            request: .get(
                "/documents/\(did)/thumbnail",
                queryItems: [URLQueryItem(name: "artifact", value: "certificated")]
            )
        )
    }

    /// Mirrors the signer-scoped `GET /documents/{documentId}/thumbnail` operation.
    public func downloadThumbnail(documentId: String, signerAccessCode: String) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        let request = APIRequest.get(
            "/documents/\(did)/thumbnail", queryItems: try signingQuery(signerAccessCode)
        ).withoutWorkspaceCredential()
        return try await callData("Failed to download thumbnail", request: request)
    }

    /// Downloads a specific page of the document as an image.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    ///   - pageId: The page identifier returned by document metadata.
    /// - Returns: Raw image data for the requested page.
    public func downloadPage(
        documentId: String,
        pageId: String
    ) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        let pid = try requireId(pageId, name: "Page ID")
        return try await callData(
            "Failed to download page",
            request: .get("/documents/\(did)/pages/\(pid)/download"))
    }

    /// Downloads a page rendered from the certificated document.
    public func downloadCertificatedPage(documentId: String, pageId: String) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        let pid = try requireId(pageId, name: "Page ID")
        return try await callData(
            "Failed to download certificated page",
            request: .get(
                "/documents/\(did)/pages/\(pid)/download",
                queryItems: [URLQueryItem(name: "artifact", value: "certificated")]
            )
        )
    }

    /// Mirrors the signer-scoped `GET /documents/{documentId}/pages/{pageId}/download` operation.
    public func downloadPage(
        documentId: String, pageId: String, signerAccessCode: String
    ) async throws -> Data {
        let did = try requireId(documentId, name: "Document ID")
        let pid = try requireId(pageId, name: "Page ID")
        let request = APIRequest.get(
            "/documents/\(did)/pages/\(pid)/download",
            queryItems: try signingQuery(signerAccessCode)
        ).withoutWorkspaceCredential()
        return try await callData("Failed to download page", request: request)
    }

    /// Fetches the first page of document activities, newest first (20 by default).
    /// Use ``activities(documentId:params:)`` to read subsequent pages.
    public func activities(
        documentId: String
    ) async throws -> [DocumentActivity] {
        try await activities(documentId: documentId, params: ListParams()).data
    }

    /// Mirrors `GET /documents/{documentId}/activities` with pagination metadata.
    /// `params` supports `page`, `per-page`, and `sort`: `-id` (newest first) or `id`.
    public func activities(
        documentId: String,
        params: ListParams
    ) async throws -> PaginatedResult<DocumentActivity> {
        let did = try requireId(documentId, name: "Document ID")
        let items = params.toQueryItems()
        return try await callList(
            "Failed to fetch document activities",
            request: .get("/documents/\(did)/activities", queryItems: items.isEmpty ? nil : items)
        )
    }

    /// Mirrors `PUT /documents/{documentId}/cancel`, retaining the document and its history.
    public func cancel(documentId: String) async throws -> DocumentDetails {
        let did = try requireId(documentId, name: "Document ID")
        return try await call("Failed to cancel document", request: .put("/documents/\(did)/cancel"))
    }

    /// Permanently deletes a document from the workspace.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    public func delete(documentId: String) async throws {
        try await delete(documentId: documentId, unassignedOnly: false)
    }

    /// Mirrors `DELETE /documents/{documentId}`. With unassignedOnly the server atomically
    /// refuses assigned documents (409 DocumentAssigned). Pending schedules do not prevent deletion.
    public func delete(documentId: String, unassignedOnly: Bool) async throws {
        let id = try requireId(documentId, name: "Document ID")
        let query = unassignedOnly ? [URLQueryItem(name: "unassigned_only", value: "true")] : nil
        try await callVoid("Failed to delete document", request: .delete("/documents/\(id)", queryItems: query))
    }

    /// Delivers the result on the main queue.
    @objc(deleteDocumentWithId:unassignedOnly:completion:)
    public func delete(documentId: String, unassignedOnly: Bool, completion: @escaping (Error?) -> Void) {
        withVoidCompletion(
            { try await self.delete(documentId: documentId, unassignedOnly: unassignedOnly) }, completion: completion)
    }

    /// Creates a new document from a template with pre-assigned signers.
    ///
    /// - Parameters:
    ///   - templateId: The template to instantiate.
    ///   - signers: Mapping of role IDs to signer references.
    ///   - options: Optional name, message, and expiry.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: The newly created ``DocumentUploadResponse``.
    public func createFromTemplate(
        templateId: String,
        signers: [TemplateSigner],
        options: CreateDocumentFromTemplateOptions? = nil,
        accountId: String? = nil
    ) async throws -> DocumentUploadResponse {
        let id = try self.accountId(accountId)
        let tid = try requireId(templateId, name: "Template ID")
        for signer in signers { try signer.validateForDocumentCreation() }
        try options?.validatePrivacy(for: signers)
        let ceiling = options?.maxTotalCredits?.decimalValue
        try validateCreditCeiling(ceiling)
        struct Body: Encodable {
            let teamId: String?
            let maxTotalCredits: Decimal?
            let requireSignatureImage: Bool?
            let hideSigners: Bool?
            let hideSignerCount: Bool?
            let signers: [TemplateSigner]
            let name: String?
            let message: String?
            let expiresAt: String?
            let editorFields: [TemplateEditorField]?
            let tags: [String]?
            enum CodingKeys: String, CodingKey {
                case teamId = "team_id"
                case maxTotalCredits = "max_total_credits"
                case requireSignatureImage = "require_signature_image"
                case hideSigners = "hide_signers"
                case hideSignerCount = "hide_signer_count"
                case signers, name, message
                case expiresAt = "expires_at"
                case editorFields = "editor_fields"
                case tags
            }
        }
        let teamId = try options?.teamId.map { try requireId($0, name: "Team ID") }
        let body = Body(
            teamId: teamId, maxTotalCredits: ceiling, requireSignatureImage: options?.requireSignatureImage?.boolValue,
            hideSigners: options?.hideSigners?.boolValue, hideSignerCount: options?.hideSignerCount?.boolValue,
            signers: signers, name: options?.name,
            message: options?.message, expiresAt: options?.expiresAt,
            editorFields: options?.editorFields.isEmpty == false ? options?.editorFields : nil,
            tags: options?.tags.isEmpty == false ? options?.tags : nil)
        let request = try APIRequest.post(
            "/accounts/\(id)/templates/\(tid)/documents", body: body
        ).withIdempotencyKey(options?.idempotencyKey)
        return try await call("Failed to create document from template", request: request)
    }

    /// Estimates the cost of signing all signers on a template document.
    ///
    /// - Parameters:
    ///   - templateId: The template identifier.
    ///   - signers: Template signer role mappings (cost purposes only).
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A ``CostEstimate`` containing the price breakdown.
    public func estimateCostFromTemplate(
        templateId: String,
        signers: [TemplateSigner],
        accountId: String? = nil
    ) async throws -> CostEstimate {
        try await estimateCostFromTemplate(
            templateId: templateId, signers: signers, requireSignatureImage: nil, accountId: accountId)
    }

    /// Mirrors `POST /accounts/{accountId}/templates/{templateId}/documents/estimate-cost`.
    /// The image requirement can match creation but does not change the price.
    @nonobjc public func estimateCostFromTemplate(
        templateId: String, signers: [TemplateSigner], requireSignatureImage: Bool?, accountId: String? = nil
    ) async throws -> CostEstimate {
        let options = CreateDocumentFromTemplateOptions()
        options.requireSignatureImage = requireSignatureImage.map(NSNumber.init(value:))
        return try await estimateCostFromTemplate(
            templateId: templateId, signers: signers, options: options, accountId: accountId)
    }

    /// Mirrors `POST /accounts/{accountId}/templates/{templateId}/documents/estimate-cost`.
    /// Sends the signature-image and signer-privacy settings, so the API can refuse what creation would refuse.
    /// The remaining options do not affect the price and are not sent.
    @nonobjc public func estimateCostFromTemplate(
        templateId: String, signers: [TemplateSigner], options: CreateDocumentFromTemplateOptions,
        accountId: String? = nil
    ) async throws -> CostEstimate {
        try options.validatePrivacy(for: signers)
        let id = try self.accountId(accountId)
        let tid = try requireId(templateId, name: "Template ID")
        struct Body: Encodable {
            let signers: [TemplateSignerCostEstimatePayload]
            let requireSignatureImage: Bool?
            let hideSigners: Bool?
            let hideSignerCount: Bool?
            enum CodingKeys: String, CodingKey {
                case signers
                case requireSignatureImage = "require_signature_image"
                case hideSigners = "hide_signers"
                case hideSignerCount = "hide_signer_count"
            }
        }
        let body = try Body(
            signers: signers.map { try $0.costEstimatePayload() },
            requireSignatureImage: options.requireSignatureImage?.boolValue,
            hideSigners: options.hideSigners?.boolValue, hideSignerCount: options.hideSignerCount?.boolValue)
        let request = try APIRequest.post(
            "/accounts/\(id)/templates/\(tid)/documents/estimate-cost", body: body
        )
        return try await call("Failed to estimate template document cost", request: request)
    }

    /// Verifies the integrity of a signed document.
    ///
    /// - Parameters:
    ///   - signatureHash: The signature hash printed on a signed document.
    /// - Returns: `true` when the document's cryptographic signatures are valid.
    @discardableResult
    public func verify(signatureHash: String) async throws -> Bool {
        try await verifyDetails(signatureHash: signatureHash).isValid
    }

    /// Returns the full certification result for a signed document.
    ///
    /// Invalid or unknown hashes still return a result with ``DocumentVerification/isValid``
    /// set to `false` and a human-readable message.
    ///
    /// - Parameter signatureHash: The signature hash printed on a signed document.
    /// - Returns: Complete verification metadata from the API.
    public func verifyDetails(signatureHash: String) async throws -> DocumentVerification {
        let hash = try requireId(signatureHash, name: "Signature hash")
        return try await call(
            "Failed to verify signature",
            request: APIRequest.get("/documents/\(hash)/verify").withoutWorkspaceCredential()
        )
    }

    /// Returns `true` when all signers on the document have signed.
    public func isFullySigned(documentId: String) async throws -> Bool {
        let details = try await get(documentId: documentId)
        guard let summary = details.assignment?.summary else { return false }
        return summary.completedCount >= summary.signerCount && summary.signerCount > 0
    }

    /// Computes signing progress as completed / total counts and a percentage.
    ///
    /// - Parameters:
    ///   - documentId: The document identifier.
    /// - Returns: A ``SigningProgress`` value suitable for display in a UI progress component.
    public func getSigningProgress(
        documentId: String
    ) async throws -> SigningProgress {
        let details = try await get(documentId: documentId)
        let total = details.assignment?.summary?.signerCount ?? 0
        let signed = details.assignment?.summary?.completedCount ?? 0
        let pending = total - signed
        let pct = total > 0 ? (Double(signed) / Double(total)) * 100.0 : 0
        return SigningProgress(signed: signed, total: total, pending: pending, percentage: pct)
    }

    /// Lists every supported document status and whether documents in that
    /// status can be deleted.
    ///
    /// Mirrors `GET /documents/statuses`. Useful when you need to render UI
    /// controls (e.g. "delete" buttons) that depend on the deletability rule
    /// for the document's current state.
    public func listStatuses() async throws -> [DocumentStatusInfo] {
        let result: PaginatedResult<DocumentStatusInfo> = try await callList(
            "Failed to list document statuses",
            request: .get("/documents/statuses")
        )
        return result.data
    }

    /// Fetches the unauthenticated public summary of a document.
    ///
    /// Mirrors `GET /public/documents/{id}`. Safe to call before the signer
    /// has verified their access code.
    public func getPublicInfo(documentId: String) async throws -> PublicDocumentInfo {
        let did = try requireId(documentId, name: "Document ID")
        return try await call(
            "Failed to fetch public document info",
            request: APIRequest.get("/public/documents/\(did)")
                .withoutWorkspaceCredential())
    }

    /// Emails the 6-digit signing token to a signer.
    ///
    /// Mirrors `PUT /public/documents/{id}/send-token`, a public route: no
    /// workspace credential is sent. The token is delivered by email only;
    /// WhatsApp verification codes are sent by the assignment notification flow.
    ///
    /// Request body: `{ "channel": "email", "recipient": string }`, both required.
    /// Response `data`: `{ "document": { "resource", "id", "name", "page_count",
    /// "created_by" }, "channel": "email", "recipient": string }`.
    ///
    /// - Throws: ``ValidationError`` before any I/O when the recipient is not a
    ///   valid email address or the channel is not ``SendTokenChannel/email``.
    @discardableResult
    public func sendPublicSignToken(
        documentId: String,
        payload: SendTokenPayload
    ) async throws -> SendTokenResponse {
        try await call(
            "Failed to send signing token",
            request: sendPublicSignTokenRequest(documentId: documentId, payload: payload)
        )
    }

    /// Emails the signing token to `email`, discarding the response body.
    ///
    /// Sends `{ "channel": "email", "recipient": email }` to
    /// `PUT /public/documents/{id}/send-token`.
    public func sendPublicSignToken(documentId: String, email: String) async throws {
        try await callVoid(
            "Failed to send signing token",
            request: sendPublicSignTokenRequest(
                documentId: documentId,
                payload: SendTokenPayload(recipient: email, channel: .email)
            )
        )
    }

    /// Confirms a signer's data for a virtual assignment.
    ///
    /// Signers must confirm their data before they can sign the document.
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - payload: The data to confirm (email and/or WhatsApp phone number).
    public func confirmSignerData(
        documentId: String,
        signerAccessCode: String,
        payload: ConfirmSignerDataPayload
    ) async throws {
        let did = try requireId(documentId, name: "Document ID")
        let items = try signingQuery(signerAccessCode)
        let request = try APIRequest.put(
            "/documents/\(did)/signers/confirm-data",
            body: payload,
            queryItems: items
        ).withoutWorkspaceCredential()
        try await callVoid("Failed to confirm signer data", request: request)
    }

    /// Confirms signer data, then reads the signer from `GET /signers/self`.
    ///
    /// The confirmation itself returns no signer. If the read fails, the data is already confirmed:
    /// call `signers.getSelf` instead of confirming again.
    public func confirmSignerDataAndReturnSigner(
        documentId: String,
        signerAccessCode: String,
        payload: ConfirmSignerDataPayload
    ) async throws -> Signer {
        try await confirmSignerData(documentId: documentId, signerAccessCode: signerAccessCode, payload: payload)
        return try await call(
            "Failed to read confirmed signer",
            request: APIRequest.get("/signers/self", queryItems: signingQuery(signerAccessCode))
                .withoutWorkspaceCredential())
    }

    private func sendPublicSignTokenRequest(
        documentId: String,
        payload: SendTokenPayload
    ) throws -> APIRequest {
        let did = try requireId(documentId, name: "Document ID")
        guard payload.channel == .email else {
            throw ValidationError("Signing tokens are delivered by email only")
        }
        _ = try validateEmail(payload.recipient)
        return try APIRequest.put("/public/documents/\(did)/send-token", body: payload)
            .withoutWorkspaceCredential()
    }

    // MARK: - Objective-C / completion-handler API

    /// Uploads a PDF document and delivers the result on the **main queue**.
    @objc(uploadDocument:accountId:completion:)
    public func upload(
        _ data: Data,
        accountId: String?,
        completion: @escaping (DocumentUploadResponse?, Error?) -> Void
    ) {
        let options = DocumentUploadOptions(accountId: accountId)
        withCompletion({ try await self.upload(data, options: options) }, completion: completion)
    }

    /// Lists documents and delivers the result on the **main queue**.
    @objc(listDocumentsWithAccountId:completion:)
    public func list(
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(accountId: accountId) }, completion: completion)
    }

    /// Fetches full document details and delivers the result on the **main queue**.
    @objc(getDocumentWithId:completion:)
    public func get(
        documentId: String,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion({ try await self.get(documentId: documentId) }, completion: completion)
    }

    /// Fetches signer-scoped document details on the main queue.
    @objc(getDocumentWithId:signerAccessCode:completion:)
    public func get(
        documentId: String,
        signerAccessCode: String,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.get(documentId: documentId, signerAccessCode: signerAccessCode)
            }, completion: completion)
    }

    /// Deletes a document and notifies the **main queue** upon completion.
    @objc(deleteDocumentWithId:completion:)
    public func delete(
        documentId: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.delete(documentId: documentId) }, completion: completion)
    }

    /// Cancels a document without deleting it and delivers the result on the main queue.
    @objc(cancelDocumentWithId:completion:)
    public func cancel(
        documentId: String,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion({ try await self.cancel(documentId: documentId) }, completion: completion)
    }

    /// Renames a document and delivers the result on the **main queue**.
    @objc(renameDocumentWithId:name:completion:)
    public func rename(
        documentId: String,
        name: String,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion({ try await self.rename(documentId: documentId, name: name) }, completion: completion)
    }

    /// Searches documents and delivers the result on the **main queue**.
    @objc(searchDocumentsWithTerm:status:accountId:completion:)
    public func search(
        search: String?,
        status: String?,
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.search(search: search, status: status, accountId: accountId) },
            completion: completion)
    }

    /// Completion form of `upload`; delivers the result on the main queue.
    @objc(uploadWithData:options:completion:)
    public func upload(
        _ data: Data,
        options: DocumentUploadOptions?,
        completion: @escaping (DocumentUploadResponse?, Error?) -> Void
    ) {
        withCompletion({ try await self.upload(data, options: options) }, completion: completion)
    }

    /// Completion form of `list`; delivers the result on the main queue.
    @nonobjc
    public func list(
        params: ListParams,
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: params, accountId: accountId) }, completion: completion)
    }

    /// Completion form of `list`; delivers the result on the main queue.
    @objc(listWithDocumentListParams:accountId:completion:)
    public func list(
        params: DocumentListParams,
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: params, accountId: accountId) }, completion: completion)
    }

    /// Completion form of `search`; delivers the result on the main queue.
    @objc(searchWithSearch:status:page:perPage:accountId:completion:)
    public func search(
        search: String?,
        status: String?,
        page: Int,
        perPage: Int,
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.search(
                    search: search, status: status, page: page, perPage: perPage, accountId: accountId)
            }, completion: completion)
    }

    /// Searches with sorting and pagination and delivers items on the main queue.
    @objc(searchWithSearch:status:sort:page:perPage:accountId:completion:)
    public func search(
        search: String?, status: String?, sort: String?, page: Int, perPage: Int, accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.search(
                    search: search, status: status, sort: sort,
                    page: page, perPage: perPage, accountId: accountId)
            }, completion: completion)
    }

    /// Delivers the filtered search on the main queue.
    @objc(searchDocumentsWithParams:expand:accountId:completion:)
    public func search(
        params: DocumentListParams, expand: [String], accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.search(params: params, expand: expand, accountId: accountId) }, completion: completion)
    }

    /// Delivers expanded search results on the main queue.
    public func search(
        search: String?, status: String?, sort: String?, page: Int, perPage: Int, expand: [String], accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.search(
                    search: search, status: status, sort: sort, page: page, perPage: perPage, expand: expand,
                    accountId: accountId)
            }, completion: completion)
    }

    /// Completion form of `waitUntilReady`; delivers the result on the main queue.
    @objc(waitUntilReadyWithDocumentId:options:completion:)
    public func waitUntilReady(
        documentId: String,
        options: WaitUntilReadyOptions,
        completion: @escaping (DocumentUploadResponse?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.waitUntilReady(documentId: documentId, options: options) }, completion: completion)
    }

    /// Completion form of `downloadArtifact`; delivers the result on the main queue.
    @objc(downloadArtifactWithDocumentId:artifact:completion:)
    public func downloadArtifact(
        documentId: String,
        artifact: DocumentArtifactName,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.downloadArtifact(documentId: documentId, artifact: artifact) }, completion: completion)
    }

    /// Downloads a signer-scoped artifact on the main queue.
    @objc(downloadArtifactWithDocumentId:artifact:signerAccessCode:completion:)
    public func downloadArtifact(
        documentId: String,
        artifact: DocumentArtifactName,
        signerAccessCode: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadArtifact(
                    documentId: documentId, artifact: artifact, signerAccessCode: signerAccessCode
                )
            }, completion: completion)
    }

    /// Completion form of `downloadThumbnail`; delivers the result on the main queue.
    @objc(downloadThumbnailWithDocumentId:completion:)
    public func downloadThumbnail(
        documentId: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion({ try await self.downloadThumbnail(documentId: documentId) }, completion: completion)
    }

    /// Downloads the certificated thumbnail on the main queue.
    @objc(downloadCertificatedThumbnailWithDocumentId:completion:)
    public func downloadCertificatedThumbnail(
        documentId: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadCertificatedThumbnail(documentId: documentId)
            }, completion: completion)
    }

    /// Downloads a signer-scoped thumbnail on the main queue.
    @objc(downloadThumbnailWithDocumentId:signerAccessCode:completion:)
    public func downloadThumbnail(
        documentId: String,
        signerAccessCode: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadThumbnail(
                    documentId: documentId, signerAccessCode: signerAccessCode
                )
            }, completion: completion)
    }

    /// Completion form of `downloadPage`; delivers the result on the main queue.
    @objc(downloadPageWithDocumentId:pageId:completion:)
    public func downloadPage(
        documentId: String,
        pageId: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion({ try await self.downloadPage(documentId: documentId, pageId: pageId) }, completion: completion)
    }

    /// Downloads a certificated page render on the main queue.
    @objc(downloadCertificatedPageWithDocumentId:pageId:completion:)
    public func downloadCertificatedPage(
        documentId: String,
        pageId: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadCertificatedPage(documentId: documentId, pageId: pageId)
            }, completion: completion)
    }

    /// Downloads a signer-scoped page on the main queue.
    @objc(downloadPageWithDocumentId:pageId:signerAccessCode:completion:)
    public func downloadPage(
        documentId: String,
        pageId: String,
        signerAccessCode: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadPage(
                    documentId: documentId, pageId: pageId, signerAccessCode: signerAccessCode
                )
            }, completion: completion)
    }

    /// Completion form of `activities`; delivers the result on the main queue.
    @objc(activitiesWithDocumentId:completion:)
    public func activities(
        documentId: String,
        completion: @escaping ([DocumentActivity]?, Error?) -> Void
    ) {
        withCompletion({ try await self.activities(documentId: documentId) }, completion: completion)
    }

    /// Reads an activity page and delivers the items on the main queue.
    @nonobjc
    public func activities(
        documentId: String, params: ListParams,
        completion: @escaping ([DocumentActivity]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.activities(documentId: documentId, params: params) }, completion: completion)
    }

    /// Accepts `page`, `per-page`, and `sort` and delivers activity items on the main queue.
    @objc(activitiesWithDocumentId:query:completion:)
    public func activities(
        documentId: String, query: [String: String],
        completion: @escaping ([DocumentActivity]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.activities(documentId: documentId, params: ListParams(extra: query)) },
            completion: completion)
    }

    /// Completion form of `createFromTemplate`; delivers the result on the main queue.
    @objc(createFromTemplateWithTemplateId:signers:options:accountId:completion:)
    public func createFromTemplate(
        templateId: String,
        signers: [TemplateSigner],
        options: CreateDocumentFromTemplateOptions?,
        accountId: String?,
        completion: @escaping (DocumentUploadResponse?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.createFromTemplate(
                    templateId: templateId, signers: signers, options: options, accountId: accountId)
            }, completion: completion)
    }

    /// Completion form of `estimateCostFromTemplate`; delivers the result on the main queue.
    @objc(estimateCostFromTemplateWithTemplateId:signers:accountId:completion:)
    public func estimateCostFromTemplate(
        templateId: String,
        signers: [TemplateSigner],
        accountId: String?,
        completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        estimateCostFromTemplate(
            templateId: templateId, signers: signers, requireSignatureImage: nil, accountId: accountId,
            completion: completion)
    }

    /// Delivers the template estimate on the main queue. Pass nil to omit the image requirement.
    @objc(estimateCostFromTemplateWithTemplateId:signers:requireSignatureImage:accountId:completion:)
    public func estimateCostFromTemplate(
        templateId: String, signers: [TemplateSigner], requireSignatureImage: NSNumber?, accountId: String?,
        completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.estimateCostFromTemplate(
                    templateId: templateId, signers: signers, requireSignatureImage: requireSignatureImage?.boolValue,
                    accountId: accountId)
            }, completion: completion)
    }

    /// Delivers the template estimate for these creation options on the main queue.
    @objc(estimateCostFromTemplateWithTemplateId:signers:options:accountId:completion:)
    public func estimateCostFromTemplate(
        templateId: String, signers: [TemplateSigner], options: CreateDocumentFromTemplateOptions,
        accountId: String?, completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.estimateCostFromTemplate(
                    templateId: templateId, signers: signers, options: options, accountId: accountId)
            }, completion: completion)
    }

    /// Completion form of `verify`; delivers the result on the main queue.
    @objc(verifyWithSignatureHash:completion:)
    public func verify(
        signatureHash: String,
        completion: @escaping (NSNumber?, Error?) -> Void
    ) {
        withCompletion({ NSNumber(value: try await self.verify(signatureHash: signatureHash)) }, completion: completion)
    }

    /// Completion form of `verifyDetails`; delivers the result on the main queue.
    @objc(verifyDetailsWithSignatureHash:completion:)
    public func verifyDetails(
        signatureHash: String,
        completion: @escaping (DocumentVerification?, Error?) -> Void
    ) {
        withCompletion({ try await self.verifyDetails(signatureHash: signatureHash) }, completion: completion)
    }

    /// Completion form of `isFullySigned`; delivers the result on the main queue.
    @objc(isFullySignedWithDocumentId:completion:)
    public func isFullySigned(
        documentId: String,
        completion: @escaping (NSNumber?, Error?) -> Void
    ) {
        withCompletion(
            { NSNumber(value: try await self.isFullySigned(documentId: documentId)) }, completion: completion)
    }

    /// Completion form of `getSigningProgress`; delivers the result on the main queue.
    @objc(getSigningProgressWithDocumentId:completion:)
    public func getSigningProgress(
        documentId: String,
        completion: @escaping (SigningProgress?, Error?) -> Void
    ) {
        withCompletion({ try await self.getSigningProgress(documentId: documentId) }, completion: completion)
    }

    /// Completion form of `listStatuses`; delivers the result on the main queue.
    @objc(listStatusesWithCompletion:)
    public func listStatuses(
        completion: @escaping ([DocumentStatusInfo]?, Error?) -> Void
    ) {
        withCompletion({ try await self.listStatuses() }, completion: completion)
    }

    /// Completion form of `getPublicInfo`; delivers the result on the main queue.
    @objc(getPublicInfoWithDocumentId:completion:)
    public func getPublicInfo(
        documentId: String,
        completion: @escaping (PublicDocumentInfo?, Error?) -> Void
    ) {
        withCompletion({ try await self.getPublicInfo(documentId: documentId) }, completion: completion)
    }

    /// Completion form of `sendPublicSignToken`; delivers the result on the main queue.
    @objc(sendPublicSignTokenWithDocumentId:payload:completion:)
    public func sendPublicSignToken(
        documentId: String,
        payload: SendTokenPayload,
        completion: @escaping (SendTokenResponse?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.sendPublicSignToken(documentId: documentId, payload: payload) }, completion: completion)
    }

    /// Completion form of `sendPublicSignToken`; delivers the result on the main queue.
    @objc(sendPublicSignTokenWithDocumentId:email:completion:)
    public func sendPublicSignToken(
        documentId: String,
        email: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            { try await self.sendPublicSignToken(documentId: documentId, email: email) }, completion: completion)
    }

    /// Completion form of `confirmSignerData`; delivers the result on the main queue.
    @objc(confirmSignerDataWithDocumentId:signerAccessCode:payload:completion:)
    public func confirmSignerData(
        documentId: String,
        signerAccessCode: String,
        payload: ConfirmSignerDataPayload,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.confirmSignerData(
                    documentId: documentId, signerAccessCode: signerAccessCode, payload: payload)
            }, completion: completion)
    }

    /// Completion form of `confirmSignerDataAndReturnSigner`; delivers the result on the main queue.
    @objc(confirmSignerDataAndReturnSignerWithDocumentId:signerAccessCode:payload:completion:)
    public func confirmSignerDataAndReturnSigner(
        documentId: String,
        signerAccessCode: String,
        payload: ConfirmSignerDataPayload,
        completion: @escaping (Signer?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.confirmSignerDataAndReturnSigner(
                    documentId: documentId, signerAccessCode: signerAccessCode, payload: payload)
            }, completion: completion)
    }

    /// Accepts wire query names and delivers list items on the main queue.
    @objc(listWithQuery:accountId:completion:)
    public func list(
        query: [String: String],
        accountId: String?,
        completion: @escaping ([DocumentListItem]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.list(params: ListParams(extra: query), accountId: accountId) }, completion: completion)
    }

}
