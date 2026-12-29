import Foundation

/// Manages signer records within a workspace.
///
/// Access this resource through ``AssinafyClient/signers``.
///
/// ## Idempotent creation
/// ``create(_:accountId:)`` first searches for an existing signer with the same
/// email address. If one is found it is returned without creating a duplicate.
///
/// ## Example
/// ```swift
/// let signer = try await client.signers.create(
///     CreateSignerPayload(fullName: "John Doe", email: "john@example.invalid")
/// )
/// ```
@objcMembers
public final class SignerResource: BaseResource, @unchecked Sendable {

    /// Mirrors `GET /sign/theme`. Uses only the signer code; available before verification and after access closes.
    public func theme(signerAccessCode: String) async throws -> AccountTheme {
        let query = try signingQuery(signerAccessCode)
        return try await call(
            "Failed to fetch signer branding",
            request: APIRequest.get("/sign/theme", queryItems: query)
                .withoutWorkspaceCredential())
    }

    /// Delivers the result on the main queue.
    public func theme(signerAccessCode: String, completion: @escaping (AccountTheme?, Error?) -> Void) {
        withCompletion({ try await self.theme(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Mirrors `GET /sign/logo`. Uses only the signer code; available before verification and after access closes.
    public func downloadLogo(signerAccessCode: String) async throws -> Data {
        let query = try signingQuery(signerAccessCode)
        return try await callData(
            "Failed to fetch signer branding",
            request: APIRequest.get("/sign/logo", queryItems: query)
                .withoutWorkspaceCredential())
    }

    /// Delivers the result on the main queue.
    public func downloadLogo(signerAccessCode: String, completion: @escaping (Data?, Error?) -> Void) {
        withCompletion({ try await self.downloadLogo(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Mirrors `POST /sign/certified-copy`. Sends only to the original contact. documentId selects another document of the code’s envelope.
    public func resendCertifiedCopy(signerAccessCode: String, documentId: String? = nil) async throws -> CertifiedCopy {
        let query = try signingQuery(signerAccessCode)
        var body: [String: String] = [:]
        if let documentId { body["document_id"] = try requireId(documentId, name: "Document ID") }
        let request = APIRequest(
            method: .post, path: "/sign/certified-copy",
            queryItems: query,
            body: try JSONEncoder.assinafy.encode(body), credential: .withheld)
        return try await call("Failed to resend certified copy", request: request)
    }

    /// Delivers the result on the main queue.
    public func resendCertifiedCopy(
        signerAccessCode: String, documentId: String?, completion: @escaping (CertifiedCopy?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.resendCertifiedCopy(signerAccessCode: signerAccessCode, documentId: documentId) },
            completion: completion)
    }

    /// Mirrors `POST /signers/downloads/{token}/resend`. Works with an expired token; enforces the original channel and resend limits.
    public func resendCertifiedCopy(downloadToken: String) async throws -> CertifiedCopy {
        let token = try requireId(downloadToken, name: "Download token")
        return try await call(
            "Failed to resend certified copy",
            request: APIRequest.post("/signers/downloads/\(token)/resend").withoutWorkspaceCredential())
    }

    /// Delivers the result on the main queue.
    public func resendCertifiedCopy(downloadToken: String, completion: @escaping (CertifiedCopy?, Error?) -> Void) {
        withCompletion({ try await self.resendCertifiedCopy(downloadToken: downloadToken) }, completion: completion)
    }

    /// Mirrors `GET /signers/downloads/{token}` with optional /pades. Expired links throw APIError 302; request a new copy.
    public func downloadCertifiedCopy(downloadToken: String, pades: Bool = false) async throws -> Data {
        let token = try requireId(downloadToken, name: "Download token")
        var request = APIRequest.get("/signers/downloads/\(token)" + (pades ? "/pades" : ""))
            .withoutWorkspaceCredential()
        // Expired links redirect to HTML; surface the 302 instead of returning it as PDF bytes.
        request.followsRedirects = false
        return try await callData("Failed to download certified copy", request: request)
    }

    /// Delivers the result on the main queue.
    public func downloadCertifiedCopy(downloadToken: String, pades: Bool, completion: @escaping (Data?, Error?) -> Void)
    {
        withCompletion(
            { try await self.downloadCertifiedCopy(downloadToken: downloadToken, pades: pades) }, completion: completion
        )
    }

    // MARK: - Swift async API

    /// Creates a signer in the workspace, or returns the existing signer if the email already exists.
    ///
    /// - Parameters:
    ///   - payload: The signer creation payload.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: The newly created or pre-existing ``Signer``.
    /// - Throws: ``ValidationError`` for invalid input, ``APIError`` on HTTP failure.
    public func create(
        _ payload: CreateSignerPayload,
        accountId: String? = nil
    ) async throws -> Signer {
        try validateCreatePayload(payload)
        let id = try self.accountId(accountId)

        if let email = payload.email {
            do {
                if let existing = try await findByEmail(email, accountId: id) {
                    logger.info("Using existing signer", context: ["signerId": existing.id])
                    return existing
                }
            } catch let error as APIError where error.code == "InsufficientScope" {
                // A write-only OAuth token may create a signer but not look one up.
            }
        }

        logger.info("Creating signer")
        do {
            let request = try APIRequest.post("/accounts/\(id)/signers", body: payload)
                .withIdempotencyKey(payload.idempotencyKey)
            return try await call("Failed to create signer", request: request)
        } catch let error as APIError where error.statusCode == 409 {
            if let email = payload.email {
                if let duplicate = try await findByEmail(email, accountId: id) {
                    logger.info("Signer already exists, reusing", context: ["signerId": duplicate.id])
                    return duplicate
                }
            }
            throw error
        }
    }

    /// Fetches a signer by their ID.
    ///
    /// - Parameters:
    ///   - signerId: The unique signer identifier.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: The matching ``Signer``.
    public func get(signerId: String, accountId: String? = nil) async throws -> Signer {
        let id = try self.accountId(accountId)
        let sid = try requireId(signerId, name: "Signer ID")
        return try await call(
            "Failed to fetch signer",
            request: .get("/accounts/\(id)/signers/\(sid)"))
    }

    /// Lists all signers in the workspace.
    ///
    /// - Parameters:
    ///   - params: Pagination and search parameters.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: A ``PaginatedResult`` containing ``Signer`` objects.
    public func list(
        params: ListParams = ListParams(),
        accountId: String? = nil
    ) async throws -> PaginatedResult<Signer> {
        let id = try self.accountId(accountId)
        let items = params.toQueryItems()
        return try await callList(
            "Failed to list signers",
            request: .get(
                "/accounts/\(id)/signers",
                queryItems: items.isEmpty ? nil : items))
    }

    /// Updates a signer's details.
    ///
    /// - Parameters:
    ///   - signerId: The ID of the signer to update.
    ///   - payload: Fields to change.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: The updated ``Signer``.
    public func update(
        signerId: String,
        payload: UpdateSignerPayload,
        accountId: String? = nil
    ) async throws -> Signer {
        let id = try self.accountId(accountId)
        let sid = try requireId(signerId, name: "Signer ID")
        let request = try APIRequest.put("/accounts/\(id)/signers/\(sid)", body: payload)
        return try await call("Failed to update signer", request: request)
    }

    /// Deletes a signer from the workspace.
    ///
    /// - Parameters:
    ///   - signerId: The ID of the signer to delete.
    ///   - accountId: Override the client's default account ID.
    public func delete(signerId: String, accountId: String? = nil) async throws {
        let id = try self.accountId(accountId)
        let sid = try requireId(signerId, name: "Signer ID")
        try await callVoid(
            "Failed to delete signer",
            request: .delete("/accounts/\(id)/signers/\(sid)"))
    }

    /// Searches for a signer by email address.
    ///
    /// Email matching is case-insensitive; pagination headers drive later search pages.
    ///
    /// - Parameters:
    ///   - email: The email address to search for.
    ///   - accountId: Override the client's default account ID.
    /// - Returns: The matching ``Signer``, or `nil` if none exists.
    public func findByEmail(_ email: String, accountId: String? = nil) async throws -> Signer? {
        try assertValidEmail(email)
        do {
            var params = ListParams(perPage: 100, search: email)
            let lower = email.lowercased()
            while true {
                let result = try await list(params: params, accountId: accountId)
                if let signer = result.data.first(where: { $0.email?.lowercased() == lower }) {
                    return signer
                }
                let page = params.page ?? 1
                guard let lastPage = result.meta?.lastPage, page < lastPage else { return nil }
                params.page = page + 1
            }
        } catch let error as APIError where error.statusCode == 404 {
            return nil
        }
    }

    // MARK: - Signer Self-Service (signer-facing flows)

    /// Mirrors `GET /signers/workflow`. Read the participant's role and available handoff after verification.
    public func workflow(signerAccessCode: String) async throws -> SigningWorkflow {
        let query = try signingQuery(signerAccessCode)
        return try await call(
            "Failed to read signing workflow",
            request: APIRequest.get("/signers/workflow", queryItems: query)
                .withoutWorkspaceCredential())
    }

    /// Delivers the workflow on the main queue.
    public func workflow(signerAccessCode: String, completion: @escaping (SigningWorkflow?, Error?) -> Void) {
        withCompletion({ try await self.workflow(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Mirrors `POST /signers/approve`. Only an approver can approve. Confirm scrolling only after reading.
    public func approve(signerAccessCode: String, scrolledToEnd: Bool = false) async throws {
        try await submitWorkflowAction(
            "/signers/approve", code: signerAccessCode, body: ["scrolled_to_end": scrolledToEnd])
    }

    /// Delivers the approval result on the main queue.
    public func approve(signerAccessCode: String, scrolledToEnd: Bool, completion: @escaping (Error?) -> Void) {
        withVoidCompletion(
            { try await self.approve(signerAccessCode: signerAccessCode, scrolledToEnd: scrolledToEnd) },
            completion: completion)
    }

    /// Mirrors `POST /signers/handoff`. Transfers the previewed documents once and expires their old links.
    public func handoff(signerAccessCode: String, payload: SignerHandoffPayload) async throws {
        try validateTransfer(documentIds: payload.documentIds, reason: payload.reason)
        guard !payload.fullName.isBlank, payload.email != nil || payload.whatsappPhoneNumber?.isBlank == false else {
            throw ValidationError("A handoff requires a name and contact details for the invitation channel")
        }
        if let email = payload.email { try validateEmail(email) }
        try await submitWorkflowAction("/signers/handoff", code: signerAccessCode, body: payload)
    }

    /// Delivers the handoff result on the main queue.
    public func handoff(signerAccessCode: String, payload: SignerHandoffPayload, completion: @escaping (Error?) -> Void)
    {
        withVoidCompletion(
            { try await self.handoff(signerAccessCode: signerAccessCode, payload: payload) }, completion: completion)
    }

    private func submitWorkflowAction(_ path: String, code: String, body: some Encodable & Sendable) async throws {
        var request = APIRequest(
            method: .post, path: path, queryItems: try signingQuery(code),
            body: try JSONEncoder.assinafy.encode(body)
        ).withoutWorkspaceCredential()
        request.followsRedirects = false
        try await callVoid("Failed to submit signing workflow action", request: request)
    }

    /// Mirrors `GET /signers/identity-verification`, using only the signer access code.
    /// `InReview` permits signing; certification waits for the workspace's decision.
    public func identityVerification(signerAccessCode: String) async throws -> IdentityVerificationState {
        let query = try signingQuery(signerAccessCode)
        let request = APIRequest.get(
            "/signers/identity-verification",
            queryItems: query
        ).withoutWorkspaceCredential()
        return try await call("Failed to fetch identity verification", request: request)
    }

    /// Mirrors `POST /signers/identity-verification`. Records explicit biometric consent.
    /// Start only when `canStart` is true; preserve the returned capture URL's fragment.
    public func startIdentityVerification(
        signerAccessCode: String,
        payload: StartIdentityVerificationPayload
    ) async throws -> IdentityVerificationSession {
        let query = try signingQuery(signerAccessCode)
        guard payload.consent else { throw ValidationError("Explicit biometric consent is required") }
        let request = APIRequest(
            method: .post,
            path: "/signers/identity-verification",
            queryItems: query,
            body: try JSONEncoder.assinafy.encode(payload),
            credential: .withheld
        )
        return try await call("Failed to start identity verification", request: request)
    }

    /// Fetches the signer's own information using a signer access code.
    ///
    /// - Parameter signerAccessCode: The access code issued for this signing session.
    /// - Returns: ``SignerSelfInfo`` with additional fields like `hasSignature` and `hasInitial`.
    public func getSelf(signerAccessCode: String) async throws -> SignerSelfInfo {
        let items = try signingQuery(signerAccessCode)
        return try await call(
            "Failed to fetch signer self info",
            request: APIRequest.get("/signers/self", queryItems: items)
                .withoutWorkspaceCredential())
    }

    /// Allows a signer to accept the terms of use.
    ///
    /// - Parameter signerAccessCode: The access code issued for this signing session.
    /// - Returns: ``AcceptTermsResponse`` confirming acceptance. The current
    ///   API returns no profile data, so legacy `fullName` and `email` values
    ///   are empty unless an older server includes them.
    public func acceptTerms(signerAccessCode: String) async throws -> AcceptTermsResponse {
        let request = try acceptTermsRequest(signerAccessCode: signerAccessCode)
        let data = try await callData("Failed to accept terms", request: request)
        guard !data.isEmpty else {
            return AcceptTermsResponse(fullName: "", email: "", hasAcceptedTerms: true)
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            object["status"] != nil || object["message"] != nil || object["data"] != nil,
            let envelope = try? JSONDecoder.assinafy.decode(
                AssinafyEnvelope<AcceptTermsResponse>.self,
                from: data
            )
        {
            if let status = envelope.status, !(200..<300).contains(status) {
                throw APIError.from(statusCode: status, responseData: object)
            }
            return envelope.data
                ?? AcceptTermsResponse(fullName: "", email: "", hasAcceptedTerms: true)
        }
        return try JSONDecoder.assinafy.decode(AcceptTermsResponse.self, from: data)
    }

    /// Accepts the signer terms and handles the documented bare response envelope.
    public func acceptTermsWithoutResponse(signerAccessCode: String) async throws {
        try await callVoid(
            "Failed to accept terms",
            request: try acceptTermsRequest(signerAccessCode: signerAccessCode)
        )
    }

    /// Mirrors `PUT /signers/language`. Returns the saved language for this and future requests in this workspace.
    public func setLanguage(_ language: String, signerAccessCode: String) async throws -> String {
        let query = try signingQuery(signerAccessCode)
        guard !language.isBlank else { throw ValidationError("Language is required") }
        let request = try APIRequest.put(
            "/signers/language", body: ["language": language],
            queryItems: query
        )
        .withoutWorkspaceCredential()
        struct SavedLanguage: Decodable { let language: String }
        let result: SavedLanguage = try await call("Failed to save signer language", request: request)
        return result.language
    }

    /// Delivers the saved language on the main queue.
    @objc(setLanguage:signerAccessCode:completion:)
    public func setLanguage(
        _ language: String, signerAccessCode: String, completion: @escaping (String?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.setLanguage(language, signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Mirrors `PUT /signers/stop-reminders`. Stops automatic reminders for the current signing request.
    public func stopReminders(signerAccessCode: String) async throws {
        let query = try signingQuery(signerAccessCode)
        let request = APIRequest(
            method: .put,
            path: "/signers/stop-reminders",
            queryItems: query,
            credential: .withheld
        )
        try await callVoid("Failed to stop signer reminders", request: request)
    }

    /// Verifies a signer's email or WhatsApp channel using its verification code.
    ///
    /// - Parameter payload: The verification code and signer access code.
    /// - Throws: ``APIError`` if verification fails.
    public func verifyEmail(payload: VerifyEmailPayload) async throws {
        guard !payload.verificationCode.isBlank else { throw ValidationError("Verification code is required") }
        let query = try signingQuery(payload.signerAccessCode)
        let request = APIRequest(
            method: .post,
            path: "/verify",
            queryItems: query,
            body: try JSONEncoder.assinafy.encode(payload),
            credential: .withheld
        )
        try await callVoid("Failed to verify email", request: request)
    }

    /// Uploads a signature or initial image for a signer.
    ///
    /// - Parameters:
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - type: The type of image to upload (signature or initial).
    ///   - imageData: PNG or JPEG image data.
    ///   - reuse: When `true`, marks the uploaded image to be reused for future
    ///     documents (sends `reuse=true`). Defaults to `false`.
    public func uploadSignature(
        signerAccessCode: String,
        type: SignatureType,
        imageData: Data,
        reuse: Bool = false
    ) async throws {
        try await uploadSignature(
            signerAccessCode: signerAccessCode, type: type,
            imageData: imageData, reusePreference: reuse ? true : nil)
    }

    /// Mirrors `POST /signature`, explicitly setting or preserving the reuse preference.
    /// Pass false to stop reusing the saved image, true to opt in, or nil to leave it unchanged.
    @nonobjc
    public func uploadSignature(
        signerAccessCode: String,
        type: SignatureType,
        imageData: Data,
        reusePreference: Bool?
    ) async throws {
        var items = try signingQuery(signerAccessCode)
        let contentType: String
        if imageData.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            contentType = "image/png"
        } else if imageData.starts(with: [0xFF, 0xD8, 0xFF]) {
            contentType = "image/jpeg"
        } else {
            throw ValidationError("Signature image must be PNG or JPEG data")
        }
        items.append(.init(name: "type", value: type.stringValue))
        if let reusePreference { items.append(.init(name: "reuse", value: reusePreference ? "true" : "false")) }
        let request = APIRequest(
            method: .post,
            path: "/signature",
            queryItems: items,
            body: imageData,
            contentType: contentType,
            credential: .withheld
        )
        try await callVoid("Failed to upload signature", request: request)
    }

    /// Downloads a signer's signature or initial image.
    ///
    /// - Parameters:
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - type: The type of image to download (signature or initial).
    /// - Returns: The raw image data (PNG or JPEG).
    public func downloadSignature(
        signerAccessCode: String,
        type: SignatureType
    ) async throws -> Data {
        let items = try signingQuery(signerAccessCode)
        return try await callData(
            "Failed to download signature",
            request: APIRequest.get("/signature/\(type.stringValue)", queryItems: items)
                .withoutWorkspaceCredential())
    }

    // MARK: - Signer-facing document endpoints

    /// Retrieves the signer's current document via the access code.
    ///
    /// Mirrors `GET /signers/{signer_id}/document?signer-access-code=...`.
    /// The returned document mirrors the standard ``DocumentDetails`` shape
    /// but omits the `pages` array and filters `assignment.items` to the
    /// current signer's items.
    public func getCurrentDocument(
        signerId: String,
        signerAccessCode: String
    ) async throws -> DocumentDetails {
        try await getCurrentDocument(signerId: signerId, signerAccessCode: signerAccessCode, expand: [])
    }

    /// Mirrors `GET /signers/{signerId}/document` with optional envelope expansion.
    public func getCurrentDocument(signerId: String, signerAccessCode: String, expand: [String]) async throws
        -> DocumentDetails
    {
        let sid = try requireId(signerId, name: "Signer ID")
        var items = try signingQuery(signerAccessCode)
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        return try await call(
            "Failed to fetch signer's current document",
            request: APIRequest.get(
                "/signers/\(sid)/document",
                queryItems: items
            )
            .withoutWorkspaceCredential())
    }

    /// Delivers the result on the main queue.
    @objc(getCurrentDocumentWithSignerId:signerAccessCode:expand:completion:)
    public func getCurrentDocument(
        signerId: String, signerAccessCode: String, expand: [String],
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.getCurrentDocument(
                    signerId: signerId, signerAccessCode: signerAccessCode, expand: expand)
            }, completion: completion)
    }

    /// Lists every document the signer has access to with the given access code.
    ///
    /// Mirrors `GET /signers/{signer_id}/documents?signer-access-code=...`.
    public func listSignerDocuments(
        signerId: String,
        signerAccessCode: String,
        params: SignerDocumentListParams = SignerDocumentListParams()
    ) async throws -> PaginatedResult<DocumentDetails> {
        let sid = try requireId(signerId, name: "Signer ID")
        let items = try params.toQueryItems() + signingQuery(signerAccessCode)
        return try await callList(
            "Failed to list signer documents",
            request: APIRequest.get("/signers/\(sid)/documents", queryItems: items)
                .withoutWorkspaceCredential()
        )
    }

    /// Searches the signer's accessible documents (lightweight).
    ///
    /// Mirrors `GET /signers/{signer_id}/documents/search?signer-access-code=...`.
    ///
    /// - Parameters:
    ///   - signerId: The signer identifier.
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - search: Free-text search term.
    ///   - status: One document status, or several separated by commas.
    public func searchSignerDocuments(
        signerId: String,
        signerAccessCode: String,
        search: String? = nil,
        status: String? = nil
    ) async throws -> PaginatedResult<DocumentDetails> {
        try await searchSignerDocuments(
            signerId: signerId, signerAccessCode: signerAccessCode,
            params: SignerDocumentListParams(status: status, search: search))
    }

    /// Searches with every filter, sorting and pagination option. Sends only the signer access code.
    public func searchSignerDocuments(
        signerId: String, signerAccessCode: String, params: SignerDocumentListParams
    ) async throws -> PaginatedResult<DocumentDetails> {
        let sid = try requireId(signerId, name: "Signer ID")
        let items = try params.toQueryItems() + signingQuery(signerAccessCode)
        return try await callList(
            "Failed to search signer documents",
            request: APIRequest.get("/signers/\(sid)/documents/search", queryItems: items)
                .withoutWorkspaceCredential()
        )
    }

    /// Lists a workspace signer's documents using the client's workspace credential.
    ///
    /// Mirrors `GET /signers/{signer_id}/documents` authenticated with the
    /// API key or bearer token; the signer must belong to the credential's
    /// workspace. Response `data`: an array of
    /// documents in the ``DocumentDetails`` shape, with `X-Pagination-*` headers
    /// in ``PaginatedResult/meta``. Use
    /// ``listSignerDocuments(signerId:signerAccessCode:params:)`` from a signer's
    /// signing link instead; that form sends only the access code.
    public func listDocumentsAsWorkspace(
        signerId: String,
        params: SignerDocumentListParams = SignerDocumentListParams()
    ) async throws -> PaginatedResult<DocumentDetails> {
        let sid = try requireId(signerId, name: "Signer ID")
        return try await callList(
            "Failed to list signer documents",
            request: .get("/signers/\(sid)/documents", queryItems: params.toQueryItems())
        )
    }

    /// Searches a workspace signer's documents using the client's workspace credential.
    ///
    /// Mirrors `GET /signers/{signer_id}/documents/search?search=...`
    /// authenticated with the API key or bearer token; the signer must belong
    /// to the credential's workspace. Response `data`: an array of compact
    /// documents decoded as ``DocumentDetails``.
    public func searchDocumentsAsWorkspace(
        signerId: String,
        search: String? = nil
    ) async throws -> PaginatedResult<DocumentDetails> {
        try await searchDocumentsAsWorkspace(signerId: signerId, params: SignerDocumentListParams(search: search))
    }

    /// Searches with every filter, sorting and pagination option, using the workspace credential.
    public func searchDocumentsAsWorkspace(
        signerId: String, params: SignerDocumentListParams
    ) async throws -> PaginatedResult<DocumentDetails> {
        let sid = try requireId(signerId, name: "Signer ID")
        return try await callList(
            "Failed to search signer documents",
            request: .get("/signers/\(sid)/documents/search", queryItems: params.toQueryItems())
        )
    }

    /// Signs multiple virtual-method documents in one call.
    ///
    /// Mirrors `PUT /signers/documents/sign-multiple?signer-access-code=...`.
    public func signMultipleDocuments(
        signerAccessCode: String,
        documentIds: [String]
    ) async throws {
        try await signMultipleDocuments(
            signerAccessCode: signerAccessCode, documentIds: documentIds, scrolledToEnd: false)
    }

    /// Set scrolledToEnd only after the signer reaches the end of every submitted document.
    public func signMultipleDocuments(signerAccessCode: String, documentIds: [String], scrolledToEnd: Bool) async throws
    {
        let query = try signingQuery(signerAccessCode, scrolledToEnd: scrolledToEnd)
        guard !documentIds.isEmpty else {
            throw ValidationError("documentIds must not be empty")
        }
        for documentId in documentIds {
            _ = try requireId(documentId, name: "Document ID")
        }
        let payload = SignMultipleDocumentsPayload(documentIds: documentIds)
        let body = try JSONEncoder.assinafy.encode(payload)
        let request = APIRequest(
            method: .put,
            path: "/signers/documents/sign-multiple",
            queryItems: query,
            body: body,
            credential: .withheld
        )
        try await callVoid("Failed to sign multiple documents", request: request)
    }

    /// Delivers the signing result on the main queue.
    public func signMultipleDocuments(
        signerAccessCode: String, documentIds: [String], scrolledToEnd: Bool, completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.signMultipleDocuments(
                    signerAccessCode: signerAccessCode, documentIds: documentIds, scrolledToEnd: scrolledToEnd)
            }, completion: completion)
    }

    /// Declines multiple documents in one call.
    ///
    /// Mirrors `PUT /signers/documents/decline-multiple?signer-access-code=...`.
    public func declineMultipleDocuments(
        signerAccessCode: String,
        documentIds: [String],
        reason: String
    ) async throws {
        let query = try signingQuery(signerAccessCode)
        guard !documentIds.isEmpty else {
            throw ValidationError("documentIds must not be empty")
        }
        for documentId in documentIds {
            _ = try requireId(documentId, name: "Document ID")
        }
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Decline reason is required")
        }
        let payload = DeclineMultipleDocumentsPayload(documentIds: documentIds, declineReason: reason)
        let body = try JSONEncoder.assinafy.encode(payload)
        let request = APIRequest(
            method: .put,
            path: "/signers/documents/decline-multiple",
            queryItems: query,
            body: body,
            credential: .withheld
        )
        try await callVoid("Failed to decline multiple documents", request: request)
    }

    /// Mirrors `GET /signers/{signerId}/documents/{documentId}/download/{artifactName}`.
    /// Legacy links without a code return APIError 302. Use a signer code for the
    /// original, or downloadCertifiedCopy(downloadToken:pades:) for a completed copy.
    public func downloadSignerDocumentArtifact(
        signerId: String, documentId: String, artifact: DocumentArtifactName
    ) async throws -> Data {
        let sid = try requireId(signerId, name: "Signer ID")
        let did = try requireId(documentId, name: "Document ID")
        var request = APIRequest.get("/signers/\(sid)/documents/\(did)/download/\(artifact.pathValue)")
            .withoutWorkspaceCredential()
        request.followsRedirects = false
        return try await callData("Failed to download signer document artifact", request: request)
    }

    /// Downloads the original using only the signer access code. Certified copies
    /// are delivered through the original notification channel; other artifacts return 403.
    public func downloadSignerDocumentArtifact(
        signerId: String, documentId: String, artifact: DocumentArtifactName,
        signerAccessCode: String
    ) async throws -> Data {
        let sid = try requireId(signerId, name: "Signer ID")
        let did = try requireId(documentId, name: "Document ID")
        let query = try signingQuery(signerAccessCode)
        return try await callData(
            "Failed to download signer document artifact",
            request: APIRequest.get(
                "/signers/\(sid)/documents/\(did)/download/\(artifact.pathValue)",
                queryItems: query
            ).withoutWorkspaceCredential())
    }

    /// Retrieves document assignment details from the generic signer endpoint.
    ///
    /// Mirrors `GET /sign?signer-access-code=...`. This is useful when a
    /// signing URL carries only an access code and not a signer ID.
    public func getSigningDocument(
        signerAccessCode: String,
        hasAcceptedTerms: Bool? = nil
    ) async throws -> DocumentDetails {
        try await getSigningDocument(signerAccessCode: signerAccessCode, hasAcceptedTerms: hasAcceptedTerms, expand: [])
    }

    /// Mirrors `GET /sign` with envelope or require_scroll_to_end expansion and optional document selection.
    public func getSigningDocument(
        signerAccessCode: String, hasAcceptedTerms: Bool? = nil, expand: [String], documentId: String? = nil
    ) async throws -> DocumentDetails {
        var items = try signingQuery(signerAccessCode)
        if !expand.isEmpty { items.append(.init(name: "expand", value: expand.joined(separator: ","))) }
        if let documentId {
            items.append(.init(name: "document_id", value: try requireId(documentId, name: "Document ID")))
        }
        if let hasAcceptedTerms {
            items.append(.init(name: "has_accepted_terms", value: hasAcceptedTerms ? "true" : "false"))
        }
        return try await call(
            "Failed to fetch signing document",
            request: APIRequest.get("/sign", queryItems: items).withoutWorkspaceCredential()
        )
    }

    /// Delivers an expanded signing document on the main queue.
    @objc(getSigningDocumentWithSignerAccessCode:hasAcceptedTerms:expand:documentId:completion:)
    public func getSigningDocument(
        signerAccessCode: String, hasAcceptedTerms: NSNumber?, expand: [String], documentId: String?,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.getSigningDocument(
                    signerAccessCode: signerAccessCode,
                    hasAcceptedTerms: hasAcceptedTerms?.boolValue, expand: expand, documentId: documentId)
            }, completion: completion)
    }

    // MARK: - Objective-C / completion-handler API

    /// Fetches the verification state and delivers it on the main queue.
    @objc(identityVerificationWithSignerAccessCode:completion:)
    public func identityVerification(
        signerAccessCode: String,
        completion: @escaping (IdentityVerificationState?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.identityVerification(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Opens a consented session and delivers it on the main queue.
    @objc(startIdentityVerificationWithSignerAccessCode:payload:completion:)
    public func startIdentityVerification(
        signerAccessCode: String,
        payload: StartIdentityVerificationPayload,
        completion: @escaping (IdentityVerificationSession?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.startIdentityVerification(signerAccessCode: signerAccessCode, payload: payload) },
            completion: completion)
    }

    /// Creates a signer and delivers the result on the **main queue**.
    ///
    /// ```objc
    /// [client.signers createSigner:payload accountId:nil
    ///     completion:^(Signer *signer, NSError *error) {
    ///         // runs on main thread
    /// }];
    /// ```
    @objc(createSigner:accountId:completion:)
    public func create(
        _ payload: CreateSignerPayload,
        accountId: String?,
        completion: @escaping (Signer?, Error?) -> Void
    ) {
        withCompletion({ try await self.create(payload, accountId: accountId) }, completion: completion)
    }

    /// Fetches a signer by ID and delivers the result on the **main queue**.
    @objc(getSignerWithId:accountId:completion:)
    public func get(
        signerId: String,
        accountId: String?,
        completion: @escaping (Signer?, Error?) -> Void
    ) {
        withCompletion({ try await self.get(signerId: signerId, accountId: accountId) }, completion: completion)
    }

    /// Updates a signer and delivers the result on the **main queue**.
    @objc(updateSignerWithId:payload:accountId:completion:)
    public func update(
        signerId: String,
        payload: UpdateSignerPayload,
        accountId: String?,
        completion: @escaping (Signer?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.update(signerId: signerId, payload: payload, accountId: accountId) },
            completion: completion)
    }

    /// Deletes a signer and notifies the **main queue** upon completion.
    @objc(deleteSignerWithId:accountId:completion:)
    public func delete(
        signerId: String,
        accountId: String?,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.delete(signerId: signerId, accountId: accountId) }, completion: completion)
    }

    /// Finds a signer by email and delivers the result on the **main queue**.
    @objc(findSignerByEmail:accountId:completion:)
    public func findByEmail(
        _ email: String,
        accountId: String?,
        completion: @escaping (Signer?, Error?) -> Void
    ) {
        withOptionalCompletion({ try await self.findByEmail(email, accountId: accountId) }, completion: completion)
    }

    // MARK: - Private

    private func acceptTermsRequest(signerAccessCode: String) throws -> APIRequest {
        let query = try signingQuery(signerAccessCode)
        return APIRequest(
            method: .put,
            path: "/signers/accept-terms",
            queryItems: query,
            credential: .withheld
        )
    }

    /// Validates signer input without performing network I/O.
    ///
    /// Internal workflows use this before creating prerequisite resources so
    /// invalid signer input cannot leave those resources orphaned.
    func validateCreatePayload(_ payload: CreateSignerPayload) throws {
        guard !payload.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Signer full name is required")
        }
        if let email = payload.email {
            try assertValidEmail(email)
        }
    }

    private func assertValidEmail(_ email: String) throws {
        try validateEmail(email)
    }

    /// Completion form of `list`; delivers the result on the main queue.
    @nonobjc
    public func list(
        params: ListParams,
        accountId: String?,
        completion: @escaping ([Signer]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: params, accountId: accountId) }, completion: completion)
    }

    /// Completion form of `getSelf`; delivers the result on the main queue.
    @objc(getSelfWithSignerAccessCode:completion:)
    public func getSelf(
        signerAccessCode: String,
        completion: @escaping (SignerSelfInfo?, Error?) -> Void
    ) {
        withCompletion({ try await self.getSelf(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Completion form of `acceptTerms`; delivers the result on the main queue.
    @objc(acceptTermsWithSignerAccessCode:completion:)
    public func acceptTerms(
        signerAccessCode: String,
        completion: @escaping (AcceptTermsResponse?, Error?) -> Void
    ) {
        withCompletion({ try await self.acceptTerms(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Completion form of `acceptTermsWithoutResponse`; delivers the result on the main queue.
    @objc(acceptTermsWithoutResponseWithSignerAccessCode:completion:)
    public func acceptTermsWithoutResponse(
        signerAccessCode: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            { try await self.acceptTermsWithoutResponse(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Completion form of `stopReminders`; delivers the result on the main queue.
    @objc(stopRemindersWithSignerAccessCode:completion:)
    public func stopReminders(
        signerAccessCode: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.stopReminders(signerAccessCode: signerAccessCode) }, completion: completion)
    }

    /// Completion form of `verifyEmail`; delivers the result on the main queue.
    @objc(verifyEmailWithPayload:completion:)
    public func verifyEmail(
        payload: VerifyEmailPayload,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion({ try await self.verifyEmail(payload: payload) }, completion: completion)
    }

    /// Completion form of `uploadSignature`; delivers the result on the main queue.
    @objc(uploadSignatureWithSignerAccessCode:type:imageData:reuse:completion:)
    public func uploadSignature(
        signerAccessCode: String,
        type: SignatureType,
        imageData: Data,
        reuse: Bool,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.uploadSignature(
                    signerAccessCode: signerAccessCode, type: type, imageData: imageData, reuse: reuse)
            }, completion: completion)
    }

    /// Uploads with an explicit reuse preference and completes on the main queue.
    /// A nil preference preserves the server's existing setting.
    @objc(uploadSignatureWithSignerAccessCode:type:imageData:reusePreference:completion:)
    public func uploadSignature(
        signerAccessCode: String, type: SignatureType, imageData: Data, reusePreference: NSNumber?,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.uploadSignature(
                    signerAccessCode: signerAccessCode, type: type,
                    imageData: imageData, reusePreference: reusePreference?.boolValue)
            }, completion: completion)
    }

    /// Completion form of `downloadSignature`; delivers the result on the main queue.
    @objc(downloadSignatureWithSignerAccessCode:type:completion:)
    public func downloadSignature(
        signerAccessCode: String,
        type: SignatureType,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.downloadSignature(signerAccessCode: signerAccessCode, type: type) }, completion: completion
        )
    }

    /// Completion form of `getCurrentDocument`; delivers the result on the main queue.
    @objc(getCurrentDocumentWithSignerId:signerAccessCode:completion:)
    public func getCurrentDocument(
        signerId: String,
        signerAccessCode: String,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.getCurrentDocument(signerId: signerId, signerAccessCode: signerAccessCode) },
            completion: completion)
    }

    /// Completion form of `listSignerDocuments`; delivers the result on the main queue.
    @objc(listSignerDocumentsWithSignerId:signerAccessCode:params:completion:)
    public func listSignerDocuments(
        signerId: String,
        signerAccessCode: String,
        params: SignerDocumentListParams,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.listSignerDocuments(
                    signerId: signerId, signerAccessCode: signerAccessCode, params: params)
            }, completion: completion)
    }

    /// Completion form of `listDocumentsAsWorkspace`; delivers the result on the main queue.
    @objc(listDocumentsAsWorkspaceWithSignerId:params:completion:)
    public func listDocumentsAsWorkspace(
        signerId: String,
        params: SignerDocumentListParams,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.listDocumentsAsWorkspace(signerId: signerId, params: params) }, completion: completion)
    }

