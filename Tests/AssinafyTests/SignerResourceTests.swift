import XCTest

@testable import Assinafy

final class SignerResourceTests: XCTestCase {
    var mock: MockHTTPClient!
    var resource: SignerResource!

    override func setUp() {
        super.setUp()
        mock = MockHTTPClient()
        resource = SignerResource(http: mock, defaultAccountId: "test-account")
    }

    private func signerDict(id: String = "1", name: String = "Test", email: String = "test@example.invalid") -> [String:
        Any]
    {
        ["id": id, "full_name": name, "email": email]
    }

    // MARK: - Validation

    func testCreatePayloadSupportsGovernmentIdAndKeepsLegacyShape() throws {
        let old = CreateSignerPayload(fullName: "Signer", email: "signer@example.invalid")
        let new = CreateSignerPayload(fullName: "Signer", email: "signer@example.invalid", governmentId: "00000000000")
        let oldBody = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder.assinafy.encode(old)) as? [String: Any])
        let newBody = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder.assinafy.encode(new)) as? [String: Any])
        XCTAssertNil(oldBody["government_id"])
        XCTAssertEqual(newBody["government_id"] as? String, "00000000000")
    }

    func testLegacyPublicArtifactRejectsBlankCodeBeforeIO() async {
        do {
            _ = try await resource.downloadSignerDocumentArtifact(
                signerId: "signer", documentId: "doc", artifact: .original, signerAccessCode: " ")
            XCTFail("Expected ValidationError")
        } catch { XCTAssertTrue(error is ValidationError) }
        XCTAssertNil(mock.lastRequest)
    }

    func testThrowsWhenUpdatingWithoutSignerID() async {
        await assertThrowsValidationError {
            _ = try await self.resource.update(signerId: "", payload: UpdateSignerPayload(fullName: "Test"))
        }
    }

    func testThrowsWhenDeletingWithoutSignerID() async {
        await assertThrowsValidationError {
            try await self.resource.delete(signerId: "")
        }
    }

    func testThrowsWhenNoAccountIDAvailable() async {
        let noAccount = SignerResource(http: mock, defaultAccountId: nil)
        await assertThrowsValidationError {
            _ = try await noAccount.create(
                CreateSignerPayload(fullName: "Test", email: "test@example.invalid")
            )
        }
    }

    func testRejectsInvalidEmail() async {
        await assertThrowsValidationError {
            _ = try await self.resource.create(
                CreateSignerPayload(fullName: "Test", email: "not-an-email")
            )
        }
        await assertThrowsValidationError {
            _ = try await self.resource.create(
                CreateSignerPayload(fullName: "Test", email: " test@example.invalid ")
            )
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testRejectsEmptyEmail() async {
        await assertThrowsValidationError {
            _ = try await self.resource.create(
                CreateSignerPayload(fullName: "Test", email: "")
            )
        }
    }

    func testCreateAllowsWhatsappOnlySigner() async throws {
        mock.stubEnvelope(signerDict(id: "123", email: ""))
        _ = try await resource.create(
            CreateSignerPayload(fullName: "John", whatsappPhoneNumber: "+5548999990000")
        )
        XCTAssertEqual(mock.lastRequest?.method, .post)
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/signers")
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No request body")
            return
        }
        XCTAssertNil(json["email"])
        XCTAssertEqual(json["whatsapp_phone_number"] as? String, "+5548999990000")
    }

    func testCreateAllowsDocumentedFullNameOnlyPayload() async throws {
        mock.stubEnvelope(signerDict())

        _ = try await resource.create(CreateSignerPayload(fullName: "Test"))

        let data = try XCTUnwrap(mock.lastRequest?.body)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body.count, 1)
        XCTAssertEqual(body["full_name"] as? String, "Test")
    }

    func testValidateCreatePayloadRejectsBlankFullNameSynchronously() {
        XCTAssertThrowsError(try resource.validateCreatePayload(CreateSignerPayload(fullName: "  \n"))) { error in
            XCTAssertTrue(error is ValidationError)
        }
    }

    // MARK: - Create

    func testUsesCustomAccountIDWhenProvided() async throws {
        mock.stubEnvelopeList([])
        mock.stubEnvelope(signerDict(id: "123"))
        _ = try await resource.create(
            CreateSignerPayload(fullName: "Test", email: "test@example.invalid"),
            accountId: "custom-account"
        )
        XCTAssertTrue(mock.allRequests.contains { $0.path == "/accounts/custom-account/signers" })
    }

    func testCreateReuseExistingSignerByEmail() async throws {
        mock.stubEnvelopeList([signerDict(id: "existing", email: "john@example.invalid")])
        let result = try await resource.create(
            CreateSignerPayload(fullName: "John", email: "john@example.invalid")
        )
        XCTAssertEqual(result.id, "existing")
        XCTAssertEqual(mock.lastRequest?.method, .get, "Should reuse existing — no POST expected")
    }

    func testCreateSendsWhatsappPhoneNumber() async throws {
        mock.stubEnvelopeList([])
        mock.stubEnvelope(signerDict(id: "123"))
        _ = try await resource.create(
            CreateSignerPayload(fullName: "John", email: "john@example.invalid", whatsappPhoneNumber: "+5548999990000")
        )
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No request body")
            return
        }
        XCTAssertEqual(json["whatsapp_phone_number"] as? String, "+5548999990000")
    }

    func testCreateOmitsGovernmentIDWhenNotProvided() async throws {
        mock.stubEnvelopeList([])
        mock.stubEnvelope(signerDict(id: "123"))
        _ = try await resource.create(
            CreateSignerPayload(fullName: "John", email: "john@example.invalid")
        )
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No request body")
            return
        }
        XCTAssertNil(json["cpf"])
        XCTAssertNil(json["government_id"])
        XCTAssertEqual(json["full_name"] as? String, "John")
    }

    // MARK: - List

    func testListPassesSearchViaQueryItems() async throws {
        mock.stubEnvelopeList([])
        _ = try await resource.list(params: ListParams(perPage: 25, search: "john@example.invalid"))
        let queryItems = mock.lastRequest?.queryItems
        XCTAssertTrue(queryItems?.contains(URLQueryItem(name: "search", value: "john@example.invalid")) == true)
        XCTAssertTrue(queryItems?.contains(URLQueryItem(name: "per-page", value: "25")) == true)
    }

    func testListReturnsPaginationMeta() async throws {
        let headers = MockHTTPClient.paginationHeaders(currentPage: 2, perPage: 20, total: 45, pageCount: 3)
        mock.stubEnvelopeList([], headers: headers)
        let result = try await resource.list(params: ListParams(page: 2))
        XCTAssertEqual(result.meta?.currentPage, 2)
        XCTAssertEqual(result.meta?.perPage, 20)
        XCTAssertEqual(result.meta?.total, 45)
        XCTAssertEqual(result.meta?.lastPage, 3)
    }

    // MARK: - findByEmail

    func testFindByEmailReturnsNilWhenNoMatch() async throws {
        mock.stubEnvelopeList([])
        let result = try await resource.findByEmail("nobody@example.invalid")
        XCTAssertNil(result)
    }

    func testFindByEmailReturnsCaseInsensitiveMatch() async throws {
        mock.stubEnvelopeList([signerDict(id: "1", email: "JOHN@EXAMPLE.INVALID")])
        let result = try await resource.findByEmail("john@example.invalid")
        XCTAssertEqual(result?.id, "1")
    }

    func testFindByEmailRequiresValidEmail() async {
        await assertThrowsValidationError {
            _ = try await self.resource.findByEmail("not-an-email")
        }
    }

    // MARK: - Get / Update / Delete paths

    func testGetUsesCorrectPath() async throws {
        mock.stubEnvelope(signerDict(id: "s1"))
        _ = try await resource.get(signerId: "s1")
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/signers/s1")
        XCTAssertEqual(mock.lastRequest?.method, .get)
    }

    func testUpdateUsesCorrectPath() async throws {
        mock.stubEnvelope(signerDict(id: "s1", name: "Updated"))
        _ = try await resource.update(signerId: "s1", payload: UpdateSignerPayload(fullName: "Updated"))
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/signers/s1")
        XCTAssertEqual(mock.lastRequest?.method, .put)
    }

    func testUpdateEncodesGovernmentId() async throws {
        mock.stubEnvelope(signerDict(id: "s1"))

        _ = try await resource.update(
            signerId: "s1",
            payload: UpdateSignerPayload(governmentId: "39053344705")
        )

        let data = try XCTUnwrap(mock.lastRequest?.body)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body.count, 1)
        XCTAssertEqual(body["government_id"] as? String, "39053344705")
    }

    func testUpdateCanCancelPreviousLinks() async throws {
        mock.stubEnvelope(signerDict(id: "s1"))
        let payload = UpdateSignerPayload(email: "new@example.invalid")
        payload.cancelPreviousLinks = true
        _ = try await resource.update(signerId: "s1", payload: payload)
        try mock.assertWorkspaceRequest(
            .put, "/accounts/test-account/signers/s1",
            ["email": "new@example.invalid", "cancel_previous_links": true])
    }

    func testDeleteUsesCorrectPath() async throws {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 204))
        try await resource.delete(signerId: "s1")
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/signers/s1")
        XCTAssertEqual(mock.lastRequest?.method, .delete)
    }

    // MARK: - Display

    func testSignerDescriptionIsReadable() {
        let signer = Signer(id: "1", fullName: "Test", email: "signer@example.invalid")
        XCTAssertFalse(signer.description.isEmpty)
        XCTAssertFalse(signer.description.contains("signer@example.invalid"))
    }

    func testSignerDecodesDocumentAssignmentFields() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "resource": "signer",
            "id": "s1",
            "full_name": "Test",
            "email": NSNull(),
            "verification_method": "Whatsapp",
            "notification_methods": ["Whatsapp"],
            "notified": true,
            "completed": true,
            "notification_history": [
                ["event": "signature_requested", "status": "sent", "sent_at": "2026-05-04T15:00:00Z"]
            ],
        ])
        let signer = try JSONDecoder.assinafy.decode(Signer.self, from: data)
        XCTAssertEqual(signer.resource, "signer")
        XCTAssertNil(signer.email)
        XCTAssertEqual(signer.verificationMethod, "Whatsapp")
        XCTAssertEqual(signer.notificationMethods, ["Whatsapp"])
        XCTAssertEqual(signer.notified?.boolValue, true)
        XCTAssertTrue(signer.completed)
        XCTAssertEqual(signer.notificationHistory.first?.event, "signature_requested")
    }

    // MARK: - Signer-facing document endpoints

    func testGetSelfDecodesSignatureReuseFlag() async throws {
        mock.stubEnvelope([
            "resource": "signer",
            "id": "s1",
            "full_name": "Signer",
            "has_signature": true,
            "has_initial": false,
            "is_signature_reusable": true,
        ])

        let result = try await resource.getSelf(signerAccessCode: "code")

        XCTAssertEqual(result.resource, "signer")
        XCTAssertTrue(result.hasSignature)
        XCTAssertTrue(result.isSignatureReusable)
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code")
            ])
    }

    func testAcceptTermsUsesQueryAndHandlesBareEnvelope() async throws {
        mock.stubJSON(["status": 200, "message": "Accepted"])

        let result = try await resource.acceptTerms(signerAccessCode: "code")

        XCTAssertTrue(result.hasAcceptedTerms)
        XCTAssertEqual(result.fullName, "")
        XCTAssertEqual(mock.lastRequest?.method, .put)
        XCTAssertEqual(mock.lastRequest?.path, "/signers/accept-terms")
        XCTAssertNil(mock.lastRequest?.body)
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code")
            ])
    }

    func testAcceptTermsStillDecodesLegacyResponseData() async throws {
        mock.stubEnvelope([
            "full_name": "Signer",
            "email": "signer@example.invalid",
            "has_accepted_terms": true,
        ])

        let result = try await resource.acceptTerms(signerAccessCode: "code")

        XCTAssertEqual(result.fullName, "Signer")
        XCTAssertEqual(result.email, "signer@example.invalid")
    }

    func testAcceptTermsStillDecodesLegacyDirectResponse() async throws {
        mock.stubJSON([
            "full_name": "Signer",
            "email": "signer@example.invalid",
            "has_accepted_terms": true,
        ])

        let result = try await resource.acceptTerms(signerAccessCode: "code")

        XCTAssertEqual(result.fullName, "Signer")
        XCTAssertTrue(result.hasAcceptedTerms)
    }

    func testVerifyEmailUsesQueryAndExactBody() async throws {
        mock.stubJSON(["status": 200, "message": "Verified"])

        try await resource.verifyEmail(
            payload: VerifyEmailPayload(verificationCode: "123456", signerAccessCode: "code")
        )

        XCTAssertEqual(mock.lastRequest?.method, .post)
        XCTAssertEqual(mock.lastRequest?.path, "/verify")
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code")
            ])
        let data = try XCTUnwrap(mock.lastRequest?.body)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body.count, 1)
        XCTAssertEqual(body["verification-code"] as? String, "123456")
    }

    func testDownloadSignatureDoesNotRepeatTypeAsQuery() async throws {
        mock.stub(response: APIResponse(data: Data([0x89]), headers: [:], statusCode: 200))

        _ = try await resource.downloadSignature(signerAccessCode: "code", type: .initial)

        XCTAssertEqual(mock.lastRequest?.path, "/signature/initial")
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code")
            ])
    }

    func testGetCurrentDocumentUsesSignerEndpoint() async throws {
        mock.stubEnvelope([
            "id": "doc1",
            "current_signer": [
                "id": "s1", "full_name": "Signer", "verification_method": "IdDocumentFaceMatchBasic", "completed": true,
            ],
            "account_id": "acc1",
            "name": "test.pdf",
            "status": "metadata_ready",
            "pages": [],
            "created_at": "2024-01-01",
            "updated_at": "2024-01-01",
        ])
        let document = try await resource.getCurrentDocument(signerId: "s1", signerAccessCode: "code")
        XCTAssertEqual(document.currentSigner?.id, "s1")
        XCTAssertEqual(document.currentSigner?.verificationMethod, "IdDocumentFaceMatchBasic")
        XCTAssertEqual(document.currentSigner?.completed, true)
        XCTAssertEqual(mock.lastRequest?.path, "/signers/s1/document")
        XCTAssertEqual(mock.lastRequest?.queryItems?.first?.name, "signer-access-code")
        XCTAssertEqual(mock.lastRequest?.queryItems?.first?.value, "code")
    }

    func testListSignerDocumentsPreservesLegacyFiltersWithPagination() async throws {
        mock.stubEnvelopeList([])
        let params = SignerDocumentListParams(
            status: "pending_signature",
            method: "virtual",
            search: "legacy",
            sort: "name"
        )
        params.page = 2
        params.perPage = 25
        _ = try await resource.listSignerDocuments(
            signerId: "s1",
            signerAccessCode: "code",
            params: params
        )
        let pairs = (mock.lastRequest?.queryItems ?? []).reduce(into: [String: String]()) { acc, item in
            acc[item.name] = item.value
        }
        XCTAssertEqual(pairs["status"], "pending_signature")
        XCTAssertEqual(pairs["method"], "virtual")
        XCTAssertEqual(pairs["search"], "legacy")
        XCTAssertEqual(pairs["sort"], "name")
        XCTAssertEqual(pairs["page"], "2")
        XCTAssertEqual(pairs["per-page"], "25")
        XCTAssertEqual(pairs["signer-access-code"], "code")
    }

    func testSearchSignerDocumentsPreservesLegacyStatus() async throws {
        mock.stubEnvelopeList([])

        _ = try await resource.searchSignerDocuments(
            signerId: "s1",
            signerAccessCode: "code",
            search: "contract",
            status: "pending_signature"
        )

        let pairs = (mock.lastRequest?.queryItems ?? []).reduce(into: [String: String]()) { result, item in
            result[item.name] = item.value
        }
        XCTAssertEqual(pairs["search"], "contract")
        XCTAssertEqual(pairs["status"], "pending_signature")
    }

    func testSignMultipleSendsArrayOfIDs() async throws {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 200))
        try await resource.signMultipleDocuments(
            signerAccessCode: "code",
            documentIds: ["d1", "d2"]
        )
        XCTAssertEqual(mock.lastRequest?.method, .put)
        XCTAssertEqual(mock.lastRequest?.path, "/signers/documents/sign-multiple")
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No body")
            return
        }
        XCTAssertEqual(json["document_ids"] as? [String], ["d1", "d2"])
    }

    func testSignMultipleRejectsEmpty() async {
        await assertThrowsValidationError {
            try await self.resource.signMultipleDocuments(signerAccessCode: "c", documentIds: [])
        }
    }

    func testDeclineMultipleEncodesReason() async throws {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 200))
        try await resource.declineMultipleDocuments(
            signerAccessCode: "code",
            documentIds: ["d1"],
            reason: "Bad terms"
        )
        XCTAssertEqual(mock.lastRequest?.path, "/signers/documents/decline-multiple")
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No body")
            return
        }
        XCTAssertEqual(json["document_ids"] as? [String], ["d1"])
        XCTAssertEqual(json["decline_reason"] as? String, "Bad terms")
    }

    func testBatchOperationsValidateEveryDocumentIDAndDeclineReason() async {
        await assertThrowsValidationError {
            try await self.resource.signMultipleDocuments(
                signerAccessCode: "code",
                documentIds: ["valid", "../invalid"]
            )
        }
        await assertThrowsValidationError {
            try await self.resource.declineMultipleDocuments(
                signerAccessCode: "code",
                documentIds: ["valid"],
                reason: "  "
            )
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testUploadSignatureRejectsUnsupportedImageDataBeforeRequest() async {
        await assertThrowsValidationError {
            try await self.resource.uploadSignature(
                signerAccessCode: "code",
                type: .signature,
                imageData: Data("not-an-image".utf8)
            )
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testSignatureReusePreferenceCanOptOutOrPreserveExistingChoice() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        for preference: Bool? in [true, false, nil] {
            mock.stubJSON(["status": 200])
            try await resource.uploadSignature(
                signerAccessCode: "code", type: .signature, imageData: png, reusePreference: preference)
            XCTAssertEqual(mock.lastRequest?.path, "/signature")
            XCTAssertEqual(mock.lastRequest?.method, .post)
            XCTAssertEqual(mock.lastRequest?.body, png)
            XCTAssertEqual(mock.lastRequest?.contentType, "image/png")
            XCTAssertEqual(mock.lastRequest?.credential, .withheld)
            XCTAssertEqual(
                mock.lastRequest?.queryItems?.first { $0.name == "reuse" }?.value,
                preference.map { $0 ? "true" : "false" })
        }
        mock.stubJSON(["status": 200])
        try await resource.uploadSignature(signerAccessCode: "code", type: .signature, imageData: png)
        XCTAssertNil(mock.lastRequest?.queryItems?.first { $0.name == "reuse" })
    }

    func testAcceptTermsWithoutResponseUsesBareEnvelope() async throws {
        mock.stubJSON(["status": 200, "message": "Accepted"])
        try await resource.acceptTermsWithoutResponse(signerAccessCode: "code")
        XCTAssertEqual(mock.lastRequest?.path, "/signers/accept-terms")
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [URLQueryItem(name: "signer-access-code", value: "code")]
        )
    }

    func testStopRemindersUsesSignerCodeWithoutBody() async throws {
        mock.stubJSON(["status": 200, "data": []])

        try await resource.stopReminders(signerAccessCode: "code")

        XCTAssertEqual(mock.lastRequest?.method, .put)
        XCTAssertEqual(mock.lastRequest?.path, "/signers/stop-reminders")
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code")
            ])
        XCTAssertNil(mock.lastRequest?.body)
        XCTAssertEqual(mock.lastRequest?.credential, .withheld)

        let count = mock.allRequests.count
        await assertThrowsValidationError {
            try await self.resource.stopReminders(signerAccessCode: " ")
        }
        XCTAssertEqual(mock.allRequests.count, count)
    }

    func testDownloadSignerArtifactBuildsCorrectPath() async throws {
        mock.stub(response: APIResponse(data: Data([0xFF]), headers: [:], statusCode: 200))
        _ = try await resource.downloadSignerDocumentArtifact(
            signerId: "s1",
            documentId: "d1",
            artifact: .certificated
        )
        XCTAssertEqual(mock.lastRequest?.path, "/signers/s1/documents/d1/download/certificated")
        XCTAssertNil(mock.lastRequest?.queryItems)
    }

    func testSignerArtifactAccessCodeIsSent() async throws {
        mock.stub(response: APIResponse(data: Data([0xFF]), headers: [:], statusCode: 200))

        _ = try await resource.downloadSignerDocumentArtifact(
            signerId: "s1",
            documentId: "d1",
            artifact: .original,
            signerAccessCode: "legacy-code"
        )

        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "signer-access-code", value: "legacy-code")])
    }

    func testGetSigningDocumentUsesGenericSignEndpoint() async throws {
        mock.stubEnvelope([
            "id": "doc1",
            "current_signer": [
                "id": "s1", "full_name": "Signer", "verification_method": "IdDocumentFaceMatchBasic", "completed": true,
            ],
            "account_id": "acc1",
            "name": "test.pdf",
            "status": "pending_signature",
            "pages": [],
            "created_at": "2024-01-01",
            "updated_at": "2024-01-01",
        ])
        let document = try await resource.getSigningDocument(signerAccessCode: "code", hasAcceptedTerms: true)
        XCTAssertEqual(document.currentSigner?.id, "s1")
        XCTAssertEqual(document.currentSigner?.verificationMethod, "IdDocumentFaceMatchBasic")
        XCTAssertEqual(document.currentSigner?.completed, true)
        XCTAssertEqual(mock.lastRequest?.path, "/sign")
        let pairs = (mock.lastRequest?.queryItems ?? []).reduce(into: [String: String]()) { acc, item in
            acc[item.name] = item.value
        }
        XCTAssertEqual(pairs["signer-access-code"], "code")
        XCTAssertEqual(pairs["has_accepted_terms"], "true")
    }
    func testFindByEmailContinuesToLaterSearchPages() async throws {
        mock.stubEnvelopeList(
            [signerDict(id: "other", email: "other@example.invalid")],
            headers:
                MockHTTPClient.paginationHeaders(currentPage: 1, perPage: 100, total: 101, pageCount: 2))
        mock.stubEnvelopeList(
            [signerDict(id: "matched", email: "MATCH@example.invalid")],
            headers:
                MockHTTPClient.paginationHeaders(currentPage: 2, perPage: 100, total: 101, pageCount: 2))
        let result = try await resource.findByEmail("match@example.invalid")
        XCTAssertEqual(result?.id, "matched")
        XCTAssertEqual(mock.allRequests.count, 2)
        XCTAssertEqual(mock.lastRequest?.queryItems?.first { $0.name == "page" }?.value, "2")
        XCTAssertEqual(mock.lastRequest?.queryItems?.first { $0.name == "search" }?.value, "match@example.invalid")
    }

}
