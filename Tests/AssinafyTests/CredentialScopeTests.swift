import XCTest

@testable import Assinafy

/// Pins which routes may carry the workspace credential.
///
/// The Assinafy OpenAPI document splits every operation into one of three
/// authentication classes: `bearerAuth`/`apiKeyAuth`, `signerAccessCode`, or
/// no security at all. Only the first may receive the client's `X-Api-Key` or
/// `Authorization` header. These tests assert the SDK honours that split for
/// every method reaching a public or signer-scoped route, and that the
/// transport actually withholds the headers.
final class CredentialScopeTests: XCTestCase {
    private var mock: MockHTTPClient!

    override func setUp() {
        super.setUp()
        mock = MockHTTPClient()
    }

    private func assertNoCredential(
        _ path: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let request = mock.lastRequest
        XCTAssertEqual(request?.path, path, file: file, line: line)
        XCTAssertEqual(
            request?.credential,
            APIRequest.Credential.withheld,
            "\(path) must not carry the workspace credential",
            file: file,
            line: line
        )
    }

    private func stubEmpty() {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 200))
    }

    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

    private let documentDetailsJSON: [String: Any] = [
        "id": "doc1", "account_id": "acc", "name": "d.pdf",
        "status": "metadata_ready", "pages": [],
        "created_at": "2026-01-01", "updated_at": "2026-01-01",
    ]

    // MARK: - Routes the spec documents with `security: []`

    func testPublicAuthRoutesOmitWorkspaceCredential() async throws {
        let auth = AuthResource(http: mock)

        mock.stubEnvelope(["token": "t", "accounts": []])
        _ = try? await auth.login(LoginPayload(email: "user@example.invalid", password: "pw"))
        assertNoCredential("/login")

        mock.stubEnvelope(["token": "t", "accounts": []])
        _ = try? await auth.verifyMFA(VerifyMFAPayload(mfaToken: "m", code: "123456"))
        assertNoCredential("/authentication/mfa/verify")

        mock.stubEnvelope(["token": "t", "accounts": []])
        _ = try? await auth.socialLogin(SocialLoginPayload(provider: "google", token: "tok", hasAcceptedTerms: true))
        assertNoCredential("/authentication/social-login")

        stubEmpty()
        try await auth.requestPasswordReset(
            RequestPasswordResetPayload(email: "user@example.invalid")
        )
        assertNoCredential("/authentication/request-password-reset")

        mock.stubEnvelope(["email": "user@example.invalid"])
        _ = try await auth.requestPasswordResetAndReturnResponse(
            RequestPasswordResetPayload(email: "user@example.invalid")
        )
        assertNoCredential("/authentication/request-password-reset")

        stubEmpty()
        try await auth.resetPassword(
            ResetPasswordPayload(email: "user@example.invalid", token: "t", newPassword: "pw")
        )
        assertNoCredential("/authentication/reset-password")

        mock.stubEnvelope(["email": "user@example.invalid"])
        _ = try await auth.resetPasswordAndReturnResponse(
            ResetPasswordPayload(email: "user@example.invalid", token: "t", newPassword: "pw")
        )
        assertNoCredential("/authentication/reset-password")
    }

    func testPublicDocumentRoutesOmitWorkspaceCredential() async throws {
        let documents = DocumentResource(http: mock, defaultAccountId: "acc")

        mock.stubEnvelope(["hash": "h", "is_valid": true])
        _ = try await documents.verifyDetails(signatureHash: "h")
        assertNoCredential("/documents/h/verify")

        mock.stubEnvelope(["id": "doc1", "name": "d.pdf", "status": "metadata_ready"])
        _ = try await documents.getPublicInfo(documentId: "doc1")
        assertNoCredential("/public/documents/doc1")

        stubEmpty()
        try await documents.sendPublicSignToken(documentId: "doc1", email: "user@example.invalid")
        assertNoCredential("/public/documents/doc1/send-token")
    }

    func testPublicSignerArtifactDownloadOmitsWorkspaceCredential() async throws {
        let signers = SignerResource(http: mock, defaultAccountId: "acc")
        mock.stub(response: APIResponse(data: Data("%PDF".utf8), headers: [:], statusCode: 200))
        _ = try await signers.downloadSignerDocumentArtifact(
            signerId: "s1",
            documentId: "doc1",
            artifact: .original
        )
        assertNoCredential("/signers/s1/documents/doc1/download/original")
    }

    // MARK: - Routes the spec documents with `security: [signerAccessCode]`

    func testLanguageUsesOnlySignerCodeAndReturnsNormalizedValue() async throws {
        let signers = SignerResource(http: mock, defaultAccountId: "acc")
        await assertThrowsValidationError { _ = try await signers.setLanguage("en", signerAccessCode: " ") }
        await assertThrowsValidationError { _ = try await signers.setLanguage("", signerAccessCode: "code") }
        XCTAssertNil(mock.lastRequest)
        mock.stubEnvelope(["language": "en"])
        let language = try await signers.setLanguage("en-US", signerAccessCode: "code")
        XCTAssertEqual(language, "en")
        assertNoCredential("/signers/language")
        XCTAssertEqual(mock.lastRequest?.method, .put)
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "signer-access-code", value: "code")])
        let body = try JSONDecoder().decode([String: String].self, from: XCTUnwrap(mock.lastRequest?.body))
        XCTAssertEqual(body, ["language": "en-US"])
    }

    func testSignerScopedRoutesOmitWorkspaceCredential() async throws {
        let signers = SignerResource(http: mock, defaultAccountId: "acc")

        mock.stubEnvelope(["can_start": true])
        _ = try await signers.identityVerification(signerAccessCode: "code")
        assertNoCredential("/signers/identity-verification")

        mock.stubEnvelope(["id": "session", "url": "https://verify.example.invalid/c/session#t=synthetic"])
        _ = try await signers.startIdentityVerification(
            signerAccessCode: "code", payload: StartIdentityVerificationPayload(consent: true))
        assertNoCredential("/signers/identity-verification")

        mock.stubEnvelope(["id": "s1", "full_name": "S"])
        _ = try await signers.getSelf(signerAccessCode: "code")
        assertNoCredential("/signers/self")

        stubEmpty()
        try await signers.acceptTermsWithoutResponse(signerAccessCode: "code")
        assertNoCredential("/signers/accept-terms")

        stubEmpty()
        try await signers.stopReminders(signerAccessCode: "code")
        assertNoCredential("/signers/stop-reminders")

        stubEmpty()
        try await signers.verifyEmail(
            payload: VerifyEmailPayload(verificationCode: "123456", signerAccessCode: "code")
        )
        assertNoCredential("/verify")

        stubEmpty()
        try await signers.uploadSignature(
            signerAccessCode: "code",
            type: .signature,
            imageData: png
        )
        assertNoCredential("/signature")

        stubEmpty()
        try await signers.uploadSignature(
            signerAccessCode: "code", type: .signature, imageData: png, reusePreference: false
        )
        assertNoCredential("/signature")

        mock.stub(response: APIResponse(data: png, headers: [:], statusCode: 200))
        _ = try await signers.downloadSignature(signerAccessCode: "code", type: .signature)
        assertNoCredential("/signature/signature")

        mock.stubEnvelope(documentDetailsJSON)
        _ = try await signers.getCurrentDocument(signerId: "s1", signerAccessCode: "code")
        assertNoCredential("/signers/s1/document")

        mock.stubEnvelopeList([])
        _ = try await signers.listSignerDocuments(signerId: "s1", signerAccessCode: "code")
        assertNoCredential("/signers/s1/documents")

        mock.stubEnvelopeList([])
        _ = try await signers.searchSignerDocuments(signerId: "s1", signerAccessCode: "code")
        assertNoCredential("/signers/s1/documents/search")

        stubEmpty()
        try await signers.signMultipleDocuments(signerAccessCode: "code", documentIds: ["doc1"])
        assertNoCredential("/signers/documents/sign-multiple")

        stubEmpty()
        try await signers.declineMultipleDocuments(
            signerAccessCode: "code",
            documentIds: ["doc1"],
            reason: "no"
        )
        assertNoCredential("/signers/documents/decline-multiple")

        mock.stubEnvelope(documentDetailsJSON)
        _ = try await signers.getSigningDocument(signerAccessCode: "code")
        assertNoCredential("/sign")
    }

    func testSignerScopedAssignmentAndConfirmDataRoutesOmitWorkspaceCredential() async throws {
        let assignments = AssignmentResource(http: mock, defaultAccountId: "acc")

        stubEmpty()
        try await assignments.sign(documentId: "doc1", assignmentId: "a1", signerAccessCode: "code")
        assertNoCredential("/documents/doc1/assignments/a1")

        stubEmpty()
        try await assignments.decline(
            documentId: "doc1",
            assignmentId: "a1",
            signerAccessCode: "code",
            reason: "no"
        )
        assertNoCredential("/documents/doc1/assignments/a1/reject")

        let documents = DocumentResource(http: mock, defaultAccountId: "acc")

        stubEmpty()
        try await documents.confirmSignerData(
            documentId: "doc1",
            signerAccessCode: "code",
            payload: ConfirmSignerDataPayload(email: "user@example.invalid")
        )
        assertNoCredential("/documents/doc1/signers/confirm-data")

        mock.stubEnvelope(["id": "s1", "full_name": "S"])
        _ = try await documents.confirmSignerDataAndReturnSigner(
            documentId: "doc1",
            signerAccessCode: "code",
            payload: ConfirmSignerDataPayload(email: "user@example.invalid")
        )
        assertNoCredential("/documents/doc1/signers/confirm-data")
    }

    func testSignerScopedDocumentRoutesSendOnlyTheAccessCode() async throws {
        let documents = DocumentResource(http: mock, defaultAccountId: "acc")
        let expected = [URLQueryItem(name: "signer-access-code", value: "code")]

        mock.stubEnvelope(documentDetailsJSON)
        _ = try await documents.get(documentId: "doc1", signerAccessCode: "code")
        assertNoCredential("/documents/doc1")
        XCTAssertEqual(mock.lastRequest?.queryItems, expected)

        for operation in [
            {
                try await documents.downloadArtifact(
                    documentId: "doc1", artifact: .original, signerAccessCode: "code"
                )
            },
            {
                try await documents.downloadThumbnail(
                    documentId: "doc1", signerAccessCode: "code"
                )
            },
            {
                try await documents.downloadPage(
                    documentId: "doc1", pageId: "page1", signerAccessCode: "code"
                )
            },
        ] {
            mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 200))
            _ = try await operation()
            XCTAssertEqual(mock.lastRequest?.credential, .withheld)
            XCTAssertEqual(mock.lastRequest?.queryItems, expected)
        }

        let idle = MockHTTPClient()
        let guarded = DocumentResource(http: idle)
        await assertThrowsValidationError {
            _ = try await guarded.get(documentId: "doc1", signerAccessCode: " ")
        }
        XCTAssertTrue(idle.allRequests.isEmpty)
    }

    // MARK: - Workspace routes keep the credential

    func testWorkspaceScopedRoutesKeepTheCredential() async throws {
        let documents = DocumentResource(http: mock, defaultAccountId: "acc")
        mock.stubEnvelopeList([])
        _ = try await documents.list()
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)

        let auth = AuthResource(http: mock)
        stubEmpty()
        try await auth.changePassword(
            ChangePasswordPayload(
                email: "user@example.invalid",
                password: "old",
                newPassword: "new"
            )
        )
        XCTAssertEqual(mock.lastRequest?.path, "/authentication/change-password")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)

        let fields = FieldResource(http: mock, defaultAccountId: "acc")
        mock.stubEnvelope(["field_id": "f1", "success": true])
        _ = try await fields.validate(fieldId: "f1", value: "v")
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/acc/fields/f1/validate")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)
        XCTAssertNil(mock.lastRequest?.queryItems)

        // Signer documents accept either credential; the workspace form is explicit.
        let signers = SignerResource(http: mock, defaultAccountId: "acc")
        mock.stubEnvelopeList([])
        _ = try await signers.listDocumentsAsWorkspace(
            signerId: "s1", params: SignerDocumentListParams(page: 2, perPage: 10))
        XCTAssertEqual(mock.lastRequest?.path, "/signers/s1/documents")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "page", value: "2"), URLQueryItem(name: "per-page", value: "10"),
            ])
        mock.stubEnvelopeList([])
        _ = try await signers.searchDocumentsAsWorkspace(signerId: "s1", search: "contract")
        XCTAssertEqual(mock.lastRequest?.path, "/signers/s1/documents/search")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "search", value: "contract")])
    }

    func testFieldValidationWithSignerCodeSendsOnlyTheCode() async throws {
        let fields = FieldResource(http: mock, defaultAccountId: "acc")
        mock.stubEnvelope(["field_id": "f1", "success": true])
        _ = try await fields.validate(fieldId: "f1", value: "v", signerAccessCode: "code")
        assertNoCredential("/accounts/acc/fields/f1/validate")
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "signer-access-code", value: "code")])

        mock.stubEnvelopeList([])
        _ = try await fields.validateMultiple(
            items: [FieldValidateMultipleItem(fieldId: "f1", value: "v")],
            signerAccessCode: "code"
        )
        assertNoCredential("/accounts/acc/fields/validate-multiple")

        let idle = MockHTTPClient()
        let guarded = FieldResource(http: idle, defaultAccountId: "acc")
        await assertThrowsValidationError {
            _ = try await guarded.validate(fieldId: "f1", value: "v", signerAccessCode: " ")
        }
        await assertThrowsValidationError {
            _ = try await guarded.validateMultiple(
                items: [FieldValidateMultipleItem(fieldId: "f1", value: "v")],
                signerAccessCode: ""
            )
        }
        XCTAssertTrue(idle.allRequests.isEmpty)
    }

    // MARK: - Transport

    func testTransportWithholdsCredentialHeadersForUncredentialedRequests() throws {
        let client = URLSessionHTTPClient(
            baseURL: URL(string: "https://sandbox.assinafy.com.br/v1")!,
            defaultHeaders: [
                "Accept": "application/json",
                "User-Agent": "assinafy-ios-sdk/test",
                "X-Api-Key": "secret-key",
                "Authorization": "Bearer secret-token",
            ]
        )

        let credentialed = try client.buildURLRequest(from: .get("/accounts"))
        XCTAssertEqual(credentialed.value(forHTTPHeaderField: "X-Api-Key"), "secret-key")
        XCTAssertEqual(
            credentialed.value(forHTTPHeaderField: "Authorization"),
            "Bearer secret-token"
        )

        let publicRequest = try client.buildURLRequest(
            from: APIRequest.get("/sign").withoutWorkspaceCredential()
        )
        XCTAssertNil(publicRequest.value(forHTTPHeaderField: "X-Api-Key"))
        XCTAssertNil(publicRequest.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(publicRequest.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertEqual(
            publicRequest.value(forHTTPHeaderField: "User-Agent"),
            "assinafy-ios-sdk/test"
        )
    }

    func testCredentialHeaderMatchingIsCaseInsensitive() throws {
        let client = URLSessionHTTPClient(
            baseURL: URL(string: "https://sandbox.assinafy.com.br/v1")!,
            defaultHeaders: ["x-api-key": "secret-key", "authorization": "Bearer secret-token"]
        )
        let request = try client.buildURLRequest(
            from: APIRequest.get("/sign").withoutWorkspaceCredential()
        )
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Api-Key"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testWithoutWorkspaceCredentialPreservesEveryOtherField() throws {
        let original = APIRequest(
            method: .put,
            path: "/signers/accept-terms",
            queryItems: [URLQueryItem(name: "signer-access-code", value: "code")],
            body: Data("body".utf8),
            contentType: "image/png"
        )
        let stripped = original.withoutWorkspaceCredential()
        XCTAssertEqual(stripped.method, original.method)
        XCTAssertEqual(stripped.path, original.path)
        XCTAssertEqual(stripped.queryItems, original.queryItems)
        XCTAssertEqual(stripped.body, original.body)
        XCTAssertEqual(stripped.contentType, original.contentType)
        XCTAssertEqual(original.credential, .workspace)
        XCTAssertEqual(stripped.credential, .withheld)
    }

    // MARK: - OAuth

    func testOAuthPublicRoutesOmitWorkspaceCredential() async throws {
        let oauth = OAuthResource(
            http: mock,
            apiBaseURL: URL(string: "https://api.assinafy.com.br/v1")!
        )

        mock.stubJSON(["access_token": "at", "token_type": "Bearer", "expires_in": 3600])
        _ = try await oauth.exchangeAuthorizationCode(
            .authorizationCode(
                code: "c",
                redirectURI: "https://app.example.invalid/callback",
                codeVerifier: OAuthPKCE().codeVerifier,
                clientId: "client"
            )
        )
        assertNoCredential("/oauth/token")

        stubEmpty()
        try await oauth.revoke(OAuthRevokePayload(token: "at", clientId: "client"))
        assertNoCredential("/oauth/revoke")

        mock.stubJSON(["resource": "https://api.assinafy.com.br"])
        _ = try await oauth.protectedResourceMetadata()
        assertNoCredential("https://api.assinafy.com.br/.well-known/oauth-protected-resource")

        mock.stubJSON([
            "issuer": "https://auth.assinafy.com.br",
            "authorization_endpoint": "https://auth.assinafy.com.br/oauth/authorize",
            "token_endpoint": "https://api.assinafy.com.br/v1/oauth/token",
        ])
        _ = try await oauth.authorizationServerMetadata()
        assertNoCredential("https://auth.assinafy.com.br/.well-known/oauth-authorization-server")
    }

    func testOAuthUserinfoKeepsTheBearerCredential() async throws {
        // `GET /oauth/userinfo` is spec'd `bearerAuth|apiKeyAuth`: the OAuth
        // access token is presented as the bearer credential.
        let oauth = OAuthResource(
            http: mock,
            apiBaseURL: URL(string: "https://api.assinafy.com.br/v1")!
        )
        mock.stubJSON(["sub": "abc"])
        _ = try await oauth.userInfo()
        XCTAssertEqual(mock.lastRequest?.path, "/oauth/userinfo")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)
    }

    // MARK: - Cross-origin transport

    func testTransportWithholdsCredentialsFromAnotherOrigin() throws {
        let client = URLSessionHTTPClient(
            baseURL: URL(string: "https://api.assinafy.com.br/v1")!,
            defaultHeaders: [
                "Accept": "application/json",
                "X-Api-Key": "secret-key",
                "Authorization": "Bearer secret-token",
            ]
        )

        // Same origin, host root: the credential is still allowed in principle,
        // and the request itself decides via `withoutWorkspaceCredential()`.
        let sameOrigin = try client.buildURLRequest(
            from: .get("https://api.assinafy.com.br/.well-known/oauth-protected-resource")
        )
        XCTAssertEqual(sameOrigin.url?.path, "/.well-known/oauth-protected-resource")
        XCTAssertEqual(sameOrigin.value(forHTTPHeaderField: "X-Api-Key"), "secret-key")

        // Another origin: the transport drops the credential even when the
        // request asked for it, so a mistake upstream cannot leak the key.
        let crossOrigin = try client.buildURLRequest(
            from: .get("https://auth.assinafy.com.br/.well-known/oauth-authorization-server")
        )
        XCTAssertEqual(crossOrigin.url?.host, "auth.assinafy.com.br")
        XCTAssertNil(crossOrigin.value(forHTTPHeaderField: "X-Api-Key"))
        XCTAssertNil(crossOrigin.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(crossOrigin.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testTransportRejectsUnsafeAbsolutePaths() throws {
        let client = URLSessionHTTPClient(
            baseURL: URL(string: "https://api.assinafy.com.br/v1")!,
            defaultHeaders: [:]
        )
        for path in [
            "http://api.assinafy.com.br/.well-known/oauth-protected-resource",
            "https://user:pw@api.assinafy.com.br/.well-known/oauth-protected-resource",
            "//evil.example/.well-known/oauth-protected-resource",
        ] {
            XCTAssertThrowsError(try client.buildURLRequest(from: .get(path)), path) { error in
                XCTAssertTrue(error is ValidationError, "\(path) -> \(type(of: error))")
            }
        }
    }

    func testRelativePathsStillResolveUnderTheVersionedBase() throws {
        let client = URLSessionHTTPClient(
            baseURL: URL(string: "https://api.assinafy.com.br/v1")!,
            defaultHeaders: ["X-Api-Key": "secret-key"]
        )
        let request = try client.buildURLRequest(from: .get("/accounts"))
        XCTAssertEqual(request.url?.absoluteString, "https://api.assinafy.com.br/v1/accounts")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Key"), "secret-key")
    }
}

extension CredentialScopeTests {
    func testSignerBrandingAndCertifiedCopiesWithholdWorkspaceCredentials() async throws {
        let signers = SignerResource(http: mock)
        mock.stubEnvelope(["account_name": "Example", "primary_color": "000000", "secondary_color": "ffffff"])
        _ = try await signers.theme(signerAccessCode: "code")
        assertNoCredential("/sign/theme")
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "signer-access-code", value: "code")])
        let summary: [String: Any] = [
            "id": "d", "name": "Document", "status": "certificated", "is_signer_access_closed": true,
        ]
        mock.stubEnvelope(summary)
        _ = try await signers.getCurrentDocument(signerId: "s", signerAccessCode: "code", expand: ["envelope"])
        assertNoCredential("/signers/s/document")
        mock.stubEnvelope(summary)
        _ = try await signers.getSigningDocument(signerAccessCode: "code", expand: ["envelope"], documentId: "d")
        assertNoCredential("/sign")
        mock.stub(response: APIResponse(data: Data("image".utf8), statusCode: 200))
        _ = try await signers.downloadLogo(signerAccessCode: "code")
        assertNoCredential("/sign/logo")
        mock.stubEnvelope([
            "available": true, "notification_method": "Email", "resends_left": NSNull(),
            "sent_to": "s***@example.invalid",
        ])
        let copy = try await signers.resendCertifiedCopy(signerAccessCode: "code", documentId: "d")
        assertNoCredential("/sign/certified-copy")
        XCTAssertEqual(mock.lastRequest?.method, .post)
        XCTAssertEqual(copy.notificationMethod, "Email")
        let body = try JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? [String: String]
        XCTAssertEqual(body, ["document_id": "d"])
        mock.stubEnvelope(["available": false, "notification_method": "Whatsapp", "resends_left": 0])
        _ = try await signers.resendCertifiedCopy(downloadToken: "token")
        assertNoCredential("/signers/downloads/token/resend")
        XCTAssertNil(mock.lastRequest?.queryItems)
        mock.stub(response: APIResponse(data: Data("%PDF".utf8), statusCode: 200))
        _ = try await signers.downloadCertifiedCopy(downloadToken: "token", pades: true)
        assertNoCredential("/signers/downloads/token/pades")
        XCTAssertEqual(mock.lastRequest?.followsRedirects, false)
        mock.stub(response: APIResponse(data: Data("%PDF".utf8), statusCode: 200))
        _ = try await signers.downloadSignerDocumentArtifact(
            signerId: "s", documentId: "d", artifact: .original, signerAccessCode: "code")
        assertNoCredential("/signers/s/documents/d/download/original")
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "signer-access-code", value: "code")])
    }

    func testNewSignerRoutesRejectBlankCredentialsBeforeIO() async {
        let signers = SignerResource(http: mock)
        do {
            _ = try await signers.theme(signerAccessCode: " ")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.downloadLogo(signerAccessCode: " ")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.resendCertifiedCopy(signerAccessCode: " ")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.resendCertifiedCopy(downloadToken: " ")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.downloadCertifiedCopy(downloadToken: " ")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.getCurrentDocument(signerId: "s", signerAccessCode: " ", expand: [])
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        do {
            _ = try await signers.getSigningDocument(signerAccessCode: " ", expand: [])
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testScrollConfirmationAndScalarFieldsUseOnlySignerCode() async throws {
        let c = AssinafyClient(http: mock, defaultAccountId: "a")
        var data = documentDetailsJSON
        data["require_scroll_to_end"] = true
        data["is_readable"] = false
        mock.stubEnvelope(data)
        let document = try await c.signers.getSigningDocument(
            signerAccessCode: "code", expand: ["require_scroll_to_end"])
        XCTAssertEqual(document.requireScrollToEnd, true)
        XCTAssertEqual(document.isReadable, false)
        assertNoCredential("/sign")
        let query: [URLQueryItem] = [
            .init(name: "signer-access-code", value: "code"), .init(name: "scrolled_to_end", value: "true"),
        ]
        stubEmpty()
        try await c.assignments.sign(
            documentId: "d", assignmentId: "a", signerAccessCode: "code",
            fields: [
                .init(itemId: "i", fieldId: "f", pageId: "p", checked: false),
                .init(itemId: "j", fieldId: "g", pageId: "p", number: 12.5),
                .init(itemId: "k", fieldId: "h", pageId: "p", number: nil),
            ], scrolledToEnd: true)
        assertNoCredential("/documents/d/assignments/a")
        XCTAssertEqual(mock.lastRequest?.queryItems, query)
        let items = try XCTUnwrap(
            JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? [[String: Any]])
        XCTAssertEqual(items[0]["value"] as? Bool, false)
        XCTAssertEqual(items[1]["value"] as? Double, 12.5)
        XCTAssertTrue(items[2]["value"] is NSNull)
        stubEmpty()
        try await c.signers.signMultipleDocuments(signerAccessCode: "code", documentIds: ["d"], scrolledToEnd: true)
        assertNoCredential("/signers/documents/sign-multiple")
        XCTAssertEqual(mock.lastRequest?.queryItems, query)
        await assertThrowsValidationError {
            try await c.assignments.sign(documentId: "d", assignmentId: "a", signerAccessCode: "", scrolledToEnd: true)
        }
        await assertThrowsValidationError {
            try await c.signers.signMultipleDocuments(signerAccessCode: "", documentIds: ["d"], scrolledToEnd: true)
        }
    }

    func testParticipantWorkflowUsesOnlyTheSignerCode() async throws {
        let client = AssinafyClient(http: mock)
        let query = [URLQueryItem(name: "signer-access-code", value: "verified")]
        mock.stubEnvelope(["role": "approver", "handoff": NSNull()])
        let review = try await client.signers.workflow(signerAccessCode: "verified")
        XCTAssertEqual(review.role, "approver")
        XCTAssertNil(review.handoff)
        assertNoCredential("/signers/workflow")
        XCTAssertEqual(mock.lastRequest?.method, .get)
        XCTAssertNil(mock.lastRequest?.body)
        XCTAssertEqual(mock.lastRequest?.queryItems, query)

        mock.stubEnvelopeList([])
        try await client.signers.approve(signerAccessCode: "verified", scrolledToEnd: true)
        assertNoCredential("/signers/approve")
        XCTAssertEqual(mock.lastRequest?.method, .post)
        XCTAssertEqual(mock.lastRequest?.queryItems, query)
        XCTAssertEqual(mock.lastRequest?.followsRedirects, false)
        XCTAssertEqual(
            try JSONDecoder().decode([String: Bool].self, from: XCTUnwrap(mock.lastRequest?.body)),
            ["scrolled_to_end": true])

        mock.stubEnvelope([
            "role": "signer",
            "handoff": [
                "documents": [["id": "b", "name": "Second"], ["id": "a", "name": "First"]],
                "channels": ["Email"], "credits": 0,
            ],
        ])
        let workflow = try await client.signers.workflow(signerAccessCode: "verified")
        let scope = try XCTUnwrap(workflow.handoff)
        XCTAssertEqual(scope.channels, ["Email"])
        let done = expectation(description: "handoff")
        mock.stubEnvelopeList([])
        client.signers.handoff(
            signerAccessCode: "verified",
            payload: .init(
                documentIds: scope.documentIds, fullName: "New Contact", reason: "New representative",
                email: "new@example.invalid")
        ) { error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertNil(error)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 3)
        assertNoCredential("/signers/handoff")
        XCTAssertEqual(mock.lastRequest?.method, .post)
        XCTAssertEqual(mock.lastRequest?.queryItems, query)
        XCTAssertEqual(mock.lastRequest?.followsRedirects, false)
        let body = try JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? NSDictionary
        XCTAssertEqual(
            body,
            [
                "document_ids": ["b", "a"], "full_name": "New Contact", "email": "new@example.invalid",
                "reason": "New representative",
            ])
    }

    func testWorkflowRejectsBlankCodeOrIncompleteRecipientBeforeIO() async {
        let signers = SignerResource(http: mock)
        let valid = SignerHandoffPayload(
            documentIds: ["a"], fullName: "New Contact", reason: "Transfer", email: "new@example.invalid")
        await assertThrowsValidationError { _ = try await signers.workflow(signerAccessCode: " ") }
        await assertThrowsValidationError { try await signers.approve(signerAccessCode: "") }
        await assertThrowsValidationError { try await signers.handoff(signerAccessCode: "", payload: valid) }
        for invalid in [
            SignerHandoffPayload(documentIds: ["a"], fullName: "Name", reason: "Transfer"),
            SignerHandoffPayload(documentIds: ["a"], fullName: "Name", reason: "Transfer", email: "bad"),
            SignerHandoffPayload(documentIds: ["a"], fullName: " ", reason: "Transfer", email: "new@example.invalid"),
        ] {
            await assertThrowsValidationError { try await signers.handoff(signerAccessCode: "code", payload: invalid) }
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }
}
