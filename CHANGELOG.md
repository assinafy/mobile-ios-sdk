# Changelog

## [1.24.0] - 2026-12-31

### Added

- `DocumentUploadOptions.fileName` and `AssinafyClient.UploadOptions.fileName` set the document name signers see.
- `tags.listDocumentTags` can return usage counts.

### Fixed

- Reading a document after its signer access closes decodes the reduced `currentSigner`.
- Releasing an `AssinafyClient` frees its network session.
- Assignment and envelope JSON accept an expiry in Unix seconds.
- Assignment JSON uses `signer_ids` when `signers` is empty.
- Envelope creation leaves out per-document credit ceilings, which apply only when a document is added.
- Field positions stored as text decode into `displaySettingsObject`.
- Document activities without a message, and users, workspaces or signers without optional profile data, decode.
- Replacing document tags with an empty response reads the saved tags on every host.
- Tags accept an empty color, and names are measured after extra spaces are collapsed.
- Scheduling a collect assignment without listed signers is refused before the request.
- Signer search by email requests the page size the API supports.

## [1.23.0] - 2026-12-29

### Added

- Senders can hide signers, and how many there are, from each other on assignments, envelopes, scheduled sends and documents created from templates.
- A collect field can have its own name and required setting on one document.
- Changing a signer's email or phone can cancel signing links already sent to the previous contact.
- Template estimates accept the creation options, signing steps and embedded signers.
- Password changes return the login token that replaces the one in use, as `EmailResponse.accessToken`.
- Uploads, assignments, workspaces, signers, fields, tags and teams accept an idempotency key.
- Workspace colors can be set and cleared.
- Document search, signer documents, tags, templates and webhook deliveries accept every documented filter, sort and page option.
- Template editor fields accept numbers and checked checkboxes.
- `Signer` exposes `role` and `allowHandoff`.

### Deprecated

- `AssinafyClient.socialLoginAuthorizationURL(authClient:)`. A sign-in started from this URL cannot return to the app. Use `auth.socialLogin(_:)` with the provider's token.

### Fixed

- Attaching tags to a document by ID attaches those tags. The IDs were stored as the names of new tags.
- `tagNames` attaches tags by name and is no longer deprecated.
- `confirmSignerDataAndReturnSigner` returns the signer after a successful confirmation.
- Webhook deliveries without an event and envelopes without signing links decode.
- Collect estimates work without field positions, and approval estimates need only one signer ID.
- Assignment JSON accepts `signer_ids` and defaults to the virtual method.
- Template documents accept copy receivers alongside ordered or certificate signers.
- Email addresses with characters such as an apostrophe are accepted.
- Signers can be created with an OAuth token that cannot read them.
- `webhooks.register` accepts an HTTP URL when it is exactly the one already stored. Every other webhook URL must use HTTPS.
- OAuth discovery supports issuers with a path, and authorization endpoints keep their path and query.

## [1.22.0] - 2026-12-24

### Added

- Senders can require a signature image on virtual assignments, envelopes, scheduled sends and documents created from templates.
- Owners can read and update email alerts for undeliverable signing invitations.
- Login and profile account summaries include workspace colors and the invitation sender type.
- API errors expose stable refusal codes and field details in Swift and Objective-C.

### Fixed

- Assignment estimates preserve signing steps and embedded signing settings.
- Objective-C callers can construct `SignerInput` and `UploadOptions` for the upload and signing workflow.
- OAuth discovery verifies the requested issuer. Callback validation checks the registered HTTPS destination and its fixed query parameters.

## [1.21.0] - 2026-12-22

### Added

- Approver review before signing, signer handoff and sender replacement with an ordered document preview and credit ceiling.
- DOC, DOCX and ODT uploads with server-side PDF conversion.
- Webhook event constants for approval, signer changes, invitation delivery, reminders and document expiry.

### Fixed

- Empty notification lists allow the API to infer the delivery channel from the verification method.

## [1.20.0] - 2026-12-18

### Added

