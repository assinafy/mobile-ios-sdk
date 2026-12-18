import XCTest

@testable import Assinafy

final class WorkspaceResourceTests: XCTestCase {
    var mock: MockHTTPClient!
    var resource: WorkspaceResource!

    override func setUp() {
        super.setUp()
        mock = MockHTTPClient()
        resource = WorkspaceResource(http: mock, defaultAccountId: "test-account")
    }

    func testRetentionSettingAndDocumentLifecycle() async throws {
        let client = AssinafyClient(http: mock, defaultAccountId: "a")
        let base = "/accounts/a/document-retention"
        mock.stubEnvelope(["period": NSNull()])
        let initial = try await client.workspaces.documentRetention()
        XCTAssertNil(initial.period)
        try mock.assertWorkspaceRequest(.get, base)
        for period in ["P3M", "P6M", "P12M", "P24M", "P60M", nil] {
            let body: [String: Any] = ["period": period as Any? ?? NSNull()]
            mock.stubEnvelope(body)
            let result = try await client.workspaces.updateDocumentRetention(period: period)
            XCTAssertEqual(result.period, period)
            try mock.assertWorkspaceRequest(.put, base, body)
        }
        mock.stubEnvelope(["deletes_on": "2099-01-02", "kept": false])
        let info = try await client.documents.retention(documentId: "d")
        XCTAssertEqual(info.deletesOn, "2099-01-02")
        try mock.assertWorkspaceRequest(.get, "/documents/d/retention")
        mock.stubEnvelope(["deletes_on": NSNull(), "kept": true])
        let kept = try await client.documents.keep(documentId: "d")
        XCTAssertTrue(kept.kept)
        XCTAssertNil(kept.deletesOn)
        try mock.assertWorkspaceRequest(.put, "/documents/d/retention/keep")
        mock.stubEnvelopeList(
            [["id": "x", "name": NSNull(), "hidden_on": "2099-01-02", "erases_on": "2099-02-01"]],
            headers: MockHTTPClient.paginationHeaders(currentPage: 2, perPage: 1, total: 2, pageCount: 2))
        let page = try await client.workspaces.hiddenDocuments(page: 2, perPage: 1)
        XCTAssertEqual(page.meta?.total, 2)
        XCTAssertEqual(page.data.first?.erasesOn, "2099-02-01")
        try mock.assertWorkspaceRequest(
            .get, base + "/hidden", query: [.init(name: "page", value: "2"), .init(name: "per-page", value: "1")])
        mock.stubEnvelope(["deletes_on": NSNull(), "kept": true])
        _ = try await client.workspaces.restoreHiddenDocument(documentId: "x", accountId: "b")
        try mock.assertWorkspaceRequest(.put, "/accounts/b/document-retention/hidden/x/restore")
        mock.stubEnvelope(["is_valid": true, "erased_at": "2099-02-01T00:00:00Z"])
        let result = try await client.documents.verifyDetails(signatureHash: "hash")
        XCTAssertEqual(result.erasedAt, "2099-02-01T00:00:00Z")
    }

