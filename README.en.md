# Assinafy SDK for iOS

A dependency-free Swift 6.3+ SDK (language mode 6) for the Assinafy v1 API. It supports iOS 16+ and macOS 12+, with `async/await` APIs and Objective-C adapters that return on the main queue.

[Português](README.md) · [Complete reference](docs/API_REFERENCE.md) · [JSON payloads](docs/PAYLOADS.md) · [Assinafy API](https://api.assinafy.com.br/v1/docs)

## Installation

Add this repository as a Swift Package in Xcode, or declare:

```swift
.package(url: "https://github.com/assinafy/mobile-ios-sdk.git", from: "1.24.0")
```

The product is `Assinafy`. Import it with `import Assinafy`.

## Authentication

Use one credential per client. Never distribute an API key in a third-party application.

```swift
let workspaceClient = AssinafyClient(
    apiKey: apiKey,
    defaultAccountId: accountId
)

let userClient = AssinafyClient(
    token: accessToken,
    defaultAccountId: selectedAccountId
)
```

The transport requires HTTPS/TLS 1.2+, refuses token and revocation redirects, and never retries a request automatically. Responses are received in chunks and limited to 50 MiB; set `AssinafyClientConfiguration.maximumResponseSize` when an expected ZIP needs a higher ceiling.

## OAuth 2.1 with PKCE

Marketplace apps are public clients: exact HTTPS callback, PKCE S256, and no `client_secret`. OAuth is available only in production.

```swift
let publicClient = AssinafyClient(configuration: AssinafyClientConfiguration())
let resource = try await publicClient.oauth.protectedResourceMetadata()
guard let issuer = resource.authorizationServers.first else { throw URLError(.badServerResponse) }
let server = try await publicClient.oauth.authorizationServerMetadata(issuer: issuer)
let request = OAuthAuthorizationRequest(
    clientId: clientId,
    redirectURI: "https://app.example.invalid/oauth/callback",
    scopes: [.documentsRead, .documentsWrite, .accountRead, .openID, .offlineAccess],
    resource: resource.resource
)
guard let authorizationURL = request.authorizationURL(endpoint: server.authorizationEndpoint) else { throw URLError(.badURL) }
```

Open `authorizationURL` with `ASWebAuthenticationSession` and retain `request` with its PKCE verifier, state and nonce. Discovery checks the issuer. Before exchanging the code, validate `state`, `iss` and the exact callback URL, including any fixed query parameters.

```swift
guard let callback = OAuthCallback(callbackURL: callbackURL) else { throw URLError(.badServerResponse) }
let code = try callback.validate(against: request, issuer: server.issuer)
let token = try await publicClient.oauth.exchangeAuthorizationCode(
    .authorizationCode(
        code: code,
        redirectURI: request.redirectURI,
        codeVerifier: request.pkce.codeVerifier,
        clientId: clientId,
        resource: resource.resource
    )
)
```

If you use the `id_token`, validate its signature, `iss`, `aud`, `exp`, and the `nonce` from `request`. Alternatively, read identity with `oauth.userInfo()`. The advertised introspection endpoint requires confidential credentials and is not a mobile-app operation.

After the exchange:

1. Save tokens in Keychain.
2. Call `userClient.workspaces.list()` and set the authorized workspace ID as `defaultAccountId`.
3. Refresh once at a time per connection. Every refresh rotates the refresh token; persist the new value before using the access token.
4. If the refresh outcome is uncertain, never reuse the token that was sent; reconnect the user.
5. On disconnect, revoke the latest refresh token once and delete local token storage.

OAuth tokens obey scopes and cannot access billing, account lifecycle, administration, or API keys.

## Teams and workspace identity

Use `teams.list()` with `OAuthScope.teamsRead` in `scopeStrings`. Owners manage teams and members with `OAuthScope.teamsWrite`. Credential visibility and workspace identity (`workspaces.identity` and `updateIdentity`) require a direct owner credential.

To restrict access from the start, set `teamId` on upload or template creation options. Everyone in the workspace can see unfiled documents. Use `moveToTeam` for documents, envelopes, and templates. New documents inherit the template’s team. To discard an upload without cancelling a signing request, call `documents.delete(documentId:unassignedOnly:)` with `true`. An existing assignment blocks deletion with HTTP 409. Pending schedules do not prevent deletion.

## Complete signing flow

PDF is the default. For Word or OpenDocument files, set `options.format` to `.doc`, `.docx` or `.odt` before upload. Wait for conversion before placing fields. The limit is 25 MB and 2,000 pages.

```swift
let options = AssinafyClient.UploadOptions(signers: [
    .init(name: "Example Person", email: "signer@example.invalid")
])
let result = try await workspaceClient.uploadAndRequestSignatures(
    documentData: pdfData,
    options: options
)
```

The helper creates a virtual email assignment. For full control, call `documents.upload`, `documents.waitUntilReady`, `signers.create`, `assignments.estimateCost`, and `assignments.create`. A failure after upload does not roll back resources already created. Idempotent signer creation may reuse an email match without updating it; update reused signers explicitly.

To require scrolling, set `requireScrollToEnd = true` on the assignment. Call `signers.getSigningDocument` with `expand: ["require_scroll_to_end"]`. Pass `scrolledToEnd: true` to `assignments.sign` or `signers.signMultipleDocuments` only after the signer reaches the end of every document.

On paid plans, set `approvers` on the assignment before estimating. After verification, read `signers.workflow`. Each approver calls `signers.approve` or `assignments.decline`. Signing begins only after all approvals. A rejection stops the document.

Set `allowHandoff` on an assignment or envelope to let an eligible signer transfer once. Review `workflow.handoff` before `signers.handoff`. Senders use `assignments.previewSignerReplacement` and `assignments.replaceSigner`. Keep the [preview order](docs/API_REFERENCE.md#approvals-and-signer-transfers) and confirm again after HTTP 409.

### Verification and notification methods

| Verification | Requirements | Experience |
| --- | --- | --- |
| `Email` | Exactly one Email notification | OTP checked by `signers.verifyEmail` before native signing |
| `Whatsapp` | Enabled feature, phone, and one Whatsapp notification | OTP through Whatsapp |
| `IdDocumentFaceMatchBasic` | Enabled feature, CPF, and Email or Whatsapp | Explicit consent, ID capture, and selfie; workspace review may be required |
| `DigitalCertificate` | Enabled feature, CPF/CNPJ, virtual assignment, and signer alone in the step | ICP-Brasil A1 or A3 certificate through the web page and Web PKI |

Omit the channel or pass `[]` to infer it. Both methods default to Email. Estimate with `assignments.estimateCost` before sending. Whatsapp, biometric, and certificate verification may consume credits. A1/A3 never uploads a private key to this SDK: open the signing URL in the browser.

In the biometric flow, the signer reads `signers.identityVerification` and calls `startIdentityVerification` only after consent and `canStart`. Preserve the URL fragment and treat the URL as a secret. `pending_identity_review` permits signing but holds certification. The workspace reads `assignments.identityReview`; evidence images and review decisions require a direct workspace credential.

With the signer code, call `signers.getSelf` to check the verification method and saved images. Verify the OTP with `signers.verifyEmail` when required, confirm the contact with `documents.confirmSignerData` and call `signers.acceptTerms` only after consent. These calls withhold the workspace credential.

Set `requireSignatureImage = true` on the assignment, envelope, template options or upload workflow to require an image for virtual signing. For `SignatureMissing` or `InitialsMissing`, collect the signer's chosen PNG or JPEG with `signers.uploadSignature` and ask them to confirm again. [Image requirements](docs/API_REFERENCE.md#signature-images) also apply to scheduled sends.
On paid plans, set `hideSigners = true` on the same types to keep signers from seeing each other. Add `hideSignerCount = true` to withhold how many there are. Certificate signers are not supported. See [signer privacy](docs/API_REFERENCE.md#signer-privacy).

Submit `assignments.sign` after confirmation. Signers can stop reminders with `signers.stopReminders`. Watch `signer_signed_document` and `document_ready`. After certification, call `documents.downloadArtifact(documentId: id, artifact: .certificated)` with the workspace client.

For ordered signing, assign every signer a step starting at 1 without gaps. Signers on the same step work in parallel. In `collect`, each listed signer needs a field; `AssignmentField.fieldName` and `fieldRequired` adjust a field for one document. Use `copyReceivers` for contacts who should receive a completed copy.

On eligible plans, set `reminder` to `.daily` or `.weekly` on an assignment or envelope for up to five email reminders. Before verification, the signer can choose `pt-BR` or `en` with `signers.setLanguage`. The choice carries over to future invitations in this workspace.

## Envelopes and embedded signing

Group 1–20 processed documents with `envelopes.estimateCost` and `envelopes.create`. Each document keeps its own assignment, status, and certification; each signer receives one group invitation. Envelopes have no ordered signing steps. `envelopes.update` changes the name, message, or order; `addDocument`, `removeDocument`, `cancel`, and `delete` manage the lifecycle. Removal cancels the document; deletion requires all documents closed and preserves them.

Set an `idempotencyKey` when creating uploads, assignments, envelopes, template documents, signers, fields, tags, teams or workspaces. Persist it with the payload before sending and reuse both after an uncertain result. `maxTotalCredits` caps spending on assignments, envelopes, added documents, and templates; exceeding the ceiling rejects the operation.

For an embedded signer, set their ID in `embeddedSignerIds` (or `TemplateSigner.embedded`), register the HTTPS origin with `workspaces.addEmbedOrigin`, and call `assignments.createEmbedSession`. Open its single-use URL in an iframe on that origin within five minutes; keep credentials on the backend. Do not treat `signing_urls` as access codes: email invitations request access, while Whatsapp/embedded entries may have `url: null`.

Use `getSigningDocument(..., expand: ["envelope"], documentId: ...)` to navigate the group and `signMultipleDocuments` to sign together. When `isSignerAccessClosed` is true, show only status and `certifiedCopy`; `resendCertifiedCopy` sends to the original contact. `downloadCertifiedCopy` takes the new link's token; expired links raise error 302. Signer-code downloads provide only `original`; certified copies use a download token.

Workspace policy can suppress personal alerts. Use `auth.getNotificationPreferences` and `auth.updateNotificationPreferences` with `signerEmailFailed` to control failed invitation email alerts. Use `auth.getPushPreferences` for push settings. Owners control `planLimitNear` and `planLimitReached` and can require MFA with `UpdateWorkspacePayload.requireMFA`. Check `workspaces.get(..., expand: ["signing_features"])` before offering a signing method. Usage requires a direct credential.

## Scheduling and delivery tracking

Use `assignments.schedule` or `envelopes.schedule` with `sendAt` between one hour and 90 days ahead. List, cancel, or send immediately through `assignments`; execution uses current prices and respects `maxTotalCredits`. After an uncertain response, list scheduled sends before creating another.

Set `signerCapacities` on assignments or envelopes and `TemplateSigner.signAs` on template roles. For two capacities on one assignment, set `secondSignerCapacities` for the same contact ID. In `collect`, set `signAs` on each of that contact’s fields. `documents.setWatchers` registers up to ten contacts to receive the outcome without signing. Read `documents.signerCapacities` and `documents.notificationHistory`; email opens do not prove human reading. `envelopes.estimateResendCost` prices a reminder before sending.

## Templates, contracts, and fields

- Map roles with `TemplateSigner`, estimate with `documents.estimateCostFromTemplate`, and send with `documents.createFromTemplate`.
- Set `choices` and `display` on `choice` fields. For a `checkbox`, use `SignAssignmentField` with `checked:`. Use `tags` to organize documents: attach them by `tagIds`, or by `tagNames` to create the missing ones.
- `contracts` manages terms, renewals, terminations, and amendment instruments. Send `updated_at` for optimistic concurrency and preserve the original request after an uncertain outcome.
- `documents` exposes paginated activities and `original`, `certificated`, `certificate-page`, `pades`, and `bundle` artifacts; `documents.cancel` closes the flow without deleting the document or its history.

## Document retention

Owners can read `workspaces.documentRetention` and set the period with `updateDocumentRetention`. Use `documents.keep` to exempt a document. **Disabling retention leaves hidden files queued for erasure.** Check `workspaces.hiddenDocuments` and call `restoreHiddenDocument` before erasure starts, normally 30 days after hiding. [Retention rules and dates](docs/API_REFERENCE.md#document-retention).

## Signed webhooks

Create endpoints with `webhooks.createEndpoint`. When `signing_enabled` is enabled, save the one-time `secret` on the receiving server. Verify `webhook-id`, `webhook-timestamp`, and `webhook-signature` over the raw body:

```swift
guard WebhookSignature.verify(
    body: rawBody,
    id: headers["webhook-id"] ?? "",
    timestamp: headers["webhook-timestamp"] ?? "",
    signatureHeader: headers["webhook-signature"] ?? "",
    secret: secret
) else { throw AssinafySDKError("Invalid webhook signature") }
```

`webhooks.testEndpoint` sends a test event without changing endpoint state and returns the delivery attempt.

Verification uses HMAC-SHA256 and a 300-second window. Deduplicate verified deliveries by `webhook-id`. New or changed endpoints require HTTPS. Rotation invalidates the old secret immediately, or `keepPrevious: true` keeps both for 24 hours. OAuth apps can rotate with `webhooks:write`, but cannot read an existing secret.

## Objective-C, errors, and limits

Every public async method has an explicit completion-handler form delivered on the main queue. Swift types without an Objective-C representation have raw-string or JSON overloads.

Use `APIError.statusCode` and `code` to choose the next action. Show `fieldErrors` next to the affected inputs. For `429 FreePlanEmailLimit`, wait for `retryAfter` before offering a new send. Estimates do not reserve capacity. See [errors and recovery](docs/API_REFERENCE.md#errors).

## Validation

```bash
swift test -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift build -c release -Xswiftc -warnings-as-errors
```

Unit tests run offline. See the [live test requirements](docs/API_REFERENCE.md#live-test-safety-gates) before enabling real requests. Keep credentials, private callbacks and recipients out of the repository.

## Documentation
- [API_REFERENCE.md](docs/API_REFERENCE.md): every method, parameter, model, Objective-C selector, and credential rule.
- [PAYLOADS.md](docs/PAYLOADS.md): complete request bodies and synthetic response examples.
- [CHANGELOG.md](CHANGELOG.md): release history.
- [Official documentation](https://api.assinafy.com.br/v1/docs): live API contract.