- Workspace retention periods, document exemptions, recovery of hidden documents and erasure dates in hash verification.
- Template team filing and template counts in bulk moves.
- Scroll confirmation for individual and batch signing, choice fields and typed checkbox, number and null values.
- Two signing capacities for one contact on an assignment, plus envelope and template capacities.
- Member MFA requirements, login challenge methods and owner plan alerts.
- Certification status in document search, signer readability and expanded tag usage counts.

## [1.19.0] - 2026-12-12

### Added

- Team membership, visibility, credential access flags and OAuth scopes.
- Team filing for uploads, template documents and envelopes.
- Owner access to workspace identity and partial address updates.
- Subscription type, included features and user notification language.
- Signer language preferences, automatic email reminders and guarded document deletion.

### Changed

- Assignment requests send completed-copy recipient IDs in `copy_receiver_ids`.
- Collect creation can infer signers from field placements.
- Assignment and template creation validate signing order and certificate step isolation.

## [1.18.0] - 2026-12-08

### Added

- Signer-controlled automatic reminder cancellation with Swift and Objective-C APIs.

### Changed

- Embed-origin changes validate exact origin syntax before network I/O.
- Response bodies are received incrementally and rejected above a configurable 50 MiB default ceiling.

## [1.17.0] - 2026-12-02

### Added

- Signer-code access to document details, artifacts, thumbnails, and pages.
- Certified thumbnail and page rendering, plus contract document expansion.
- Explicit Objective-C completion handlers for deprecated tag-label overloads.

### Changed

- Mobile OAuth rejects client secrets before network I/O.
- Assignment and template payloads validate verification and notification pairings.
- Missing notification preference fields use their enabled defaults.
- Deprecated API-key lifecycle methods fail locally without sending requests.

## [1.16.0] - 2026-11-30

### Added

- Non-destructive document cancellation with Swift and Objective-C APIs.
- Webhook signing-secret rotation with an optional 24-hour overlap.
- Certification and scheduled-send retry timestamps in response models.

### Changed

- Signature and initial uploads accept PNG and JPEG data with the matching media type.
- New or changed webhook endpoint URLs require HTTPS before network I/O.
- API-key creation methods are deprecated for mobile integrations; OAuth is the supported marketplace flow.

## [1.15.1] - 2026-11-24

### Fixed

- Signature and initial uploads require PNG data; JPEG is rejected before network I/O.

## [1.15.0] - 2026-11-24

### Added

- Scheduled assignment and envelope sends with listing, cancellation, and immediate execution.
- Document watchers, signer capacities, delivery timestamps, and envelope reminder estimates.
- Webhook endpoint test deliveries and delivery duration.

### Fixed

- Signature uploads accept JPEG media types as well as PNG.
- Assignment creation and estimates preserve signer capacity choices through Swift and Objective-C JSON forms.

## [1.14.0] - 2026-11-11

### Added

- Document envelopes with cost estimates, idempotent creation, ordering, reminders, cancellation, activities, and ZIP downloads.
- Embedded signer sessions and workspace origin management.
- Workspace notification policy, user push preferences, usage balances, and signing feature discovery.
- Signer branding, certified-copy delivery and downloads, closed-access summaries, and envelope navigation.
- Credit ceilings for assignments, templates, and envelopes, with template idempotency keys.

### Fixed

- Signer artifact downloads forward the access code without workspace credentials.
- Nullable invitation URLs and reduced signing responses decode safely.
- Expired certified-download redirects surface as errors instead of HTML file contents.
- Webhook examples check signature verification before accepting a delivery.

## [1.13.0] - 2026-11-02

### Added

- OAuth authorization requests generate, expose, and send a single-use OpenID Connect nonce, with an overload for restoring an in-flight request.
- Authorization-server metadata exposes the introspection endpoint, its authentication methods, and client metadata-document support.

### Changed

- The application guides provide compact end-to-end marketplace, signing, biometric, certificate, contract, and webhook flows.

## [1.12.0] - 2026-10-28

