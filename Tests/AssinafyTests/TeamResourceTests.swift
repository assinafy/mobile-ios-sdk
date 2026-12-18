import XCTest

@testable import Assinafy

final class TeamResourceTests: XCTestCase {
    private let mock = MockHTTPClient()
    private let team: [String: Any] = ["id": "t", "name": "Legal", "visibility": "sender", "member_ids": ["u"]]
    private let reach: [String: Any] = [
        "api_key": false, "oauth_grants": [["id": "g", "client": NSNull(), "workspace_wide": true]],
    ]

    func testTeamLifecycleAndDeletionDestinations() async throws {
        let teams = AssinafyClient(http: mock, defaultAccountId: "a").teams
        mock.stubEnvelopeList([team])
        let listed = try await teams.list(accountId: "other")
        XCTAssertEqual(listed.first?.memberIds, ["u"])
        try mock.assertWorkspaceRequest(.get, "/accounts/other/teams")
        mock.stubEnvelope(team)
        let created = try await teams.create(name: "Legal", visibility: "sender")
        XCTAssertEqual(created.visibility, "sender")
        try mock.assertWorkspaceRequest(.post, "/accounts/a/teams", ["name": "Legal", "visibility": "sender"])
        mock.stubEnvelope(team)
        _ = try await teams.update(teamId: created.id, name: "Legal")
        try mock.assertWorkspaceRequest(.put, "/accounts/a/teams/t", ["name": "Legal"])
        mock.stubEnvelope(["documents": 2, "envelopes": 1, "templates": 3])
        let moved = try await teams.moveContents(teamId: "t", destinationTeamId: nil)
        XCTAssertEqual(moved.documents, 2)
        XCTAssertEqual(moved.envelopes, 1)
        XCTAssertEqual(moved.templates, 3)
        try mock.assertWorkspaceRequest(.put, "/accounts/a/teams/t/move", ["team_id": NSNull()])
        for destination in [nil, "", "next"] as [String?] {
            mock.stubEnvelope(["deleted": true])
            try await teams.delete(teamId: "t", destinationTeamId: destination)
            try mock.assertWorkspaceRequest(
                .delete, "/accounts/a/teams/t", query: destination.map { [URLQueryItem(name: "team_id", value: $0)] })
        }
    }

    func testMembershipAndExplicitAccessFlags() async throws {
        let teams = TeamResource(http: mock, defaultAccountId: "a")
        var member = reach
        member["user_id"] = "u"
        mock.stubEnvelope(["team": team, "credentials": [member]])
        let added = try await teams.addMembers(teamId: "t", userIds: ["u"])
        XCTAssertEqual(added.credentials.first?.userId, "u")
        try mock.assertWorkspaceRequest(.post, "/accounts/a/teams/t/members", ["user_ids": ["u"]])
        mock.stubEnvelope(reach)
        let flags = try await teams.credentialReach(userId: "u")
        XCTAssertEqual(flags.oauthGrants.first?.workspaceWide, true)
        XCTAssertNil(flags.userId)
        try mock.assertWorkspaceRequest(.get, "/accounts/a/members/u/credentials")
        mock.stubEnvelope(reach)
        _ = try await teams.updateCredentialReach(userId: "u", apiKey: false, oauthGrants: ["g": true])
        try mock.assertWorkspaceRequest(
            .put, "/accounts/a/members/u/credentials", ["api_key": false, "oauth_grants": ["g": true]])
        mock.stubEnvelope(team)
        _ = try await teams.removeMember(teamId: "t", userId: "u")
        try mock.assertWorkspaceRequest(.delete, "/accounts/a/teams/t/members/u")
    }