    func testInvalidRetentionInputsStayLocal() async {
        let c = AssinafyClient(http: mock, defaultAccountId: "a")
        await assertThrowsValidationError { _ = try await c.workspaces.updateDocumentRetention(period: "P1Y") }
        await assertThrowsValidationError { _ = try await c.workspaces.hiddenDocuments(perPage: 101) }
        await assertThrowsValidationError { _ = try await c.workspaces.restoreHiddenDocument(documentId: " ") }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testExplicitMemberMFARequirement() async throws {
        mock.stubEnvelope(["id": "a", "name": "Example", "created_at": "2099-01-01", "require_mfa": false])
        let update = UpdateWorkspacePayload()
        update.requireMFA = false
        let workspace = try await resource.update(workspaceId: "a", payload: update)
        XCTAssertEqual(workspace.requireMFA, false)
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/a")
        XCTAssertEqual(
            try JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? [String: Bool],
            ["require_mfa": false])
        update.requireMFA = 2
        await assertThrowsValidationError { _ = try await self.resource.update(workspaceId: "a", payload: update) }
        XCTAssertEqual(mock.allRequests.count, 1)
    }

    func testIdentityBeforeSetupAndPartialUpdates() async throws {
        mock.stubEnvelope(["name": NSNull(), "address": ["house_number": NSNull()]])
        let initial = try await resource.identity()
        XCTAssertNil(initial.name)
        XCTAssertNil(initial.address?.houseNumber)
        XCTAssertEqual(mock.lastRequest?.method, .get)
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/customer")
        let payload = UpdateAccountIdentityPayload()
        payload.taxpayerId = "AB000000000000"
        payload.address = AccountIdentityAddress()
        payload.address?.postalCode = "00000000"
        let fields: [String: Any] = ["taxpayer_id": "AB000000000000", "address": ["postal_code": "00000000"]]
        mock.stubEnvelope(fields)
        let saved = try await resource.updateIdentity(payload: payload, accountId: "other")
        XCTAssertEqual(saved.taxpayerId, payload.taxpayerId)
        XCTAssertEqual(saved.address?.postalCode, "00000000")
        XCTAssertEqual(mock.lastRequest?.method, .put)
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/other/customer")
        XCTAssertEqual(mock.lastRequest?.credential, .workspace)
        XCTAssertEqual(
            try JSONSerialization.jsonObject(with: XCTUnwrap(mock.lastRequest?.body)) as? NSDictionary,
            fields as NSDictionary)
    }

    private func workspaceDict(id: String = "ws1", name: String = "Test Workspace") -> [String: Any] {
        [
            "resource": "account",
            "id": id,
            "name": name,
            "primary_color": "aabbcc",
            "secondary_color": "112233",
            "notification_sender_type": "Account",
            "created_at": "2024-01-01",
            "is_delete_allowed": true,
            "roles": ["owner"],
            "limits": ["webhook_endpoints": 3],
        ]
    }

    func testCreatePostsToAccountsEndpoint() async throws {
        mock.stubEnvelope(workspaceDict())
        _ = try await resource.create(CreateWorkspacePayload(name: "Test Workspace"))
        XCTAssertEqual(mock.lastRequest?.path, "/accounts")
        XCTAssertEqual(mock.lastRequest?.method, .post)
    }

    func testCreateEncodesPayloadFields() async throws {
        mock.stubEnvelope(workspaceDict())
        _ = try await resource.create(
            CreateWorkspacePayload(name: "Acme Corp", notificationSenderType: NotificationSenderType.account)
        )
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No request body")
            return
        }
        XCTAssertEqual(json["name"] as? String, "Acme Corp")
        XCTAssertEqual(json["notification_sender_type"] as? String, "Account")
    }