### Added

- Contract tracking with terms, amendments, filtered lists, renewals, termination, and concurrent-update protection.
- Contract notification preferences, lifecycle webhook events, and document contract indicators.
- Webhook delivery pause state, retry metadata, and workspace endpoint limits.
- Paginated document activities, document search sorting, and template signer creation by email.
- Document verification links, current-signer details, and assignment document identifiers and timestamps.
- Explicit signature-image reuse opt-out with Swift and Objective-C completion forms.

### Fixed

- Assignment lists include the configured workspace on production and sandbox.
- WhatsApp notification history accepts ISO-8601 timestamps while retaining integer timestamp access.
- Resend estimates expose total cost and the sufficient-credit result.
- Query and OAuth callback encoding preserves literal plus signs.

## [1.11.1] - 2026-10-19

### Fixed

- Collect assignments with `DigitalCertificate` signers now fail locally before creation or cost
  estimation with the stable validation code `digital_certificate_requires_virtual_assignment`.

## [1.11.0] - 2026-10-16

### Added

- Hosted biometric verification with explicit consent, workspace evidence/image retrieval and review decisions.
- Biometric `IdDocumentFaceMatchBasic` assignments, identity webhook events, and `pending_identity_review` readiness handling.
- Signer creation with `governmentId`, signer verification state, and template-list default document tags.
- Webhook endpoint lookup and deletion by exact registered URL, with Objective-C completion methods.

### Fixed

- Webhook creation retains the one-time signing secret for OAuth integrations.
- OAuth authorization and code exchange require registered-style HTTPS callbacks.
- Document readiness recognizes completed signatures awaiting identity review.

## [1.10.1] - 2026-10-12

### Added

- `SignerResource.listDocumentsAsWorkspace(signerId:params:)` and
  `searchDocumentsAsWorkspace(signerId:search:)` list and search a workspace signer's documents
  with the API key or bearer token. The existing access-code methods still send only the code.
- `APIError.rateLimitLimit`, `rateLimitRemaining`, `rateLimitReset` and `retryAfter`, read from
  `X-Rate-Limit-Limit`, `X-Rate-Limit-Remaining`, `X-Rate-Limit-Reset` and `Retry-After`
  (`429 Too Many Requests`), and bridged to Objective-C `userInfo` under the same keys.

### Changed

- `documents.sendPublicSignToken` sends `{ "channel": "email", "recipient": … }`, the body the API
  now requires; the previous `{ "email": … }` body is rejected with `400`. The payload form returns
  the API's own `data: { document, channel, recipient }` in one request instead of a follow-up
  document lookup.
- `send-token` delivers by email only: `SendTokenChannel.whatsapp` is deprecated and a WhatsApp
  channel now throws `ValidationError` before any request. WhatsApp verification and notifications
  are unchanged.
- `fields.validate` and `fields.validateMultiple` called with a signer access code send only that
  code and no longer attach the workspace credential; an empty code throws `ValidationError`
  instead of being dropped. Calls without a code keep the workspace credential.
- `workspaces.create` sends `notification_sender_type` on every host.

## [1.10.0] - 2026-10-07

### Added

- Webhook endpoints: `WebhookResource.listEndpoints`, `createEndpoint`, `getEndpoint`,
  `updateEndpoint` and `deleteEndpoint` manage up to three endpoints per workspace on paid plans.
- Signed webhook deliveries: `signing_enabled` on endpoints, `signingSecret(endpointId:)` and
  `rotateSigningSecret(endpointId:)`, and `WebhookSignature.verify` for Standard Webhooks
  HMAC-SHA256 signatures with replay tolerance.
- `WebhookDispatch.endpointId` and the `WebhookDispatchListParams.endpointId` filter.
- Two-factor authentication: `AuthResource.verifyMFA`, `mfaStatus`, `enrollTOTP`, `confirmTOTP`,
  `regenerateRecoveryCodes` and `removeMFAMethod`.