    /// Completion form of `searchDocumentsAsWorkspace`; delivers the result on the main queue.
    @objc(searchDocumentsAsWorkspaceWithSignerId:search:completion:)
    public func searchDocumentsAsWorkspace(
        signerId: String,
        search: String?,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.searchDocumentsAsWorkspace(signerId: signerId, search: search) }, completion: completion)
    }

    /// Delivers the filtered workspace search on the main queue.
    @objc(searchDocumentsAsWorkspaceWithSignerId:params:completion:)
    public func searchDocumentsAsWorkspace(
        signerId: String, params: SignerDocumentListParams,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.searchDocumentsAsWorkspace(signerId: signerId, params: params) }, completion: completion)
    }

    /// Delivers the filtered signer search on the main queue.
    @objc(searchSignerDocumentsWithSignerId:signerAccessCode:params:completion:)
    public func searchSignerDocuments(
        signerId: String, signerAccessCode: String, params: SignerDocumentListParams,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.searchSignerDocuments(
                    signerId: signerId, signerAccessCode: signerAccessCode, params: params)
            }, completion: completion)
    }

    /// Completion form of `searchSignerDocuments`; delivers the result on the main queue.
    @objc(searchSignerDocumentsWithSignerId:signerAccessCode:search:status:completion:)
    public func searchSignerDocuments(
        signerId: String,
        signerAccessCode: String,
        search: String?,
        status: String?,
        completion: @escaping ([DocumentDetails]?, Error?) -> Void
    ) {
        withListCompletion(
            {
                try await self.searchSignerDocuments(
                    signerId: signerId, signerAccessCode: signerAccessCode, search: search, status: status)
            }, completion: completion)
    }

    /// Completion form of `signMultipleDocuments`; delivers the result on the main queue.
    @objc(signMultipleDocumentsWithSignerAccessCode:documentIds:completion:)
    public func signMultipleDocuments(
        signerAccessCode: String,
        documentIds: [String],
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            { try await self.signMultipleDocuments(signerAccessCode: signerAccessCode, documentIds: documentIds) },
            completion: completion)
    }

    /// Completion form of `declineMultipleDocuments`; delivers the result on the main queue.
    @objc(declineMultipleDocumentsWithSignerAccessCode:documentIds:reason:completion:)
    public func declineMultipleDocuments(
        signerAccessCode: String,
        documentIds: [String],
        reason: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.declineMultipleDocuments(
                    signerAccessCode: signerAccessCode, documentIds: documentIds, reason: reason)
            }, completion: completion)
    }

    /// Completion form of `downloadSignerDocumentArtifact`; delivers the result on the main queue.
    @objc(downloadSignerDocumentArtifactWithSignerId:documentId:artifact:completion:)
    public func downloadSignerDocumentArtifact(
        signerId: String,
        documentId: String,
        artifact: DocumentArtifactName,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadSignerDocumentArtifact(
                    signerId: signerId, documentId: documentId, artifact: artifact)
            }, completion: completion)
    }

    /// Completion form of `downloadSignerDocumentArtifact`; delivers the result on the main queue.
    @objc(downloadSignerDocumentArtifactWithSignerId:documentId:artifact:signerAccessCode:completion:)
    public func downloadSignerDocumentArtifact(
        signerId: String,
        documentId: String,
        artifact: DocumentArtifactName,
        signerAccessCode: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadSignerDocumentArtifact(
                    signerId: signerId, documentId: documentId, artifact: artifact, signerAccessCode: signerAccessCode)
            }, completion: completion)
    }

    /// Completion form of `getSigningDocument`; delivers the result on the main queue.
    @objc(getSigningDocumentWithSignerAccessCode:hasAcceptedTerms:completion:)
    public func getSigningDocument(
        signerAccessCode: String,
        hasAcceptedTerms: NSNumber?,
        completion: @escaping (DocumentDetails?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.getSigningDocument(
                    signerAccessCode: signerAccessCode, hasAcceptedTerms: hasAcceptedTerms?.boolValue)
            }, completion: completion)
    }

    /// Accepts wire query names and delivers list items on the main queue.
    @objc(listWithQuery:accountId:completion:)
    public func list(
        query: [String: String],
        accountId: String?,
        completion: @escaping ([Signer]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.list(params: ListParams(extra: query), accountId: accountId) }, completion: completion)
    }

}
