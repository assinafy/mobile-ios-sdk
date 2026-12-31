import Foundation

/// Manages signing assignments that link documents to signers.
///
/// Access this resource through ``AssinafyClient/assignments``.
///
/// ## Example
/// ```swift
/// let assignment = try await client.assignments.create(
///     documentId: "doc_id",
///     payload: .withSignerIds(["signer_id"])
/// )
/// ```
@objcMembers
public final class AssignmentResource: BaseResource, @unchecked Sendable {

    private func replacementPath(_ documentId: String, _ signerId: String) throws -> String {
        let did = try requireId(documentId, name: "Document ID")
        let sid = try requireId(signerId, name: "Signer ID")
        return "/documents/\(did)/signers/\(sid)/replacement"
    }

    /// Mirrors `GET /documents/{documentId}/signers/{signerId}/replacement`. Preview all affected documents and credits.
    public func previewSignerReplacement(documentId: String, signerId: String) async throws -> SignerReplacementPreview
    {
        try await call("Failed to preview signer replacement", request: .get(replacementPath(documentId, signerId)))
    }

    /// Delivers the preview on the main queue.
    public func previewSignerReplacement(
        documentId: String, signerId: String, completion: @escaping (SignerReplacementPreview?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.previewSignerReplacement(documentId: documentId, signerId: signerId) },
            completion: completion)
    }

    /// Mirrors `POST /documents/{documentId}/signers/{signerId}/replacement`. After a conflict, confirm a fresh preview.
    public func replaceSigner(documentId: String, signerId: String, payload: ReplaceSignerPayload) async throws {
        let path = try replacementPath(documentId, signerId)
        try validateTransfer(documentIds: payload.documentIds, reason: payload.reason)
        let newId = try requireId(payload.signerId, name: "Replacement signer ID")
        guard try newId != requireId(signerId, name: "Signer ID") else {
            throw ValidationError("Choose a different signer")
        }
        var request = try APIRequest.post(path, body: payload)
        request.followsRedirects = false
        try await callVoid("Failed to replace signer", request: request)
    }

    /// Delivers the replacement result on the main queue.
    public func replaceSigner(
        documentId: String, signerId: String, payload: ReplaceSignerPayload, completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            { try await self.replaceSigner(documentId: documentId, signerId: signerId, payload: payload) },
            completion: completion)
    }

    /// Mirrors `POST /documents/{documentId}/scheduled-sends`. Saves an assignment for 1 hour–90 days ahead.
    /// Expiration must be at least two hours after sendAt. The server checks its clock and permissions.
    /// Nothing is sent or charged until execution; an uncertain creation must not be retried blindly.
    /// Unlike an immediate collect assignment, a scheduled one must list its signers.
    public func schedule(documentId: String, payload: CreateAssignmentPayload, sendAt: Date) async throws
        -> ScheduledSend
    {
        let id = try requireId(documentId, name: "Document ID")
        guard !payload.signers.isEmpty else {
            throw ValidationError("Scheduled assignments require at least one signer")
        }
        let body = try ScheduledSendBody(payload: buildAssignmentBody(payload), sendAt: sendAt)
        return try await call(
            "Failed to schedule assignment", request: .post("/documents/\(id)/scheduled-sends", body: body))
    }

    /// Accepts the assignment JSON payload and delivers the saved schedule on the main queue.
    public func schedule(
        documentId: String, payloadJSON: Data, sendAt: Date, completion: @escaping (ScheduledSend?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.schedule(
                    documentId: documentId, payload: CreateAssignmentPayload(jsonData: payloadJSON), sendAt: sendAt)
            }, completion: completion)
    }

    /// Mirrors `GET /accounts/{accountId}/scheduled-sends`. Includes assignments and envelopes in every status.
    /// OAuth requires documents:write. Filter one document with params.extra["document_id"].
    public func listScheduledSends(params: ListParams = ListParams(), accountId: String? = nil) async throws
        -> PaginatedResult<ScheduledSend>
    {
        try await callList(
            "Failed to list scheduled sends",
            request: .get("/accounts/\(self.accountId(accountId))/scheduled-sends", queryItems: params.toQueryItems()))
    }

    /// Delivers scheduled sends on the main queue; accepts page, per-page and document_id query names.
    public func listScheduledSends(
        query: [String: String], accountId: String?, completion: @escaping ([ScheduledSend]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.listScheduledSends(params: ListParams(extra: query), accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/scheduled-sends/{scheduledSendId}/cancel`. Only pending sends can be cancelled.
    public func cancelScheduledSend(scheduledSendId: String, accountId: String? = nil) async throws -> ScheduledSend {
        let id = try requireId(scheduledSendId, name: "Scheduled send ID")
        return try await call(
            "Failed to cancel scheduled send",
            request: .put("/accounts/\(self.accountId(accountId))/scheduled-sends/\(id)/cancel"))
    }

    /// Delivers the cancelled schedule on the main queue.
    public func cancelScheduledSend(
        scheduledSendId: String, accountId: String?, completion: @escaping (ScheduledSend?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.cancelScheduledSend(scheduledSendId: scheduledSendId, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `PUT /accounts/{accountId}/scheduled-sends/{scheduledSendId}/send`. Executes a pending send as its author.
    /// Uses current prices and the saved credit ceiling. A refusal leaves the schedule pending.
    public func sendScheduledSend(scheduledSendId: String, accountId: String? = nil) async throws -> ScheduledSend {
        let id = try requireId(scheduledSendId, name: "Scheduled send ID")
        return try await call(
            "Failed to send scheduled request",
            request: .put("/accounts/\(self.accountId(accountId))/scheduled-sends/\(id)/send"))
    }

    /// Delivers the executed schedule on the main queue.
    public func sendScheduledSend(
        scheduledSendId: String, accountId: String?, completion: @escaping (ScheduledSend?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.sendScheduledSend(scheduledSendId: scheduledSendId, accountId: accountId) },
            completion: completion)
    }

    /// Mirrors `POST /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/embed-sessions`. Not available to OAuth applications. Open the returned URL once within five minutes.
    public func createEmbedSession(documentId: String, assignmentId: String, signerId: String) async throws
        -> EmbedSession
    {
        let path = try signerPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        return try await call(
            "Failed to create embed session",
            request: .post(path + "/embed-sessions"))
    }

    /// Delivers the result on the main queue.
    public func createEmbedSession(
        documentId: String, assignmentId: String, signerId: String,
        completion: @escaping (EmbedSession?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.createEmbedSession(
                    documentId: documentId, assignmentId: assignmentId, signerId: signerId)
            }, completion: completion)
    }

    // MARK: - Swift async API

    /// Mirrors `GET /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/identity-verification`.
    /// Workspace evidence summary, available with the `documents:read` OAuth scope.
    public func identityReview(
        documentId: String, assignmentId: String, signerId: String
    ) async throws -> SignerIdentityReview {
        let path = try identityReviewPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        return try await call("Failed to fetch signer identity review", request: .get(path))
    }

    /// Mirrors `GET /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/identity-verification/images/{name}`.
    /// Returns JPEG, PNG, or PDF bytes only while InReview; do not persist sensitive evidence.
    /// OAuth applications receive 403; a person reviews the evidence in Assinafy.
    public func downloadIdentityReviewImage(
        documentId: String, assignmentId: String, signerId: String, name: String
    ) async throws -> Data {
        guard ["document_front", "document_back", "document_pdf", "face"].contains(name) else {
            throw ValidationError("Unknown identity review image name")
        }
        let path = try identityReviewPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        return try await callData("Failed to download identity review image", request: .get(path + "/images/\(name)"))
    }

    /// Mirrors `POST /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/identity-verification/review`.
    /// Approval releases certification when every signer is done. Rejection cancels the
    /// document and notifies all recipients; the optional note is never shown to signers.
    /// OAuth applications receive 403; a person makes the decision in Assinafy.
    public func reviewIdentityVerification(
        documentId: String, assignmentId: String, signerId: String,
        payload: ReviewIdentityVerificationPayload
    ) async throws -> SignerIdentityReview {
        guard ["Approved", "Rejected"].contains(payload.decision) else {
            throw ValidationError("Identity review decision must be Approved or Rejected")
        }
        guard (payload.note?.unicodeScalars.count ?? 0) <= 2000 else {
            throw ValidationError("Identity review note must not exceed 2000 characters")
        }
        let path = try identityReviewPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        return try await call(
            "Failed to decide signer identity review", request: try .post(path + "/review", body: payload))
    }

    private func identityReviewPath(documentId: String, assignmentId: String, signerId: String) throws -> String {
        try signerPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
            + "/identity-verification"
    }

    private func signerPath(documentId: String, assignmentId: String, signerId: String) throws -> String {
        let did = try requireId(documentId, name: "Document ID")
        let aid = try requireId(assignmentId, name: "Assignment ID")
        let sid = try requireId(signerId, name: "Signer ID")
        return "/documents/\(did)/assignments/\(aid)/signers/\(sid)"
    }

    /// Lists assignments for the authenticated user's current account.
    ///
    /// Mirrors `GET /assignments`. API-key and session credentials require
    /// `accountId`; OAuth tokens can derive the workspace from the token.
    /// Sends the explicit account or the client's default when available.
    ///
    /// - Parameters:
    ///   - params: Pagination and sort (`created_at`, `expires_at`, `id`; prefix `-` for descending).
    ///   - accountId: Override the client's default workspace.
    /// - Returns: A ``PaginatedResult`` of ``Assignment`` objects.
    public func list(
        params: ListParams = ListParams(),
        accountId: String? = nil
    ) async throws -> PaginatedResult<Assignment> {
        var items = params.toQueryItems()
        if let accountId = accountId ?? defaultAccountId {
            items.append(
                URLQueryItem(
                    name: "accountId",
                    value: try requireId(accountId, name: "Account ID")
                ))
        }
        return try await callList(
            "Failed to list assignments",
            request: .get("/assignments", queryItems: items.isEmpty ? nil : items)
        )
    }

    /// Creates a signing assignment for a document.
    ///
    /// - Parameters:
    ///   - documentId: The document to assign.
    ///   - payload: Signing method, signers, message, and optional expiry.
    /// - Returns: The created ``Assignment``.
    public func create(
        documentId: String,
        payload: CreateAssignmentPayload
    ) async throws -> Assignment {
        let did = try requireId(documentId, name: "Document ID")
        let body = try buildAssignmentBody(payload)
        let request = try APIRequest.post("/documents/\(did)/assignments", body: body)
            .withIdempotencyKey(payload.idempotencyKey)
        return try await call("Failed to create assignment", request: request)
    }

    /// Estimates the cost of an assignment before creating it.
    ///
    /// Useful for displaying price breakdowns before confirming with the user.
    ///
    /// - Parameters:
    ///   - documentId: The document to estimate for.
    ///   - payload: The proposed assignment configuration.
    /// - Returns: A ``CostEstimate`` containing the price breakdown.
    public func estimateCost(
        documentId: String,
        payload: CreateAssignmentPayload
    ) async throws -> CostEstimate {
        let did = try requireId(documentId, name: "Document ID")
        let body = try buildAssignmentEstimateBody(payload)
        let request = try APIRequest.post("/documents/\(did)/assignments/estimate-cost", body: body)
        return try await call("Failed to estimate assignment cost", request: request)
    }

    /// Resets the expiration date on an existing assignment.
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - assignmentId: The assignment ID to reset.
    ///   - expiresAt: New expiration date, or `nil` to remove the expiration.
    /// - Returns: The updated ``Assignment``.
    public func resetExpiration(
        documentId: String,
        assignmentId: String,
        expiresAt: String? = nil
    ) async throws -> Assignment {
        let did = try requireId(documentId, name: "Document ID")
        let aid = try requireId(assignmentId, name: "Assignment ID")
        let request = try APIRequest.put(
            "/documents/\(did)/assignments/\(aid)/reset-expiration",
            body: ResetExpirationPayload(expiresAt: expiresAt)
        )
        return try await call("Failed to reset assignment expiration", request: request)
    }

    /// Sets a non-null expiration date using the current API contract.
    public func resetExpiration(
        documentId: String,
        assignmentId: String,
        newExpiresAt: String
    ) async throws -> Assignment {
        guard !newExpiresAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Expiration date is required")
        }
        return try await resetExpiration(
            documentId: documentId,
            assignmentId: assignmentId,
            expiresAt: newExpiresAt
        )
    }

    /// Resends a signing notification to one pending signer.
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - assignmentId: The assignment ID.
    ///   - signerId: The signer who should receive the new notification.
    /// - Returns: A ``ResendNotificationResponse`` confirming delivery.
    public func resendNotification(
        documentId: String,
        assignmentId: String,
        signerId: String
    ) async throws -> ResendNotificationResponse {
        let path = try signerPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        let request = APIRequest.put(
            path + "/resend"
        )
        return try await call("Failed to resend notification", request: request)
    }

    /// Estimates the cost of resending a notification to one signer.
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - assignmentId: The assignment ID.
    ///   - signerId: The signer who would receive the notification.
    /// - Returns: A ``CostEstimate`` with the resend cost breakdown.
    public func estimateResendCost(
        documentId: String,
        assignmentId: String,
        signerId: String
    ) async throws -> CostEstimate {
        let path = try signerPath(documentId: documentId, assignmentId: assignmentId, signerId: signerId)
        let request = APIRequest.post(
            path + "/estimate-resend-cost"
        )
        return try await call("Failed to estimate resend cost", request: request)
    }

    /// Signs an assignment on behalf of the signer (collect or virtual).
    ///
    /// Mirrors `POST /documents/{documentId}/assignments/{assignmentId}`.
    ///
    /// For **virtual** assignments, ``DocumentResource/confirmSignerData(documentId:signerAccessCode:payload:)``
    /// must be called first or the API responds with a `400` error
    /// (`"Signer data must be confirmed before signing."`).
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - assignmentId: The assignment ID.
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - fields: Array of signed field placements; pass an empty array for
    ///     virtual assignments without input fields.
    public func sign(
        documentId: String,
        assignmentId: String,
        signerAccessCode: String,
        fields: [SignAssignmentField] = []
    ) async throws {
        try await sign(
            documentId: documentId, assignmentId: assignmentId, signerAccessCode: signerAccessCode, fields: fields,
            scrolledToEnd: false)
    }

    /// Set scrolledToEnd only after the signer reaches the end of every submitted document.
    public func sign(
        documentId: String, assignmentId: String, signerAccessCode: String, fields: [SignAssignmentField] = [],
        scrolledToEnd: Bool
    ) async throws {
        let did = try requireId(documentId, name: "Document ID")
        let aid = try requireId(assignmentId, name: "Assignment ID")
        let query = try signingQuery(signerAccessCode, scrolledToEnd: scrolledToEnd)
        for field in fields {
            _ = try requireId(field.itemId, name: "Assignment item ID")
            _ = try requireId(field.fieldId, name: "Field ID")
            _ = try requireId(field.pageId, name: "Page ID")
        }
        let body = try JSONEncoder.assinafy.encode(fields)
        let request = APIRequest(
            method: .post,
            path: "/documents/\(did)/assignments/\(aid)",
            queryItems: query,
            body: body,
            credential: .withheld
        )
        try await callVoid("Failed to sign assignment", request: request)
    }

    /// Delivers the signing result on the main queue.
    public func sign(
        documentId: String, assignmentId: String, signerAccessCode: String, fields: [SignAssignmentField],
        scrolledToEnd: Bool, completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.sign(
                    documentId: documentId, assignmentId: assignmentId, signerAccessCode: signerAccessCode,
                    fields: fields, scrolledToEnd: scrolledToEnd)
            }, completion: completion)
    }

    /// Declines (rejects) an assignment on behalf of the signer.
    ///
    /// Mirrors `PUT /documents/{documentId}/assignments/{assignmentId}/reject`.
    ///
    /// - Parameters:
    ///   - documentId: The document ID.
    ///   - assignmentId: The assignment ID.
    ///   - signerAccessCode: The access code issued for this signing session.
    ///   - reason: Descriptive reason for declining the invitation.
    public func decline(
        documentId: String,
        assignmentId: String,
        signerAccessCode: String,
        reason: String
    ) async throws {
        let did = try requireId(documentId, name: "Document ID")
        let aid = try requireId(assignmentId, name: "Assignment ID")
        let query = try signingQuery(signerAccessCode)
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Decline reason is required")
        }
        let payload = DeclineAssignmentPayload(declineReason: reason)
        let body = try JSONEncoder.assinafy.encode(payload)
        let request = APIRequest(
            method: .put,
            path: "/documents/\(did)/assignments/\(aid)/reject",
            queryItems: query,
            body: body,
            credential: .withheld
        )
        try await callVoid("Failed to decline assignment", request: request)
    }

    /// Lists WhatsApp notification messages dispatched for an assignment.
    ///
    /// Mirrors `GET /documents/{documentId}/assignments/{assignmentId}/whatsapp-notifications`.
    public func listWhatsappNotifications(
        documentId: String,
        assignmentId: String
    ) async throws -> [WhatsappNotification] {
        let did = try requireId(documentId, name: "Document ID")
        let aid = try requireId(assignmentId, name: "Assignment ID")
        let result: PaginatedResult<WhatsappNotification> = try await callList(
            "Failed to list WhatsApp notifications",
            request: .get("/documents/\(did)/assignments/\(aid)/whatsapp-notifications")
        )
        return result.data
    }

    // MARK: - Objective-C / completion-handler API

    /// Fetches review evidence and delivers it on the main queue.
    @objc(identityReviewWithDocumentId:assignmentId:signerId:completion:)
    public func identityReview(
        documentId: String, assignmentId: String, signerId: String,
        completion: @escaping (SignerIdentityReview?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.identityReview(documentId: documentId, assignmentId: assignmentId, signerId: signerId) },
            completion: completion)
    }

    /// Downloads evidence bytes and delivers them on the main queue.
    @objc(downloadIdentityReviewImageWithDocumentId:assignmentId:signerId:name:completion:)
    public func downloadIdentityReviewImage(
        documentId: String, assignmentId: String, signerId: String, name: String,
        completion: @escaping (Data?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.downloadIdentityReviewImage(
                    documentId: documentId, assignmentId: assignmentId, signerId: signerId, name: name)
            },
            completion: completion)
    }

    /// Decides the review and delivers the updated evidence on the main queue.
    @objc(reviewIdentityVerificationWithDocumentId:assignmentId:signerId:payload:completion:)
    public func reviewIdentityVerification(
        documentId: String, assignmentId: String, signerId: String,
        payload: ReviewIdentityVerificationPayload,
        completion: @escaping (SignerIdentityReview?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.reviewIdentityVerification(
                    documentId: documentId, assignmentId: assignmentId, signerId: signerId, payload: payload)
            },
            completion: completion)
    }

    /// Lists assignments and delivers the result on the **main queue**.
    @objc(listAssignmentsWithAccountId:completion:)
    public func list(
        accountId: String?,
        completion: @escaping ([Assignment]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(accountId: accountId) }, completion: completion)
    }

    /// Creates an assignment and delivers the result on the **main queue**.
    @objc(createAssignmentForDocument:signerIds:completion:)
    public func create(
        documentId: String,
        signerIds: [String],
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        let payload = CreateAssignmentPayload.withSignerIds(signerIds)
        withCompletion({ try await self.create(documentId: documentId, payload: payload) }, completion: completion)
    }

    /// Resends a notification and delivers the result on the **main queue**.
    @objc(resendNotificationForDocument:assignmentId:signerId:completion:)
    public func resendNotification(
        documentId: String,
        assignmentId: String,
        signerId: String,
        completion: @escaping (ResendNotificationResponse?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.resendNotification(
                    documentId: documentId, assignmentId: assignmentId, signerId: signerId)
            }, completion: completion)
    }

    /// Completion form of `list`; delivers the result on the main queue.
    @nonobjc
    public func list(
        params: ListParams,
        accountId: String?,
        completion: @escaping ([Assignment]?, Error?) -> Void
    ) {
        withListCompletion({ try await self.list(params: params, accountId: accountId) }, completion: completion)
    }

    /// Completion form of `create`; delivers the result on the main queue.
    @nonobjc
    public func create(
        documentId: String,
        payload: CreateAssignmentPayload,
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        withCompletion({ try await self.create(documentId: documentId, payload: payload) }, completion: completion)
    }

    /// Completion form of `estimateCost`; delivers the result on the main queue.
    @nonobjc
    public func estimateCost(
        documentId: String,
        payload: CreateAssignmentPayload,
        completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.estimateCost(documentId: documentId, payload: payload) }, completion: completion)
    }

    /// Completion form of `resetExpiration`; delivers the result on the main queue.
    @objc(resetExpirationWithDocumentId:assignmentId:expiresAt:completion:)
    public func resetExpiration(
        documentId: String,
        assignmentId: String,
        expiresAt: String?,
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.resetExpiration(documentId: documentId, assignmentId: assignmentId, expiresAt: expiresAt)
            }, completion: completion)
    }

    /// Completion form of `resetExpiration`; delivers the result on the main queue.
    @objc(resetExpirationWithDocumentId:assignmentId:newExpiresAt:completion:)
    public func resetExpiration(
        documentId: String,
        assignmentId: String,
        newExpiresAt: String,
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.resetExpiration(
                    documentId: documentId, assignmentId: assignmentId, newExpiresAt: newExpiresAt)
            }, completion: completion)
    }

    /// Completion form of `estimateResendCost`; delivers the result on the main queue.
    @objc(estimateResendCostWithDocumentId:assignmentId:signerId:completion:)
    public func estimateResendCost(
        documentId: String,
        assignmentId: String,
        signerId: String,
        completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.estimateResendCost(
                    documentId: documentId, assignmentId: assignmentId, signerId: signerId)
            }, completion: completion)
    }

    /// Completion form of `sign`; delivers the result on the main queue.
    @objc(signWithDocumentId:assignmentId:signerAccessCode:fields:completion:)
    public func sign(
        documentId: String,
        assignmentId: String,
        signerAccessCode: String,
        fields: [SignAssignmentField],
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.sign(
                    documentId: documentId, assignmentId: assignmentId, signerAccessCode: signerAccessCode,
                    fields: fields)
            }, completion: completion)
    }

    /// Completion form of `decline`; delivers the result on the main queue.
    @objc(declineWithDocumentId:assignmentId:signerAccessCode:reason:completion:)
    public func decline(
        documentId: String,
        assignmentId: String,
        signerAccessCode: String,
        reason: String,
        completion: @escaping (Error?) -> Void
    ) {
        withVoidCompletion(
            {
                try await self.decline(
                    documentId: documentId, assignmentId: assignmentId, signerAccessCode: signerAccessCode,
                    reason: reason)
            }, completion: completion)
    }

    /// Completion form of `listWhatsappNotifications`; delivers the result on the main queue.
    @objc(listWhatsappNotificationsWithDocumentId:assignmentId:completion:)
    public func listWhatsappNotifications(
        documentId: String,
        assignmentId: String,
        completion: @escaping ([WhatsappNotification]?, Error?) -> Void
    ) {
        withCompletion(
            { try await self.listWhatsappNotifications(documentId: documentId, assignmentId: assignmentId) },
            completion: completion)
    }

    /// Accepts the documented JSON assignment payload and delivers the result on the main queue.
    @objc(createAssignmentForDocument:payloadJSON:completion:)
    public func create(
        documentId: String,
        payloadJSON: Data,
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.create(documentId: documentId, payload: CreateAssignmentPayload(jsonData: payloadJSON))
            }, completion: completion)
    }

    /// Creates an assignment with an idempotency key and delivers the result on the main queue.
    @objc(createAssignmentForDocument:payloadJSON:idempotencyKey:completion:)
    public func create(
        documentId: String, payloadJSON: Data, idempotencyKey: String?,
        completion: @escaping (Assignment?, Error?) -> Void
    ) {
        withCompletion(
            {
                var payload = try CreateAssignmentPayload(jsonData: payloadJSON)
                payload.idempotencyKey = idempotencyKey
                return try await self.create(documentId: documentId, payload: payload)
            }, completion: completion)
    }

    /// Accepts the documented JSON assignment payload and delivers the result on the main queue.
    @objc(estimateAssignmentCostForDocument:payloadJSON:completion:)
    public func estimateCost(
        documentId: String,
        payloadJSON: Data,
        completion: @escaping (CostEstimate?, Error?) -> Void
    ) {
        withCompletion(
            {
                try await self.estimateCost(
                    documentId: documentId, payload: CreateAssignmentPayload(jsonData: payloadJSON))
            }, completion: completion)
    }

    /// Accepts wire query names and delivers list items on the main queue.
    @objc(listWithQuery:accountId:completion:)
    public func list(
        query: [String: String],
        accountId: String?,
        completion: @escaping ([Assignment]?, Error?) -> Void
    ) {
        withListCompletion(
            { try await self.list(params: ListParams(extra: query), accountId: accountId) }, completion: completion)
    }

}

private struct ResetExpirationPayload: Encodable {
    let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case expiresAt = "expires_at"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(expiresAt, forKey: .expiresAt)
    }
}