- `MFARequiredError`, thrown by `login` and `socialLogin` when the user must enter a second factor;
  Objective-C receives it in `ASFErrorDomain.mfaRequired` with `userInfo["mfaToken"]`.
- `Signer.governmentId` and `SignerSelfInfo.governmentId`.

### Fixed

- Optional response fields (`activity_id`, event-type `description`, password-operation `email`,
  tag `deleted`/`detached`, accept-terms fields) decode when absent.

## [1.9.0] - 2026-10-05

### Added

- Main-queue completion methods for resource operations and the upload/signature workflow.
- Objective-C query dictionaries and JSON assignment payload adapters.
- Complete JSON request and response examples in `docs/PAYLOADS.md`.

### Security

- OAuth callbacks reject duplicate security parameters and simultaneous code/error outcomes.
- PKCE verifiers require the RFC 7636 ASCII grammar; token methods require their matching grant type.
- Malformed response envelopes fail decoding instead of being interpreted as flat responses.

### Fixed

- Blank signer IDs, document names, signing-token recipients and verification codes fail before I/O.
- Signer reuse searches subsequent result pages using pagination metadata.
- Polling intervals reject the floating-point boundary that would overflow nanosecond conversion.

## [1.8.0] - 2026-09-25

### Added
- `DocumentVerification.agreementCode` exposes the `agreement_code` printed on the document
  certificate, with an `init(signatureHash:id:agreementCode:status:…)` initializer alongside the
  existing one.
- `APIError.insufficientScope` returns the scope named by a `403`
  `WWW-Authenticate: Bearer error="insufficient_scope", scope="…"` challenge, so an app can ask the
  user to connect again with that scope added.
- An `APIError` bridged to `NSError` carries `userInfo["insufficientScope"]` and the raw challenge
  as `userInfo["wwwAuthenticate"]`, so Objective-C callers can read the missing scope.

### Changed
- `POST /oauth/token` and `POST /oauth/revoke` send `application/x-www-form-urlencoded` bodies, the
  encoding RFC 6749 and RFC 7009 define.
- `refreshAccessToken(_:)` throws `AssinafySDKError` when a successful response carries no new
  refresh token, a blank one, or the one sent: the token sent is retired either way.

### Security
- `OAuthCallback.validate(against:issuer:)` checks `state` and `iss` before anything else, on error
  redirects too, so a forged `error=` redirect is rejected rather than reported as the user's
  decision. Without an `issuer:` argument it checks `iss` against `OAuthResource.defaultIssuer`,
  and a callback without `iss` is rejected.
- `POST /oauth/token` and `POST /oauth/revoke` follow no redirect: a `3xx` throws `APIError` rather
  than sending the code or token again.

### Documentation
- The OAuth refresh example saves the renewed tokens first, builds a new client from the new access
  token, and revokes the refresh token saved last. After a refresh fails without an OAuth error, a
  saved refresh token that is still the one sent is never sent again: the user connects again.
  Only failures before the request left — DNS, a refused connection, the TLS handshake — are safe
  to retry.

## [1.7.1] - 2026-09-25

### Security
- The SDK's own HTTPS client now requires TLS 1.2 or newer; TLS 1.0 and 1.1 are refused. Caller-supplied clients are unchanged.

## [1.7.0] - 2026-09-23

### Added
- `OAuthScope.webhooksWrite` can be passed to the existing `scopeStrings` initializer to request permission to configure and deactivate a workspace webhook subscription.

## [1.6.0] - 2026-09-21

### Fixed
- `buildAssignmentEstimateBody` now requires at least one signer in both methods and always sends
  the `signers` key. The published contract marks `signers` as required only for `virtual`, but the
  API prices per signer in both modes and answers a signer-less estimate with
  `400 "Pelo menos um signatários precisa ser informado."` The builder nil'd the key when the list
  was empty, so a `collect` estimate could never be priced.

## [1.5.0] - 2026-09-20

