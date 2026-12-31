import XCTest

@testable import Assinafy

/// Optional request settings and nullable responses shared by several resources.
final class RequestOptionTests: XCTestCase {
    private let mock = MockHTTPClient()
    private var client: AssinafyClient { AssinafyClient(http: mock, defaultAccountId: "acc") }

    private func body() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? [String: Any])
    }

    private func query() -> [String: String] {
        Dictionary(uniqueKeysWithValues: (mock.lastRequest?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    /// Each route's response decoding has its own test, so only the request matters here.
    private func assertKeySent(_ path: String, _ call: () async throws -> Void) async throws {
        mock.stubEnvelope([:])
        try? await call()
        let request = try XCTUnwrap(mock.allRequests.last { $0.method == .post })
        XCTAssertEqual(request.path, path)
        XCTAssertEqual(request.idempotencyKey, "key-1")
        if request.contentType == "application/json" {
            XCTAssertFalse(String(decoding: request.body ?? Data(), as: UTF8.self).contains("key-1"))
        }
    }

    func testCreationsCarryTheIdempotencyKeyInTheHeaderOnly() async throws {
        let client = client
        let signer = CreateSignerPayload(fullName: "Signer")
        signer.idempotencyKey = "key-1"
        try await assertKeySent("/accounts/acc/signers") { _ = try await client.signers.create(signer) }
        let field = CreateFieldPayload(type: "text", name: "Field")
        field.idempotencyKey = "key-1"
        try await assertKeySent("/accounts/acc/fields") { _ = try await client.fields.create(field) }
        let tag = CreateTagPayload(name: "Tag")
        tag.idempotencyKey = "key-1"
        try await assertKeySent("/accounts/acc/tags") { _ = try await client.tags.create(tag) }
        let workspace = CreateWorkspacePayload(name: "Workspace")
        workspace.idempotencyKey = "key-1"
        try await assertKeySent("/accounts") { _ = try await client.workspaces.create(workspace) }
        try await assertKeySent("/accounts/acc/teams") {
            _ = try await client.teams.create(name: "Team", idempotencyKey: "key-1")
        }
        var assignment = CreateAssignmentPayload.withSignerIds(["s1"])
        assignment.idempotencyKey = "key-1"
        try await assertKeySent("/documents/doc/assignments") {
            _ = try await client.assignments.create(documentId: "doc", payload: assignment)
        }
        let upload = DocumentUploadOptions()
        upload.idempotencyKey = "key-1"
        try await assertKeySent("/accounts/acc/documents") {
            _ = try await client.documents.upload(Data("%PDF-1.4\n%%EOF".utf8), options: upload)
        }
    }

    func testListFiltersReachTheQuery() async throws {
        mock.stubEnvelopeList([])
        let tags = TagListParams()
        tags.sort = "-name"
        tags.page = 2
        tags.perPage = 50
        _ = try await client.tags.list(params: tags)
        XCTAssertEqual(query(), ["sort": "-name", "page": "2", "per-page": "50"])

        let documents = SignerDocumentListParams(status: "pending_signature", method: "virtual", sort: "name")
        documents.page = 2
        documents.envelopeId = "env"
        documents.tagIds = ["t1", "t2"]
        let expected = [
            "page": "2", "status": "pending_signature", "method": "virtual", "sort": "name", "envelope_id": "env",
            "tags": "t1,t2",
        ]
        mock.stubEnvelopeList([])
        _ = try await client.signers.searchDocumentsAsWorkspace(signerId: "s1", params: documents)
        XCTAssertEqual(query(), expected)
        mock.stubEnvelopeList([])
        _ = try await client.signers.searchSignerDocuments(
            signerId: "s1", signerAccessCode: "code", params: documents)
        XCTAssertEqual(query(), expected.merging(["signer-access-code": "code"]) { $1 })
        XCTAssertEqual(mock.lastRequest?.credential, .withheld)

        let search = DocumentListParams(method: "collect", tagIds: ["t1"])
        search.envelopeId = "env"
        mock.stubEnvelopeList([])
        _ = try await client.documents.search(params: search, expand: ["awaiting_certification"])
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/acc/documents/search")
        XCTAssertEqual(
            query(),
            ["method": "collect", "tags": "t1", "envelope_id": "env", "expand": "awaiting_certification"])

        let templates = TemplateListParams()
        templates.expand = ["default_document_tags"]
        XCTAssertEqual(templates.toQueryItems(), [URLQueryItem(name: "expand", value: "default_document_tags")])
        let dispatches = WebhookDispatchListParams()
        dispatches.sort = "-delivered"
        XCTAssertEqual(dispatches.toQueryItems(), [URLQueryItem(name: "sort", value: "-delivered")])
    }

    func testWorkspaceColorsSendAndClear() throws {
        func json(_ value: some Encodable) throws -> NSDictionary {
            try XCTUnwrap(
                JSONSerialization.jsonObject(with: JSONEncoder.assinafy.encode(value)) as? NSDictionary)
        }
        let create = CreateWorkspacePayload(name: "Workspace")
        create.primaryColor = "1a2b3c"
        XCTAssertEqual(try json(create), ["name": "Workspace", "primary_color": "1a2b3c"])
        let update = UpdateWorkspacePayload()
        XCTAssertEqual(try json(update), [:])
        update.primaryColor = "1a2b3c"
        update.clearsSecondaryColor = true
        XCTAssertEqual(try json(update), ["primary_color": "1a2b3c", "secondary_color": NSNull()])
        update.clearsPrimaryColor = true
        XCTAssertThrowsError(try JSONEncoder.assinafy.encode(update))
    }

    func testSignerCreationContinuesWhenTheTokenCannotLookUpSigners() async throws {
        mock.stub(
            error: APIError(statusCode: 403, message: "Forbidden", responseData: ["code": "InsufficientScope"]))
        mock.stubEnvelope(["id": "s1", "full_name": "Signer"])
        let signer = try await client.signers.create(
            CreateSignerPayload(fullName: "Signer", email: "o'brien@example.invalid"))
        XCTAssertEqual(signer.id, "s1")
        XCTAssertEqual(mock.lastRequest?.method, .post)
    }

    func testEmailShapeCheckLeavesDeliverabilityToTheAPI() {
        for email in ["o'brien@example.invalid", "a&b@example.invalid", "joão@exemplo.invalid"] {
            XCTAssertNoThrow(try validateEmail(email), email)
        }
        for email in ["", "invalid", "a@b", "a b@example.invalid", "a@b@example.invalid", "a@example..invalid"] {
            XCTAssertThrowsError(try validateEmail(email), email)
        }
    }

    func testNullableResponseMembersDecode() throws {
        let dispatch = try JSONDecoder.assinafy.decode(
            WebhookDispatch.self, from: Data(#"{"id":"d1","event":null,"delivered":true}"#.utf8))
        XCTAssertEqual(dispatch.event, "")
        let envelope = try JSONDecoder.assinafy.decode(
            DocumentEnvelope.self,
            from: Data(#"{"id":"e1","name":"Envelope","documents":[],"created_at":"2026-01-01T00:00:00Z"}"#.utf8))
        XCTAssertTrue(envelope.signingUrls.isEmpty)
        let signer = try JSONDecoder.assinafy.decode(
            Signer.self, from: Data(#"{"id":"s1","full_name":"S","role":"approver","allow_handoff":false}"#.utf8))
        XCTAssertEqual(signer.role, "approver")
        XCTAssertEqual(signer.allowHandoff, false)
    }

    func testAssignmentJSONDefaultsToVirtualAndReadsSignerIDs() throws {
        let payload = try CreateAssignmentPayload(jsonData: Data(#"{"signer_ids":["s1","s2"]}"#.utf8))
        XCTAssertEqual(payload.method, .virtual)
        XCTAssertEqual(try buildAssignmentBody(payload).signers?.compactMap(\.id), ["s1", "s2"])
    }

    func testEstimatesAcceptMissingEntriesAndOneNamedSignerWithApprovers() throws {
        XCTAssertNil(
            try buildAssignmentEstimateBody(CreateAssignmentPayload(method: .collect, signers: [.id("s1")])).entries)
        var reviewed = CreateAssignmentPayload(
            method: .virtual,
            signers: [
                .id("s1"), .descriptor(id: nil, verificationMethod: "Email", notificationMethods: ["Email"], step: nil),
            ])
        reviewed.approvers = [AssignmentApprover(id: "a1")]
        XCTAssertEqual(try buildAssignmentEstimateBody(reviewed).signers?.map(\.id), ["s1", nil])
        XCTAssertThrowsError(try buildAssignmentBody(reviewed))
    }

    func testTemplateCopyReceiverNeedsNoStep() async throws {
        mock.stubEnvelope([:])
        _ = try? await client.documents.createFromTemplate(
            templateId: "t1",
            signers: [
                TemplateSigner(roleId: "r1", id: "s1", step: 1), TemplateSigner(roleId: "r2", id: "s2", step: 2),
                TemplateSigner(roleId: "copy", id: "s3"),
            ])
        XCTAssertEqual((try body()["signers"] as? [[String: Any]])?.count, 3)
    }

    func testTemplateEditorFieldKeepsJSONTypes() throws {
        func json(_ field: TemplateEditorField) throws -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            return String(decoding: try encoder.encode(field), as: UTF8.self)
        }
        XCTAssertEqual(try json(.init(fieldId: "f", value: "1")), #"{"field_id":"f","value":"1"}"#)
        XCTAssertEqual(try json(.init(fieldId: "f", number: 1)), #"{"field_id":"f","value":1}"#)
        XCTAssertEqual(
            try json(.init(fieldId: "f", number: NSDecimalNumber(string: "10.35"))), #"{"field_id":"f","value":10.35}"#)
        XCTAssertEqual(try json(.init(fieldId: "f", number: true)), #"{"field_id":"f","value":true}"#)
        XCTAssertThrowsError(try json(.init(fieldId: "f", number: false)))
    }

    func testAuthorizationKeepsEndpointPathAndQuery() async throws {
        let request = OAuthAuthorizationRequest(
            clientId: "c", redirectURI: "https://app.example.invalid/cb", scopes: [])
        let url = try XCTUnwrap(request.authorizationURL(endpoint: "https://auth.example.invalid/authorize/?tenant=t"))
        XCTAssertTrue(
            url.absoluteString.hasPrefix("https://auth.example.invalid/authorize/?tenant=t&response_type=code"))

        mock.stubJSON(["issuer": "https://auth.example.invalid/tenant"])
        _ = try? await client.oauth.authorizationServerMetadata(issuer: "https://auth.example.invalid/tenant")
        XCTAssertEqual(
            mock.lastRequest?.path, "https://auth.example.invalid/.well-known/oauth-authorization-server/tenant")
    }

    func testAssignmentJSONAcceptsUnixExpiryAndSignerIdsBesideAnEmptyList() throws {
        let json = Data(#"{"signers":[],"signer_ids":["s1"],"expires_at":1798761599}"#.utf8)
        let payload = try CreateAssignmentPayload(jsonData: json)
        XCTAssertEqual(payload.expiresAt, "1798761599")
        let sent = try JSONEncoder.assinafy.encode(buildAssignmentBody(payload))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        XCTAssertEqual(body["expires_at"] as? String, "1798761599")
        XCTAssertEqual((body["signers"] as? [[String: Any]])?.first?["id"] as? String, "s1")
    }

    func testEnvelopeCreationOmitsDocumentCreditCeilings() throws {
        let json = Data(#"{"id":"d1","signer_ids":["s1"],"expires_at":1798761599,"max_total_credits":2}"#.utf8)
        let document = try EnvelopeDocumentPayload(jsonData: json)
        XCTAssertEqual(document.expiresAt, "1798761599")
        let added = String(decoding: try JSONEncoder.assinafy.encode(document), as: UTF8.self)
        XCTAssertTrue(added.contains("max_total_credits"))
        let envelope = CreateEnvelopePayload(name: "Example", signers: [.id("s1")], documents: [document])
        let created = String(decoding: try JSONEncoder.assinafy.encode(envelope), as: UTF8.self)
        XCTAssertFalse(created.contains("max_total_credits"))
    }

    func testStoredGeometryAcceptsNumbersSentAsText() throws {
        let json = Data(
            #"{"id":"i1","display_settings":{"left":"69","top":10,"width":"42.5","height":"9","fontSize":"12"}}"#.utf8)
        let settings = try JSONDecoder.assinafy.decode(AssignmentItem.self, from: json).displaySettingsObject
        XCTAssertEqual(settings?.left, 69)
        XCTAssertEqual(settings?.top, 10)
        XCTAssertEqual(settings?.width, 42.5)
    }

    func testActivityWithoutAMessageOrClientAddressDecodes() throws {
        let json = Data(
            #"{"id":1,"event":"document_ready","message":null,"origin":{"ip":null,"location":{"city":"Example"}},"created_at":"2099-01-01T12:00:00Z"}"#
                .utf8)
        let activity = try JSONDecoder.assinafy.decode(DocumentActivity.self, from: json)
        XCTAssertEqual(activity.message, "")
        XCTAssertTrue(activity.origin.contains("Example"))
    }

    func testUploadNamesTheDocument() async throws {
        let mock = MockHTTPClient()
        let documents = DocumentResource(http: mock, defaultAccountId: "acc")
        let options = DocumentUploadOptions()
        for (name, sent) in [
            (nil, "document.pdf"), ("Contract", "Contract.pdf"), ("Contract.PDF", "Contract.PDF"),
            ("a\"b\r\n", "a\\\"b.pdf"),
        ] {
            options.fileName = name
            _ = try? await documents.upload(Data("%PDF-1.4".utf8), options: options)
            let body = String(decoding: try XCTUnwrap(mock.lastRequest?.body), as: UTF8.self)
            XCTAssertTrue(body.contains("filename=\"\(sent)\""), body)
        }
    }

    func testDocumentTagsRequestUsageCounts() async throws {
        let mock = MockHTTPClient()
        mock.stubEnvelopeList([])
        _ = try await TagResource(http: mock, defaultAccountId: "acc")
            .listDocumentTags(documentId: "d1", expand: ["in_use", "documents_count"])
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/acc/documents/d1/tags")
        XCTAssertEqual(mock.lastRequest?.queryItems, [URLQueryItem(name: "expand", value: "in_use,documents_count")])
    }

    func testClosedSignerReadsDecodeWithoutTheSignersPersonalData() throws {
        let json = Data(
            #"{"id":"d1","name":"Example.pdf","status":"certificated","current_signer":{"id":"s1","verification_method":"Email","notification_methods":null,"completed":true},"is_signer_access_closed":true,"certified_copy":{"available":true,"notification_method":"Email","resends_left":null}}"#
                .utf8)
        let document = try JSONDecoder.assinafy.decode(DocumentDetails.self, from: json)
        XCTAssertEqual(document.currentSigner?.fullName, "")
        XCTAssertEqual(document.currentSigner?.completed, true)
        XCTAssertTrue(document.isSignerAccessClosed)
    }

    func testTagsAcceptCollapsibleWhitespaceAndAnEmptyColor() async throws {
        let tags = TagResource(http: mock, defaultAccountId: "acc")
        mock.stubEnvelope(["id": "t1", "name": "Alpha Beta"])
        _ = try await tags.create(
            CreateTagPayload(name: "Alpha" + String(repeating: " ", count: 62) + "Beta", color: ""))
        XCTAssertEqual(try body()["color"] as? String, "")
        await assertThrowsValidationError { _ = try await tags.create(CreateTagPayload(name: " \n ", color: nil)) }
    }

    func testScheduledCollectAssignmentsNameTheirSigners() async throws {
        let payload = try CreateAssignmentPayload(
            jsonData: Data(
                #"{"method":"collect","entries":[{"page_id":"p1","fields":[{"signer_id":"s1","field_id":"f1","display_settings":{"left":1,"top":1,"width":1,"height":1,"fontSize":1}}]}]}"#
                    .utf8))
        XCTAssertNil(try buildAssignmentBody(payload).signers)
        await assertThrowsValidationError {
            _ = try await self.client.assignments.schedule(
                documentId: "d1", payload: payload, sendAt: Date(timeIntervalSinceNow: 7200))
        }
        XCTAssertNil(mock.lastRequest)
    }
}
