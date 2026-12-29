import XCTest

@testable import Assinafy

final class SigningLifecycleTests: XCTestCase {
    func testMissingSignatureRequiresSignerActionBeforeResubmission() async throws {
        let mock = MockHTTPClient()
        let client = AssinafyClient(http: mock)
        mock.stubJSON(["status": 400, "code": "SignatureMissing", "message": "Assinatura obrigatória"])
        do {
            try await client.assignments.sign(documentId: "d", assignmentId: "a", signerAccessCode: "signer")
            XCTFail("Expected a missing signature")
        } catch let error as APIError {
            XCTAssertEqual(error.code, "SignatureMissing")
            XCTAssertTrue(error.fieldErrors.isEmpty)
        }
        XCTAssertEqual(mock.allRequests.count, 1)
        mock.stubEnvelope([:])
        try await client.signers.uploadSignature(
            signerAccessCode: "signer", type: .signature, imageData: Data([0xFF, 0xD8, 0xFF, 0xD9]))
        mock.stubEnvelope([:])
        try await client.assignments.sign(documentId: "d", assignmentId: "a", signerAccessCode: "signer")
        let path = "/documents/d/assignments/a"
        XCTAssertEqual(mock.allRequests.map(\.path), [path, "/signature", path])
        XCTAssertTrue(mock.allRequests.allSatisfy { $0.credential == .withheld })
    }

    func testSignerEnvelopeNavigationPreservesCredentialScope() async throws {
        let mock = MockHTTPClient()
        let resource = SignerResource(http: mock)
        let summary: [String: Any] = [
            "id": "d", "name": "Document", "status": "certificated", "is_signer_access_closed": true,
        ]
        mock.stubEnvelope(summary)
        _ = try await resource.getSigningDocument(signerAccessCode: "code", expand: ["envelope"], documentId: "d")
        XCTAssertEqual(mock.lastRequest?.credential, .withheld)
        XCTAssertEqual(
            mock.lastRequest?.queryItems,
            [
                URLQueryItem(name: "signer-access-code", value: "code"),
                URLQueryItem(name: "expand", value: "envelope"),
                URLQueryItem(name: "document_id", value: "d"),
            ])
        mock.stubEnvelope(summary)
        let done = expectation(description: "expanded signer completion")
        resource.getCurrentDocument(signerId: "s", signerAccessCode: "code", expand: ["envelope"]) { document, error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(document?.id, "d")
            XCTAssertNil(error)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 5)
        XCTAssertEqual(mock.lastRequest?.credential, .withheld)
        XCTAssertEqual(mock.lastRequest?.path, "/signers/s/document")
        XCTAssertEqual(mock.lastRequest?.queryItems?.last, URLQueryItem(name: "expand", value: "envelope"))
        let count = mock.allRequests.count
        do {
            _ = try await resource.getSigningDocument(signerAccessCode: "code", expand: [], documentId: "")
            XCTFail()
        } catch { XCTAssertTrue(error is ValidationError) }
        XCTAssertEqual(mock.allRequests.count, count)
    }

    func testNullSigningLinksAndClosedAccessSummaryDecode() throws {
        for embedded in [false, true] {
            let data = try JSONSerialization.data(withJSONObject: [
                "signer_id": "s", "url": NSNull(), "embedded": embedded,
            ])
            let link = try JSONDecoder.assinafy.decode(AssignmentSigningURL.self, from: data)
            XCTAssertNil(link.signingURL)
            XCTAssertEqual(link.url, "")
            XCTAssertEqual(link.embedded, embedded)
        }
        let data = Data(
            #"{"id":"d","name":"Agreement","status":"certificated","is_signer_access_closed":true,"certified_copy":{"available":true,"notification_method":"Email","resends_left":null},"envelope":{"id":"e","name":"Pack"}}"#
                .utf8)
        let document = try JSONDecoder.assinafy.decode(DocumentDetails.self, from: data)
        XCTAssertTrue(document.isSignerAccessClosed)
        XCTAssertEqual(document.createdAt, "")
        XCTAssertTrue(document.certifiedCopy?.available == true)
        XCTAssertEqual(document.envelope?.id, "e")
    }