### Added
- OAuth 2.1 support through `client.oauth`: the authorization code flow with mandatory PKCE
  (S256), token exchange and refresh, token revocation, OpenID Connect userinfo, and RFC 9728
  / RFC 8414 discovery of the protected resource and its authorization server.
- `OAuthPKCE` generates a code verifier and S256 challenge from 256 bits of secure randomness,
  and `OAuthAuthorizationRequest` builds the authorization URL without ever placing the
  verifier in it.
- `OAuthCallback.validate(against:issuer:)` verifies a redirect before its code is exchanged,
  comparing `state` in constant time and checking the RFC 9207 `iss` parameter.
- `APIError.oauthError` exposes the flat `{error, error_description}` body that the OAuth
  endpoints return in place of the API envelope.
- `SignerVerificationMethod` and `SignerNotificationMethod` give the signer's verification and
  notification channels typed values — `Email`, `Whatsapp`, and the ICP-Brasil A1/A3
  `DigitalCertificate`. `SignerReference.signer(id:verification:notifications:step:)` and
  `TemplateSigner(roleId:id:verification:notifications:step:)` accept them, and
  `Signer.verification` and `Signer.notifications` read them back.

### Security
- The transport withholds `Authorization` and `X-Api-Key` from any request whose URL does not
  share the base URL's origin, so a credential cannot reach the authorization server or any
  other host through a mistaken absolute path.
- An absolute request URL must be HTTPS and free of embedded credentials; anything else is
  rejected as a `ValidationError` rather than resolved as a relative path.

### Changed
- `README.md` is a complete guide to the SDK in Portuguese, covering the full document
  lifecycle, both sides of the signing flow, and OAuth.

## [1.4.0] - 2026-08-27

### Security
- The workspace credential (`Authorization` / `X-Api-Key`) is now sent only to operations
  that accept it. Every operation the v1 API declares as public or as authenticated by the
  `signer-access-code` query parameter is issued without it, so an API-key or bearer-token
  client cannot transmit its credential to a route that has no use for one.

### Added
- `APIRequest.Credential`, the `APIRequest(method:path:queryItems:body:contentType:credential:)`
  initializer, and `APIRequest.withoutWorkspaceCredential()` for custom transports and
  callers that build requests directly.

### Changed
- The `Live Sandbox` workflow runs on every push to `main` in addition to release tags,
  scheduled runs, and manual dispatch. It always runs exactly one suite and fails when no
  live test actually ran, so a run that never reached the API can no longer report success.

## [1.3.1] - 2026-08-27

### Security
- Configuration validation rejects conflicting or malformed credentials, unsafe base URLs,
  invalid identifiers, and invalid timeouts before a request is sent.
- Redirect handling prevents credentials from being forwarded to another origin and rejects
  unsafe redirects while preserving credential-free HTTPS downloads.

### Fixed
- Request encoding and response decoding now handle the documented nullable and alternate
  payload shapes across assignments, authentication, documents, fields, signers, tags,
  templates, webhooks, and workspaces.
- Task cancellation is preserved as `CancellationError`, and bridged network errors retain
  their underlying `URLError` codes.
- Tag pagination and document-tag resolution handle multi-page results consistently.

### Added
- Objective-C-compatible configuration initialization and explicit configuration validation.
- Typed workspace-deletion restrictions on `APIError`.
- Release API compatibility checks, warning-free documentation and iOS test builds, and
  credential-gated sandbox workflows for scheduled and tagged runs.
- Expanded unit, contract, and opt-in sandbox coverage plus complete public request and
  response payload documentation.

## [1.3.0] - 2026-08-21

### Added — new endpoint coverage
- **`client.documents.rename(documentId:name:)`** — `PATCH /documents/{id}`.
- **`client.documents.search(search:status:accountId:)`** — `GET /accounts/{id}/documents/search`.
- **`client.assignments.list(params:accountId:)`** — `GET /assignments`, with an
  optional account-context compatibility query.
