import XCTest

@testable import Assinafy

final class PayloadDocumentationTests: XCTestCase {
    func testResponseExamplesDecodeWithSDKModels() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("docs/PAYLOADS.md"), encoding: .utf8)
        let pattern = try NSRegularExpression(
            pattern: "### ([A-Za-z][A-Za-z0-9-]*)\\n(?:(?!\\n### )[\\s\\S])*?```json\\n([\\s\\S]*?)\\n```")
        let examples = Dictionary(
            uniqueKeysWithValues: pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)).map {
                (
                    String(source[Range($0.range(at: 1), in: source)!]),
                    Data(source[Range($0.range(at: 2), in: source)!].utf8)
                )
            })
        func decode<T: Decodable>(_ name: String, as type: T.Type) throws {
            let data = try XCTUnwrap(examples[name], "Missing \(name) payload")
            XCTAssertNoThrow(try JSONDecoder.assinafy.decode(type, from: data), "\(name) payload")
        }
        func refusal(_ name: String) throws -> APIError {
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(examples[name])) as? [String: Any])
            return APIError.from(statusCode: try XCTUnwrap(body["status"] as? Int), responseData: body)
        }
        XCTAssertEqual(try refusal("ErrorEnvelope").fieldErrors.first?.field, "full_name")
        XCTAssertEqual(try refusal("ContractInputError").fieldErrors.map(\.code), ["TooSmall", "Invalid"])
        XCTAssertEqual(try refusal("SignatureMissing").code, "SignatureMissing")
        XCTAssertEqual(try refusal("FreePlanEmailLimit").code, "FreePlanEmailLimit")
        try decode("DocumentRetentionSetting", as: DocumentRetentionSetting.self)
        try decode("DocumentRetention", as: DocumentRetention.self)
        try decode("HiddenDocument", as: HiddenDocument.self)
        let dual = try CreateAssignmentPayload(jsonData: XCTUnwrap(examples["DualCapacityAssignment"]))
        XCTAssertEqual(try buildAssignmentBody(dual).signers?.count, 2)
        XCTAssertEqual(try buildAssignmentEstimateBody(dual).signers?.compactMap(\.id), ["signer_001", "signer_001"])
        try decode("Team", as: Team.self)
        try decode("TeamMembership", as: TeamMembership.self)
        try decode("TeamCredentialReach", as: TeamCredentialReach.self)
        try decode("TeamMoveResult", as: TeamMoveResult.self)
        try decode("AccountIdentity", as: AccountIdentity.self)
        let signer = try JSONDecoder.assinafy.decode(Signer.self, from: XCTUnwrap(examples["Signer"]))
        let signerSelf = try JSONDecoder.assinafy.decode(SignerSelfInfo.self, from: XCTUnwrap(examples["SignerSelf"]))
        XCTAssertEqual(signer.language, "en")
        XCTAssertEqual(signerSelf.language, signer.language)
        let scheduledSend = try JSONDecoder.assinafy.decode(
            ScheduledSend.self, from: XCTUnwrap(examples["ScheduledSend"]))
        XCTAssertNil(scheduledSend.nextAttemptAt)
        try decode("SignerCapacity", as: SignerCapacity.self)
        try decode("DocumentNotificationHistory", as: DocumentNotificationHistory.self)
        let testDelivery = try JSONDecoder.assinafy.decode(
            WebhookDispatch.self, from: XCTUnwrap(examples["WebhookTestDelivery"]))
        XCTAssertEqual(testDelivery.durationMilliseconds?.intValue, 120)
        XCTAssertEqual(testDelivery.kind, "manual")
        let scheduledAssignment = try CreateAssignmentPayload(
            jsonData: XCTUnwrap(examples["ScheduledAssignmentRequest"]))
        XCTAssertEqual(scheduledAssignment.signerCapacities["signer_example_001"], "Witness")
        let scheduledEnvelope = try CreateEnvelopePayload(jsonData: XCTUnwrap(examples["ScheduledEnvelopeRequest"]))
        let sendAt = try XCTUnwrap(ISO8601DateFormatter().date(from: "2099-01-02T12:00:00Z"))
        try decode("SigningWorkflow", as: SigningWorkflow.self)
        try decode("ApproverWorkflow", as: SigningWorkflow.self)
        let preview = try JSONDecoder.assinafy.decode(
            SignerReplacementPreview.self, from: XCTUnwrap(examples["SignerReplacementPreview"]))
        let replacement = ReplaceSignerPayload(
            documentIds: preview.documentIds, signerId: "signer_002", reason: "New representative",
            maxTotalCredits: preview.credits)
        let handoff = SignerHandoffPayload(
            documentIds: preview.documentIds, fullName: "Example Representative", reason: "New representative",
            email: "representative@example.invalid")
        let creation = try CreateAssignmentPayload(jsonData: XCTUnwrap(examples["request-4"]))
        let estimate = try CreateAssignmentPayload(jsonData: XCTUnwrap(examples["request-5"]))
        let requestBodies = [
            ("request-4", try JSONEncoder.assinafy.encode(buildAssignmentBody(creation))),
            ("request-5", try JSONEncoder.assinafy.encode(buildAssignmentEstimateBody(estimate))),
            ("ReplaceSignerPayload", try JSONEncoder.assinafy.encode(replacement)),
            ("SignerHandoffPayload", try JSONEncoder.assinafy.encode(handoff)),
            ("ApprovalRequest", try JSONEncoder.assinafy.encode(["scrolled_to_end": true])),
            (
                "ScheduledAssignmentRequest",
                try JSONEncoder.assinafy.encode(
                    ScheduledSendBody(payload: buildAssignmentBody(scheduledAssignment), sendAt: sendAt))
            ),
            (
                "ScheduledEnvelopeRequest",
                try JSONEncoder.assinafy.encode(ScheduledSendBody(payload: scheduledEnvelope, sendAt: sendAt))
            ),
        ]
        for (name, body) in requestBodies {
            let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? NSDictionary)
            let documented = try XCTUnwrap(
                JSONSerialization.jsonObject(with: XCTUnwrap(examples[name])) as? NSDictionary)
            XCTAssertEqual(encoded, documented, "\(name) must match the complete request body")
        }
        try decode("DocumentEnvelope", as: DocumentEnvelope.self)
        try decode("EnvelopeCancellation", as: EnvelopeCancellation.self)
        try decode("EnvelopeReminder", as: ResendNotificationResponse.self)
        try decode("EnvelopeActivity", as: DocumentActivity.self)
        try decode("NotificationPolicy", as: NotificationPolicy.self)
        try decode("PushPreferences", as: [String: Bool].self)
        let usage = try JSONDecoder.assinafy.decode(WorkspaceUsage.self, from: XCTUnwrap(examples["WorkspaceUsage"]))
        XCTAssertEqual(usage.type, "plan")
        XCTAssertEqual(usage.features.first?.code, "WhatsappNotification")
        try decode("EmbedOrigin", as: EmbedOrigin.self)
        try decode("EmbedSession", as: EmbedSession.self)
        try decode("CertifiedCopy", as: CertifiedCopy.self)
        try decode("ClosedSigningDocument", as: DocumentDetails.self)
        let envelopePayload = try CreateEnvelopePayload(jsonData: XCTUnwrap(examples["CreateEnvelopePayload"]))
        XCTAssertEqual(envelopePayload.allowHandoff, false)
        XCTAssertNoThrow(try JSONEncoder.assinafy.encode(envelopePayload))
        XCTAssertEqual(envelopePayload.documents[1].entries?.first?.pageId, "page_example_001")
        let addedDocument = try EnvelopeDocumentPayload(jsonData: XCTUnwrap(examples["EnvelopeDocumentPayload"]))
        XCTAssertNoThrow(try JSONEncoder.assinafy.encode(addedDocument))
        let embeddedAssignment = try CreateAssignmentPayload(jsonData: XCTUnwrap(examples["EmbeddedAssignmentPayload"]))
        XCTAssertEqual(try buildAssignmentBody(embeddedAssignment).signers?.first?.embedded, true)
        for name in ["DocumentContract", "DocumentContractRenewed", "DocumentContractTerminated"] {
            try decode(name, as: DocumentContract.self)
        }
        for name in ["DocumentContractAmendment", "DocumentContractAmendmentApplied"] {
            try decode(name, as: DocumentContractAmendment.self)
        }
        let contract = try JSONDecoder.assinafy.decode(
            ContractDetails.self, from: XCTUnwrap(examples["DocumentContract"]))
        XCTAssertEqual(contract.contract?.value, NSDecimalNumber(string: "1300"))
        XCTAssertNotNil(contract.contract?.document)
        XCTAssertEqual(contract.contract?.amendments.count, 1)
        XCTAssertNil(contract.amendment)
        let amendment = try JSONDecoder.assinafy.decode(
            ContractDetails.self, from: XCTUnwrap(examples["DocumentContractAmendment"]))
        XCTAssertEqual(amendment.amendment?.relationType, "amendment")
        XCTAssertNotNil(amendment.amendment?.termsJSON)
        XCTAssertNil(amendment.contract)
        try decode("IdentityVerificationState", as: IdentityVerificationState.self)
        try decode("IdentityVerificationSession", as: IdentityVerificationSession.self)
        try decode("SignerIdentityReview", as: SignerIdentityReview.self)
        try decode("CreatedWebhookEndpoint", as: WebhookEndpoint.self)
        let review = try JSONDecoder.assinafy.decode(
            SignerIdentityReview.self, from: XCTUnwrap(examples["SignerIdentityReview"]))
        XCTAssertEqual(review.expected?.cpf, "00000000000")
        XCTAssertEqual(review.document?.type, "CNH")
        XCTAssertEqual(review.matches?.cpf?.boolValue, true)
        XCTAssertEqual(review.matches?.name?.doubleValue, 0.52)
        XCTAssertNil(review.matches?.birthDate)
        XCTAssertEqual(review.reasonCodes.first?.reasonDescription, "Name requires review")
        XCTAssertEqual(review.checks.first?.reasons, ["NAME_MISMATCH"])
        XCTAssertEqual(review.checks.first?.score?.doubleValue, 0.52)
        XCTAssertEqual(review.images, ["document_front", "document_back", "face"])
        let endpoint = try JSONDecoder.assinafy.decode(
            WebhookEndpoint.self, from: XCTUnwrap(examples["CreatedWebhookEndpoint"]))
        XCTAssertNotNil(endpoint.secret)
        XCTAssertFalse(endpoint.isHeld)
        XCTAssertNil(endpoint.heldSince)
        try decode("response-9", as: OAuthTokenResponse.self)
        try decode("response-10", as: OAuthUserInfo.self)
        try decode("response-18", as: OAuthProtectedResourceMetadata.self)
        try decode("OAuthAuthorizationServerMetadata", as: OAuthAuthorizationServerMetadata.self)
        let user = try JSONDecoder.assinafy.decode(User.self, from: XCTUnwrap(examples["AuthUser"]))
        XCTAssertEqual(user.language, "en")
        try decode("AuthAccount", as: Account.self)
        let profile = try JSONDecoder.assinafy.decode(SelfResponse.self, from: XCTUnwrap(examples["UserWithAccounts"]))
        XCTAssertEqual(profile.accounts.first?.secondaryColor, "2064ab")
        XCTAssertEqual(profile.accounts.first?.notificationSenderType, "User")
        try decode("AuthSession", as: LoginResponse.self)
        try decode("DocumentPage", as: DocumentPage.self)
        try decode("DisplaySettings", as: DisplaySettings.self)
        try decode("DocumentStatus", as: DocumentStatusInfo.self)
        try decode("Document", as: DocumentDetails.self)
        try decode("Document", as: DocumentListItem.self)
        try decode("Document", as: DocumentUploadResponse.self)
        try decode("Document", as: PublicDocumentInfo.self)
        let document = try JSONDecoder.assinafy.decode(DocumentDetails.self, from: XCTUnwrap(examples["Document"]))
        XCTAssertEqual(document.verificationCode, "verification_example_001")
        XCTAssertEqual(document.verificationURL, "https://app.example.invalid/verify/verification_example_001")
        XCTAssertEqual(document.hasContract?.boolValue, false)
        XCTAssertEqual(document.currentSigner?.id, "id_example_001")
        XCTAssertEqual(document.assignment?.documentId, "id_example_001")
        XCTAssertEqual(document.teamId, "team_example_001")
        XCTAssertEqual(document.envelopeId, "envelope_example_001")
        try decode("Account", as: WorkspaceResponse.self)
        let account = try JSONDecoder.assinafy.decode(WorkspaceResponse.self, from: XCTUnwrap(examples["Account"]))
        XCTAssertEqual(account.limits?.webhookEndpoints?.intValue, 3)
        XCTAssertEqual(account.signingFeatures?["Embed"], true)
        try decode("AccountTheme", as: AccountTheme.self)
        try decode("Field", as: FieldDefinition.self)
        try decode("Tag", as: Tag.self)
        let signingURL = try JSONDecoder.assinafy.decode(
            AssignmentSigningURL.self, from: XCTUnwrap(examples["SigningUrl"]))
        XCTAssertFalse(signingURL.embedded)
        try decode("AssignmentSigner", as: Signer.self)
        try decode("AssignmentItem", as: AssignmentItem.self)
        try decode("AssignmentSummary", as: AssignmentSummary.self)
        try decode("Assignment", as: Assignment.self)
        let assignment = try JSONDecoder.assinafy.decode(Assignment.self, from: XCTUnwrap(examples["Assignment"]))
        XCTAssertEqual(assignment.documentId, "document_example_001")
        XCTAssertEqual(assignment.createdAt, "2099-01-01T12:00:00Z")
        try decode("CostEstimate", as: CostEstimate.self)
        let reminder = try JSONDecoder.assinafy.decode(
            CostEstimate.self, from: XCTUnwrap(examples["ResendCostEstimate"]))
        XCTAssertEqual(reminder.totalCredits, 0.45)
        XCTAssertTrue(reminder.hasSufficientResources)
        XCTAssertTrue(reminder.hasSufficientBalance)
        XCTAssertTrue(reminder.raw["credit_balance"] is NSNull)
        XCTAssertEqual(reminder.breakdown.first?.cost, 0.45)
        try decode("TemplateFieldPlacement", as: TemplateFieldPlacement.self)
        try decode("TemplatePage", as: TemplatePage.self)
        try decode("TemplateRole", as: TemplateRole.self)
        try decode("Template", as: TemplateDetails.self)
        try decode("WebhookSubscription", as: WebhookSubscription.self)
        try decode("WebhookDispatch", as: WebhookDispatch.self)
        let dispatch = try JSONDecoder.assinafy.decode(
            WebhookDispatch.self, from: XCTUnwrap(examples["WebhookDispatch"]))
        XCTAssertEqual(dispatch.webhookId, "delivery_example_001")
        XCTAssertEqual(dispatch.attempt?.intValue, 2)
        XCTAssertEqual(dispatch.kind, "scheduled")
        XCTAssertFalse(dispatch.willRetry)
        XCTAssertEqual(dispatch.httpStatusCode?.intValue, 200)
        try decode("WebhookEventType", as: WebhookEventTypeInfo.self)
        try decode("FieldType", as: FieldTypeInfo.self)
        try decode("FieldValidationResult", as: FieldValidationResult.self)
        let verification = try JSONDecoder.assinafy.decode(
            DocumentVerification.self, from: XCTUnwrap(examples["DocumentVerification"]))
        XCTAssertEqual(verification.certificatedAt, "2099-01-01T12:00:01Z")
        try decode("SendToken", as: SendTokenResponse.self)
        try decode("DocumentActivity", as: DocumentActivity.self)
        try decode("WhatsappNotification", as: WhatsappNotification.self)
        let notification = try JSONDecoder.assinafy.decode(
            WhatsappNotification.self, from: XCTUnwrap(examples["WhatsappNotification"]))
        XCTAssertEqual(notification.sentAtString, "2099-01-01T12:00:00Z")
        XCTAssertGreaterThan(notification.sentAt, 0)
        try decode("DocumentStatsRow", as: DocumentStatsRow.self)
        let preferences = try JSONDecoder.assinafy.decode(
            NotificationPreferences.self, from: XCTUnwrap(examples["NotificationPreferences"]))
        XCTAssertFalse(preferences.signerEmailFailed)
        XCTAssertTrue(preferences.contractRenewalNotice)
        XCTAssertTrue(preferences.contractExpiring)
        XCTAssertTrue(preferences.contractExpired)
        XCTAssertTrue(preferences.contractRenewed)
        try decode("WebhookEndpoint", as: WebhookEndpoint.self)
        try decode("WebhookSigningSecret", as: WebhookSigningSecret.self)
        try decode("WebhookSigningSecretRotation", as: WebhookSigningSecretRotation.self)
        try decode("MFAStatus", as: MFAStatus.self)
        try decode("TOTPEnrollment", as: TOTPEnrollment.self)
        try decode("RecoveryCodes", as: MFARecoveryCodes.self)
        XCTAssertThrowsError(
            try JSONDecoder.assinafy.decode(LoginResponse.self, from: XCTUnwrap(examples["MFAChallenge"]))
        ) {
            XCTAssertEqual(($0 as? MFARequiredError)?.mfaToken, "mfa_token_example_001")
            XCTAssertEqual(($0 as? MFARequiredError)?.methods, ["Totp"])
            XCTAssertEqual(($0 as NSError).userInfo["methods"] as? [String], ["Totp"])
        }
    }
}