    func testAssignmentEmbeddingAndCeilingSurviveJSONBridge() throws {
        let data = Data(#"{"method":"virtual","signers":[{"id":"s","embedded":true}],"max_total_credits":0.45}"#.utf8)
        let payload = try CreateAssignmentPayload(jsonData: data)
        let body = try buildAssignmentBody(payload)
        XCTAssertEqual(body.signers?.first?.embedded, true)
        XCTAssertEqual(body.maxTotalCredits, Decimal(string: "0.45"))
        let decoded = try CreateAssignmentPayload(jsonData: JSONEncoder.assinafy.encode(body))
        XCTAssertEqual(decoded.embeddedSignerIds, ["s"])
        var invalid = payload
        invalid.embeddedSignerIds = ["other"]
        XCTAssertThrowsError(try buildAssignmentBody(invalid))
        invalid = payload
        invalid.maxTotalCredits = -1
        XCTAssertThrowsError(try buildAssignmentBody(invalid))
    }

    func testSignatureImageRequirementPreservesExplicitFalseAndRejectsNonBooleans() throws {
        let json = #"{"method":"virtual","signers":[{"id":"s"}],"require_signature_image":false}"#
        let payload = try CreateAssignmentPayload(jsonData: Data(json.utf8))
        XCTAssertEqual(try buildAssignmentBody(payload).requireSignatureImage, false)
        XCTAssertNil(try buildAssignmentEstimateBody(payload).requireSignatureImage)
        XCTAssertNil(try buildAssignmentBody(.withSignerIds(["s"])).requireSignatureImage)
        for invalid in ["1", #""false""#] {
            let data = Data(json.replacingOccurrences(of: "false", with: invalid).utf8)
            XCTAssertThrowsError(try CreateAssignmentPayload(jsonData: data))
        }
    }

    func testSignerPrivacyReachesCreationAndEstimateAndRejectsUnsupportedCombinations() throws {
        let json = #"{"method":"virtual","signers":[{"id":"s"}],"hide_signers":true,"hide_signer_count":false}"#
        let payload = try CreateAssignmentPayload(jsonData: Data(json.utf8))
        for body in [try buildAssignmentBody(payload), try buildAssignmentEstimateBody(payload)] {
            XCTAssertEqual(body.hideSigners, true)
            XCTAssertEqual(body.hideSignerCount, false)
        }
        XCTAssertNil(try buildAssignmentBody(.withSignerIds(["s"])).hideSigners)
        var countOnly = CreateAssignmentPayload.withSignerIds(["s"])
        countOnly.hideSignerCount = true
        XCTAssertThrowsError(try buildAssignmentBody(countOnly))
        XCTAssertThrowsError(try buildAssignmentEstimateBody(countOnly))
        var certificate = CreateAssignmentPayload(signers: [.signer(id: "s", verification: .digitalCertificate)])
        XCTAssertNoThrow(try buildAssignmentBody(certificate))
        certificate.hideSigners = true
        XCTAssertThrowsError(try buildAssignmentBody(certificate))
        var envelope = CreateEnvelopePayload(
            name: "Agreement", signers: [.signer(id: "s", verification: .digitalCertificate)],
            documents: [.init(id: "d", signerIds: ["s"])])
        envelope.hideSigners = true
        XCTAssertThrowsError(try JSONEncoder.assinafy.encode(envelope))
    }

    func testAssignmentReportsSignerPrivacyAndDocumentFieldName() throws {
        let json = #"""
            {"id":"a","hide_signers":true,"hide_signer_count":true,
             "items":[{"id":"i","field_name":"Job title"},{"id":"j","field_name":null}]}
            """#
        let assignment = try JSONDecoder.assinafy.decode(Assignment.self, from: Data(json.utf8))
        XCTAssertTrue(assignment.hideSigners && assignment.hideSignerCount)
        XCTAssertEqual(assignment.items.map(\.fieldName), ["Job title", nil])
        let plain = try JSONDecoder.assinafy.decode(Assignment.self, from: Data(#"{"id":"a"}"#.utf8))
        XCTAssertFalse(plain.hideSigners || plain.hideSignerCount)
    }

    func testFieldOverridesRoundTripThroughAssignmentAndEnvelope() throws {
        let entries = #"""
            [{"page_id":"p","fields":[{"signer_id":"s","field_id":"f","field_name":"Job title","field_required":false}]}]
            """#
        let assignment = try CreateAssignmentPayload(
            jsonData: Data(#"{"method":"collect","signers":[{"id":"s"}],"entries":\#(entries)}"#.utf8))
        let envelope = try EnvelopeDocumentPayload(
            jsonData: Data(#"{"id":"d","signer_ids":["s"],"method":"collect","entries":\#(entries)}"#.utf8))
        let expected = try JSONSerialization.jsonObject(with: Data(entries.utf8)) as? NSArray
        for data in [
            try JSONEncoder.assinafy.encode(buildAssignmentBody(assignment)), try JSONEncoder.assinafy.encode(envelope),
        ] {
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(body["entries"] as? NSArray, expected)
        }
    }

    func testIdempotencyHeaderIsValidatedAndPreservedByCredentialWithholding() throws {
        let transport = URLSessionHTTPClient(baseURL: URL(string: "https://example.invalid/v1")!)
        let request = try APIRequest.post("/envelopes").withIdempotencyKey("same-key").withoutWorkspaceCredential()
        XCTAssertEqual(
            try transport.buildURLRequest(from: request).value(forHTTPHeaderField: "Idempotency-Key"), "same-key")
        XCTAssertThrowsError(try request.withIdempotencyKey("injected\r\nHeader: value"))
        XCTAssertThrowsError(try request.withIdempotencyKey(" "))
    }

    func testTemplateCeilingEmbeddingAndIdempotencyReachRequest() async throws {
        let mock = MockHTTPClient()
        mock.stubEnvelope([
            "id": "d", "name": "d", "status": "uploaded", "artifacts": ["original": "https://example.invalid/file"],
            "created_at": "now", "updated_at": "now",
        ])
        let options = CreateDocumentFromTemplateOptions()
        options.idempotencyKey = "key"
        options.requireSignatureImage = true
        options.hideSigners = true
        options.hideSignerCount = true
        options.maxTotalCredits = NSDecimalNumber(string: "0.45")
        let signer = TemplateSigner(roleId: "r", id: "s")
        signer.embedded = true
        _ = try await DocumentResource(http: mock, defaultAccountId: "a").createFromTemplate(
            templateId: "t", signers: [signer], options: options)
        let body = try JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? [String: Any]
        XCTAssertEqual(body?["max_total_credits"] as? Double, 0.45)
        XCTAssertEqual((body?["signers"] as? [[String: Any]])?.first?["embedded"] as? Bool, true)
        XCTAssertEqual(mock.lastRequest?.idempotencyKey, "key")
        XCTAssertEqual(body?["require_signature_image"] as? Bool, true)
        XCTAssertEqual(body?["hide_signers"] as? Bool, true)
        XCTAssertEqual(body?["hide_signer_count"] as? Bool, true)
    }

    func testTemplatePrivacyIsForwardedToEstimateOnMainQueueAndValidated() async throws {
        let mock = MockHTTPClient()
        mock.stubEnvelope(["total_credits": 0])
        let options = CreateDocumentFromTemplateOptions()
        options.hideSigners = true
        let done = expectation(description: "template estimate")
        let documents = DocumentResource(http: mock, defaultAccountId: "a")
        documents.estimateCostFromTemplate(
            templateId: "t", signers: [TemplateSigner(roleId: "r", id: "s")], options: options, accountId: nil
        ) { _, error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertNil(error)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 5)
        try mock.assertWorkspaceRequest(
            .post, "/accounts/a/templates/t/documents/estimate-cost",
            ["signers": [["role_id": "r"]], "hide_signers": true])
        options.hideSigners = nil
        options.hideSignerCount = true
        await assertThrowsValidationError {
            _ = try await documents.createFromTemplate(
                templateId: "t", signers: [TemplateSigner(roleId: "r", id: "s")], options: options)
        }
        XCTAssertEqual(mock.allRequests.count, 1)
    }

    func testTemplateEstimateForwardsExplicitImagePreferenceOnMainQueue() async throws {
        let mock = MockHTTPClient()
        mock.stubEnvelope(["total_credits": 0])
        let done = expectation(description: "template estimate")
        let documents = DocumentResource(http: mock, defaultAccountId: "a")
        documents.estimateCostFromTemplate(
            templateId: "t", signers: [TemplateSigner(roleId: "r", id: "s")],
            requireSignatureImage: false, accountId: nil
        ) { estimate, error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertNil(error)
            XCTAssertEqual(estimate?.totalCredits, 0)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 5)
        try mock.assertWorkspaceRequest(
            .post, "/accounts/a/templates/t/documents/estimate-cost",
            ["signers": [["role_id": "r"]], "require_signature_image": false])
    }

    func testReplacementPreservesPreviewOrderAndCreditCeilingAndDoesNotRetry() async throws {
        let mock = MockHTTPClient()
        let resource = AssignmentResource(http: mock)
        let path = "/documents/z/signers/outgoing/replacement"
        let response = """
            {"status":200,"data":{"documents":[{"id":"z","name":"Agreement"},{"id":"a","name":"Annex"}],
              "channels":["Whatsapp"],"credits":0.45}}
            """
        mock.stub(response: APIResponse(data: Data(response.utf8), statusCode: 200))
        let preview = try await resource.previewSignerReplacement(documentId: "z", signerId: "outgoing")
        try mock.assertWorkspaceRequest(.get, path)
        XCTAssertEqual(preview.documentIds, ["z", "a"])
        XCTAssertEqual(preview.documents.last?.name, "Annex")
        XCTAssertEqual(preview.credits, NSDecimalNumber(string: "0.45"))
        let payload = ReplaceSignerPayload(
            documentIds: preview.documentIds, signerId: "incoming", reason: "New representative",
            maxTotalCredits: preview.credits)
        mock.stubJSON(["status": 409, "message": "Changed"])
        do {
            try await resource.replaceSigner(documentId: "z", signerId: "outgoing", payload: payload)
            XCTFail("Must surface stale previews")
        } catch let error as APIError { XCTAssertEqual(error.statusCode, 409) }
        XCTAssertEqual(mock.allRequests.count, 2)
        try mock.assertWorkspaceRequest(
            .post, path,
            [
                "document_ids": ["z", "a"], "signer_id": "incoming", "reason": "New representative",
                "max_total_credits": 0.45,
            ])
        XCTAssertEqual(mock.lastRequest?.followsRedirects, false)
        mock.stubEnvelopeList([])
        let done = expectation(description: "replacement")
        resource.replaceSigner(
            documentId: "z", signerId: "outgoing",
            payload: .init(documentIds: ["z"], signerId: "incoming", reason: "Transfer", maxTotalCredits: 0)
        ) { error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertNil(error)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 3)
        try mock.assertWorkspaceRequest(
            .post, path, ["document_ids": ["z"], "signer_id": "incoming", "reason": "Transfer", "max_total_credits": 0])
    }

    func testInvalidTransfersStayLocal() async {
        let mock = MockHTTPClient()
        let resource = AssignmentResource(http: mock)
        for invalid in [
            ReplaceSignerPayload(documentIds: [], signerId: "new", reason: "Transfer"),
            ReplaceSignerPayload(documentIds: ["d", "d"], signerId: "new", reason: "Transfer"),
            ReplaceSignerPayload(documentIds: [" "], signerId: "new", reason: "Transfer"),
            ReplaceSignerPayload(documentIds: ["d"], signerId: "new", reason: " "),
            ReplaceSignerPayload(documentIds: ["d"], signerId: "new", reason: String(repeating: "a", count: 256)),
            ReplaceSignerPayload(documentIds: ["d"], signerId: "old", reason: "Transfer"),
            ReplaceSignerPayload(documentIds: ["d"], signerId: "new", reason: "Transfer", maxTotalCredits: -1),
        ] {
            await assertThrowsValidationError {
                try await resource.replaceSigner(documentId: "d", signerId: "old", payload: invalid)
            }
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testAssignmentReviewsPreserveSignerIdsDuringEstimation() async throws {
        let mock = MockHTTPClient()
        let client = AssinafyClient(http: mock)
        let input: [String: Any] = [
            "method": "virtual", "signers": [["id": "s", "notification_methods": []]],
            "approvers": [["id": "r"], ["id": "t", "verification_method": "Whatsapp"]], "allow_handoff": true,
        ]
        var payload = try CreateAssignmentPayload(jsonData: JSONSerialization.data(withJSONObject: input))
        payload.message = "Read first"
        mock.stubEnvelope(["total_credits": 0.45])
        _ = try await client.assignments.estimateCost(documentId: "d", payload: payload)
        try mock.assertWorkspaceRequest(.post, "/documents/d/assignments/estimate-cost", input)
        mock.stubEnvelope(["id": "a", "method": "virtual", "signers": []])
        _ = try await client.assignments.create(documentId: "d", payload: payload)
        var creation = input
        creation["message"] = "Read first"
        try mock.assertWorkspaceRequest(.post, "/documents/d/assignments", creation)
        for invalid: [AssignmentApprover] in [
            [.init(id: "s")], [.init(id: " ")], [.init(id: "r"), .init(id: "r")],
            [.init(id: "r", verificationMethod: "DigitalCertificate")],
        ] {
            payload.approvers = invalid
            XCTAssertThrowsError(try buildAssignmentBody(payload))
            XCTAssertThrowsError(try buildAssignmentEstimateBody(payload))
        }
        payload.approvers = [.init(id: "r")]
        payload.signers = [.descriptor(verificationMethod: "Email")]
        XCTAssertThrowsError(try buildAssignmentEstimateBody(payload))
    }
}