    func testSandboxCreateSendsNotificationSenderType() async throws {
        let sandboxResource = WorkspaceResource(
            http: mock,
            defaultAccountId: "test-account",
            usesSandboxCompatibility: true
        )
        mock.stubEnvelope(workspaceDict())

        _ = try await sandboxResource.create(
            CreateWorkspacePayload(
                name: "Acme Corp",
                notificationSenderType: NotificationSenderType.account
            )
        )

        let body = try XCTUnwrap(mock.lastRequest?.body)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["name"] as? String, "Acme Corp")
        XCTAssertEqual(json["notification_sender_type"] as? String, "Account")
    }

    func testDeleteSendsForceBody() async throws {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 204))
        try await resource.delete(workspaceId: "ws1", force: true)
        guard let body = mock.lastRequest?.body,
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            XCTFail("No request body")
            return
        }
        XCTAssertEqual(json["force"] as? Bool, true)
    }

    func testThemeUsesCorrectPath() async throws {
        mock.stubEnvelope(["account_name": "MT", "primary_color": "2072b9", "secondary_color": "ffffff"])
        let theme = try await resource.theme()
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/test-account/theme")
        XCTAssertEqual(theme.primaryColor, "2072b9")
    }

    func testListUsesAccountsEndpoint() async throws {
        mock.stubEnvelopeList([])
        _ = try await resource.list(
            params: ListParams(
                page: 999,
                perPage: 1,
                search: "ignored",
                sort: "-created_at"
            ))
        XCTAssertEqual(mock.lastRequest?.path, "/accounts")
        XCTAssertEqual(mock.lastRequest?.method, .get)
        XCTAssertNil(mock.lastRequest?.queryItems)
    }

    func testListDecodesCompleteAccountFields() async throws {
        mock.stubEnvelopeList([workspaceDict()])
        let result = try await resource.list()
        let workspace = try XCTUnwrap(result.data.first)
        XCTAssertEqual(workspace.resource, "account")
        XCTAssertEqual(workspace.primaryColor, "aabbcc")
        XCTAssertEqual(workspace.secondaryColor, "112233")
        XCTAssertEqual(workspace.notificationSenderType, "Account")
        XCTAssertEqual(workspace.roles, ["owner"])
        XCTAssertTrue(workspace.isDeleteAllowed)
        XCTAssertEqual(workspace.limits?.webhookEndpoints?.intValue, 3)
    }

    func testListReturnsPaginationMeta() async throws {
        let headers = MockHTTPClient.paginationHeaders(currentPage: 1, perPage: 10, total: 5, pageCount: 1)
        mock.stubEnvelopeList([], headers: headers)
        let result = try await resource.list()
        XCTAssertEqual(result.meta?.currentPage, 1)
        XCTAssertEqual(result.meta?.total, 5)
    }

    func testGetUsesCorrectPath() async throws {
        mock.stubEnvelope(workspaceDict())
        let workspace = try await resource.get(workspaceId: "ws1")
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/ws1")
        XCTAssertEqual(mock.lastRequest?.method, .get)
        XCTAssertEqual(workspace.resource, "account")
        XCTAssertEqual(workspace.primaryColor, "aabbcc")
        XCTAssertEqual(workspace.secondaryColor, "112233")
        XCTAssertEqual(workspace.notificationSenderType, "Account")
        XCTAssertEqual(workspace.roles, ["owner"])
        XCTAssertTrue(workspace.isDeleteAllowed)
    }

    func testGetThrowsForEmptyWorkspaceID() async {
        await assertThrowsValidationError {
            _ = try await self.resource.get(workspaceId: "")
        }
    }

    func testAccountLimitsPreserveAbsentAndExplicitZeroValues() async throws {
        var account = workspaceDict()
        account.removeValue(forKey: "limits")
        mock.stubEnvelopeList([account])
        let list = try await resource.list()
        XCTAssertNil(list.data.first?.limits)

        account["limits"] = ["webhook_endpoints": 0]
        mock.stubEnvelope(account)
        let detail = try await resource.get(workspaceId: "ws1")
        XCTAssertEqual(detail.limits?.webhookEndpoints?.intValue, 0)
        let absent = try JSONDecoder.assinafy.decode(WorkspaceLimits.self, from: Data("{}".utf8))
        XCTAssertNil(absent.webhookEndpoints)
    }

    func testUpdateUsesCorrectPath() async throws {
        mock.stubEnvelope(workspaceDict(name: "New Name"))
        _ = try await resource.update(workspaceId: "ws1", payload: UpdateWorkspacePayload(name: "New Name"))
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/ws1")
        XCTAssertEqual(mock.lastRequest?.method, .put)
    }

    func testUpdateThrowsForEmptyWorkspaceID() async {
        await assertThrowsValidationError {
            _ = try await self.resource.update(workspaceId: "", payload: UpdateWorkspacePayload())
        }
    }

    func testDeleteUsesCorrectPath() async throws {
        mock.stub(response: APIResponse(data: Data(), headers: [:], statusCode: 204))
        try await resource.delete(workspaceId: "ws1")
        XCTAssertEqual(mock.lastRequest?.path, "/accounts/ws1")
        XCTAssertEqual(mock.lastRequest?.method, .delete)
    }

    func testDeleteThrowsForEmptyWorkspaceID() async {
        await assertThrowsValidationError {
            try await self.resource.delete(workspaceId: "")
        }
    }
}