    func testDocumentAndEnvelopeFiling() async throws {
        let client = AssinafyClient(http: mock, defaultAccountId: "a")
        let data: [String: Any] = [
            "id": "d", "name": "Document", "status": "metadata_ready", "team_id": "t",
            "artifacts": ["original": "https://example.invalid/original"], "created_at": "2099-01-01",
            "updated_at": "2099-01-01",
        ]
        let upload = DocumentUploadOptions()
        upload.teamId = "t"
        mock.stubEnvelope(data)
        let uploaded = try await client.documents.upload(Data("%PDF-test".utf8), options: upload)
        XCTAssertEqual(uploaded.teamId, "t")
        let multipart = String(decoding: try XCTUnwrap(mock.lastRequest?.body), as: UTF8.self)
        XCTAssertTrue(multipart.contains("name=\"team_id\"\r\n\r\nt\r\n"))
        mock.stubEnvelope(data)
        let options = CreateDocumentFromTemplateOptions()
        options.teamId = "t"
        _ = try await client.documents.createFromTemplate(
            templateId: "tpl",
            signers: [
                TemplateSigner(roleId: "r", id: "s")
            ], options: options)
        try mock.assertWorkspaceRequest(
            .post, "/accounts/a/templates/tpl/documents", ["team_id": "t", "signers": [["role_id": "r", "id": "s"]]])
        mock.stubEnvelope(data)
        let document = try await client.documents.moveToTeam(documentId: "d", teamId: "t")
        XCTAssertEqual(document.teamId, "t")
        try mock.assertWorkspaceRequest(.put, "/documents/d/team", ["team_id": "t"])
        mock.stubEnvelope([
            "id": "e", "name": "Group", "documents": [], "signing_urls": [], "created_at": "2099-01-01",
            "team_id": NSNull(),
        ])
        let group = try await client.envelopes.moveToTeam(envelopeId: "e", teamId: nil)
        XCTAssertNil(group.teamId)
        try mock.assertWorkspaceRequest(.put, "/accounts/a/envelopes/e/team", ["team_id": NSNull()])
    }

    func testInvalidDestinationCannotShareContent() async {
        let client = AssinafyClient(http: mock, defaultAccountId: "a")
        await assertThrowsValidationError { try await client.teams.delete(teamId: "t", destinationTeamId: " ") }
        await assertThrowsValidationError { _ = try await client.documents.moveToTeam(documentId: "d", teamId: "") }
        await assertThrowsValidationError { _ = try await client.teams.create(name: "Legal", visibility: "unknown") }
        await assertThrowsValidationError { _ = try await client.teams.update(teamId: "t") }
        await assertThrowsValidationError { _ = try await client.teams.addMembers(teamId: "t", userIds: []) }
        await assertThrowsValidationError { _ = try await client.teams.updateCredentialReach(userId: "u") }
        await assertThrowsValidationError { _ = try await client.teams.updateCredentialReach(userId: "u", apiKey: 2) }
        await assertThrowsValidationError {
            _ = try await client.teams.updateCredentialReach(userId: "u", oauthGrants: ["": true])
        }
        XCTAssertTrue(mock.allRequests.isEmpty)
    }

    func testMainQueueCompletion() async {
        let done = expectation(description: "teams")
        mock.stubEnvelopeList([team])
        TeamResource(http: mock, defaultAccountId: "a").list(accountId: nil) { teams, error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertNil(error)
            XCTAssertEqual(teams?.first?.id, "t")
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 2)
    }

    func testTemplateTeamFiling() async throws {
        let c = AssinafyClient(http: mock, defaultAccountId: "a")
        let row: [String: Any] = [
            "id": "t", "name": "form", "status": "Ready", "created_at": "2099-01-01", "team_id": "g",
        ]
        mock.stubEnvelope(row)
        let moved = try await c.templates.moveToTeam(templateId: "t", teamId: "g")
        try mock.assertWorkspaceRequest(.put, "/accounts/a/templates/t/team", ["team_id": "g"])
        XCTAssertEqual(moved.teamId, "g")
        mock.stubEnvelopeList([row])
        let list = try await c.templates.list()
        XCTAssertEqual(list.data.first?.teamId, "g")
        await assertThrowsValidationError { _ = try await c.templates.moveToTeam(templateId: "t", teamId: " ") }
    }
}