- **`client.auth.currentUser()`** — `GET /users/self` (returns `SelfResponse`).
- **`client.auth.stats(params:)`** — `GET /users/self/stats`.
- **`client.auth.linkSocialLogin(_:)`** — `POST /auth/link-social-login`.
- **`client.workspaces.theme(accountId:)`** — `GET /accounts/{id}/theme` (`AccountTheme`,
  the canonical source of branding colours).
- **`client.workspaces.stats(params:accountId:)`** — `GET /accounts/{id}/stats`
  (`DocumentStatsRow` series).
- **`client.workspaces.downloadLogo/uploadLogo/deleteLogo`** — account logo endpoints.
- **`client.signers.searchSignerDocuments(...)`** — `GET /signers/{id}/documents/search`.
- **`AssinafyClient.socialLoginAuthorizationURL(authClient:)`** — builds the
  `GET /auth/authenticate` OAuth-start URL.
- Ordered-signing support: `SignerReference.descriptor(..., step:)` now encodes the
  assignment signer `step`, and `Signer.step` is decoded from responses.
- `client.signers.uploadSignature(..., reuse:)` forwards the `reuse` query flag.
- `Objective-C` completion-handler wrappers for all of the above.

### Fixed
- **`WebhookDispatch.createdAt`/`updatedAt` decode ISO-8601 values as `String?`.**
- **Account create/update send `notification_sender_type`.**
  Branding colours are exposed read-only via `workspaces.theme(...)`.
- **`workspaces.delete(workspaceId:force:)`** now sends the documented `{ "force": … }` body.
- **`send-token` requests use the documented `email` field**; the WhatsApp
  channel also sends `channel`.
- **`ConfirmSignerDataPayload`** now also carries the documented `full_name`/`government_id`.

### Removed
- **Signer `cpf`** from `CreateSignerPayload`/`UpdateSignerPayload`/`Signer`/`SignerInput`.
- **`WebhookResource.delete()`** is deprecated and now forwards to `inactivate()`
  (`PUT /accounts/{id}/webhooks/inactivate`); the API has no DELETE for subscriptions.

### Documentation
- `docs/API_REFERENCE.md` refreshed with request/response payloads for supported
  SDK operations.

## [1.2.1] - 2026-06-05

### Fixed
- **Assignment decoding accepts `"method": null`** and defaults it to `virtual`.
- **Assignment expiry decoding accepts `expires_at` and `expiration`** for
  `Assignment.expiresAt`.
- **The credential-gated test harness accepts `ASSINAFY_BASE_URL`** for an
  explicit sandbox target.
- **Document mutation tests call `waitUntilReady`** before deleting.

### Changed
- Extracted the duplicated PDF validation and multipart-body construction from
  `DocumentResource`/`TemplateResource` into shared `PDFValidation` and
  `MultipartFormData` helpers (byte-identical output; DRY).

### Added
- `docs/API_REFERENCE.md` — request/response payload reference for public SDK methods.
- Regression tests for null-method and `expiration`/`expires_at` assignment decoding.

## [1.2.0] - 2026-05-27

### Added — resources and endpoints

New surfaces:

- **`client.tags`** (new resource) — workspace tag CRUD plus document tag
  list, replace, append, and detach endpoints.
- **`client.fields`** (new resource) — `create`, `list`, `get`, `update`,
  `delete`, `validate`, `validateMultiple`, `listFieldTypes`. Supports both
  authenticated-user and signer-access-code flows on the validate endpoints.
- **`client.documents`** — `listStatuses`, `getPublicInfo` (public, no
  auth), `sendPublicSignToken` (public, no auth), document-specific filters,
  document tag decoding, and template instantiation with editor fields, tags,
  signer notification methods, and signer step ordering.
- **`client.assignments`** — `sign(documentId:assignmentId:signerAccessCode:fields:)`,
  `decline(documentId:assignmentId:signerAccessCode:reason:)`,
  `listWhatsappNotifications(documentId:assignmentId:)`. Assignment responses
  now decode items, signing URLs, summary signers, notification history, and
  documented cost estimate fields.
- **`client.signers`** — `getCurrentDocument`, `listSignerDocuments`,
  `signMultipleDocuments`, `declineMultipleDocuments`,
  `downloadSignerDocumentArtifact`, `getSigningDocument` — the signer-facing
  document endpoints driven by a signer access code. Signers may now be created
  with email or WhatsApp contact details, matching the documented nullable
  email response shape.
- **`client.templates`** — `create(name:pdfData:)`, `update(templateId:payload:)`,
  `delete(templateId:)`. Template responses now expose `documentName`,
  `message`, roles, pages, field placements, tags, default document tags, and
  template-specific list filters.

New model types include `FieldDefinition`, `FieldTypeInfo`,
`FieldValidationResult`, `FieldValidateMultipleItem`, `CreateFieldPayload`,
`UpdateFieldPayload`, `FieldListParams`, `DocumentStatusInfo`,
`PublicDocumentInfo`, `SendTokenPayload`, `SendTokenResponse`,
`SignAssignmentField`, `DeclineAssignmentPayload`, `WhatsappNotification`,
`SignMultipleDocumentsPayload`, `DeclineMultipleDocumentsPayload`,
`SignerDocumentListParams`, `UpdateTemplatePayload`, `Tag`, `TagListParams`,
`CreateTagPayload`, `UpdateTagPayload`, `DocumentListParams`,
`TemplateListParams`, `TemplatePage`, `TemplateFieldPlacement`,
`TemplateEditorField`, `AssignmentItem`, and `AssignmentSigningURL`.

### Tests
- Added unit coverage for tag endpoints, documented filters, nullable signer
  email, richer document/template/assignment decoding, and live-test gating.
- Credential-gated integration tests remain skipped by default.

## [1.1.1] - 2026-05-11

### Fixed
- `Assignment.copyReceivers` now decodes the array of signer objects that the
  API returns. The companion
  `CreateAssignmentPayload.copyReceivers` continues to accept signer-ID
  strings, matching the documented request shape.
- `DocumentResource.waitUntilReady` no longer issues a second `GET /documents/{id}`
  after detecting the ready status; the polled response is returned directly
  and the helper also unblocks on `pending_signature`, `certificating`, and
  `certificated` statuses for documents that move past `metadata_ready` while
  polling. The thrown error now includes the document ID and last observed
  status in its context.

### Added
- `DocumentArtifacts.thumbnail` exposes the document thumbnail URL when the
  server returns one (it appears after metadata processing completes).

### Changed
- The internal `URLSession` is now configured as ephemeral with cookies and
  caching disabled, so multiple `AssinafyClient` instances cannot share
  cookies/credentials and cached responses can never serve stale data.

### Tests
- New unit tests cover `copy_receivers` decoding (both populated and missing),
  `DocumentArtifacts.thumbnail` decoding, and the `waitUntilReady` happy
  paths/failure cases.

## [1.1.0] - 2026-05-08

### Added
- Authentication endpoints for login, social login, password reset, and API key management
- Typed `CostEstimate` model returned by `assignments.estimateCost`, `assignments.estimateResendCost`, and `documents.estimateCostFromTemplate`
- `AssinafyClient.sdkVersion` constant exposed in the `User-Agent` header

### Changed
- Removed non-iOS Swift availability annotations and aligned supported endpoints
  with <https://api.assinafy.com.br/v1/docs>.
- Consolidated Objective-C completion-handler bridges through shared `BaseResource` helpers
- `User-Agent` header now reports the actual SDK version

### Removed
- The unused `metadata` multipart field from `documents.upload`
- The `sandboxBaseURL` constant; clients can still pass any base URL via `AssinafyClientConfiguration`

## [1.0.0] - 2024-01-01

### Added
- Initial release
- Document upload and management
- Signer CRUD operations
- Signing assignments (virtual and collect methods)
- Webhook subscriptions
- Document templates
- Workspace management
- Objective-C bridging support
- Swift async/await and completion handler APIs
