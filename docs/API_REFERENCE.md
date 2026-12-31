# Assinafy iOS SDK API reference

This reference documents every public Swift `async` SDK operation, its exact
HTTP request, decoded result, compatibility behavior, and error surface.
[Complete JSON payload examples](PAYLOADS.md) cover request bodies and response
objects. The authoritative API sources are the
[Assinafy API documentation](https://api.assinafy.com.br/v1/docs) and its
[OpenAPI document](https://api.assinafy.com.br/v1/docs/openapi.json).

Examples in this file are synthetic. They use reserved `example.invalid` addresses
and illustrative opaque IDs; none were copied from a real account.

## Conventions

Paths below are relative to the SDK's default production base URL,
`https://api.assinafy.com.br/v1`.

- **Account auth** means either `Authorization: Bearer {token}` or
  `X-Api-Key: {api-key}`. Account-scoped methods use their `accountId` argument,
  then the client's `defaultAccountId`.
- **Signer auth** means the exact query parameter
  `signer-access-code={signer-access-code}`. It is not sent in a JSON body or a
  header.
- **Public** means the v1 OpenAPI operation declares no authentication.
- The **Auth** column is enforced, not merely descriptive. The transport
  attaches `Authorization` and `X-Api-Key` only to **Account** operations. A
  client configured with a bearer token or API key never transmits it to a
  **Signer** or **Public** operation, so a workspace credential cannot reach a
  route that has no use for it.
- JSON responses normally use
  `{ "status": integer, "message": string, "data": value }`. The SDK unwraps
  `data`. A **bare envelope** has no documented result model; `Void` methods
  validate the HTTP/envelope status and discard its body.
- Binary operations return raw `Data` rather than an envelope.
- The `/oauth/*` and `/.well-known/*` operations answer **flat** objects with no
  envelope, as RFC 6749 §5.1, OIDC Core §5.3.2, and RFC 8615 require. Their
  failures are flat `{error, error_description}` bodies, readable as
  `APIError.oauthError`.
- List operations return `PaginatedResult<T>`. `data` comes from the envelope;
  `meta` is built from `X-Pagination-Current-Page`,
  `X-Pagination-Per-Page`, `X-Pagination-Total-Count`, and
  `X-Pagination-Page-Count` when those headers are present.
- Query names, JSON keys, enum values, and case are significant. Optional means
  the key is omitted unless the method description explicitly says it sends
  JSON `null`.
- The SDK labels a small number of source-compatible overloads and host-specific
  request fields as **compatibility** behavior. Prefer the canonical methods for
  new code. Compatibility endpoints that are not in the v1 OpenAPI document may
  not be available on every configured host.

## Client configuration

The package requires Swift tools 6.3 or later, uses Swift language mode 6, and
supports iOS 16+ and macOS 12+. Swift 6.4 is supported without raising the minimum
toolchain. Foundation and CryptoKit provide networking and cryptography; there
are no third-party package dependencies.

`AssinafyClientConfiguration` is the complete configuration surface:

```swift
let configuration = AssinafyClientConfiguration(
    apiKey: nil,
    token: bearerToken,
    baseURL: AssinafyClientConfiguration.productionBaseURL,
    defaultAccountId: accountId,
    timeout: 30,
    maximumResponseSize: 50 * 1024 * 1024,
    logger: NoopLogger()
)
try configuration.validate()
let client = AssinafyClient(configuration: configuration)
```

| Public symbol | Behavior |
| --- | --- |
| `AssinafyClientConfiguration.productionBaseURL` | `https://api.assinafy.com.br/v1` |
| `init(apiKey:token:baseURL:defaultAccountId:timeout:logger:)` | Full Swift initializer. Both credentials may be `nil` for public operations, but they may not both be non-`nil`. |
| `init(apiKey:token:baseURL:defaultAccountId:timeout:maximumResponseSize:logger:)` | Swift initializer with a positive response-body ceiling in bytes. The default supplied by the source-compatible initializer is 50 MiB. Increase it only for an expected larger artifact. |
| `init(apiKey:token:baseURL:defaultAccountId:timeout:)` | Objective-C-compatible initializer using `NoopLogger`. |
| `init(apiKey:token:baseURL:defaultAccountId:timeout:maximumResponseSize:)` | Objective-C-compatible bounded-response initializer using `NoopLogger`. |
| `validate()` | Validates configuration immediately. The client also retains any validation failure and throws it before every request. |
| `AssinafyClient(configuration:)` | Designated client initializer. Exposes `auth`, `workspaces`, `signers`, `documents`, `assignments`, `templates`, `tags`, `fields`, `webhooks`, `oauth`, `contracts`, `envelopes`, and `teams`. |
| `AssinafyClient(apiKey:defaultAccountId:baseURL:)` | API-key convenience initializer, including a custom base URL. API keys are intended for trusted backend or controlled tooling, not distributed apps. |
| `AssinafyClient(token:defaultAccountId:)` | Bearer-token convenience initializer using the production base URL. Use the full configuration initializer when a bearer token must target another host. |
| `AssinafyClient.sdkVersion` | SDK version included as `assinafy-ios-sdk/{version}` in `User-Agent`. |
| `socialLoginAuthorizationURL(authClient:)` | Deprecated: the API no longer offers this page and answers `404`. Use `auth.socialLogin(_:)` with the provider's token. Builds `{baseURL}/auth/authenticate?authclient={value}`. Returns `nil` for invalid configuration or a blank provider value; it performs no network request. |

Validation rejects blank credentials; credentials containing whitespace or
control characters; simultaneous API-key and bearer-token configuration; a
non-finite or non-positive timeout; a non-positive response-size ceiling; unsafe account IDs (`.`, `..`, control
characters, `/`, `\`, `?`, or `#`); and a base URL that is not absolute HTTPS,
has no host, or contains user information, query, or fragment. Trailing slashes
are removed from accepted base URLs. Resource methods resolve an explicit
`accountId` first and then `defaultAccountId`; absence of both produces a local
`ValidationError` before network I/O.

The built-in transport always sends `Accept: application/json` and the SDK
`User-Agent`. It sends exactly one credential header: `Authorization: Bearer
{token}` or `X-Api-Key: {api-key}`.

## Authentication and current user

All methods in this section are available through `client.auth`.

| Async SDK method | Auth | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `login(_:)` | Public | `POST /login`; JSON `email` and `password`, both required | `data: AuthSession` -> `LoginResponse`; a `data.mfa_token` challenge throws `MFARequiredError` |
| `socialLogin(_:)` | Public | `POST /authentication/social-login`; JSON `provider` (`google`), `token`, and `has_accepted_terms`, all required | `data: AuthSession` -> `LoginResponse`; a `data.mfa_token` challenge throws `MFARequiredError`. `400 GoogleEmailUnverified` means Google has not verified the account's email: ask the user to verify it there or sign in with a password |
| `verifyMFA(_:)` | Public | `POST /authentication/mfa/verify`; required JSON `mfa_token` and `code` (6-digit authenticator code or recovery code) | `data: AuthSession` -> `LoginResponse` |
| `mfaStatus()` | Account | `GET /users/self/mfa` | `data: {methods: [MFAMethod], recovery_codes_remaining: integer}` -> `MFAStatus` |
| `enrollTOTP(label:)` | Account | `POST /users/self/mfa/totp`; optional JSON `label` | `data: {id, secret, provisioning_uri}` -> `TOTPEnrollment` |
| `confirmTOTP(_:)` | Account | `PUT /users/self/mfa/totp/confirm`; required `id`, `code`; `password` or `reauth_code` only when replacing a confirmed method | `data.recovery_codes: [string]` -> `[String]` |
| `regenerateRecoveryCodes(_:)` | Account | `POST /users/self/mfa/recovery-codes`; `password` and/or `code`, at least one required by the SDK | `data.recovery_codes: [string]` -> `[String]` |
| `removeMFAMethod(id:_:)` | Account | `DELETE /users/self/mfa/{id}`; JSON body `password` and/or `code`, at least one required by the SDK | `data.is_mfa_enabled: boolean` -> `Bool` |
| `linkSocialLogin(_:)` | Account | `POST /auth/link-social-login`; JSON `provider` (`google`) and `token`, both required | Bare envelope; returns `Void` |
| `currentUser()` | Account | `GET /users/self` | [UserWithAccounts](PAYLOADS.md#userwithaccounts) → `SelfResponse` with the user and account summaries |
| `currentUserProfile()` | Account | `GET /users/self` | Returns only the `User` from the same response |
| `getNotificationPreferences()` | Account | `GET /users/self/notification-preferences` | `data: NotificationPreferences` |
| `updateNotificationPreferences(_:)` | Account | `PUT /users/self/notification-preferences`; partial `NotificationPreferences` JSON; at least one key is required by the SDK | The complete updated `NotificationPreferences` |
| `stats(params:)` | Account | `GET /users/self/stats`; optional `granularity=monthly\|daily`, `month=YYYY-MM` | `[DocumentStatsRow]` |
| `changePassword(_:)` | Account | `PUT /authentication/change-password`; required JSON `email`, `password`, `new_password` | Returns `Void`. With a login token, use the next method to receive its replacement |
| `changePasswordAndReturnResponse(_:)` | Account | Same request as `changePassword(_:)` | `EmailResponse` with `email` and optional `accessToken`. When present, the login token in use has stopped working: store the new one and create a new client with it. Absent with an API key or an OAuth token |
| `requestPasswordReset(_:)` | Public | `PUT /authentication/request-password-reset`; required JSON `email` | Documented `data.email`; SDK returns `Void` |
| `requestPasswordResetAndReturnResponse(_:)` | Public | Same request as `requestPasswordReset(_:)` | Canonical `EmailResponse` with `email` |
| `resetPassword(_:)` | Public | `PUT /authentication/reset-password`; required JSON `email`, `new_password`; optional `token` | Documented `data.email`; SDK returns `Void` |
| `resetPasswordAndReturnResponse(_:)` | Public | Same request as `resetPassword(_:)` | Canonical `EmailResponse` with `email` |

Two-factor login: `login(_:)` throws `MFARequiredError` carrying `mfaToken`.
The challenge is single-use and expires five minutes after login. Pass it with
the user's code to `verifyMFA(_:)`, which returns the session. Objective-C
receives `NSError` in `ASFErrorDomain.mfaRequired` (code `401`) with
`userInfo["mfaToken"]` and `userInfo["methods"]`. The Swift error exposes `methods` as a list of strings. `TOTPEnrollment.secret` and the recovery codes from
`confirmTOTP(_:)` and `regenerateRecoveryCodes(_:)` are returned only once.

`NotificationPreferences` exposes sixteen Boolean wire keys. Updates accept any
nonempty subset. A missing response key defaults to `true`, matching the API's
enabled-by-default preferences. Each owner controls `planLimitNear` and
`planLimitReached` independently of workspace policy. They cover approaching and
reaching the monthly document limit on a free plan.

Read `auth.getNotificationPreferences().signerEmailFailed` for failed invitation emails.
To change only this alert, set `UpdateNotificationPreferencesPayload.signerEmailFailed`
to an `NSNumber` Boolean and pass the payload to `auth.updateNotificationPreferences(_:)`.
The same `SignerEmailFailed` key in `NotificationPolicy.events` controls delivery across the
workspace. It is an email preference, separate from push alerts.

The deprecated `getAPIKey()`, `createAPIKey(_:)`, and `deleteAPIKey()` symbols
remain source compatible but throw `ValidationError` without sending a request.
Their completion forms behave the same and deliver the error on the main queue;
`CreateAPIKeyPayload` remains only as the deprecated method's parameter type.
The corresponding Objective-C selectors are `getAPIKeyWithCompletion:`,
`createAPIKeyWithPayload:completion:` and `deleteAPIKeyWithCompletion:`.
API-key lifecycle is not part of the mobile API contract.

```json
{
  "DocumentCompleted": true,
  "SignerDeclined": true,
  "DocumentCancelled": true,
  "DocumentAboutToExpire": true,
  "DocumentExpired": true,
  "DocumentExpirationReset": true,
  "DocumentProcessingFailed": true,
  "TemplateProcessingFailed": true,
  "SignerWhatsappFailed": true,
  "SignerEmailFailed": false,
  "ContractRenewalNotice": true,
  "ContractExpiring": true,
  "ContractExpired": true,
  "ContractRenewed": true,
  "PlanLimitNear": true,
  "PlanLimitReached": true
}
```

`ContractRenewalNotice` covers the notice period before an end or renewal;
`ContractExpiring` covers 45-day and 30-day expiry reminders; `ContractExpired`
covers expiry without renewal; `ContractRenewed` covers automatic renewal.
Personal profile, notification preferences and user-wide statistics are unavailable
to third-party OAuth applications. Use `oauth.userInfo()` for identity claims and
`workspaces.stats(params:accountId:)` for workspace statistics.

## OAuth 2.1

All methods are available through `client.oauth`. The flow is the RFC 6749
authorization code grant with **mandatory PKCE (S256)**; the server accepts no
other challenge method. A mobile app is a public client: it sends `client_id`
with no `client_secret`, and every `clientSecret` parameter below stays `nil`.

OAuth is available at the default production base URL.

| Async SDK method | Auth | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `protectedResourceMetadata()` | Public | `GET {host}/.well-known/oauth-protected-resource` at the **host root**, outside `/v1` | Flat object -> `OAuthProtectedResourceMetadata` |
| `authorizationServerMetadata(issuer:)` | Public | `GET {issuer}/.well-known/oauth-authorization-server` on the authorization server's own host | Flat object -> `OAuthAuthorizationServerMetadata` |
| `exchangeAuthorizationCode(_:)` | Public | `POST /oauth/token`; form body below with `grant_type=authorization_code` | Flat object -> `OAuthTokenResponse` |
| `refreshAccessToken(_:)` | Public | `POST /oauth/token`; form body below with `grant_type=refresh_token` | Flat object -> `OAuthTokenResponse` |
| `revoke(_:)` | Public | `POST /oauth/revoke`; form fields `token`, `client_id` required, optional `token_type_hint` | Envelope with `data: []`; returns `Void` |
| `userInfo()` | Account | `GET /oauth/userinfo`, presenting the OAuth access token as the bearer credential | Flat claims object -> `OAuthUserInfo` |

`authorizationURL(for:)` and `OAuthAuthorizationRequest.authorizationURL(endpoint:)`
build a URL locally and send no request.

### Authorization request

`OAuthPKCE()` generates a fresh verifier and S256 challenge.
`OAuthPKCE.init(codeVerifier:)` restores the verifier of one pending attempt.
`OAuthPKCE.randomURLSafeToken()` returns 43 URL-safe characters for a single use.

`OAuthAuthorizationRequest` produces this query against the authorization
endpoint (`https://auth.assinafy.com.br/oauth/authorize`):

| Parameter | Value |
| --- | --- |
| `response_type` | Always `code` |
| `client_id` | The registered client identifier |
| `redirect_uri` | The registered `https://` redirect URI, matched exactly |
| `state` | 43 BASE64URL characters of CSPRNG output, single-use |
| `nonce` | 43 BASE64URL characters of CSPRNG output, single-use; validate it against the `id_token` claim |
| `code_challenge` | BASE64URL(SHA256(`code_verifier`)) |
| `code_challenge_method` | Always `S256` |
| `scope` | Space-separated scopes; omitted when empty |
| `resource` | RFC 8707 resource indicator; omitted when `nil` |

Swift callers use `init(clientId:redirectURI:scopes:pkce:state:resource:)` or
its trailing `nonce:` overload. Raw and Objective-C scopes use
`initWithClientId:redirectURI:scopeStrings:pkce:state:resource:` or
`initWithClientId:redirectURI:scopeStrings:pkce:state:resource:nonce:`. Both
forms expose `clientId`, `redirectURI`, `scopes`, `pkce`,
`state`, `nonce`, and `resource` as immutable properties.

The standard initializer generates a fresh nonce. The explicit-`nonce` overload
restores a retained in-flight request. The `code_verifier` is **never** sent here.
`OAuthCallback(callbackURL:)` returns nil for an unparseable URL or duplicate
response parameters. Handle nil before calling `validate(against:issuer:)`.
Discovery rejects metadata whose `issuer` differs from the requested issuer.
Validation checks `state`, then `iss`, then the registered HTTPS destination before
processing a code or refusal. Preserve the exact path and any fixed query parameters
in front of the OAuth response parameters. A fragment is invalid.
Mismatches, conflicting `code` and `error`, and missing codes raise `ValidationError`.
A refusal raises `APIError` with the OAuth error. The issuer defaults to `OAuthResource.defaultIssuer`.
Callback queries use form decoding: `+` means a space and `%2B` means a literal
plus. Authorization URLs and API queries encode literal plus signs as `%2B`.

### Token request

Build `OAuthTokenPayload` with `authorizationCode(code:redirectURI:codeVerifier:clientId:clientSecret:resource:)`
or `refreshToken(_:clientId:clientSecret:resource:)`. Keep `clientSecret` nil.

A PKCE verifier contains 43–128 unreserved ASCII characters (`A-Z`, `a-z`,
`0-9`, `-`, `.`, `_`, `~`). The exchange method accepts only the authorization-code
grant, and refresh accepts only the refresh-token grant; validation precedes I/O.

The body is `application/x-www-form-urlencoded`, fields sorted by name, with
every character outside `A-Z a-z 0-9 - . _ ~` percent-encoded:

```text
client_id=cli_2b9e44d1&code=ac_7f3c1d92b4a64e08&code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk&grant_type=authorization_code&redirect_uri=https%3A%2F%2Fapp.example.invalid%2Foauth%2Fcallback&resource=https%3A%2F%2Fapi.assinafy.com.br
```

```text
client_id=cli_2b9e44d1&grant_type=refresh_token&refresh_token=rt_6a2f08c5e1b74d39
```

`code`, `redirect_uri`, `code_verifier`, `refresh_token`, and `resource` are
omitted when `nil`. The source-compatible `clientSecret` property must be `nil`;
the SDK rejects a supplied secret before I/O. Each request is sent once, follows no
redirect, and is never retried: a code is single-use and expires 60 seconds
after approval, and a retried or redirected refresh could resend a refresh token
the first attempt already retired. A `3xx` answer throws `APIError` carrying
that status. The SDK validates locally before sending:
`client_id` must be non-blank; the authorization-code grant requires a non-blank
`code` and `redirect_uri` and a `code_verifier` of 43–128 characters; the
refresh grant requires a non-blank `refresh_token`. Any other `grant_type` is
rejected as `ValidationError`.

### Token response

```json
{
  "access_token": "at_9d41c7be20f5486a",
  "token_type": "Bearer",
  "expires_in": 3600,
  "refresh_token": "rt_6a2f08c5e1b74d39",
  "scope": "documents:read documents:write",
  "id_token": "eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9..."
}
```

`refresh_token` is present only when `offline_access` was requested **and**
consented. `id_token` is present only when `openid` was granted. Before using
its identity claims, validate its signature, issuer, audience, expiry, and
`nonce` against the originating authorization request; the SDK does not parse
or validate it. `scope` lists the access token's scopes and never contains
`offline_access`, which is a request-time signal rather than a permission, so
whether a refresh token was issued is read from `refresh_token`, never `scope`.
`OAuthTokenResponse` adds `issuedAt` (decode time), `expiresAt`, `scopes`, and
`isExpired(leeway:)`, defaulting to 60 seconds of headroom.

Every refresh returns a new `refresh_token`, valid for a fresh 30 days, and
retires the one sent; a connection expires only after 30 days without a
refresh. `refreshAccessToken(_:)` throws `AssinafySDKError` when a successful
response carries no `refresh_token`, a blank one, or the one sent. Persist the
new refresh token before using the response, and never send a retired one:
reuse ends the whole connection. Refresh one at a time per connection.

A refresh that fails without an OAuth error — a timeout, lost connection,
cancellation, `3xx`, `5xx`, or a response without a new refresh token — may
still have retired the token sent. Continue only with a different refresh token
saved since; if the stored one is still the token sent, never send it again and
ask the user to connect again.

### Revocation request

Use `OAuthRevokePayload(token:clientId:tokenTypeHint:clientSecret:)`. An optional
`OAuthTokenTypeHint.refreshToken.rawValue` or `.accessToken.rawValue` identifies
the token type. Leave `clientSecret` nil.

```text
client_id=cli_2b9e44d1&token=rt_6a2f08c5e1b74d39&token_type_hint=refresh_token
```

Revoke the refresh token saved last; every earlier one is already retired.
Every token outcome answers `200` — revoked, already revoked, unknown, or
malformed — so the endpoint cannot reveal whether a token exists. Only failed
client authentication answers `401 invalid_client`.

### Userinfo response

```json
{
  "sub": "d6zqpbyog2v3xvxerwn8la94",
  "name": "Maria Silva",
  "email": "maria@example.invalid",
  "email_verified": true
}
```

`sub` is always present and requires `openid`; `name` requires `profile`;
`email` and `email_verified` require `email`. Absent claims decode to `nil`.

### Discovery responses

```json
{
  "resource": "https://api.assinafy.com.br",
  "authorization_servers": ["https://auth.assinafy.com.br"],
  "scopes_supported": ["documents:read", "documents:write", "templates:read",
                       "templates:write", "account:read", "teams:read", "teams:write", "webhooks:write", "openid", "profile", "email"],
  "bearer_methods_supported": ["header"]
}
```

`scopes_supported` here deliberately excludes `offline_access`: requesting a
refresh token is a client concern, not something the resource is protected by.
The authorization server's own document does list it.

```json
{
  "issuer": "https://auth.assinafy.com.br",
  "authorization_endpoint": "https://auth.assinafy.com.br/oauth/authorize",
  "token_endpoint": "https://api.assinafy.com.br/v1/oauth/token",
  "revocation_endpoint": "https://api.assinafy.com.br/v1/oauth/revoke",
  "userinfo_endpoint": "https://api.assinafy.com.br/v1/oauth/userinfo",
  "jwks_uri": "https://auth.assinafy.com.br/.well-known/jwks.json",
  "introspection_endpoint": "https://api.assinafy.com.br/v1/oauth/introspect",
  "introspection_endpoint_auth_methods_supported": ["client_secret_post"],
  "scopes_supported": ["documents:read", "documents:write", "templates:read",
                       "templates:write", "account:read", "teams:read", "teams:write", "webhooks:write", "openid", "profile",
                       "email", "offline_access"],
  "response_types_supported": ["code"],
  "grant_types_supported": ["authorization_code", "refresh_token",
                            "urn:ietf:params:oauth:grant-type:token-exchange"],
  "code_challenge_methods_supported": ["S256"],
  "token_endpoint_auth_methods_supported": ["client_secret_post", "none"],
  "authorization_response_iss_parameter_supported": true,
  "client_id_metadata_document_supported": true
}
```

`OAuthAuthorizationServerMetadata` exposes every field above. Introspection and
token exchange require confidential server credentials and are not operations
of this public mobile SDK.

### Scopes

| Scope | Grants |
| --- | --- |
| `documents:read` | Read documents, their pages, tags, signers, assignments, and activity |
| `documents:write` | Create, update, and delete documents, and manage their signers, assignments, and activity |
| `templates:read` | Read templates, their pages, roles, fields, and tags |
| `templates:write` | Create, update, and delete templates, their pages, roles, fields, and tags |
| `account:read` | Read the workspace profile, theme, logo, statistics, and webhook endpoints |
| `teams:read` | List workspace teams |
| `teams:write` | Manage teams, membership and bulk filing as an owner |
| `webhooks:write` | Manage webhook subscriptions and endpoints, retry deliveries, and rotate signing secrets |
| `openid` | Identify the user and enable `GET /oauth/userinfo` |
| `profile` | Include the user's name in `id_token` and userinfo claims |
| `email` | Include the user's email and verification status in the claims |
| `offline_access` | Issue a refresh token; granted only to a client that asks for it |

An OAuth token cannot reach billing, account lifecycle, credential management,
personal settings, or admin surfaces regardless of its scopes. Biometric review
summaries permit `documents:read`; evidence images and review decisions require
the workspace's own authenticated interface. Reading an existing webhook signing
secret is blocked, while rotating it permits `webhooks:write`.
A missing scope answers `403` with
`WWW-Authenticate: Bearer error="insufficient_scope", scope="…"`;
`APIError.insufficientScope` returns that scope, to request when the user
connects again. It is `nil` for a `403` without the challenge (another
workspace, the user's role, or an area OAuth tokens never reach).

### Error surface

Failures are flat, not enveloped. `APIError.oauthError` exposes them as
`OAuthErrorDetail(code:description:)`.

| Status | `error` | Cause |
| --- | --- | --- |
| `400` | `invalid_grant` | Bad, expired, replayed, or wrong-client code; a `code_verifier` outside the 43–128 unreserved-character grammar; `redirect_uri` mismatch; a refresh token already used, expired, or revoked, or issued before the user approved the app again with different permissions. On a refresh the connection is over: ask the user to connect again |
| `400` | `invalid_target` | A `resource` this server does not issue tokens for, or one disagreeing with the authorized value |
| `400` | `unsupported_grant_type` | A grant type the server does not implement |
| `401` | `invalid_client` | Unknown or disabled client, or failed client authentication. The description never reveals whether the `client_id` exists |

## Workspaces (accounts)

All methods are available through `client.workspaces` and require account auth.

| Async SDK method | Exact request | Wire response and SDK result |
| --- | --- | --- |
| `create(_:)` | `POST /accounts`; required JSON `name`; optional `notification_sender_type=User\|Account`, `primary_color`, `secondary_color` | `data: Account` -> `WorkspaceResponse` |
| `list(params:)` | `GET /accounts`; no query is emitted | `[Account]` -> `PaginatedResult<WorkspaceListItem>` |
| `get(workspaceId:)` | `GET /accounts/{workspaceId}` | `Account` -> `WorkspaceResponse` |
| `update(workspaceId:payload:)` | `PUT /accounts/{workspaceId}`; partial JSON `name`, `notification_sender_type=User\|Account`, `require_mfa`, `primary_color`, `secondary_color` | Updated `Account` |
| `delete(workspaceId:force:)` | `DELETE /accounts/{workspaceId}`; JSON `force: boolean` | Documented `data: []`; returns `Void` |
| `theme(accountId:)` | `GET /accounts/{accountId}/theme` | `AccountTheme` |
| `stats(params:accountId:)` | `GET /accounts/{accountId}/stats`; optional `granularity=monthly\|daily`, `month=YYYY-MM` | `[DocumentStatsRow]` |
| `downloadLogo(accountId:)` | `GET /accounts/{accountId}/logo` | Raw image `Data` |
| `uploadLogo(_:filename:contentType:accountId:)` | `POST /accounts/{accountId}/logo`; multipart field `file` is required and uses the supplied filename/content type | The SDK discards `mime_type`, `version` and `updated_at` and returns `Void` |
| `deleteLogo(accountId:)` | `DELETE /accounts/{accountId}/logo` | Bare envelope; returns `Void` |

`GET /accounts` declares no query parameters. The `ListParams` argument remains
source-compatible, but the SDK intentionally emits no account-list search,
pagination, sort, or `extra` query values.

Workspace deletion can return a `400` envelope with a top-level `restrictions`
array. Catch `APIError` and read `workspaceDeletionRestrictions`; each
`WorkspaceDeletionRestriction` contains `code`, `message`, and `accountIds`.
Known codes are `ActivePaidSubscription` and `PendingDocuments`. Passing
`force: true` asks the service to resolve supported blockers before deletion.

Owners can set `UpdateWorkspacePayload.requireMFA` to a Boolean. Nil omits the key.
Enabling MFA requires the owner to enroll first (`409 OwnerMfaRequired`).
This controls member login in Assinafy apps. API keys and third-party OAuth grants
are unaffected. Read `requireMFA` on `Account`, `WorkspaceResponse` or `WorkspaceListItem`
and `isMFAEnabled` on `User`. A missing value means unknown.

## Document retention

Use a direct owner credential. All operations use the standard envelope.
[Request and response examples](PAYLOADS.md#document-retention) show the data objects.

| Swift method | HTTP request | Result |
| --- | --- | --- |
| `workspaces.documentRetention(accountId:)` | `GET /accounts/{accountId}/document-retention`, no body | `DocumentRetentionSetting.period`, a nullable string |
| `workspaces.updateDocumentRetention(period:accountId:)` | `PUT /accounts/{accountId}/document-retention`, required `{"period":"P12M"}` or `{"period":null}` | Updated `DocumentRetentionSetting` |
| `documents.retention(documentId:)` | `GET /documents/{documentId}/retention`, no body | `DocumentRetention` with nullable `deletesOn` and Boolean `kept` |
| `documents.keep(documentId:)` | `PUT /documents/{documentId}/retention/keep`, no body | `DocumentRetention`, permanently exempt |
| `workspaces.hiddenDocuments(page:perPage:accountId:)` | `GET /accounts/{accountId}/document-retention/hidden`, optional `page`, `per-page` (default 20, max 100), no body | `PaginatedResult<HiddenDocument>` with `id`, nullable `name`, `hiddenOn` and `erasesOn`, newest first |
| `workspaces.restoreHiddenDocument(documentId:accountId:)` | `PUT /accounts/{accountId}/document-retention/hidden/{documentId}/restore`, no body | `DocumentRetention` for the restored document in its original team |

Periods are `P3M`, `P6M`, `P12M`, `P24M` or `P60M` from completion,
including previously finished documents. Nil disables future hiding. Owners receive
seven days' notice. `deletes_on` is the hiding date, not the erasure date.
Dates use `YYYY-MM-DD`. Open envelopes, active signing, identity review, pending or
failed certification, drafts, tracked contracts and kept documents are excluded.
For fully signed documents, email invitees receive a copy link when the file is hidden.

**Changing or disabling the period leaves hidden documents queued for erasure.**
Restore them before erasure starts, normally 30 days after hiding. Restoration also
keeps the document. An already visible document is unchanged. Manual deletion
returns 404 and erasure in progress returns 410. Hash verification can still
return `DocumentVerification.erasedAt` after file erasure.
An eligible paid plan is required except for listing and restoring. Losing eligibility
pauses hiding and erasure. Overdue erasures can resume immediately on reactivation.

Objective-C main-queue selectors are `documentRetentionWithAccountId:completion:`,
`updateDocumentRetentionWithPeriod:accountId:completion:`, `retentionWithDocumentId:completion:`,
`keepWithDocumentId:completion:`, `hiddenDocumentsWithPage:perPage:accountId:completion:`
and `restoreHiddenDocumentWithDocumentId:accountId:completion:`.

## Signers

Workspace management methods require account auth. Signer-facing methods use the
signer code exactly where shown.

| Async SDK method | Auth | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `create(_:accountId:)` | Account | `POST /accounts/{accountId}/signers`; required `full_name`; optional `email`, `whatsapp_phone_number`, `government_id` | `Signer`. If `email` is present, the SDK first searches and reuses an exact case-insensitive match. Full-name-only creation is supported. |
| `get(signerId:accountId:)` | Account | `GET /accounts/{accountId}/signers/{signerId}` | `Signer` |
| `list(params:accountId:)` | Account | `GET /accounts/{accountId}/signers`; optional `search`, `sort`, `page`, `per-page`; `ListParams` also forwards caller-defined `extra` | `PaginatedResult<Signer>` |
| `update(signerId:payload:accountId:)` | Account | `PUT /accounts/{accountId}/signers/{signerId}`; partial `full_name`, `email`, `whatsapp_phone_number`, `government_id` | Updated `Signer` |
| `delete(signerId:accountId:)` | Account | `DELETE /accounts/{accountId}/signers/{signerId}` | Documented `data: []`; returns `Void` |
| `findByEmail(_:accountId:)` | Account | Helper over signer list with `search={email}&per-page=50`; follows pagination headers and filters returned emails case-insensitively | Matching `Signer?`; a 404 becomes `nil` |
| `getSelf(signerAccessCode:)` | Signer | `GET /signers/self?signer-access-code={code}` | `SignerSelf` -> `SignerSelfInfo` |
| `acceptTerms(signerAccessCode:)` | Signer | `PUT /signers/accept-terms?signer-access-code={code}`; no JSON body | `data: { "full_name", "email", "has_accepted_terms" }` -> `AcceptTermsResponse`. `email` is empty for a signer without one. |
| `acceptTermsWithoutResponse(signerAccessCode:)` | Signer | Same request as `acceptTerms(signerAccessCode:)` | Same response, discarded; returns `Void` |
| `setLanguage(_:signerAccessCode:)` | Signer | `PUT /signers/language?signer-access-code={code}` with `{"language":"en-US"}` | Returns the normalized String from `{"language":"en"}`. Choose `en` or `pt-BR` before verification. Applies to future invitations in this workspace. `Signer.language` and `SignerSelfInfo.language` are nil until chosen, with Portuguese as the email default. |
| `stopReminders(signerAccessCode:)` | Signer | `PUT /signers/stop-reminders?signer-access-code={code}`; no JSON body | `data: []`; returns `Void`. Stops automatic reminders for the assignment, or the whole envelope when the signer is acting in an envelope. Manual reminders and the deadline notice remain available. |
| `verifyEmail(payload:)` | Signer | `POST /verify?signer-access-code={code}`; JSON contains only `verification-code` | Bare envelope; returns `Void`. `signerAccessCode` is never emitted in the body. |
| `uploadSignature(signerAccessCode:type:imageData:reuse:)` | Signer | `POST /signature?signer-access-code={code}&type=signature\|initial[&reuse=true]`; body is PNG (`image/png`) or JPEG (`image/jpeg`) bytes | Bare envelope; returns `Void` |
| `uploadSignature(signerAccessCode:type:imageData:reusePreference:)` | Signer | Same request; `true` sends `reuse=true`, `false` sends `reuse=false`, and `nil` omits the preference | Bare envelope; returns `Void`. The older `reuse: false` overload omits the preference and preserves the server's existing choice |
| `downloadSignature(signerAccessCode:type:)` | Signer | `GET /signature/{signatureType}?signer-access-code={code}` where the path value is `signature` or `initial` | Raw image `Data`; there is no redundant `type` query |
| `getCurrentDocument(signerId:signerAccessCode:)` | Signer | `GET /signers/{signerId}/document?signer-access-code={code}` | `Document` -> `DocumentDetails`; the API omits pages and limits assignment items to this signer |
| `listSignerDocuments(signerId:signerAccessCode:params:)` | Signer | `GET /signers/{signerId}/documents?signer-access-code={code}`; `SignerDocumentListParams` | `PaginatedResult<DocumentDetails>` |
| `listDocumentsAsWorkspace(signerId:params:)` | Account | `GET /signers/{signerId}/documents` with the workspace credential and no access code; `SignerDocumentListParams`; the signer must belong to the credential's workspace | `PaginatedResult<DocumentDetails>` |
| `searchDocumentsAsWorkspace(signerId:search:)`, `searchDocumentsAsWorkspace(signerId:params:)` | Account | `GET /signers/{signerId}/documents/search` with the workspace credential; optional `search`, or every `SignerDocumentListParams` filter | `PaginatedResult<DocumentDetails>` (compact documents) |
| `searchSignerDocuments(signerId:signerAccessCode:search:status:)`, `searchSignerDocuments(signerId:signerAccessCode:params:)` | Signer | `GET /signers/{signerId}/documents/search?signer-access-code={code}`; optional `search` and `status`, or every `SignerDocumentListParams` filter | `PaginatedResult<DocumentDetails>` |
| `signMultipleDocuments(signerAccessCode:documentIds:)` | Signer | `PUT /signers/documents/sign-multiple?signer-access-code={code}`; JSON `document_ids: [string]`, nonempty | Bare envelope; returns `Void` |
| `declineMultipleDocuments(signerAccessCode:documentIds:reason:)` | Signer | `PUT /signers/documents/decline-multiple?signer-access-code={code}`; JSON `document_ids: [string]`, `decline_reason: string` | Bare envelope; returns `Void` |
| `downloadSignerDocumentArtifact(signerId:documentId:artifact:)` | Public | Legacy code-free request; retained for source compatibility | Current production redirects to expired-link HTML; SDK throws `APIError` 302 |
| `downloadSignerDocumentArtifact(signerId:documentId:artifact:signerAccessCode:)` | Signer | `GET /signers/{signerId}/documents/{documentId}/download/{artifact}?signer-access-code={code}` | Original PDF `Data`; certified artifacts require a download token and otherwise return 403 |
| `getSigningDocument(signerAccessCode:hasAcceptedTerms:)` | Signer | `GET /sign?signer-access-code={code}`; optional `has_accepted_terms=true\|false` | `DocumentDetails` |

Signer document and account document artifact path values are `original`,
`certificated`, `certificate-page`, `pades`, and `bundle`.

`SignerDocumentListParams` carries `status` (one, or several separated by commas),
`method` (`virtual` or `collect`), `search`, `sort` (`name` or `updated_at`, with a
leading `-` for descending), `envelopeId`, `tagIds`, `page` and `perPage` (at most 50).
The API ignores `tagIds` with a signer access code.

## Documents

Unless marked public, document operations require account auth.

| Async SDK method | Auth | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `upload(_:options:)` | Account | `POST /accounts/{accountId}/documents`; multipart `file` containing PDF, DOC, DOCX or ODT and optional `team_id` | `Document` -> `DocumentUploadResponse`. The SDK validates PDF magic bytes and the 25 MB limit first. |
| `list(params: ListParams, accountId:)` | Account | `GET /accounts/{accountId}/documents`; optional `page`, `per-page`, `search`, `sort`, plus caller-defined compatibility `extra` queries | `PaginatedResult<DocumentListItem>` |
| `list(params: DocumentListParams, accountId:)` | Account | Same path; optional `status`, `method=virtual\|collect`, `search`, `tags` (comma-separated tag IDs), `envelope_id`, `sort`, `page`, `per-page` | `PaginatedResult<DocumentListItem>` |
| `search(params:expand:accountId:)` | Account | `GET /accounts/{accountId}/documents/search`; the same `DocumentListParams` filters plus `expand` | `PaginatedResult<DocumentListItem>` |
| `search(search:status:accountId:)` | Account | `GET /accounts/{accountId}/documents/search`; optional `search`, `status` | Lightweight `PaginatedResult<DocumentListItem>`; preserved source-compatible overload |
| `search(search:status:page:perPage:accountId:)` | Account | Same path; optional `search`, `status`; required Swift pagination arguments below `1` are omitted, otherwise emit `page`, `per-page` | Same result |
| `search(search:status:sort:page:perPage:accountId:)` | Account | Same path; optional `search`, `status`, `sort=name\|updated_at` (prefix `-` for descending), and positive `page`, `per-page`; the optional `sort` argument is explicit | Same result |
| `get(documentId:)` | Account | `GET /documents/{documentId}` | `Document` -> `DocumentDetails` |
| `get(documentId:signerAccessCode:)` | Signer | `GET /documents/{documentId}?signer-access-code={code}` | `Document` -> `DocumentDetails` |
| `rename(documentId:name:)` | Account | `PATCH /documents/{documentId}`; JSON `{ "name": string }` | Updated `DocumentDetails` |
| `waitUntilReady(documentId:options:)` | Account | Local polling helper over `GET /documents/{documentId}` | Returns `DocumentUploadResponse` at `metadata_ready`, `pending_signature`, `pending_identity_review`, `certificating`, or `certificated`; throws `AssinafySDKError` on `failed`, `expired`, `rejected_by_signer`, `rejected_by_user`, or timeout; invalid intervals throw `ValidationError` |
| `downloadArtifact(documentId:artifact:)` | Account | `GET /documents/{documentId}/download/{artifact}` | Raw PDF/ZIP `Data` |
| `downloadArtifact(documentId:artifact:signerAccessCode:)` | Signer | `GET /documents/{documentId}/download/{artifact}?signer-access-code={code}` | Original PDF `Data`; other artifacts answer `403` with a signer code |
| `downloadThumbnail(documentId:)` | Account | `GET /documents/{documentId}/thumbnail` | Raw image `Data` |
| `downloadCertificatedThumbnail(documentId:)` | Account | `GET /documents/{documentId}/thumbnail?artifact=certificated` | Raw image `Data` |
| `downloadThumbnail(documentId:signerAccessCode:)` | Signer | `GET /documents/{documentId}/thumbnail?signer-access-code={code}` | Raw image `Data` |
| `downloadPage(documentId:pageId:)` | Account | `GET /documents/{documentId}/pages/{pageId}/download` | Raw image `Data` |
| `downloadCertificatedPage(documentId:pageId:)` | Account | `GET /documents/{documentId}/pages/{pageId}/download?artifact=certificated` | Raw image `Data` |
| `downloadPage(documentId:pageId:signerAccessCode:)` | Signer | `GET /documents/{documentId}/pages/{pageId}/download?signer-access-code={code}` | Raw image `Data` |
| `activities(documentId:)` | Account | `GET /documents/{documentId}/activities`; default first page of 20, newest first | `[DocumentActivity]` |
| `activities(documentId:params:)` | Account | Same path; required `ListParams` argument supports positive `page`, `per-page`, and `sort=id` or `-id` | `PaginatedResult<DocumentActivity>` with pagination headers |
| `cancel(documentId:)` | Account | `PUT /documents/{documentId}/cancel`; no body | Cancelled `DocumentDetails`; retains the document, files, and history |
| `delete(documentId:unassignedOnly:)` | Account | `DELETE /documents/{documentId}` with `unassigned_only=true` when enabled, no body | `Void` on `data: []`. Atomically refuses an assigned document with 409 `DocumentAssigned`. A pending scheduled send does not protect the document and fails if it is deleted. |
| `delete(documentId:)` | Account | `DELETE /documents/{documentId}` | Returns `Void` on `data: []`. Deleting an open request cancels it and notifies the signers. |
| `createFromTemplate(templateId:signers:options:accountId:)` | Account | `POST /accounts/{accountId}/templates/{templateId}/documents`; body below | `Document` -> `DocumentUploadResponse` |
| `estimateCostFromTemplate(templateId:signers:accountId:)` | Account | `POST /accounts/{accountId}/templates/{templateId}/documents/estimate-cost`; exact estimate body below | `CostEstimate` |
| `estimateCostFromTemplate(templateId:signers:requireSignatureImage:accountId:)` | Account | [Same POST with optional image requirement](PAYLOADS.md#request-35) | [CostEstimate](PAYLOADS.md#costestimate) |
| `estimateCostFromTemplate(templateId:signers:options:accountId:)` | Account | Same POST with the image and [signer privacy](#signer-privacy) settings of `CreateDocumentFromTemplateOptions` | [CostEstimate](PAYLOADS.md#costestimate) |
| `verify(signatureHash:)` | Public | `GET /documents/{signatureHash}/verify` | Projects `DocumentVerification.is_valid` to `Bool` |
| `verifyDetails(signatureHash:)` | Public | Same request | Full `DocumentVerification` |
| `isFullySigned(documentId:)` | Account | Local helper over `GET /documents/{documentId}` | `summary.completed_count >= summary.signer_count && signer_count > 0` |
| `getSigningProgress(documentId:)` | Account | Local helper over `GET /documents/{documentId}` | `SigningProgress(signed, total, pending, percentage)` from assignment summary |
| `listStatuses()` | Account | `GET /documents/statuses` | `[DocumentStatusInfo]` (`code`, `deletable`) |
| `getPublicInfo(documentId:)` | Public | `GET /public/documents/{documentId}` | [PublicDocument](PAYLOADS.md#publicdocument) -> `PublicDocumentInfo` with `id`, `name`, `pageCount` and `createdBy`; members the route does not send keep their defaults |
| `sendPublicSignToken(documentId:email:)` | Public | `PUT /public/documents/{documentId}/send-token`; required body `{ "channel": "email", "recipient": string }` | Returns `Void` after one request |
| `sendPublicSignToken(documentId:payload:)` | Public | Same `PUT` and body; `SendTokenPayload.channel` must be `.email` (other channels throw `ValidationError` before I/O) | `data: { "document": { "resource", "id", "name", "page_count", "created_by" }, "channel": "email", "recipient": string }` -> `SendTokenResponse` |
| `confirmSignerDataAndReturnSigner(documentId:signerAccessCode:payload:)` | Signer | `PUT /documents/{documentId}/signers/confirm-data?signer-access-code={code}`; body reads `email`, `whatsapp_phone_number`, `has_accepted_terms` | The confirmation answers no signer, so the SDK then reads `GET /signers/self` and returns that `Signer`. If only the read fails, the data is already confirmed: retry `signers.getSelf` |
| `confirmSignerData(documentId:signerAccessCode:payload:)` | Signer | Same request | Source-compatible overload that validates success and discards `data`; returns `Void` |

For document creation from a template, every signer requires `role_id` and either
an existing signer `id` or `email`. Email reuses a matching signer or creates one;
optional `name` and `whatsapp_phone_number` apply only to a newly created signer.
Other optional signer keys are `verification_method=Email|Whatsapp|DigitalCertificate|IdDocumentFaceMatchBasic`,
`notification_methods: [Email|Whatsapp]`, and positive `step`. Optional top-level
keys are `editor_fields: [{field_id, value}]`, `name`, `message`, `expires_at`,
`team_id`, `require_signature_image`, `hide_signers`, `hide_signer_count`,
`max_total_credits` and `tags`. `tags` are tag **names**; the API creates the ones the
workspace does not have. When supplied,
`notification_methods` accepts one value. An empty list or omitted channel lets the API infer delivery. Email and Whatsapp
verification require their matching notification; certificate and biometric
verification accept either notification channel.

Creation returns an `uploaded` document before background processing completes;
`assignment` can be null until it reaches `pending_signature`. Processing failures
produce `failed` without charging the document. Poll the document before reading
its assignment or signing links.

`DigitalCertificate` may be assigned only through a template with no placed
signer fields. The API derives a `collect` assignment from any such placement,
and certificate signers require the generated assignment to be `virtual`.

The template estimate accepts role and delivery settings. Its optional
`requireSignatureImage: Bool?` matches the creation setting without affecting cost.
Pass the creation `options` instead to include the signer privacy settings as well.

```json
{
  "require_signature_image": true,
  "signers": [
    {
      "role_id": "role_example_001",
      "verification_method": "Email",
      "notification_methods": ["Email"]
    }
  ]
}
```

Only `role_id` is required. Signer IDs, email, name, phone number, signing steps,
editor values, document metadata, expiry, and tags are not part of the estimate request.

For new email-token integrations, use the one-request `email:` overload. The
payload overload returns the typed email `SendTokenResponse` in the same request;
it rejects the WhatsApp channel before I/O. `ConfirmSignerDataPayload` omits every `nil` optional field and
emits `has_accepted_terms` only when `true`. The API ignores `full_name` and
`government_id`; update the workspace contact before assignment to change them.

## Assignments

Owner operations require account auth. Signing and decline operations require
signer auth.

| Async SDK method | Auth | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `list(params:accountId:)` | Account | `GET /assignments`; optional `page`, `per-page`, `sort=created_at\|expires_at\|id` (prefix `-` for descending); `accountId` is emitted from the explicit argument or client default on every host; required for API keys and session tokens, optional for OAuth tokens scoped to one workspace | `PaginatedResult<Assignment>` |
| `create(documentId:payload:)` | Account | `POST /documents/{documentId}/assignments`; exact body below | `Assignment` |
| `estimateCost(documentId:payload:)` | Account | `POST /documents/{documentId}/assignments/estimate-cost`; exact estimate body below | `CostEstimate` |
| `resetExpiration(documentId:assignmentId:newExpiresAt:)` | Account | `PUT /documents/{documentId}/assignments/{assignmentId}/reset-expiration`; canonical JSON `{ "expires_at": string }`; a blank value is rejected locally | Updated `Assignment` |
| `resetExpiration(documentId:assignmentId:expiresAt:)` | Account | Compatibility overload of the same `PUT`; sends `{ "expires_at": string\|null }`, including explicit JSON `null` when omitted | Updated `Assignment` |
| `resendNotification(documentId:assignmentId:signerId:)` | Account | `PUT /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/resend`; no body | `ResendNotificationResponse` |
| `estimateResendCost(documentId:assignmentId:signerId:)` | Account | `POST /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/estimate-resend-cost`; no body | Reminder shape `{total, breakdown, credit_balance, has_sufficient_credits}` decoded as `CostEstimate` |
| `sign(documentId:assignmentId:signerAccessCode:fields:)` | Signer | `POST /documents/{documentId}/assignments/{assignmentId}?signer-access-code={code}`; top-level JSON array of `{itemId, fieldId, pageId, value}` | Bare envelope; returns `Void`. Confirm virtual signer data first; an empty array is valid for virtual assignments. |
| `decline(documentId:assignmentId:signerAccessCode:reason:)` | Signer | `PUT /documents/{documentId}/assignments/{assignmentId}/reject?signer-access-code={code}`; JSON `decline_reason` | Bare envelope; returns `Void` |
| `listWhatsappNotifications(documentId:assignmentId:)` | Account | `GET /documents/{documentId}/assignments/{assignmentId}/whatsapp-notifications` | `[WhatsappNotification]` |

The full creation body is:

```json
{
  "method": "collect",
  "allow_handoff": true,
  "approvers": [{"id":"reviewer_001","verification_method":"Email"}],
  "require_scroll_to_end": true,
  "max_total_credits": 0,
  "signers": [
    {
      "id": "signer_example_001",
      "verification_method": "Email",
      "notification_methods": ["Email"],
      "step": 1
    }
  ],
  "entries": [
    {
      "page_id": "page_example_001",
      "fields": [
        {
          "signer_id": "signer_example_001",
          "field_id": "field_example_001",
          "display_settings": {
            "left": 72,
            "top": 144,
            "width": 320,
            "height": 48,
            "fontFamily": "Example Sans",
            "fontSize": 18,
            "backgroundColor": "#D5EBFF"
          }
        }
      ]
    }
  ],
  "message": "Please review the example document.",
  "expires_at": "2030-12-31T23:59:59Z",
  "reminder": "weekly",
  "copy_receiver_ids": ["signer_example_002"]
}
```

Virtual creation requires a nonempty `signers` array. For collect creation an empty Swift array omits `signers` so the API infers them from the fields. Each listed signer must own a field. Every explicit creation signer must
have `id`; descriptor fields are optional. `sign_as` is supplied
through `signerCapacities`. `entries` is required and
nonempty for `collect`. `display_settings` is a JSON object, never a JSON-encoded
string. Its required fields are `left`, `top`, `width`, `height`, and `fontSize`;
`fontFamily` and `backgroundColor` are optional. Coordinates are pixels in the
API's 150-DPI page image. `left` and `top` must be nonnegative; width, height,
and font size must be positive and the rectangle must fit the selected page.

`DigitalCertificate` signers require `method: virtual`. Certificate signing
completes the signer's virtual item through the hosted Web PKI flow; the ordinary
field-signing endpoint does not accept certificate signers, so a `collect`
assignment containing one cannot be completed. Both `create` and `estimateCost`
reject that combination before network I/O with `ValidationError` and the stable
field code `errors["method"] = "digital_certificate_requires_virtual_assignment"`.

For ordered assignments and templates, give every signer a positive step,
starting at 1 without gaps. Signers on the same step work in parallel, and a
certificate signer needs an exclusive step. Omit steps for parallel signing.

Set `CreateAssignmentPayload.reminder` or `CreateEnvelopePayload.reminder`
to `.daily` or `.weekly` for automatic email reminders on eligible plans.
Nil omits the field. The JSON adapters accept `"daily"` and `"weekly"`.
Each signer can receive up to five reminders, weekdays 09:00–18:00 São Paulo time,
counted from invitation or the last reminder. An envelope groups outstanding
documents into one reminder per signer. `stopReminders` stops automatic reminders.
Schedules retain the interval. Use `copyReceivers` to supply workspace signer IDs
for the completed copy. Requests encode `copy_receiver_ids`, responses contain
`copy_receivers` objects. JSON input also accepts the legacy `copy_receivers`
array of IDs and rejects conflicting lists.

Assignment estimates preserve `step` and `embedded` so the service checks certificate
isolation and embedding eligibility. IDs are included for approvals and two-capacity
signers. Estimates omit the message, expiry, reminder, image and scroll requirements,
spending ceiling and copy recipients. A virtual estimate requires a nonempty
`signers` array whose entries contain optional `verification_method`,
`notification_methods`, and `sign_as`; `{}` means the Email defaults. A collect estimate
needs signers too, and needs `entries` only when a contact signs in two capacities.
With approvers, at least one signer needs an ID. Template estimates keep `step` and
`embedded` as well.

```json
{
  "method": "virtual",
  "signers": [
    { "verification_method": "Email", "notification_methods": ["Email"] }
  ]
}
```

The assignment list operation accepts `page`, `per-page` and `sort`; leave generic
`ListParams.search` and `extra` unset unless the server supports the supplied values.
The workspace query key is camelCase `accountId`.
The SDK uses the explicit argument before `defaultAccountId`; OAuth may derive the
workspace from the access token when both are absent.

### Approvals and signer transfers

[Complete requests and response data](PAYLOADS.md#approvals-and-signer-transfers)

On paid plans, set `CreateAssignmentPayload.approvers` to a list of
`AssignmentApprover(id:verificationMethod:)`. Each contact must be distinct from
every signer and other approver. The method is `Email` by default or `Whatsapp`.
Supply at least one named signer, including in estimates. The API invites signers
only after all reviews pass. An approver can reject with `assignments.decline`
(`DeclineAssignmentPayload.declineReason` maps to `decline_reason`), which stops the document.
An approval records a decision and contributes no signature. A signing capacity
of `Approve` still requires a signature.

Set `allowHandoff: Bool?` on `CreateAssignmentPayload` or `CreateEnvelopePayload`
to permit a one-time transfer by an eligible verified signer. Nil omits the flag
and the server defaults to false. Estimates, creation, schedules and their JSON
adapters use `allow_handoff`. Approvers are available on individual assignments.
Embedded, certificate and biometric signers cannot transfer. A transfer covers
every eligible pending document for that signer in the envelope.

| Swift call | HTTP request | Result |
| --- | --- | --- |
| `signers.workflow(signerAccessCode:)` | `GET /signers/workflow`, no body | `SigningWorkflow` with `role` (`signer` or `approver`) and optional `handoff: SignerReplacementPreview?` |
| `signers.approve(signerAccessCode:scrolledToEnd:)` | `POST /signers/approve` with `{"scrolled_to_end":true}` after reading, default false | `Void` |
| `signers.handoff(signerAccessCode:payload:)` | `POST /signers/handoff` with `SignerHandoffPayload` | `Void`, old pending links expire |
| `assignments.previewSignerReplacement(documentId:signerId:)` | `GET /documents/{documentId}/signers/{signerId}/replacement`, no body | `SignerReplacementPreview` |
| `assignments.replaceSigner(documentId:signerId:payload:)` | `POST` to the same path with `ReplaceSignerPayload` | `Void`, existing signatures and placements remain |

The first three calls use only the `signer-access-code` query value. Read
`workflow` after verifying the participant. A null `handoff` means transfer is
unavailable. The last two calls require the sender's workspace credential.
The path identifies the outgoing signer. Preview `documents` contains ordered
`PendingSignatureDocument` values with `id` and `name`. Show the document list,
`channels` and immediate invitation `credits` (`NSDecimalNumber`) before confirmation.
A future signing step has no immediate charge. A signer handoff reports zero in
the preview and may still charge the workspace for the original invitation channel.

For either transfer, pass `preview.documentIds` unchanged and a nonblank plain-text
`reason` of up to 255 characters. Use `SignerHandoffPayload(documentIds:fullName:reason:email:whatsappPhoneNumber:)`
with the new recipient's contact detail for the original channel. The recipient
must verify independently. A sender uses `ReplaceSignerPayload(documentIds:signerId:reason:maxTotalCredits:)`
with an existing workspace contact. An omitted ceiling allows the calculated cost.
Zero forbids credit spending. For HTTP 409 refresh the preview and ask for confirmation
again. A missing pending participant returns 404. Closed signer access returns 410.

Objective-C completion selectors deliver on the main queue. Reads return the
model and error, and writes return only an error.

- `workflowWithSignerAccessCode:completion:`
- `approveWithSignerAccessCode:scrolledToEnd:completion:`
- `handoffWithSignerAccessCode:payload:completion:`
- `previewSignerReplacementWithDocumentId:signerId:completion:`
- `replaceSignerWithDocumentId:signerId:payload:completion:`

### Signer privacy

On a paid plan, set `hideSigners` so that signers cannot see each other. No other signer,
approver or copy receiver is named in the messages they get, in reads with a signer access
code, or in their certified copy. The sender is still named. Approvers, copy receivers and
the workspace get the whole document. `hideSignerCount` also withholds the number of
signers and requires `hideSigners`. Public verification then returns null counts, so
`DocumentVerification.signerCount` and `completedCount` are nil.

| Type | Settings |
| --- | --- |
| `CreateAssignmentPayload`, `CreateEnvelopePayload` | `hideSigners: Bool?`, `hideSignerCount: Bool?` |
| `AssinafyClient.UploadOptions`, `CreateDocumentFromTemplateOptions` | `hideSigners: NSNumber?`, `hideSignerCount: NSNumber?` |

Nil omits `hide_signers` and `hide_signer_count`. Scheduled sends and estimates use the same
values and the price does not change. Documents added to an envelope inherit its settings.
The settings cannot change after sending. A certificate signer is rejected locally, because
all certificate signatures share one file. A plan without the feature answers 403
`PlanRestricted`. Read the settings back from `Assignment.hideSigners` and
`Assignment.hideSignerCount`. The document's own text is not changed.

### Signature images

Set `requireSignatureImage` before sending a virtual assignment. The [assignment](PAYLOADS.md#request-4)
and [envelope](PAYLOADS.md#createenvelopepayload) payloads take `Bool?`.
`AssinafyClient.UploadOptions` and `CreateDocumentFromTemplateOptions` take an
`NSNumber?` Boolean. Nil omits `require_signature_image`. Explicit false stays false.
The setting carries through the JSON adapters and scheduled sends. Each document
added to an envelope inherits the envelope setting. A digital certificate needs no
drawn signature. Collect assignments already require an image.

Check the signer's `hasSignature` and `hasInitial` before signing. A previously saved
image counts. If needed, call `signers.uploadSignature` with the signer code, type
`.signature` or `.initial` and the chosen PNG or JPEG bytes. Uploading an image
replaces that type for future signatures across the signer's documents.
Use `reusePreference` to set or preserve their reuse choice. Never upload a certificate key.

On HTTP 400, handle `SignatureMissing` or `InitialsMissing` by collecting the missing
image. For `SignatureImageBlank` or `SignatureImageInvalid`, ask for a new image.
A missing required signature prevents the whole batch from signing. After the
upload, let the signer confirm the action again. See [the refusal and upload](PAYLOADS.md#signaturemissing).

### Scroll confirmation and signer access

Set `CreateAssignmentPayload.requireScrollToEnd` for immediate or scheduled
assignments. Omission leaves the API default. Fetch the open document with
`getSigningDocument(signerAccessCode:hasAcceptedTerms:expand:documentId:)` and
`expand: ["require_scroll_to_end"]`. When `DocumentDetails.requireScrollToEnd` is true,
wait until the signer reaches the last page's end before enabling signing.
The API rejects missing confirmation with `400 ScrollToEndRequired`.

| Swift method | Request and result | Objective-C selector |
| --- | --- | --- |
| `assignments.sign(documentId:assignmentId:signerAccessCode:fields:scrolledToEnd:)` | Same signing POST and [field array](PAYLOADS.md#request-24), returns `Void` | `signWithDocumentId:assignmentId:signerAccessCode:fields:scrolledToEnd:completion:` |
| `signers.signMultipleDocuments(signerAccessCode:documentIds:scrolledToEnd:)` | Same sign-multiple PUT and `document_ids`, returns `Void` | `signMultipleDocumentsWithSignerAccessCode:documentIds:scrolledToEnd:completion:` |

True adds `scrolled_to_end=true` alongside the signer code for **every** submitted
document. False or the original overload omits the assertion. Signer document lists
may include `is_readable`. If `DocumentDetails.isReadable` is false, direct the signer
to that document's own invitation to complete its required check.

Use `documents.search(search:status:sort:page:perPage:expand:accountId:)` with
`expand: ["awaiting_certification"]` to add that query to workspace search.
`DocumentListItem.awaitingCertification` is nullable. A true value means all
signers finished and certification is pending. The Objective-C selector is
`searchWithSearch:status:sort:page:perPage:expand:accountId:completion:`.

## Templates

All template methods require account auth.

| Async SDK method | Contract status | Exact request | Wire response and SDK result |
| --- | --- | --- | --- |
| `list(params: ListParams, accountId:)` | v1 operation with compatibility queries | `GET /accounts/{accountId}/templates`; use `search`, `page`, and `per-page`; generic `ListParams` also forwards nonempty `sort` and caller-defined `extra` | `PaginatedResult<TemplateListItem>` |
| `list(params: TemplateListParams, accountId:)` | v1 operation | Same path; `status`, `search`, comma-separated tag IDs as `tags`, `sort`, `page`, `per-page` and `expand=default_document_tags` | Same result |
| `moveToTeam(templateId:teamId:accountId:)` | OAuth `templates:write` | `PUT /accounts/{accountId}/templates/{templateId}/team`, [TeamDestination](PAYLOADS.md#teamdestination) | [Template](PAYLOADS.md#template) → `TemplateDetails` |
| `create(name:pdfData:accountId:)` | Compatibility endpoint | `POST /accounts/{accountId}/templates`; multipart required text part `name` and PDF part `file`; the SDK validates a nonblank name, PDF magic bytes, and the 25 MB limit | `TemplateDetails` |
| `get(templateId:accountId:)` | Compatibility endpoint | `GET /accounts/{accountId}/templates/{templateId}` | `TemplateDetails` |
| `update(templateId:payload:accountId:)` | Compatibility endpoint | `PUT /accounts/{accountId}/templates/{templateId}`; partial JSON `name`, `document_name`, `message` | Updated `TemplateDetails` |
| `delete(templateId:accountId:)` | Compatibility endpoint | `DELETE /accounts/{accountId}/templates/{templateId}` | Returns `Void` |

Filter with `status` or comma-separated `tags` (all must match). Sort by `name`
or `updated_at`, optionally prefixed with `-` for descending. A template creator
can move it into a team they belong to. Owners can move any template or pass nil
to send `team_id: null` and make it workspace-wide. Read `teamId` on list items
and details. New documents inherit the team, existing ones keep their filing.
Omit `team_id` or supply the same team when creating from a filed template.
The Objective-C selector is `moveToTeamWithTemplateId:teamId:accountId:completion:`.

## Tags

All tag methods require account auth. `TagListParams.expand` joins requested
fields with commas. `in_use`, `documents_count`, `templates_count` and
`default_for_templates_count` populate optional `Tag.inUse`, `documentsCount`,
`templatesCount` and `defaultForTemplatesCount`. Members without visibility
across all teams can receive 403.

| Async SDK method | Exact request | Wire response and SDK result |
| --- | --- | --- |
| `list(params:accountId:)` | `GET /accounts/{accountId}/tags`; optional `search` | `PaginatedResult<Tag>` |
| `create(_:accountId:)` | `POST /accounts/{accountId}/tags`; required `name`; optional nullable `color` (six hex digits, with or without input `#`) | `Tag` |
| `update(tagId:payload:accountId:)` | `PUT /accounts/{accountId}/tags/{tagId}`; partial `name`, nullable `color`; `clearsColor` sends `color: null`, and an empty `color` also clears it | Updated `Tag` |
| `delete(tagId:force:accountId:)` | `DELETE /accounts/{accountId}/tags/{tagId}`; optional query `force=true` | Documented `data.deleted: boolean`; SDK returns `Void` |
| `deleteAndReturnStatus(tagId:force:accountId:)` | Same request as `delete(tagId:force:accountId:)` | Canonical `data.deleted: boolean` -> `Bool` |
| `listDocumentTags(documentId:accountId:)` | `GET /accounts/{accountId}/documents/{documentId}/tags` | `[Tag]` |
| `listDocumentTags(documentId:expand:accountId:)` | Same route with `expand`, the usage counts accepted by `TagListParams.expand` | `[Tag]` with the requested counts |
| `replaceDocumentTags(documentId:tagIds:accountId:)` | `PUT` to the preceding collection. The API takes names, so the SDK first reads `GET /accounts/{accountId}/tags?page=N&per-page=50` and sends `{ "tags": [tag names] }`. An unknown ID throws `ValidationError` before any change. An empty array removes all tags without the lookup | `[Tag]` |
| `replaceDocumentTags(documentId:tagNames:accountId:)` | Same request with the names as given and no lookup; a name the workspace does not have becomes a new tag | `[Tag]` |
| `appendDocumentTags(documentId:tagIds:accountId:)` | `POST` to the document tag collection. The API takes names, so the SDK first reads `GET /accounts/{accountId}/tags?page=N&per-page=50` and sends `{ "tags": [tag names] }`. An unknown ID throws `ValidationError` before any change. At least one ID is required | `[Tag]` |
| `appendDocumentTags(documentId:tagNames:accountId:)` | Same request with the names as given and no lookup; a name the workspace does not have becomes a new tag | `[Tag]` |
| `detachDocumentTag(documentId:tagId:accountId:)` | `DELETE /accounts/{accountId}/documents/{documentId}/tags/{tagId}` | Documented `data.detached: boolean`; SDK returns `Void` |
| `detachDocumentTagAndReturnStatus(documentId:tagId:accountId:)` | Same request as `detachDocumentTag(documentId:tagId:accountId:)` | Canonical `data.detached: boolean` -> `Bool` |

A document write takes at most 1,000 tag names. When a write answers without the
updated tags, the SDK reads them from the document.

## Fields

Create and update a `choice` field using `choices` and `display` on the payload.
Use 2–20 distinct Windows-1252 texts of 1–100 characters, without surrounding
spaces, control characters, angle brackets or HTML entities. Display is `menu`
(default) or `radio`. `FieldDefinition` exposes both. Existing assignments keep
their original choices. Submit the exact selected text with `SignAssignmentField`.
Use `checked:` for a JSON Boolean (required checkboxes must be true), or
`number:` for an `NSDecimalNumber` or explicit null. The existing `value:` sends text.
Use `JSONValue` for typed validation before submission.

| Async SDK method | Exact request | Wire response and SDK result |
| --- | --- | --- |
| `create(_:accountId:)` | `POST /accounts/{accountId}/fields`; required `name`, `type`; optional `regex`, `is_required`, `is_active`, `choices`, `display` | `Field` -> `FieldDefinition` |
| `list(params:accountId:)` | `GET /accounts/{accountId}/fields`; optional `include_inactive`, `include_standard` | `PaginatedResult<FieldDefinition>` |
| `get(fieldId:accountId:)` | `GET /accounts/{accountId}/fields/{fieldId}` | `FieldDefinition` |
| `update(fieldId:payload:accountId:)` | `PUT /accounts/{accountId}/fields/{fieldId}`; partial `name`, `type`, nullable `regex`, `is_active`, `is_required`, `choices`, `display` | Updated `FieldDefinition` |
| `delete(fieldId:accountId:)` | `DELETE /accounts/{accountId}/fields/{fieldId}` | Documented `data: []`; returns `Void` |
| `validate(fieldId:value: String, signerAccessCode:accountId:)` | `POST /accounts/{accountId}/fields/{fieldId}/validate`; JSON `{ "value": string }`. Without `signerAccessCode` the workspace credential is sent; with one, only `signer-access-code` is sent (an empty code throws before I/O) | `FieldValidationResult` |
| `validate(fieldId:value: JSONValue, signerAccessCode:accountId:)` | Same path and query; `value` preserves its string, integer, unsigned integer, number, Boolean, object, array, or null JSON type | `FieldValidationResult` |
| `validateMultiple(items: [FieldValidateMultipleItem], signerAccessCode:accountId:)` | `POST /accounts/{accountId}/fields/validate-multiple`; nonempty top-level array of `{field_id: string, value: string}`; signer code handled as in `validate` | `[FieldValidationResult]`; each item also carries `field_id` |
| `validateMultiple(items: [FieldJSONValidationItem], signerAccessCode:accountId:)` | Same request with each `value: JSONValue`, preserving the JSON type | `[FieldValidationResult]` |
| `listFieldTypes()` | `GET /field-types` | `[FieldTypeInfo]` |

### Field request rules

- Create sends `is_active: false` when requested; `true` is omitted as the
  default.
- Update may send `type` and `is_required`. `clearsRegex` sends `regex: null`.
- `validate` and `validateMultiple` append `signer-access-code={code}` when a
  nonempty code is supplied.

## Webhooks

All webhook methods require account auth. A workspace has one endpoint, or up
to three on paid plans; `WorkspaceResponse.limits?.webhookEndpoints` exposes the
configured limit when returned. The `subscriptions` routes act on the oldest endpoint;
the `endpoints` routes manage each one.

| Async SDK method | Exact request | Wire response and SDK result |
| --- | --- | --- |
| `listEndpoints(accountId:)` | `GET /accounts/{accountId}/webhooks/endpoints`; scope `account:read` | `data: [WebhookEndpoint]`, oldest first -> `[WebhookEndpoint]` |
| `createEndpoint(_:accountId:)` | `POST /accounts/{accountId}/webhooks/endpoints`; required HTTPS `url`, `email`, `events`; optional `name`, `is_active` (default `true`), `signing_enabled` (default `false`); scope `webhooks:write` | `WebhookEndpoint`, including one-time `secret` when signing is enabled. `403` past the plan limit; `400` when another endpoint uses the URL |
| `getEndpoint(id:accountId:)` | `GET /accounts/{accountId}/webhooks/endpoints/{endpointId}`; scope `account:read` | `WebhookEndpoint` |
| `updateEndpoint(id:_:accountId:)` | `PUT /accounts/{accountId}/webhooks/endpoints/{endpointId}`; any nonempty subset of HTTPS `url`, `email`, `events`, `name`, `is_active`, `signing_enabled`; scope `webhooks:write` | Updated `WebhookEndpoint`. Enabling signing returns a newly generated secret once if none exists; disabling discards it |
| `deleteEndpoint(id:accountId:)` | `DELETE /accounts/{accountId}/webhooks/endpoints/{endpointId}`; scope `webhooks:write` | Documented `data: []`; returns `Void` |
| `signingSecret(endpointId:accountId:)` | `GET /accounts/{accountId}/webhooks/endpoints/{endpointId}/secret`; not available to OAuth applications | `data.secret` (`whsec_…`) -> `String`; `400` when signing is disabled |
| `rotateSigningSecret(endpointId:accountId:)` | `POST /accounts/{accountId}/webhooks/endpoints/{endpointId}/secret/rotate`; no body; scope `webhooks:write` | New `data.secret` -> `String`; the old secret stops working immediately |
| `rotateSigningSecret(endpointId:keepPrevious:accountId:)` | Same path; body `{ "keep_previous": bool }` | `WebhookSigningSecretRotation`; when true, `previousSecretExpiresAt` marks the 24-hour overlap |
| `register(_:accountId:)` | `PUT /accounts/{accountId}/webhooks/subscriptions`; required `events: [string]`, `is_active: boolean`, `url: HTTPS URI` (an HTTP URL is sent only when a preceding `GET` shows it is the one already stored), `email: email` | `WebhookSubscription` |
| `get(accountId:)` | `GET /accounts/{accountId}/webhooks/subscriptions` | `WebhookSubscription` |
| `delete(accountId:)` | Deprecated SDK alias for `PUT /accounts/{accountId}/webhooks/inactivate`; the API has no destructive subscription delete | Response discarded; returns `Void` |
| `inactivate(accountId:)` | `PUT /accounts/{accountId}/webhooks/inactivate`; no body | Documented updated `WebhookSubscription` is discarded; returns `Void` |
| `inactivateAndReturn(accountId:)` | Same request | Updated `WebhookSubscription` |
| `listEventTypes()` | `GET /webhooks/event-types` | `[WebhookEventTypeInfo]` |
| `listDispatches(params:accountId:)` | `GET /accounts/{accountId}/webhooks`; optional `event`, `endpoint_id`, `delivered=true\|false`, `from`, `to`, `page`, `per-page` | `PaginatedResult<WebhookDispatch>` |
| `retryDispatch(dispatchId:accountId:)` | `POST /accounts/{accountId}/webhooks/{historyId}/retry`; no body | New `WebhookDispatch` |

`from` and `to` are integer Unix timestamps. A dispatch's `http_status` is
nullable when no HTTP response was received; use `httpStatusCode` to preserve
that distinction. The deprecated `httpStatus` compatibility property maps null
to zero.

Ten consecutive failures pause automatic deliveries (`is_held: true`); scheduled
probes test recovery. Changing the URL or sending `is_active: true` lifts the pause.
Manual `retryDispatch` sends even while paused, and success lifts the pause.
`webhook_id` stays stable across attempts for one event and endpoint; `attempt`
starts at one, `kind` is `scheduled`, `probe`, or `manual`, and `will_retry` indicates
another server attempt. Unknown future kinds are preserved.

New or changed URLs require HTTPS and public DNS resolution. Private, loopback,
link-local and reserved destinations are rejected by the API. Deliveries do not
follow redirects; a 3xx response is a failure. Previously stored HTTP endpoints
remain available for exact-URL lookup and deletion.

### Verifying signed deliveries

Deliveries to an endpoint with `signing_enabled` carry the Standard Webhooks
headers `webhook-id`, `webhook-timestamp` and `webhook-signature`. On the
receiving server, verify the **raw** body:

```swift
let valid = WebhookSignature.verify(
    body: rawBody,
    id: headers["webhook-id"] ?? "",
    timestamp: headers["webhook-timestamp"] ?? "",
    signatureHeader: headers["webhook-signature"] ?? "",
    secret: endpointSecret            // "whsec_…"
)
```

`verify` computes HMAC-SHA256 of `{webhook-id}.{webhook-timestamp}.{body}`
with the base64 key after `whsec_`, accepts any matching space-separated
`v1,<base64>` entry using a constant-time comparison, and rejects timestamps
more than `tolerance` seconds (default `WebhookSignature.defaultTolerance`,
300) from `now`. Objective-C uses
`verifyBody:webhookId:timestamp:signatureHeader:secret:`.

A valid signature does not make a delivery unique. A retry, including
`retryDispatch`, carries the event's same `webhook-id`: skip IDs already processed
and answer them with a `2xx`. An event's `origin` has the same members as
`DocumentActivity.origin`, and its `ip` can be null.

## Request payload and parameter catalog

The operation tables define where each model is used. This catalog gives the
complete encoded shape for public request models and query containers.

### Authentication and account requests

- `LoginPayload`: required `email: string`, `password: string`.
- `SocialLoginPayload`: required `provider: "google"`, `token: string`,
  `has_accepted_terms: boolean`.
- `LinkSocialLoginPayload`: required `provider: "google"`, `token: string`.
- `ChangePasswordPayload`: required `email`, `password`, `new_password`.
- `RequestPasswordResetPayload`: required `email`.
- `ResetPasswordPayload`: required `email`, `new_password`; optional `token`.
- `UpdateNotificationPreferencesPayload`: any nonempty subset of the sixteen
  case-sensitive Boolean notification keys shown above. `nil` values are
  omitted and explicit `false` values are encoded.
- `CreateWorkspacePayload`: required `name`; optional
  `notification_sender_type` (`User` or `Account`), `primary_color` and
  `secondary_color` (six hex digits without `#`).
- `UpdateWorkspacePayload`: optional `name`, `notification_sender_type`, `require_mfa`,
  `primary_color` and `secondary_color` (six hex digits without `#`).
  `clearsPrimaryColor` and `clearsSecondaryColor` send `null`, which restores the default.
  Omitted keys remain unchanged.
- `delete(workspaceId:force:)`: always sends `{ "force": boolean }` in the
  `DELETE` body.
- `AccountStatsParams`: optional `granularity` (`monthly` or `daily`) and
  `month` (`YYYY-MM`).

### Signer and document requests

- `CreateSignerPayload`: required `full_name`; optional `email`,
  `whatsapp_phone_number` and `government_id` (four-argument initializer). The SDK rejects a blank name and validates a supplied
  email before searching or creating. With an email, creation first searches
  for and reuses an exact case-insensitive match.
- `UpdateSignerPayload`: partial `full_name`, `email`,
  `whatsapp_phone_number`, and `government_id`. The four-argument initializer
  is used when `government_id` is needed. Set `cancelPreviousLinks` when replacing the email
  or phone to send `cancel_previous_links: true`. Links already sent through that channel for
  certificate or biometric verification stop working and are replaced. Nothing is sent, so
  resend the invitation to deliver the new link. A signer who has already signed keeps theirs.
- `VerifyEmailPayload`: the initializer accepts `verificationCode` and
  `signerAccessCode`; JSON contains only `{ "verification-code": string }` and
  the access code is emitted only as a query parameter.
- `ConfirmSignerDataPayload`: optional `email` and `whatsapp_phone_number`;
  `has_accepted_terms: true` is encoded only when requested. Legacy `full_name`
  and `government_id` remain encodable but the API ignores them.
- `SignMultipleDocumentsPayload`: `{ "document_ids": [string] }`.
- `DeclineMultipleDocumentsPayload`: `{ "document_ids": [string],
  "decline_reason": string }`.
- `SendTokenPayload`: `{ "channel": "email", "recipient": string }`; both keys
  are required by the API and the recipient must be the signer's email.
- `DocumentUploadOptions(accountId:)` accepts an account override, `teamId`,
  `fileName` and `format: DocumentUploadFormat`. `fileName` becomes the document name
  signers see; the extension is added when missing and the default is `document`. Uploads use [multipart file parts](PAYLOADS.md#document-upload).
  Use `.pdf` (default), `.doc`, `.docx` or `.odt`. The SDK checks the file header
  and 25 MB limit. The API validates the contents and converts text documents
  to PDF. Wait for processing before using page IDs or downloading the PDF.
  Template files still require PDF.
- `DocumentListParams`: optional `status`, `method`, `search`, comma-separated
  tag IDs as `tags`, `envelopeId` (`envelope_id`), `sort`; positive `page` and
  `perPage` become `page` and `per-page`.
- `WaitUntilReadyOptions`: local finite positive `maxWaitSeconds` and
  `pollIntervalSeconds`; neither is sent to the API.
- `SignAssignmentField`: top-level signing arrays contain `itemId`, `fieldId`,
  `pageId`, and `value`. The initializer retains an optional `pageId` for source
  compatibility, but `sign(...)` requires all three IDs before sending.

### Assignment and template requests

- `CreateAssignmentPayload`: `method` (`virtual` or `collect`),
  `signers`, optional `entries`, `message`, `expires_at`, and
  `copy_receiver_ids`, `reminder`, `require_scroll_to_end`, `require_signature_image`, `hide_signers`, `hide_signer_count`, `approvers` and `allow_handoff`. `SignerReference.id` encodes only `id`;
  `SignerReference.signer(...)` and descriptor values
  may also encode `verification_method`, `notification_methods`, and positive
  `step`. Creation requires an ID for every signer. `embeddedSignerIds` adds
  `embedded: true`; `signerCapacities` adds `sign_as` by ID;
  `maxTotalCredits: Decimal?` adds `max_total_credits`.
- `AssignmentEntry`: `page_id` and nonempty `fields`. Every field encodes
  `signer_id`, `field_id`, and optional `sign_as`, `field_name`, `field_required` and `display_settings`.
  `AssignmentField.fieldName` (up to 255 characters, no HTML) and `fieldRequired` replace the
  definition's name and required setting on this document only. The API ignores both for
  `signature`, `initial` and `signatureDate` fields.
- `DisplaySettings`: required finite numeric `left`, `top`, `width`, `height`,
  and `fontSize`; optional `fontFamily`, `backgroundColor`. Left/top must be
  nonnegative and width/height/font size must be positive. The deprecated
  assignment-field initializer accepts a JSON string, decodes it locally to
  this object, and never sends a JSON-encoded string.
- `CreateAssignmentPayload.init(jsonData:)`: decodes the creation JSON shape,
  including descriptor signers and collect entries, for the `payloadJSON`
  Objective-C adapters. Unknown `method` values fail locally. Creation and
  estimation then apply the same validation as typed Swift requests. Malformed
  JSON or incompatible field types throw standard `DecodingError`; the completion
  adapter delivers it as an error on the main queue.
- `CreateAssignmentPayload.withSignerIds(...)`: local convenience constructor
  for virtual assignments using signer IDs. It performs no request itself.
- [Assignment estimates](PAYLOADS.md#request-5) retain steps, delivery, embedding,
  capacities and approval settings. Both methods require signers. Collect also requires entries.
- Expiration reset always sends `expires_at`; a date sets it and the `expiresAt:`
  overload sends explicit `null` to clear it.
- `TemplateSigner`: required `role_id`; document creation also requires an existing
  signer `id` or `email`. The email initializer accepts optional `name` and
  `whatsapp_phone_number` for a new signer. Other optional values are
  `verification_method`, `notification_methods`, and positive `step`.
  Verification and notification pairing follows the document-creation rules above;
  embedded signers accept only Email or Whatsapp verification.
  Template cost estimation removes all signer identity fields and steps.
  Use `TemplateSigner(roleId:email:name:whatsappPhoneNumber:verificationMethod:notificationMethods:step:)`
  for email lookup/creation; existing `id:` initializers remain available.
- `CreateDocumentFromTemplateOptions`: optional `team_id`, `name`, `message`,
  `expires_at`, `require_signature_image`, `hide_signers`, `hide_signer_count`, `max_total_credits`, nonempty `editor_fields`, and nonempty `tags`. Empty arrays are
  omitted. Each `TemplateEditorField` contains `field_id` and `value`:
  a string, or with `init(fieldId:number:)` a JSON number or `true` for a checked checkbox.
  Leave unchecked checkboxes out.
- `UpdateTemplatePayload`: partial `name`, `document_name`, and `message`.
- `TemplateListParams`: optional `status`, `search`, comma-separated tag IDs as
  `tags`, `sort`, `expand` (`default_document_tags`); positive `page` and `perPage`
  become `page` and `per-page`.

### Tag, field, webhook, and generic list requests

- `CreateTagPayload`: required `name`, optional nullable `color`. The SDK
  accepts six hexadecimal digits with or without a leading `#`.
- `UpdateTagPayload`: optional `name` and `color`; `clearsColor: true` sends
  `color: null`. At least one change is required.
- `TagListParams`: optional nonempty `search` and `expand`, `sort` (`name`, `created_at`,
  `updated_at`; `-` for descending), `page` and `perPage` (at most 50).
- Document tag replacement and append accept tag IDs or names and encode
  `{ "tags": [tag names] }`, resolving IDs to names first. Replacement accepts an empty list; append
  requires at least one ID.
- `CreateFieldPayload`: required `type`, `name`, and `is_required`; optional
  `regex`. `is_active` is omitted when true and sent as `false` when disabled.
- `UpdateFieldPayload`: partial `type`, `name`, `regex`, `is_required`, and
  `is_active`; `clearsRegex: true` sends `regex: null`.
- `FieldListParams`: `include_inactive` and `include_standard` Booleans.
- `FieldValidateMultipleItem`: `field_id` plus string `value`.
- `FieldJSONValidationItem`: `field_id` plus lossless `JSONValue`.
- `WebhookRegisterPayload`: required `url`, `email`, `events`, and `is_active`.
  Omitted `events` at initialization uses `WebhookEventType.defaultEvents`.
  The SDK requires an absolute HTTPS URL without user information, a valid email,
  and no blank event names. Stored HTTP URLs remain addressable for lookup and deletion.
- `CreateWebhookEndpointPayload`: required `url`, `email`, `events`,
  `is_active`, `signing_enabled`; optional `name`. Omitted `events` uses
  `WebhookEventType.defaultEvents`. URL, email and event validation match
  `WebhookRegisterPayload`.
- `UpdateWebhookEndpointPayload`: partial `url`, `email`, `events`, `name`,
  `is_active` and `signing_enabled` (`NSNumber` for the Booleans). At least one
  change is required; set values are validated like creation.
- `WebhookSigningSecretRotation`: new `secret` and nullable
  `previous_secret_expires_at` for an overlapping rotation.
- `VerifyMFAPayload`: required `mfa_token` and `code`.
- `ConfirmTOTPPayload`: required `id` and `code`; optional `password` and
  `reauth_code`.
- `MFAReauthPayload`: optional `password` and `code`; at least one nonblank
  value is required.
- `WebhookDispatchListParams`: positive `page` and `perPage`; optional `event`
  and `endpointId` (`endpoint_id`), `sort` (`created_at` or `delivered`; `-` for descending);
  `delivered` only when `hasDeliveredFilter`; positive Unix `from`/`to` only
  when `hasTimeFilter`.
- `ListParams`: positive `page` and `perPage`, nonempty `search` and `sort`, and
  sorted caller-defined `extra` entries. Each operation table states which of
  these values belongs to that route.

## `JSONValue`

`JSONValue` is a public, `Codable`, `Sendable`, and `Equatable` lossless JSON
container. Construct it with one of these `JSONValue.Storage` cases:

```swift
let count = JSONValue(.integer(42))
let unsigned = JSONValue(.unsignedInteger(42))
let ratio = JSONValue(.number(0.5))
let enabled = JSONValue(.bool(true))
let object = JSONValue(.object([
    "label": JSONValue(.string("Example")),
    "values": JSONValue(.array([count, ratio])),
]))
let empty = JSONValue(.null)
```

The storage cases are `string(String)`, `integer(Int64)`,
`unsignedInteger(UInt64)`, `number(Double)`, `bool(Bool)`,
`object([String: JSONValue])`, `array([JSONValue])`, and `null`. Codable
round-trips the corresponding JSON type. `stringValue` returns strings
unchanged, formats scalar values, serializes objects/arrays as JSON, and maps
`null` to the empty string. Prefer the typed JSON properties described below;
their legacy views use this conversion.

## Response model schemas

The following catalog is shared by the operation tables above. Names are JSON
wire names; `?` means nullable or conditionally present.

### Authentication schemas

- `AuthSession`: `access_token: string`, `user: AuthUser`,
  `accounts: [AuthAccount]`.
- `AuthUser`: `id: string`, `name: string`, `email: string`, `telephone?: string`,
  `government_id?: string`, `is_email_verified: boolean`, `is_mfa_enabled?: boolean`,
  `has_accepted_terms: boolean`, `created_at: date-time`,
  `language?: string` (email and push preference), `to_be_deleted_at?: date-time`. The SDK also tolerates the legacy optional
  `is_password_set` field.
- `AuthAccount` maps to `Account` with `id: string`, `name: string`, `roles: [string]`,
  `primary_color?: string` (primaryColor), `secondary_color?: string` (secondaryColor),
  `notification_sender_type?: User|Account` (notificationSenderType),
  `is_delete_allowed: boolean`, `require_mfa?: boolean`, `created_at: date-time`.
- `NotificationPreferences`: the sixteen Boolean keys listed in the authentication
  section. Missing keys default to `true`. Swift property names use lower camel case.
- MFA challenge: `{mfa_required: true, mfa_token: string, methods: [string]}` in place of `AuthSession`; surfaced as
  `MFARequiredError.mfaToken`.
- `MFAStatus`: `methods: [MFAMethod]`, `recovery_codes_remaining: integer`.
- `MFAMethod`: `id: string`, `type: string` (`Totp`), `label?: string`,
  `confirmed_at?: date-time`, `last_used_at?: date-time`.
- `TOTPEnrollment`: `id: string`, `secret: string` (base32),
  `provisioning_uri: string` (`otpauth://`).
- `EmailResponse`: `email: string`, `access_token?: string` (only after a password change made with a login token).
- `SelfResponse` contains `user: User` and `accounts: [Account]`. The decoder also
  accepts a direct user response, returning an empty accounts array.

### Account and statistics schemas

- `Account`: `resource: string`, `id: string`, `name: string`,
  `primary_color?: string`, `secondary_color?: string`,
  `notification_sender_type: User|Account`, `roles: [string]`,
  `is_delete_allowed: boolean`, `require_mfa?: boolean`, `created_at: date-time`,
  `limits?: {webhook_endpoints?: integer}`. `WorkspaceResponse.limits` and
  `WorkspaceListItem.limits` are optional `WorkspaceLimits`;
  `webhookEndpoints: NSNumber?` preserves an omitted limit. Account lists may omit it.
- `AccountTheme`: `account_name: string`, `primary_color: string`,
  `secondary_color?: string`, `logo: URL string`.
- `WorkspaceDeletionRestriction`: `code: ActivePaidSubscription|PendingDocuments`,
  `message: string`, `account_ids: [string]` from a failed delete envelope.
- `DocumentStatsRow`: `period: YYYY-MM|YYYY-MM-DD`,
  `documents_uploaded: integer`, `documents_sent: integer`,
  `signature_requests: integer`,
  `signature_requests_notification_bypass: integer`,
  `signature_requests_notification_email: integer`,
  `signature_requests_notification_whatsapp: integer`,
  `signature_requests_verification_bypass: integer`,
  `signature_requests_verification_email: integer`,
  `signature_requests_verification_whatsapp: integer`,
  `signature_requests_verification_digital_certificate: integer`,
  `signature_requests_viewed: integer`,
  `signature_requests_completed: integer`, and
  `documents_certified: integer`.

Notification channel totals can exceed `signature_requests` when more than one
channel was used. The four verification counters add to `signature_requests`.

### Signer schemas

- `Signer`: `resource?: string`, `id: string`, `full_name: string`,
  `email?: string`, `whatsapp_phone_number?: string`,
  `government_id?: string`, `has_accepted_terms: boolean`.
- `SignerSelf`: all `Signer` fields plus `has_signature: boolean`,
  `has_initial: boolean`, `is_signature_reusable: boolean`, `verification_method?: string`.
- `AcceptTermsResponse` is a source-compatible SDK view with `full_name`,
  `email`, and `has_accepted_terms`; the canonical bare response has no data,
  so the SDK synthesizes empty strings and `true`.
- `AssignmentSigner`: all `Signer` fields plus
  `verification_method?: string`, `notification_methods?: [string]`,
  `identity_verification_status?: string`, `step?: integer`, `notified?: boolean`, `completed?: boolean`, and
  `notification_history?: [NotificationHistoryEntry]`.
- `NotificationHistoryEntry`: `event: string`, `status: sent|delivered|opened|failed`,
  `error_code?: string`, `error_message?: string`, `sent_at?: date-time`,
  `failed_at?: date-time`, `delivered_at?: date-time`, `opened_at?: date-time`.

### Document schemas

- `Document`: `resource?: string`, `id: string`, `account_id: string`,
  `template_id?: string`, `name: string`, `status: string`,
  `artifacts: DocumentArtifacts`, `is_closed: boolean`,
  `signing_url: string`, `decline_reason?: string`, `declined_by?: Signer`,
  `verification_code?: string`, `verification_url?: string`, `has_contract?: boolean`,
  `tags: [{id: string, name: string}]`, `assignment?: Assignment`,
  `pages: [DocumentPage]`, `created_at: date-time`, `updated_at: date-time`.
  Signer-facing `GET /sign` and `GET /signers/{signerId}/document` can also return
  `current_signer?: Signer`, exposed as `DocumentDetails.currentSigner`.
- `DocumentArtifacts`: URL strings keyed by `original`, `thumbnail?`,
  `certificated?`, `certificate-page?`, `pades?`, and `bundle?`.
- `DocumentPage`: `id: string`, `number: integer`, `height: integer`,
  `width: integer`, `download_url: URL string`.
- `DocumentActivity`: `id: integer`, `event: string`, `message: string`,
  `payload?: object`,
  `origin?: {ip: string|null, user-agent: string, location?: RequestLocation}`,
  `created_at: date-time`. Swift callers receive lossless `payloadJSON` and
  `originJSON` values. The `payload` and `origin` properties are compatibility
  strings produced by `JSONValue.stringValue`.
- `RequestLocation`, inside `origin`: optional strings `city`, `region`,
  `region_code`, `postal_code`, `country`, `continent`, `latitude`, `longitude`,
  `timezone` and `metro_code`. This is personal data. Store only what you need.
- `DocumentVerification`: `hash: string`, `id?: string`,
  `agreement_code?: string` (printed on the document certificate), `status?: string`,
  `page_count?: string`, `signer_count?: string`, `completed_count?: integer`,
  `completed_at?: date-time`, `certificated_at?: date-time`, `erased_at?: date-time`, `verified_at: date-time`, `is_valid: boolean`,
  `message: string`. Unknown or invalid hashes return `is_valid: false` with
  the document-specific fields null.
- `DocumentStatus`: `code: string`, `deletable: boolean`.
- `SigningProgress` is SDK-derived, not a wire payload: `signed: integer`,
  `total: integer`, `pending: integer`, `percentage: number`.
- `SendTokenResponse` decodes the response `data`:
  `document: PublicDocumentInfo` (`id`, `name`, `pageCount`, `createdBy`),
  `channel: string`, `recipient: string`.

`DocumentUploadResponse` and `DocumentDetails` expose the full documented
`declined_by` signer as `declinedBySigner`. Their `declinedBy` property remains
a compact `DeclinedBySigner(id:fullName:email:)` compatibility projection.
`DocumentListItem` and `PublicDocumentInfo` expose the full signer directly as
`declinedBy`.

`PublicDocumentInfo`, `DocumentDetails`, `DocumentUploadResponse`, and
`DocumentListItem` are typed views of the `Document` wire object. They preserve
the rich pages, assignment, artifacts, tags, decline, lifecycle, and timestamp
fields instead of reducing the public response to a summary. Compatibility-only
fields such as `downloadUrl`, `downloadFinalUrl`, `createdBy`, or a derived
`pageCount` are optional and may be absent. All four views expose optional
`verificationCode`, `verificationURL`, and `hasContract: NSNumber?`; missing or
null contract state remains unknown rather than becoming false.

### Assignment and cost schemas

- `Assignment`: `resource: string`, `id: string`, `sender_email: string`,
  `document_id?: string`, `created_at?: date-time`,
  `method: virtual|collect`, `expires_at?: date-time`, `message?: string`,
  `signers: [AssignmentSigner]`, `copy_receivers: [Signer-compatible object]`,
  `items: [AssignmentItem]`, `summary: AssignmentSummary`,
  `signing_urls: [SigningUrl]`. `hide_signers` and `hide_signer_count` are present only
  when true; `hideSigners` and `hideSignerCount` are otherwise false.
- `AssignmentItem`: `id: string`, `page?: DocumentPage`, `signer: object`,
  `field?: Field`, `field_name?: string` (this document's name for the field), `display_settings?: DisplaySettings|legacy value`,
  `value?: any`, `completed: boolean`. Swift callers receive lossless
  `valueJSON`; `value` is its compatibility string view.
- `AssignmentSummary`: `signer_count: integer`, `completed_count: integer`,
  `signers: [Signer-compatible object]`.
- `SigningUrl`: `signer_id: string`, `url: URL string|null`, optional `embedded: boolean`. Use the optional Swift `signingURL`; legacy `url` is empty when null.
- `DisplaySettings`: required numeric `left`, `top`, `width`, `height`,
  `fontSize`; optional string `fontFamily`, `backgroundColor`.
- `ResendNotificationResponse`: `is_sent: boolean`, `document_id: string`,
  `signer_id: string`, optional `envelope_id: string` for group reminders.
- `WhatsappNotification`: `sent_at: date-time`, `header: string`, `body: string`,
  `buttons: [{text: string}]`, `phone_number: string`, `signer_id: string`.
  `sentAtString: String?` retains the ISO-8601 value; the compatibility `sentAt: Int`
  derives Unix seconds, or zero when absent. Legacy numeric timestamps also decode.
- `CostEstimate`: `documents: integer`, `credits: number`,
  `needs_extra_document: boolean`, `extra_document_cost: number`,
  `total_credits: number`, `breakdown: [CostEstimateBreakdownItem]`,
  `document_balance: number|null`, `credit_balance: number|null` (null when the account is not limited;
  the typed properties then read `0` and `raw` keeps the null),
  `has_sufficient_resources: boolean`,
  `blocking_reason?: PendingPayment|InsufficientDocuments|InsufficientCredits`,
  `message?: string`.
- Reminder estimates use `total: number`, `breakdown: [{code, name, cost}]`,
  `credit_balance: number|null`, and `has_sufficient_credits: boolean`.
  `estimateResendCost` returns `CostEstimate`: `totalCredits` reads `total`, and
  `hasSufficientResources` / `hasSufficientBalance` read `has_sufficient_credits`.
  A null balance means unlimited credits and remains `NSNull` in `raw`; the numeric
  compatibility `creditBalance` is zero. Use the sufficiency flag for decisions.
- `CostEstimateBreakdownItem`: `code: string`, `name: string`, `cost: number`,
  `quantity: integer`, `unit_cost: number`; reminder estimates omit the last two,
  whose compatibility properties default to zero.

`CostEstimate.documentCount` is the integer projection of the current
`documents` field. The `documents: Double`, `estimatedCost`,
`hasSufficientBalance`, and `raw` properties remain available for compatible
payloads. Current decisions should use `documentCount`,
`hasSufficientResources`, and `blockingReason`.

### Template and tag schemas

- `Template`: `resource: string`, `id: string`, `name: string`,
  `document_name?: string`, `message?: string`, `status: string`,
  `pages: [TemplatePage]`, `roles: [TemplateRole]`,
  `tags: [{id: string, name: string}]`,
  `default_document_tags: [{id: string, name: string}]`,
  `created_at: date-time`, `updated_at: date-time`.
- `TemplatePage`: `id: string`, `number: integer`, `height: integer`,
  `width: integer`, `download_url: URL string`,
  `fields: [TemplateFieldPlacement]`.
- `TemplateFieldPlacement`: `id: string`, `field_id: string`,
  `role_id: string`, `label: string`, `display_settings: any`,
  `created_at: date-time`, `updated_at: date-time`. Swift callers receive
  lossless `displaySettingsJSON`; `displaySettings` is its compatibility string
  view.
- `TemplateRole`: `id: string`, `name: string`, `assignment_type: string`,
  `created_at: date-time`, `updated_at: date-time`.
- `Tag`: `resource: string`, `id: string`, `name: string`, `color?: string`,
  `created_at: date-time`, `updated_at: date-time`.

Template list items may omit `default_document_tags`; compatible single-template
responses can include them. The SDK also tolerates optional `account_id` fields.

### Field schemas

- `Field`: `resource: string`, `id: string`, `name: string`, `type: string`,
  `regex?: string`, `is_pre_defined: boolean`, `is_active: boolean`,
  `is_required: boolean`, `is_standard: boolean`, `is_read_only: boolean`,
  `is_visible: boolean`, `choices?: [string]`, `display?: string`.
- `FieldValidation`: `type: string`, `success: boolean`,
  `error_message: string`; validate-multiple results additionally contain
  `field_id: string`.
- `FieldType`: `type: string`, `name: string`.
- `FieldValidateMultipleItem`: `field_id: string`, `value: string`.
- `FieldJSONValidationItem`: `field_id: string`, `value: JSONValue`.

### Webhook schemas

- `WebhookSubscription`: `events: [string]`, `is_active: boolean`,
  `is_held: boolean`, `held_since?: integer` Unix seconds,
  `url?: URL string`, `email?: string`, `updated_at?: date-time`. The SDK also
  tolerates extension/legacy `id` and `created_at` fields.
- `WebhookEndpoint`: `id: string`, `name?: string`, `url: string`,
  `email: string`, `events: [string]`, `is_active: boolean`,
  `signing_enabled: boolean`, `is_held: boolean`, `held_since?: integer` Unix seconds,
  `created_at: date-time`, `updated_at: date-time`;
  `secret?: string` is returned once when creation or update generates a secret.
  Both endpoint and subscription expose `isHeld: Bool` (false if absent) and
  `heldSince: NSNumber?` (nil if missing or null).
- `WebhookEventType`: `id: string`, `description: string`.
- `WebhookDispatch`: `resource: string`, `id: string`, `event: string|null` (null maps to an empty string),
  `activity_id?: integer` (null maps to the legacy `activityId: 0`), `endpoint?: URL string`, `endpoint_id?: string`,
  `webhook_id?: string`, `attempt?: integer`, `kind?: string`, `will_retry: boolean`,
  `payload?: object`, `duration_ms?: integer`,
  `delivered: boolean`, `http_status?: integer`, `response_body?: string`,
  `error?: string`, `created_at: date-time`, `updated_at: date-time`.
  `payloadJSON` is the lossless Swift value; `payload` is a Foundation
  dictionary compatibility view. `httpStatusCode` preserves a missing/null
  status; deprecated `httpStatus` maps it to zero. `webhookId: String?`,
  `attempt: NSNumber?`, `kind: String?`, and `willRetry: Bool` expose retry metadata;
  omitted `will_retry` defaults false.

The contract event constants on `WebhookEventType` are:

| Swift constant | Wire event |
| --- | --- |
| `documentContractUpdated` | `document_contract_updated` |
| `documentContractRenewalNotice` | `document_contract_renewal_notice` |
| `documentContractExpiring` | `document_contract_expiring` |
| `documentContractExpired` | `document_contract_expired` |
| `documentContractRenewed` | `document_contract_renewed` |
| `documentContractTerminated` | `document_contract_terminated` |
| `documentContractAmended` | `document_contract_amended` |
| `documentContractAmendmentUpdated` | `document_contract_amendment_updated` |

## Shared public utilities and enums

- `PaginatedResult<T>(data:meta:)` stores a result array and optional
  `PaginationMeta`. Its `currentPage`, `lastPage`, `perPage`, and `total`
  properties are decoded from response headers by SDK list methods.
- `Logger` requires `debug(_:context:)`, `info(_:context:)`,
  `warn(_:context:)`, and `error(_:context:)`, each with a message and
  `[String: Any]` context. Protocol-extension overloads `debug(_:)`,
  `info(_:)`, `warn(_:)`, and `error(_:)` supply an empty context.
  `NoopLogger()` implements all four by discarding the event.
- `AssignmentMethod` maps `.virtual` / `.collect` to `virtual` / `collect`.
  `init(string:)` treats only `collect` as collect and otherwise returns
  virtual.
- `SignerVerificationMethod` encodes `.email`, `.whatsapp`, and
  `.digitalCertificate` as `Email`, `Whatsapp`, and `DigitalCertificate`.
  Biometric assignments use the raw-string `IdDocumentFaceMatchBasic` form to
  preserve exhaustive switches over this enum.
  `SignerNotificationMethod` encodes `.email` and `.whatsapp` the same way.
  `SignerReference.signer(id:verification:notifications:step:)` and
  `TemplateSigner(roleId:id:verification:notifications:step:)` take these
  typed values; the raw-`String` forms remain for values added to the API after
  an SDK release. Reading a signer back, `Signer.verification` and
  `Signer.notifications` return the typed values and drop anything unknown
  rather than failing to decode.
  - `Email` is the default and is free.
  - `Whatsapp` bills the plan price for the required notification channel and is
    available on paid subscriptions only.
  - `DigitalCertificate` has the signer sign with their own ICP-Brasil
    certificate — **A1** (a software file) or **A3** (a smart card or USB
    token), both presented through the Web PKI browser extension, producing a
    qualified PAdES signature. It requires the Digital Certificate feature, a
    CPF or CNPJ in the signer's `government_id`, and that the signer be alone
    in their step. The assignment must be `virtual`; it bills 0.45 credits plus
    its notification. A CPF requires that person's certificate
    (an e-CPF, or an e-CNPJ naming them as legal representative); a CNPJ
    requires an e-CNPJ for that company. The signing handshake itself happens
    in the browser and is not wrapped by this SDK.
- `DocumentArtifactName` path values are `original`, `certificated`,
  `certificate-page`, `pades`, and `bundle`.
- `SignatureType` path/query values are `signature` and `initial`.
- `SendTokenChannel.email` encodes `email`, the only channel `send-token`
  accepts; the deprecated `.whatsapp` is rejected before I/O.
- `NotificationSenderType.user` and `.account` encode `User` and `Account`.
- `DocumentStatus` maps `uploading`, `uploaded`, `metadata_processing`,
  `metadata_ready`, `pending_signature`, `expired`, `certificating`,
  `certificated`, `rejected_by_signer`, `rejected_by_user`, and `failed`.
  Unknown strings decode to `.unknown`; `stringValue` performs the reverse
  mapping. `pending_identity_review` remains available in document `statusString` and maps
  to `.unknown` in the existing enum; readiness polling recognizes the raw status.
- `WebhookEventType` provides constants for `document_uploaded`,
  `document_metadata_ready`, `document_prepared`, `assignment_created`,
  `document_ready`, `signature_requested`, `signer_created`,
  `signature_reminder_sent`, `signature_request_delivery_failed`,
  `signature_request_delivered`, `signature_request_opened`, `document_expiring`,
  `document_expired`, `document_approved`, `approval_rejected`,
  `signer_handoff`, `signer_replaced`,
  `signer_email_verified`, `signer_whatsapp_verified`,
  `signer_data_confirmed`, `signer_viewed_document`,
  `signer_signed_document`, `signer_rejected_document`,
  `user_rejected_document`, `document_processing_failed`, `template_created`,
  `template_processed`, `template_processing_failed`, `signer_identity_verified`,
  `signer_identity_verification_failed`, `signer_identity_review_required`,
  `signer_identity_review_approved`, and `signer_identity_review_rejected`. `defaultEvents`
  contains document ready/prepared, signer signed/rejected, and document
  processing failed.

## High-level and transport async methods

`client.uploadAndRequestSignatures(documentData:options:accountId:)` is a
sequential convenience workflow, not a server-side transaction. It validates
that at least one signer exists and validates every signer name/email before any
upload, then:

1. calls `documents.upload`;
2. calls `documents.waitUntilReady`;
3. creates or reuses each signer one at a time; and
4. calls `assignments.create` with a virtual assignment.

It returns `(document: DocumentUploadResponse, assignment: Assignment)`. There
is no rollback endpoint: a failure after upload can leave a document or signer
that the caller may choose to clean up.

`AssinafyClient.UploadOptions(signers:)` requires the signer array and exposes
mutable `format`, `fileName`, `teamId`, `message`, `expiresAt`, `requireSignatureImage`, `hideSigners`, `hideSignerCount` and `accountId` overrides.
Objective-C uses `SignerInput` and `UploadOptions` directly. The completion receives the
[uploaded document](PAYLOADS.md#document) and [assignment](PAYLOADS.md#assignment)
on success, or an error on failure.

```objc
SignerInput *input = [[SignerInput alloc] initWithName:@"Signer" email:@"signer@example.invalid"];
UploadOptions *options = [[UploadOptions alloc] initWithSigners:@[input]];
options.requireSignatureImage = @YES;
[client uploadAndRequestSignaturesWithDocumentData:pdf options:options accountId:nil
    completion:^(DocumentUploadResponse *document, Assignment *assignment, NSError *error) {
        if (error) { NSLog(@"%@", error.localizedDescription); return; }
        NSLog(@"%@", assignment.methodString);
    }];
```

`AssinafyClient.SignerInput(name:email:)` requires both values and exposes an
optional mutable `whatsappPhoneNumber`. The workflow rejects an empty signer
array, invalid names/emails, and duplicate case-insensitive emails before the
upload begins.

### Low-level request and transport API

`HTTPMethod` exposes `.get`, `.post`, `.put`, `.patch`, and `.delete`.
`APIRequest` is immutable and has these public constructors:

Request and response models with custom `Codable` behavior expose the standard
`encode(to:)` protocol witness. Callers normally use `JSONEncoder`; those
implementations produce the exact wire keys and compatibility rules in the
payload catalog above.

| Constructor | Result |
| --- | --- |
| `init(method:path:queryItems:body:contentType:)` | Raw request descriptor; defaults to no query/body, `application/json`, and `credential: .workspace`. |
| `init(method:path:queryItems:body:contentType:credential:)` | Same, with an explicit `APIRequest.Credential`. |
| `get(_:queryItems:)` | `GET` with optional query and no body. |
| `delete(_:queryItems:)` | `DELETE` with optional query and no body. |
| `delete(_:body:)` | `DELETE` with a JSON-encoded `Encodable` body. |
| `post(_:body:)` / `post(_:)` | `POST` with a JSON body or no body. |
| `put(_:body:)` / `put(_:)` | `PUT` with a JSON body or no body. |
| `put(_:body:queryItems:)` | `PUT` with both JSON body and query. |
| `patch(_:body:)` / `patch(_:)` | `PATCH` with a JSON body or no body. |

The generic body factories throw the underlying encoding error. JSON keys are
sorted for deterministic output. `APIResponse(data:headers:statusCode:)` stores
raw bytes, all response headers, and the HTTP status.

Every `APIRequest` carries an `APIRequest.Credential`, which decides whether the
transport may attach the workspace credential:

| Value | Meaning |
| --- | --- |
| `.workspace` | Send the configured `Authorization` or `X-Api-Key` header. The default for every constructor and factory. |
| `.withheld` | Send no workspace credential. |

`withoutWorkspaceCredential()` returns a copy with `.withheld` and every other field
unchanged. The SDK applies it to each operation the v1 OpenAPI document declares
as **Public** (`security: []`) or **Signer** (`security: [signerAccessCode]`) —
the operations marked Public or Signer in the tables above.

`HTTPClientProtocol.perform(_:)` is the public transport seam. The built-in
`URLSessionHTTPClient(baseURL:defaultHeaders:timeout:)` uses an ephemeral
session with cookies and URL caching disabled that requires TLS 1.2 or newer.
It never retries a request. Its initializer validates an
absolute HTTPS base URL without credentials/query/fragment and a finite,
positive timeout. The overload with `maximumResponseSize` sets a positive byte
ceiling; the default is 50 MiB. Response chunks that would cross the ceiling,
or a larger advertised `Content-Length`, cancel the transfer and produce a
`NetworkError`. `perform(_:)` resolves the request path against that base,
applies the default headers — withholding `Authorization` and `X-Api-Key`
(matched case-insensitively) when the request's credential is `.withheld` — returns
only 2xx responses, maps non-2xx responses to `APIError`, maps `URLError`
failures to `NetworkError`, and preserves transport cancellation as
`CancellationError`.

### Redirect policy

`urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)`
is the transport's public `URLSessionTaskDelegate` entry point and applies the
following policy.

Redirect destinations containing a username or password are always refused.
Other same-origin redirects preserve the redirected request. Origin equality
uses scheme, case-insensitive host, and effective port (`443` for HTTPS, `80`
for HTTP). A cross-origin redirect is accepted only when all of these are true:

- the destination is HTTPS;
- the redirected method is `GET` or `HEAD`; and
- there is no body or body stream.

For accepted cross-origin redirects the transport preserves only `Accept`,
`Accept-Encoding`, `Accept-Language`, `Range`, `If-Range`, and `User-Agent`
(case-insensitive). It strips `Authorization`, `Proxy-Authorization`,
`X-Api-Key`, `Cookie`, and every unknown custom header. HTTP downgrades,
credential-bearing destination URLs, and cross-origin body redirects are
refused.

`POST /oauth/token` and `POST /oauth/revoke` bypass this policy and refuse
every redirect, because their body carries a code or token: the `3xx` itself
becomes the response and is thrown as `APIError`.

## Errors

### API error payload

Use `APIError.code` for a stable, optional refusal code and `message` for display.
`fieldErrors: [APIFieldError]` preserves the order of valid `errors` entries.
Each has `field: String?`, `code: String` and `message: String`. A nil field refers to
the request as a whole. Nested fields use paths such as `address.line1` or `user_ids[0]`.
Missing details yield an empty array. The raw payload remains in `responseData`.
See [validation errors](PAYLOADS.md#errorenvelope) and [multiple fields](PAYLOADS.md#contractinputerror).

On `429 FreePlanEmailLimit`, use `retryAfter` to show when the daily allowance resets.
`429 FreePlanEmailLimitExceeded` means one send needs more emails than a whole day
allows: send to fewer signers instead of retrying. A successful estimate does not reserve email capacity.
For `403 PlanRestricted`, check the workspace plan before offering the action again.

A refusal can include a code without field errors.

```json
{
  "status": 400,
  "message": "A signature image is required.",
  "code": "SignatureMissing",
  "data": null
}
```

`status` mirrors the HTTP status and `data` is a nullable object. Workspace
deletion can additionally include a top-level payload:

```json
{
  "status": 400,
  "message": "Cannot delete while restrictions are active.",
  "data": null,
  "restrictions": [
    {
      "code": "ActivePaidSubscription",
      "message": "Account has an active paid subscription.",
      "account_ids": ["account_example_001"]
    }
  ]
}
```

The OpenAPI response component called `ValidationError` is attached to `400`
operations even though that component's embedded status example is `422`.
Applications should use `APIError.statusCode`, which comes from the actual HTTP
response. The SDK's separate local `ValidationError` bridges to code `422` and
does not imply that the server returned HTTP 422.

Any operation can answer these statuses. Every non-2xx answer throws `APIError`.

| Status | Meaning |
| --- | --- |
| `400` | A refused value or a state the caller can correct. Read `code` and `fieldErrors`. |
| `401` | Missing, invalid or expired credential or signer access code. |
| `403` | The plan, role, OAuth scope or signer does not allow the operation. |
| `404` | The resource does not exist or is not visible to this credential. |
| `409` | The current state conflicts with the operation. Read it again before deciding. |
| `410` | A signer access code closed 30 minutes after its signer finished, an erased document, or a spent embed session. |
| `415` | The uploaded file is not a PDF, DOC, DOCX or ODT. |
| `416` | A `Range` header outside the file. The SDK does not send one. |
| `429` | A rate or email limit. Wait for `retryAfter`. |
| `503` | A page render or the free plan's email limit check is busy. For a resend, the attempt still counts. |

### Refusal codes

| Status | `APIError.code` | Next action |
| --- | --- | --- |
| `400` | `SignerDataUnconfirmed` | Call `documents.confirmSignerData`, then retry. |
| `400` | `EmailVerificationRequired`, `WhatsappVerificationRequired` | Ask for the code and call `signers.verifyEmail`. |
| `400` | `IdentityVerificationRequired` | Finish the identity check with `signers.startIdentityVerification`. |
| `400` | `TermsNotAccepted` | Call `signers.acceptTerms` after consent. |
| `400` | `DigitalCertificateRequired` | Open the signing page. This signer uses a certificate. |
| `400` | `SignatureMissing`, `InitialsMissing` | Collect the image with `signers.uploadSignature`, then ask for confirmation again. |
| `400` | `SignatureImageInvalid`, `SignatureImageBlank` | Ask for another PNG or JPEG. |
| `400` | `ScrollToEndRequired` | Send `scrolledToEnd: true` once the signer reaches the end. |
| `400` | `InsufficientDocuments`, `InsufficientCredits` | Offer more documents or credits. Do not retry. |
| `400` | `InvalidEmail` | Ask for another address. The message can suggest a correction. |
| `403` | `PlanRestricted` | Offer the upgrade. Do not retry. |
| `403` | `FreePlanSignerLimit` | Send to fewer signers or offer the upgrade. |
| `403` | `InactiveWorkspaceMember` | Read `workspaces.list` again. |
| `403` | `UserInactive` | The user was deactivated and cannot sign in. |
| `403` | `InsufficientScope` | Read `insufficientScope` and ask for consent again. |
| `409` | `DocumentNotReady` | Preparation, identity review or certification is running. Read the status. |
| `409` | `DocumentClosed`, `EnvelopeClosed` | It does not open again. Do not retry. |
| `409` | `DocumentAssigned` | `unassignedOnly` found an assignment. Nothing was deleted. |
| `409` | `EnvelopeOpen` | Cancel the envelope before deleting it. |
| `409` | `CreditCeilingExceeded` | The cost is above `maxTotalCredits`. Estimate again. |
| `409` | `IdempotencyKeyInUse` | The first request is still running. Retry the same request shortly. |
| `409` | `TagInUse` | Detach the tag or delete with `force: true`. |
| `409` | `ContractChanged` | Read the contract again. |
| `409` | `OwnerMfaRequired` | The owner enables two-factor authentication first. |
| `409` | `embed_origins_missing` | Register an origin with `workspaces.addEmbedOrigin`. |
| `409` | `document_not_ready` | Retry the embed session shortly. |
| `409` | `document_unavailable`, `already_signed` | The signer cannot sign now or has finished. |
| `410` | `embed_session_invalid` | Mint a new embed session. |
| `429` | `FreePlanEmailLimit` | Wait for `retryAfter`. |
| `429` | `FreePlanEmailLimitExceeded` | Send to fewer signers at a time. |

`signers.verifyEmail` answers `409` without a code when the signer was replaced or
their contact changed meanwhile. The previous code no longer counts. Unknown codes
can appear, so handle them by status.

### Swift and Objective-C error types

| Swift error | When thrown | Important properties | `NSError` bridge |
| --- | --- | --- | --- |
| `APIError` | Non-2xx HTTP, or a response envelope whose `status` is outside 200...299 | `statusCode`, `code`, `fieldErrors`, `message`, raw `responseData`, `context`, `workspaceDeletionRestrictions`, `oauthError`, `insufficientScope`, `rateLimitLimit`, `rateLimitRemaining`, `rateLimitReset`, `retryAfter` (from `X-Rate-Limit-Limit`, `X-Rate-Limit-Remaining`, `X-Rate-Limit-Reset`, and `Retry-After` on `429`) | Domain `ASFErrorDomain.api`; code is HTTP status; `userInfo["code"]`, `userInfo["fieldErrors"]`, `userInfo["responseData"]`, the raw `WWW-Authenticate` challenge as `userInfo["wwwAuthenticate"]`, the scope a `403` `insufficient_scope` challenge names as `userInfo["insufficientScope"]`, and integer `rateLimitLimit`, `rateLimitRemaining`, `rateLimitReset`, `retryAfter`, each when present. |
| `ValidationError` | Invalid local configuration, identifier, account resolution, payload, PDF/signature-image bytes, or helper option | `message`, field-level `errors`, `context` | Domain `ASFErrorDomain.validation`; code `422`; `userInfo["errors"]`. |
| `NetworkError` | URL loading failed before a valid HTTP response, or response was not HTTP | `message`, `underlyingError` | Domain `ASFErrorDomain.network`; code is the underlying `URLError.Code`, otherwise `notConnectedToInternet`; includes `NSUnderlyingErrorKey`. |
| `AssinafySDKError` | Missing/undecodable success data, polling timeout/terminal state, failed post-delivery lookup, or another SDK contract failure | `message`, structured `context`, `underlyingError` | Domain `ASFErrorDomain.sdk`; code `-1`; context is merged into `userInfo`; includes `NSUnderlyingErrorKey` when present. |
| `CancellationError` | Swift task or URL loading cancellation | Standard Swift cancellation | Preserved without wrapping. |

The public constructors are
`APIError(statusCode:message:responseData:)`,
`ValidationError(_:errors:)`,
`NetworkError(_:underlyingError:)`, and
`AssinafySDKError(_:context:underlyingError:)`. All SDK-defined error types
conform to `AssinafyErrorProtocol`, which exposes `message` and `context`.

A malformed envelope cannot fall through to flat-object decoding.
Typed methods require decodable success `data`; a successful envelope without
it throws `AssinafySDKError`. List methods require an array. `Void` methods
accept an empty or non-JSON 2xx body and reject a JSON envelope carrying a
non-2xx `status`. Binary methods return the 2xx bytes unchanged unless those
bytes are a JSON envelope carrying a non-2xx `status`, which becomes
`APIError`.

## Objective-C completion wrappers

Completion-handler methods are main-queue mirrors of their async counterparts;
they do not define different HTTP operations or payloads. Array-returning
wrappers unwrap list `data`; error-only wrappers discard the response body.
These are the explicit resource selectors:

| Resource | Completion selectors |
| --- | --- |
| Assignment | `listAssignmentsWithAccountId:completion:`, `createAssignmentForDocument:signerIds:completion:`, `resendNotificationForDocument:assignmentId:signerId:completion:`, `resetExpirationWithDocumentId:assignmentId:expiresAt:completion:`, `resetExpirationWithDocumentId:assignmentId:newExpiresAt:completion:`, `estimateResendCostWithDocumentId:assignmentId:signerId:completion:`, `signWithDocumentId:assignmentId:signerAccessCode:fields:completion:`, `declineWithDocumentId:assignmentId:signerAccessCode:reason:completion:`, `listWhatsappNotificationsWithDocumentId:assignmentId:completion:`, `createAssignmentForDocument:payloadJSON:completion:`, `createAssignmentForDocument:payloadJSON:idempotencyKey:completion:`, `estimateAssignmentCostForDocument:payloadJSON:completion:`, `listWithQuery:accountId:completion:` |
| Auth | `loginWithPayload:completion:`, `currentUserWithCompletion:`, `getNotificationPreferencesWithCompletion:`, `updateNotificationPreferences:completion:`, `statsWithParams:completion:`, `linkSocialLogin:completion:`, `socialLoginWithPayload:completion:`, `currentUserProfileWithCompletion:`, `changePasswordWithPayload:completion:`, `changePasswordAndReturnResponseWithPayload:completion:`, `requestPasswordResetWithPayload:completion:`, `requestPasswordResetAndReturnResponseWithPayload:completion:`, `resetPasswordWithPayload:completion:`, `resetPasswordAndReturnResponseWithPayload:completion:`, `verifyMFAWithPayload:completion:`, `mfaStatusWithCompletion:`, `enrollTOTPWithLabel:completion:`, `confirmTOTPWithPayload:completion:`, `regenerateRecoveryCodesWithProof:completion:`, `removeMFAMethodWithId:proof:completion:` |
| Document | `uploadDocument:accountId:completion:`, `listDocumentsWithAccountId:completion:`, `getDocumentWithId:completion:`, `getDocumentWithId:signerAccessCode:completion:`, `cancelDocumentWithId:completion:`, `deleteDocumentWithId:completion:`, `renameDocumentWithId:name:completion:`, `searchDocumentsWithTerm:status:accountId:completion:`, `uploadWithData:options:completion:`, `listWithDocumentListParams:accountId:completion:`, `searchWithSearch:status:page:perPage:accountId:completion:`, `searchWithSearch:status:sort:page:perPage:accountId:completion:`, `waitUntilReadyWithDocumentId:options:completion:`, `downloadArtifactWithDocumentId:artifact:completion:`, `downloadArtifactWithDocumentId:artifact:signerAccessCode:completion:`, `downloadThumbnailWithDocumentId:completion:`, `downloadCertificatedThumbnailWithDocumentId:completion:`, `downloadThumbnailWithDocumentId:signerAccessCode:completion:`, `downloadPageWithDocumentId:pageId:completion:`, `downloadCertificatedPageWithDocumentId:pageId:completion:`, `downloadPageWithDocumentId:pageId:signerAccessCode:completion:`, `activitiesWithDocumentId:completion:`, `activitiesWithDocumentId:query:completion:`, `createFromTemplateWithTemplateId:signers:options:accountId:completion:`, `estimateCostFromTemplateWithTemplateId:signers:accountId:completion:`, `estimateCostFromTemplateWithTemplateId:signers:requireSignatureImage:accountId:completion:`, `estimateCostFromTemplateWithTemplateId:signers:options:accountId:completion:`, `verifyWithSignatureHash:completion:`, `verifyDetailsWithSignatureHash:completion:`, `isFullySignedWithDocumentId:completion:`, `getSigningProgressWithDocumentId:completion:`, `listStatusesWithCompletion:`, `getPublicInfoWithDocumentId:completion:`, `sendPublicSignTokenWithDocumentId:payload:completion:`, `sendPublicSignTokenWithDocumentId:email:completion:`, `confirmSignerDataWithDocumentId:signerAccessCode:payload:completion:`, `confirmSignerDataAndReturnSignerWithDocumentId:signerAccessCode:payload:completion:`, `listWithQuery:accountId:completion:`, `searchDocumentsWithParams:expand:accountId:completion:` |
| Field | `createField:accountId:completion:`, `listFieldsWithAccountId:completion:`, `getFieldWithId:accountId:completion:`, `deleteFieldWithId:accountId:completion:`, `listWithFieldListParams:accountId:completion:`, `updateWithFieldId:payload:accountId:completion:`, `validateWithFieldId:value:signerAccessCode:accountId:completion:`, `validateMultipleWithItems:signerAccessCode:accountId:completion:`, `listFieldTypesWithCompletion:` |
| OAuth | `protectedResourceMetadataWithCompletion:`, `authorizationServerMetadataWithIssuer:completion:`, `exchangeAuthorizationCode:completion:`, `refreshAccessToken:completion:`, `revokeToken:completion:`, `userInfoWithCompletion:` |
| Signer | `createSigner:accountId:completion:`, `getSignerWithId:accountId:completion:`, `updateSignerWithId:payload:accountId:completion:`, `deleteSignerWithId:accountId:completion:`, `findSignerByEmail:accountId:completion:`, `getSelfWithSignerAccessCode:completion:`, `acceptTermsWithSignerAccessCode:completion:`, `acceptTermsWithoutResponseWithSignerAccessCode:completion:`, `stopRemindersWithSignerAccessCode:completion:`, `verifyEmailWithPayload:completion:`, `uploadSignatureWithSignerAccessCode:type:imageData:reuse:completion:`, `uploadSignatureWithSignerAccessCode:type:imageData:reusePreference:completion:`, `downloadSignatureWithSignerAccessCode:type:completion:`, `getCurrentDocumentWithSignerId:signerAccessCode:completion:`, `listSignerDocumentsWithSignerId:signerAccessCode:params:completion:`, `searchSignerDocumentsWithSignerId:signerAccessCode:search:status:completion:`, `signMultipleDocumentsWithSignerAccessCode:documentIds:completion:`, `declineMultipleDocumentsWithSignerAccessCode:documentIds:reason:completion:`, `downloadSignerDocumentArtifactWithSignerId:documentId:artifact:completion:`, `downloadSignerDocumentArtifactWithSignerId:documentId:artifact:signerAccessCode:completion:`, `getSigningDocumentWithSignerAccessCode:hasAcceptedTerms:completion:`, `listDocumentsAsWorkspaceWithSignerId:params:completion:`, `searchDocumentsAsWorkspaceWithSignerId:search:completion:`, `searchDocumentsAsWorkspaceWithSignerId:params:completion:`, `searchSignerDocumentsWithSignerId:signerAccessCode:params:completion:`, `listWithQuery:accountId:completion:` |
| Tag | `listTagsWithAccountId:completion:`, `createTag:accountId:completion:`, `updateTagWithId:payload:accountId:completion:`, `deleteTagWithId:force:accountId:completion:`, `listWithTagListParams:accountId:completion:`, `deleteAndReturnStatusWithTagId:force:accountId:completion:`, `listDocumentTagsWithDocumentId:accountId:completion:`, `listDocumentTagsWithDocumentId:expand:accountId:completion:`, `replaceDocumentTagsWithDocumentId:tagIds:accountId:completion:`, `replaceDocumentTagsWithDocumentId:tagNames:accountId:completion:`, `appendDocumentTagsWithDocumentId:tagIds:accountId:completion:`, `appendDocumentTagsWithDocumentId:tagNames:accountId:completion:`, `detachDocumentTagWithDocumentId:tagId:accountId:completion:`, `detachDocumentTagAndReturnStatusWithDocumentId:tagId:accountId:completion:` |
| Template | `listTemplatesWithAccountId:completion:`, `getTemplateWithId:accountId:completion:`, `deleteTemplateWithId:accountId:completion:`, `createWithName:pdfData:accountId:completion:`, `updateWithTemplateId:payload:accountId:completion:`, `listWithTemplateListParams:accountId:completion:`, `listWithQuery:accountId:completion:` |
| Webhook | `registerWebhook:accountId:completion:`, `getWebhookWithAccountId:completion:`, `deleteWebhookWithAccountId:completion:`, `inactivateWebhookWithAccountId:completion:`, `inactivateWebhookAndReturnWithAccountId:completion:`, `listDispatchesWithAccountId:completion:`, `listEventTypesWithCompletion:`, `listDispatchesWithWebhookDispatchListParams:accountId:completion:`, `retryDispatchWithDispatchId:accountId:completion:`, `listWebhookEndpointsWithAccountId:completion:`, `createWebhookEndpoint:accountId:completion:`, `getWebhookEndpointWithId:accountId:completion:`, `updateWebhookEndpointWithId:payload:accountId:completion:`, `deleteWebhookEndpointWithId:accountId:completion:`, `webhookSigningSecretWithEndpointId:accountId:completion:`, `rotateWebhookSigningSecretWithEndpointId:accountId:completion:`, `rotateWebhookSigningSecretWithEndpointId:keepPrevious:accountId:completion:` |
| Workspace | `createWorkspace:completion:`, `listWorkspacesWithCompletion:`, `getWorkspaceWithId:completion:`, `updateWorkspaceWithId:payload:completion:`, `deleteWorkspaceWithId:force:completion:`, `themeWithAccountId:completion:`, `statsWithParams:accountId:completion:`, `downloadLogoWithAccountId:completion:`, `uploadLogo:filename:contentType:accountId:completion:`, `deleteLogoWithAccountId:completion:`, `listWithQuery:completion:` |

`ListParams` completion overloads remain Swift-only; Objective-C uses the
`query:` dictionary overload, with exact wire names such as `per-page`.
`CreateAssignmentPayload` completion overloads remain Swift-only; Objective-C
uses `payloadJSON:` (`NSData`) with the creation JSON shape. Boolean results
are nullable `NSNumber` values; nil means failure. `getSigningDocument` accepts
nullable `NSNumber` for the optional terms flag. JSON-preserving field overloads
remain Swift-only, with the string value API available to Objective-C.
The high-level client exposes
`uploadAndRequestSignaturesWithDocumentData:options:accountId:completion:`,
returning separate document and assignment arguments on the main queue.

The explicitly named non-resource initializers are
`initWithAPIKey:token:baseURL:defaultAccountId:timeout:` on configuration,
`initWithAPIKey:token:baseURL:defaultAccountId:timeout:maximumResponseSize:` on configuration,
`initWithType:name:regex:isRequired:isActive:clearsRegex:` on
`UpdateFieldPayload`,
`initWithFullName:email:whatsappPhoneNumber:governmentId:` on
`UpdateSignerPayload`, `initWithPage:perPage:` on
`SignerDocumentListParams`, and
`initWithStatus:search:tagIds:sort:page:perPage:` on `TemplateListParams`.
`TemplateSigner` provides
`initWithRoleId:email:name:whatsappPhoneNumber:verificationMethod:notificationMethods:step:`
for email lookup/creation. `reusePreference:` on signature upload uses nullable
`NSNumber`; false explicitly disables reuse, true enables it, and nil preserves it.

The client class is exported as `ASFAssinafyClient`. The generated header also
contains its configuration/client initializers and
`socialLoginAuthorizationURLWithAuthClient:`. `JSONValue`, the JSON-preserving
field-validation overloads, and the `originJSON`, `payloadJSON`, `valueJSON`,
and `displaySettingsJSON` properties are Swift-only (`@nonobjc`). Use their
documented compatibility views from Objective-C. The generated header remains
the source of truth for Swift-to-Objective-C type names and nullability.

## Live-test safety gates

The default test suite uses mocked transport and requires no credentials. Live
tests are opt-in and skip unless the host is exactly the HTTPS test host below,
with no custom port, credentials, query, or fragment:

```sh
ASSINAFY_API_KEY="{test-api-key}" \
ASSINAFY_ACCOUNT_ID="account_example_001" \
ASSINAFY_BASE_URL="https://sandbox.assinafy.com.br/v1" \
swift test --filter AssinafyTests.AssinafyLiveTests
```

Resource mutation tests require `ASSINAFY_RUN_LIVE_MUTATIONS=1`. Invitation
and disposable-workspace tests also require two distinct recipients:

```sh
ASSINAFY_RUN_LIVE_MUTATIONS=1 \
ASSINAFY_TEST_EMAIL_A="recipient-a@example.invalid" \
ASSINAFY_TEST_EMAIL_B="recipient-b@example.invalid"
```

Use two distinct controlled recipients. Never commit credentials, account IDs,
signer access codes, personal addresses, or captured API payloads.


## Identity document and face verification

Select the raw `verificationMethod: "IdDocumentFaceMatchBasic"` on
`SignerReference.descriptor` or `TemplateSigner`. The account needs the ID Document + Face Match
feature and each signer needs a valid CPF in `government_id`. Set it with
`CreateSignerPayload(fullName:email:whatsappPhoneNumber:governmentId:)`; the original
initializer omits it. `create` reuses an email match without updating it, so call
`signers.update` with `UpdateSignerPayload(..., governmentId:)` for an existing signer.
Email or WhatsApp may notify a biometric signer; exactly one channel is allowed.
Estimate the per-signer fee before assignment creation. It is charged once per signer,
including when an expired capture session is restarted.

These operations use the normal `{status,message,data}` envelope. Signer requests carry
only `signer-access-code`; workspace requests carry the configured credential.
[Complete requests and responses](PAYLOADS.md#startidentityverificationpayload) include
all evidence fields. These routes are available at the default production base URL.

| Async SDK method | Auth | Exact request | Response |
| --- | --- | --- | --- |
| `signers.identityVerification(signerAccessCode:)` | Signer | `GET /signers/identity-verification?signer-access-code={code}`; no body | `IdentityVerificationState`: `can_start: Bool`, nullable `status`, `url`, `expires_at`, `completed_at` |
| `signers.startIdentityVerification(signerAccessCode:payload:)` | Signer | `POST` to the same path/query; JSON `{ "consent": true }` | `IdentityVerificationSession`: `id`, `url`, nullable `expires_at` |
| `assignments.identityReview(documentId:assignmentId:signerId:)` | Account | `GET /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/identity-verification`; no body | `SignerIdentityReview` |
| `assignments.downloadIdentityReviewImage(documentId:assignmentId:signerId:name:)` | Account | Same path plus `/images/{name}`; no body | Raw JPEG, PNG or PDF `Data`, available only while `InReview` |
| `assignments.reviewIdentityVerification(documentId:assignmentId:signerId:payload:)` | Account | `POST` to the review path plus `/review`; JSON `{ "decision": "Approved" \| "Rejected", "note": string? }` | Updated `SignerIdentityReview` |

OAuth applications with `documents:read` may read the review summary. Image access
and review decisions return `403` for OAuth tokens regardless of scope; a workspace
reviewer performs these actions in Assinafy.

`StartIdentityVerificationPayload(consent:)` requires explicit true before I/O.
`ReviewIdentityVerificationPayload(decision:note:)` requires exactly `Approved` or
`Rejected` and at most 2,000 Unicode scalar values in its optional note. A nil note is
omitted. Invalid image names, path IDs and blank access codes fail before I/O.

`IdentityVerificationState.canStart` is true before the first session or after `Expired`.
Other statuses are `Pending`, `InReview`, `Approved`, `Declined` and `Abandoned`.
A declined or abandoned verification requires a new document and assignment. Open a
capture `url` unchanged, including its `#t=` fragment. It is a bearer link: never log it
or persist it in browser storage. `expires_at` limits capture, not later processing.

`InReview` allows viewing, confirming signer data and signing. Once all signers finish,
the `pending_identity_review` status holds certification until every open review is
approved. Rejection cancels the document as `rejected_by_user` and notifies signers and
copy recipients. Notes are recorded for the workspace/provider, never shown to signers.

`SignerIdentityReview` contains `id`, `status`, `provider`, `verificationMethod`,
`reasonCodes`, `evidenceAvailable`, nullable `expected`, `document`, `matches`,
`rulesetVersion`, `evidenceSHA256`, `reviewedBy`, `reviewedAt`, `reviewNote`, `completedAt`,
and arrays `checks` and `images`. Wire keys are snake_case. Missing arrays become empty;
missing evidence remains nil and `evidenceAvailable` defaults false.

| Nested model | Wire fields and SDK mapping |
| --- | --- |
| `IdentityReviewReason` | `code`, `description` -> `reasonDescription`; unknown reasons retain the code |
| `IdentityReviewPerson` | Nullable `name`, `cpf`; `type` is present only for the document read |
| `IdentityReviewMatches` | Nullable `cpf` and `birth_date` Booleans, `name` similarity (0–1); all use `NSNumber?` for Objective-C |
| `IdentityReviewCheck` | `name`, `result`, nullable numeric `score` (`NSNumber?`), `reasons: [String]` |
| `IdentityReviewUser` | Reviewer `id`, `name` |

The valid image names are `document_front`, `document_back`, `document_pdf`, and `face`.
The provider supplies images transiently; they disappear after the decision. Do not
persist sensitive evidence. `Signer.identityVerificationStatus` and
`SignerSelfInfo.verificationMethod` expose the assignment's current verification state.

All five operations provide explicit main-queue Objective-C forms:
`identityVerificationWithSignerAccessCode:completion:`,
`startIdentityVerificationWithSignerAccessCode:payload:completion:`,
`identityReviewWithDocumentId:assignmentId:signerId:completion:`,
`downloadIdentityReviewImageWithDocumentId:assignmentId:signerId:name:completion:`, and
`reviewIdentityVerificationWithDocumentId:assignmentId:signerId:payload:completion:`.

## Webhooks by URL and creation secrets

| Async SDK method | Auth | Request | Response |
| --- | --- | --- | --- |
| `webhooks.listEndpoints(url:accountId:)` | Account | `GET /accounts/{accountId}/webhooks/endpoints?url={exactURL}`; no body | `[WebhookEndpoint]` with exact URL matches; the SDK keeps only exact matches |
| `webhooks.deleteEndpoint(url:accountId:)` | Account | `DELETE` at the same path/query; no body | Success envelope with `data: []`, returned as `Void`; 404 when absent |

The original no-filter listing and ID deletion remain available. Exact URL forms require
an absolute HTTP(S) URL without user information and preserve query/trailing-slash values.
Their main-queue selectors are `listWebhookEndpointsWithURL:accountId:completion:` and
`deleteWebhookEndpointWithURL:accountId:completion:`.

`createEndpoint` returns `WebhookEndpoint.secret` once when signing is enabled;
`updateEndpoint` also returns a newly generated secret when enabling signing.
Save it securely on the receiving server. List/view responses omit it. OAuth applications
cannot read an existing secret, but may call `rotateSigningSecret` with `webhooks:write`.
Rotation invalidates the previous secret immediately. API-key callers may also use
`signingSecret` to read it.

Subscribe to biometric events with `WebhookEventType.signerIdentityVerified`,
`signerIdentityVerificationFailed`, `signerIdentityReviewRequired`,
`signerIdentityReviewApproved`, and `signerIdentityReviewRejected`. The default event list
is unchanged. Verify the raw body before processing and deduplicate using `webhook-id`;
a valid signature can be delivered more than once inside the timestamp tolerance.

## Contract management

`client.contracts` manages contract terms on existing workspace documents. Upload
the document first, then set its terms; uploading and tracking are separate
operations. Contract tracking does not change the document's signing method,
signers, or notification configuration.

All six operations use **Account auth**. An OAuth application needs
`documents:read` for reads and `documents:write` for writes. Writes also require
an active workspace member and a plan with contract tracking. Existing terms
remain readable when that plan feature is unavailable. `accountId` defaults to
`nil`, resolving through the client's `defaultAccountId`; document and workspace
IDs are validated before I/O.

### Operations

| Swift method | Auth | HTTP request | Response |
| --- | --- | --- | --- |
| `list(params:accountId:)` | Account; OAuth `documents:read` | `GET /accounts/{accountId}/contracts`; the filters below, no body | Envelope `data: [DocumentContract]` → `PaginatedResult<DocumentContract>` with pagination headers |
| `get(documentId:accountId:)` | Account; OAuth `documents:read` | `GET /accounts/{accountId}/documents/{documentId}/contract`; no body | Envelope `data: DocumentContract \| DocumentContractAmendment` → `ContractDetails` |
| `update(documentId:payload:accountId:)` | Account; OAuth `documents:write` | `PUT /accounts/{accountId}/documents/{documentId}/contract`; `UpdateContractPayload` JSON | Saved root terms or amendment link → `ContractDetails` |
| `related(documentId:accountId:)` | Account; OAuth `documents:read` | `GET /accounts/{accountId}/documents/{documentId}/contract/related`; no body | Root `DocumentContract` with its amendment family, whether called on the root or an instrument |
| `related(documentId:expandDocument:accountId:)` | Account; OAuth `documents:read` | Same path; `expand=document` when requested | Root contract family with each instrument's document relationship expanded |
| `renew(documentId:payload:accountId:)` | Account; OAuth `documents:write` | `POST /accounts/{accountId}/documents/{documentId}/contract/renew`; `RenewContractPayload` JSON | Renewed `DocumentContract` |
| `terminate(documentId:payload:accountId:)` | Account; OAuth `documents:write` | `POST /accounts/{accountId}/documents/{documentId}/contract/terminate`; `TerminateContractPayload` JSON, `{}` by default | Terminated `DocumentContract` |

Complete [contract request and response examples](PAYLOADS.md#contract-management)
include root terms, pending/applied instruments, renewal, termination, and errors.
Every successful response follows the standard `{status, message, data}` envelope.

### Listing and synchronization

`ContractListParams()` starts with every property `nil`. Set only the filters
needed; all supplied filters narrow the result. `list` defaults to a new empty
params object. Keep mutable params unchanged while a request is running.

| Property | Swift / Objective-C type | Query key and meaning |
| --- | --- | --- |
| `status` | `String?` / `NSString *` | `status`; comma-separated `draft`, `active`, `expired`, `terminated`; matches any listed status |
| `counterparty` | `String?` | `counterparty`; part of a counterparty name or its exact CPF/CNPJ |
| `search` | `String?` | `search`; part of the document name |
| `endDateFrom` | `String?` | `end_date_from`; inclusive earliest end date, `YYYY-MM-DD` |
| `endDateTo` | `String?` | `end_date_to`; inclusive latest end date, `YYYY-MM-DD` |
| `endingWithinDays` | `NSNumber?` | `ending_within_days`; integer 0–3650, inclusive from today in Brasília time; 0 means today |
| `externalSystem` | `String?` | `external_system`; external reference system |
| `externalId` | `String?` | `external_id`; external reference identifier |
| `sort` | `String?` | `sort`; `end_date` or `updated_at`, with optional leading `-`; server default `-updated_at`; missing end dates sort last in either direction |
| `expand` | `String?` | `expand=document`; includes each contract's document |
| `page` | `NSNumber?` | `page`; integer starting at 1 |
| `perPage` | `NSNumber?` | `per-page`; integer 1–100. The API returns at most 50 per page |

Every terms change, including a lifecycle change, moves `updated_at`. To recover
missed webhooks, page the default newest-first list until the records are older
than the application's last synchronization point. Document activity history is
available through `client.documents.activities(documentId:params:)`. The list has
no `updated_since` filter. `PaginatedResult.meta` uses the normal
`X-Pagination-*` headers; completion callers receive the items array.

### Updating root terms and amendment links

`UpdateContractPayload` has an initializer containing every property below.
All value parameters default to `nil`; `clearFields` defaults to `[]`.
The payload is immutable and encodes only supplied fields. At least one field
must be supplied. All 16 API fields are represented; `clearFields` is an SDK
encoding control and is never sent as a JSON key.

| Initializer argument / property | Type | JSON key | Meaning and API constraints |
| --- | --- | --- | --- |
| `status` | `String?` | `status` | `draft`, `active`, `expired`, or `terminated` on creation. An initial expired contract needs a past end date; an initially terminated contract needs an end date. On existing terms only permitted `draft`/`active` transitions are accepted; active never returns to draft. Null is forbidden. |
| `counterpartyName` | `String?` | `counterparty_name` | Up to 255 characters, no HTML; emoji are retained and other four-byte characters are removed by the API. |
| `counterpartyTaxpayerId` | `String?` | `counterparty_taxpayer_id` | Valid CPF/CNPJ, formatted or unformatted; returned as digits. |
| `value` | `NSDecimalNumber?` | `value` | 0 through 9999999999999.99, at most two decimal places. Encoded through Foundation `Decimal`, without converting through `Double`. |
| `currency` | `String?` | `currency` | Three letters, stored uppercase; defaults to `BRL` when a value is set without a currency. |
| `startDate` | `String?` | `start_date` | `YYYY-MM-DD`, year 1000 or later. |
| `endDate` | `String?` | `end_date` | `YYYY-MM-DD`, on or after the start date. Changing it starts a new term. |
| `autoRenew` | `NSNumber?` | `auto_renew` | Optional boolean; use `NSNumber(value: true)` or `NSNumber(value: false)`. |
| `renewalTermMonths` | `NSNumber?` | `renewal_term_months` | Integer 1–600; the API uses 12 months when unset. |
| `noticePeriodDays` | `NSNumber?` | `notice_period_days` | Integer 0–3650; no notice period when unset. |
| `ownerId` | `String?` | `owner_id` | An active workspace member. |
| `metadata` | `[String: String]?` | `metadata` | Replaces the metadata object. Up to 50 keys of 1–40 letters, digits, `_`, `-`, or `.`, each containing plain text of at most 500 characters. Numeric values under keys ending in `_at`, or under `stuck_since`, are not accepted; this SDK's metadata values are strings. |
| `externalReferences` | `[ContractExternalReference]?` | `external_references` | Replaces the entire list; up to 20 items. `[]` clears it. |
| `parentDocumentId` | `String?` | `parent_document_id` | Links this document to a contract document or any document in its family, resolved to the root. |
| `relationType` | `String?` | `relation_type` | `amendment`, `renewal`, or `termination`; required on the first link. Null is not supported. |
| `updatedAt` | `String?` | `updated_at` | Last-read root or link timestamp. A mismatch returns `409 ContractChanged` without writing. Omission or null means last write wins. |
| `clearFields` | `[String]` | Not sent | Nullable wire keys to encode as explicit JSON null; unknown keys, `status`, `relation_type`, and fields simultaneously set to a value are rejected locally. |

`ContractExternalReference(system:id:)` supplies two required strings.
`system` accepts letters, digits, `_`, `-`, and `.`, up to 64 characters, and is
stored lowercase. `id` is preserved, up to 255 characters, without emoji or
other four-byte characters. The API keeps the first of references equal ignoring
case; other database-equivalent duplicates, such as accent variants, return `400`.

The following wire names may appear in `clearFields`:
`counterparty_name`, `counterparty_taxpayer_id`, `value`, `currency`, `start_date`,
`end_date`, `auto_renew`, `renewal_term_months`, `notice_period_days`, `owner_id`,
`metadata`, `external_references`, `parent_document_id`, and `updated_at`.

For root terms, null clears the value; null `auto_renew` resets to false, and null
`currency` resets to `BRL` while a monetary value remains set. Nil Swift values
alone leave fields unchanged. For a pending amendment, null drops a field from
its delta; it does not clear that field on the parent. Explicit
`parent_document_id: null` unlinks a pending instrument. Applied instruments
cannot be edited or unlinked.

A document carries either its own terms or an amendment link. A new link cannot
be attached to a document already carrying root terms. Cancelled, declined, or
expired documents accept neither new terms nor a first link; existing terms or
links remain editable under their usual rules.

| Relation | Allowed delta |
| --- | --- |
| `amendment` | `value`, `currency`, `start_date`, `end_date`, `auto_renew`, `renewal_term_months`, `notice_period_days`, `counterparty_name`, `counterparty_taxpayer_id`, `metadata` |
| `renewal` | `end_date`, `value` |
| `termination` | `end_date`, the effective date; with no date the signing day applies |

An amendment's `start_date` is its displayed effective-from date. Linking merges
the supplied terms into a pending delta. The parent changes once the instrument
is certificated, immediately if already certificated. Instruments apply in the
order their certifications were recorded; an earlier instrument that cannot
apply holds later ones back. A certificated document without a recorded
certification waits for the hourly run to place it by certification time. An
instrument signed before one already applied remains blocked, rather than
overwriting the later terms; its `apply_error` explains the condition. Applied
instruments retain their change record and currency.

### Renewal, termination, and concurrency

`RenewContractPayload(term:endDate:value:clearsValue:updatedAt:)` defaults every
optional value to `nil` and `clearsValue` to `false`.

| Argument / property | Type | JSON key | Behavior |
| --- | --- | --- | --- |
| `term` | `NSNumber?` | `term` | Current term, integer at least 1. Required unless a nonblank explicit end date is supplied. |
| `endDate` | `String?` | `end_date` | Explicit new date after the current end date. Nil or empty uses the configured renewal interval and requires `term`; the API steps that interval until the date is in the future. |
| `value` | `NSDecimalNumber?` | `value` | New exact decimal amount; omitted when nil. |
| `clearsValue` | `Bool` | Controls `value` | True sends `value: null`; cannot be combined with a non-nil value. |
| `updatedAt` | `String?` | `updated_at` | Optional last-read root timestamp. |

Renewal increments `term`, reopens an expired contract, and restarts lifecycle
alerts for the new term. A terminated contract cannot be renewed. Repeating the
same renewal is refused once the contract has advanced: `TermMismatch`,
`EndDateNotAfterCurrent`, or `409` for a stale timestamp. The SDK never retries.

`TerminateContractPayload(reason:updatedAt:)` defaults both strings to `nil`.
`reason` is retained in the termination event, limited to 500 characters, with
HTML stripped by the API. `updatedAt` is the optional concurrency precondition.
The resource method's default payload sends `{}`. Termination changes contract
status to `terminated` and stops lifecycle alerts; it does not cancel the signed
document. Repeating termination returns `400 AlreadyTerminated`.

For all three writes, send the `updatedAt` returned by the read of the record
being changed. For an instrument use its link's timestamp, not its parent's.
Timestamps are checked to the second; fractional seconds are ignored. A new
contract or first link has no prior timestamp, so omit it. On `409`, read again,
decide whether the intended change still applies, and issue a new write using
the new timestamp. The SDK does not merge or retry a conflict.

The SDK rejects empty updates, invalid/null-conflicting clear fields, noninteger
or out-of-range numeric filters/intervals, missing renewal guards, nonfinite
decimal amounts, and termination reasons longer than 500 characters before I/O.
The API enforces date validity, permitted lifecycle transitions, tax IDs,
membership, plan entitlement, monetary bounds/scale, metadata, and link rules.

### Response models

`ContractDetails` represents the GET/PUT response union without requiring an
Objective-C caller to inspect JSON. Exactly one of `contract: DocumentContract?`
and `amendment: DocumentContractAmendment?` is populated. The discriminator
`resource: "document_contract_amendment"`, or a non-null `parent_document_id`,
selects the amendment branch.

| `DocumentContract` property | Type | Wire field |
| --- | --- | --- |
| `resource` | `String?` | `resource` |
| `documentId` | `String?` | `document_id` |
| `status` | `String?` | `status`; unknown future strings are preserved |
| `counterpartyName` | `String?` | `counterparty_name` |
| `counterpartyTaxpayerId` | `String?` | `counterparty_taxpayer_id` |
| `value` | `NSDecimalNumber?` | `value`; decoded directly through `Decimal` |
| `currency` | `String?` | `currency` |
| `startDate` | `String?` | `start_date` |
| `endDate` | `String?` | `end_date` |
| `autoRenew` | `Bool` | `auto_renew`; false when absent or null |
| `renewalTermMonths` | `NSNumber?` | `renewal_term_months` |
| `noticePeriodDays` | `NSNumber?` | `notice_period_days` |
| `term` | `NSNumber?` | `term` |
| `ownerId` | `String?` | `owner_id` |
| `metadata` | `[String: String]?` | `metadata` |
| `externalReferences` | `[ContractExternalReference]` | `external_references`; empty when absent or null |
| `document` | `DocumentDetails?` | `document`, with `expand=document` |
| `amendments` | `[DocumentContractAmendment]` | `amendments`; empty when absent or null |
| `createdAt` | `String?` | `created_at` |
| `updatedAt` | `String?` | `updated_at` |

`ContractExternalReference` exposes `system: String` and `id: String`, with
Codable support; response omission defaults either field to an empty string.
All other optional contract fields stay nil when absent or null. Dates and
timestamps remain the API's strings. Prefer `NSDecimalNumber(string:)` when
constructing monetary inputs so no binary floating-point rounding occurs before
the SDK receives them.

| `DocumentContractAmendment` property | Type | Wire field / behavior |
| --- | --- | --- |
| `resource` | `String?` | `resource` |
| `documentId` | `String?` | `document_id`, this instrument |
| `documentName` | `String?` | `document_name` |
| `parentDocumentId` | `String?` | `parent_document_id`, the root contract document |
| `relationType` | `String?` | `relation_type` |
| `number` | `NSNumber?` | `number`; position among applied instruments, nil while pending |
| `status` | `String?` | `status`; `pending` or `applied` |
| `documentStatus` | `String?` | `document_status`; independent signing status |
| `applyError` | `String?` | `apply_error`; why application is waiting |
| `currency` | `String?` | `currency`; currency of the delta and change record |
| `termsJSON` | `JSONValue?`, Swift-only | `terms`; sparse delta |
| `terms` | `[String: Any]?` | Foundation/Objective-C dictionary view of `termsJSON` |
| `changesJSON` | `JSONValue?`, Swift-only | `changes`; `{field: {from, to}}` preview or applied record |
| `changes` | `[String: Any]?` | Foundation/Objective-C dictionary view of `changesJSON` |
| `appliedAt` | `String?` | `applied_at`; nil while pending |
| `createdAt` | `String?` | `created_at` |
| `updatedAt` | `String?` | `updated_at`; the link's concurrency timestamp |

The dynamic delta and change record use the existing `JSONValue` representation:
integers retain their integer representation, fractional numbers use `Double`,
and explicit null is `.null` / `NSNull`. These dynamic amounts are for inspecting
the record; use the root contract's decimal `value` for exact monetary
calculations. A null `terms` or `changes` has a nil Foundation dictionary while
its Swift JSON representation retains `.null`.

`DocumentDetails`, `DocumentListItem`, `DocumentUploadResponse`, and
`PublicDocumentInfo` expose `hasContract: NSNumber?` from `has_contract`.
True/false are retained; nil means the API omitted the flag or did not resolve it.
The API supplies this flag on the workspace direct document-detail read while
contract tracking is enabled, excluding signer reads, lists, and webhooks.

### Lifecycle events and errors

The hourly lifecycle uses the Brasília calendar day. For active contracts it
records the renewal notice at the start of the notice period, expiry warnings
45 and 30 days before the end date, and renewal or expiration the day after the
end date. An owner's departure causes reassignment to the first owner still an
active member, or no owner if none remains. Notifications go to the first active
member among the contract owner and document creator, according to that member's
notification preferences.

When contract tracking is unavailable on the plan, automatic lifecycle changes
pause and signed instruments wait. When it becomes available, the hourly run
catches up on the contract's renewal cycle or expires it, and applies waiting
instruments in signing order. It does not send alerts whose windows passed.

Changes appear in document activities and webhooks, including
`document_contract_updated`, `document_contract_amendment_updated`,
`document_contract_amended`, `document_contract_renewal_notice`,
`document_contract_expiring`, `document_contract_expired`,
`document_contract_renewed`, and `document_contract_terminated`.

| Failure | SDK behavior |
| --- | --- |
| `400` contract rule violation | `APIError`; `responseData.errors` retains each `{field, code, message}` entry. `field` may be null for a whole-request error. The top-level message is the first entry's message. Invalid JSON can fail before this validation and omit `errors`. |
| `403` tracking unavailable or insufficient authorization | `APIError`; OAuth missing-scope challenges remain available through `insufficientScope`. |
| `404`, `code: "NoContractTerms"` | Document exists in the workspace but has no readable terms. An absent/out-of-workspace document also returns `404`, without this code. |
| `409`, `code: "ContractChanged"` | No write applied; read and reconcile before submitting again. |

`responseData` is available to Objective-C through `NSError.userInfo["responseData"]`.
The SDK preserves the error payload without introducing a separate CLM error type.

### Objective-C completions

Every async operation has an explicit completion form delivered on the **main queue**.
Payloads, params, response models, `NSDecimalNumber`, and `NSNumber` are usable from
Objective-C; the raw `JSONValue` properties remain Swift-only with dictionary views.

| Selector | Completion result |
| --- | --- |
| `listContractsWithParams:accountId:completion:` | `[DocumentContract]?`, error; items only |
| `getContractWithDocumentId:accountId:completion:` | `ContractDetails?`, error |
| `updateContractWithDocumentId:payload:accountId:completion:` | `ContractDetails?`, error |
| `relatedContractWithDocumentId:accountId:completion:` | `DocumentContract?`, error |
| `relatedContractWithDocumentId:expandDocument:accountId:completion:` | `DocumentContract?`, error |
| `renewContractWithDocumentId:payload:accountId:completion:` | `DocumentContract?`, error |
| `terminateContractWithDocumentId:payload:accountId:completion:` | `DocumentContract?`, error |

## Envelopes

Access through `client.envelopes`. Every operation uses the workspace credential;
reads require OAuth `documents:read`, writes `documents:write`. An omitted
`accountId` uses `defaultAccountId`. Creation, addition and estimation require
Envelopes in `workspaces.get(workspaceId:expand: ["signing_features"])`.

Let `E` below mean `/accounts/{accountId}/envelopes` and `/{id}` the envelope ID.
All JSON results are wrapped in `{status, message, data}`. Complete bodies and
response objects are in [the envelope payloads](PAYLOADS.md#envelopes).

| Async method | Request | Response |
| --- | --- | --- |
| `list(params:status:accountId:)` | `GET E`; `ListParams` defaults empty, `status: String? = nil` accepts `open` or `closed`; `search`, `page`, `per-page` | `PaginatedResult<DocumentEnvelope>` |
| `get(envelopeId:accountId:)` | `GET E/{id}`; no body | `DocumentEnvelope` |
| `create(payload:idempotencyKey:accountId:)` | `POST E`; `CreateEnvelopePayload`; optional `Idempotency-Key` header | `DocumentEnvelope`; one invitation per signer |
| `estimateCost(payload:accountId:)` | `POST E/estimate-cost`; same `CreateEnvelopePayload` | `CostEstimate`; creates, charges and sends nothing |
| `update(envelopeId:payload:accountId:)` | `PATCH E/{id}`; `UpdateEnvelopePayload` | `DocumentEnvelope`; sends no notification |
| `delete(envelopeId:accountId:)` | `DELETE E/{id}`; no body | Empty data; `Void`; all documents must be closed |
| `cancel(envelopeId:accountId:)` | `PUT E/{id}/cancel`; no body | `[EnvelopeCancellation]`; repeatable, notifies each recipient once for the cancellation |
| `resendNotification(envelopeId:signerId:accountId:)` | `PUT E/{id}/signers/{signerId}/resend`; no body | `ResendNotificationResponse`; `envelopeId` identifies the group |
| `addDocument(envelopeId:payload:accountId:)` | `POST E/{id}/documents`; `EnvelopeDocumentPayload` | `DocumentEnvelope`; sends the invitation again to that document's existing envelope signers |
| `removeDocument(envelopeId:documentId:accountId:)` | `DELETE E/{id}/documents/{documentId}`; no body | `DocumentEnvelope`; cancels the removed open document and notifies its recipients |
| `activities(envelopeId:params:accountId:)` | `GET E/{id}/activities`; `ListParams` defaults empty; `page`, `per-page` | `PaginatedResult<DocumentActivity>`; includes `documentId`, `documentName` |
| `download(envelopeId:artifact:accountId:)` | `GET E/{id}/download/{artifact}`; default `.original`; also `.certificated`, `.certificatePage`, `.pades`, `.bundle` | ZIP `Data`; certified files include only completed documents, bundle uses a folder per document |

`CreateEnvelopePayload(name:signers:documents:)` has mutable `message: String?`, `reminder: AutomaticReminder?`,
`allowHandoff: Bool?`, `requireSignatureImage: Bool?`, `hideSigners: Bool?`, `hideSignerCount: Bool?`, `signerCapacities: [String: String]`, `embeddedSignerIds: [String] = []` and `maxTotalCredits: Decimal?`. Its full body is
`{name, message?, reminder?, allow_handoff?, require_signature_image?, hide_signers?, hide_signer_count?, signers: [{id, verification_method?, notification_methods?, embedded?, sign_as?}], documents: [EnvelopeDocumentPayload], max_total_credits?}`.
The SDK rejects blank or over-255-character names, `<`, duplicate IDs, unused or
unknown signers, ordered steps, or counts outside 1–20. Every document must be
processed and have no assignment. Certificate signers must be alone on each of
their documents and use `virtual`. The server enforces 2,000 total fields and
100 copy receivers, including later additions, and checks plan resources.

`EnvelopeDocumentPayload(id:signerIds:)` has `method: AssignmentMethod = .virtual`,
`entries: [AssignmentEntry]?`, `expiresAt: String?` (ISO-8601 or Unix seconds),
`copyReceiverIds: [String]?`, `maxTotalCredits: Decimal?`. Wire keys are `id`,
`signer_ids`, `method`, `entries`, `expires_at`, `copy_receiver_ids`,
`max_total_credits`. Collect entries use the assignment page/field geometry;
all field signers must be in that document. Creation uses the envelope ceiling;
the document ceiling is sent by `addDocument` only. Negative or NaN ceilings are rejected.

`UpdateEnvelopePayload()` has `name: String?`, `message: String?`,
`clearMessage: Bool = false`, `documentIds: [String]?`. Nil omits a field;
`clearMessage` emits `message: null` and cannot accompany a new message.
`document_ids` is the complete new order, without omissions or duplicates.
Removing a document cancels it; deleting the group leaves its documents available.
`409/EnvelopeOpen` prevents premature group or document deletion;
`409/EnvelopeClosed` prevents adding after every document closes.

The response models expose all documented fields:

- `DocumentEnvelope`: `id`, `name`, optional `message`, ordered `documents`, optional status `counts`, `signingUrls`, `createdAt`.
- `EnvelopeDocument`: `id`, `position`, `name`, `status`, `artifacts: [String: String]`, `signers`.
- `EnvelopeSigner`: `id`, `fullName`, optional `email`, `whatsappPhoneNumber`, `signedAt`, and `completed`.
- `EnvelopeCancellation`: `id`, `status`, `cancelled` (true only when this call cancelled it).
- `EnvelopeSummary`: `id`, `name`; exposed as `DocumentDetails.envelope` by expansion.

Every operation has an explicit main-queue completion form. Creation and
estimation take `payloadJSON: Data` instead of the Swift value type; addition
also takes `payloadJSON`. Both payload types offer throwing `init(jsonData:)`.
List and activities take `query: [String: String]` and return arrays to Objective-C.
Other parameters retain their Swift names. Selectors are:

```text
listWithQuery:status:accountId:completion:
getWithEnvelopeId:accountId:completion:
createWithPayloadJSON:idempotencyKey:accountId:completion:
estimateCostWithPayloadJSON:accountId:completion:
updateWithEnvelopeId:payload:accountId:completion:
deleteWithEnvelopeId:accountId:completion:
cancelWithEnvelopeId:accountId:completion:
resendNotificationWithEnvelopeId:signerId:accountId:completion:
addDocumentWithEnvelopeId:payloadJSON:accountId:completion:
removeDocumentWithEnvelopeId:documentId:accountId:completion:
activitiesWithEnvelopeId:query:accountId:completion:
downloadWithEnvelopeId:artifact:accountId:completion:
```

## Embedded signing, notification policy, and usage

These methods use workspace credentials. Origin management, notification policy,
push preferences and usage are unavailable to third-party OAuth applications.
Minting an embed session is also unavailable to them and requires an Embed-enabled
workspace; configure its origins first.

| Resource and async method | Request | Response |
| --- | --- | --- |
| `workspaces.get(workspaceId:expand:)` | `GET /accounts/{workspaceId}?expand=signing_features`; `expand: [String]` comma-joined | `WorkspaceResponse` with optional `signingFeatures: [String: Bool]` |
| `workspaces.usage(accountId:)` | `GET /accounts/{accountId}/usage`; no body | `WorkspaceUsage` |
| `workspaces.notificationPolicy(accountId:)` | `GET /accounts/{accountId}/notification-policy`; no body | `NotificationPolicy` |
| `workspaces.updateNotificationPolicy(payload:accountId:)` | `PUT` same path; `{events?: {code: boolean}, owners_receive_all?: boolean}` | Full `NotificationPolicy` |
| `auth.getPushPreferences()` | `GET /users/self/push-preferences`; no body | `[String: Bool]`, all event keys |
| `auth.updatePushPreferences(preferences:)` | `PUT` same path; `{code: boolean, ...}` | Full `[String: Bool]` |
| `workspaces.listEmbedOrigins(accountId:)` | `GET /accounts/{accountId}/embed-origins`; no body | `[EmbedOrigin]`, oldest first |
| `workspaces.addEmbedOrigin(origin:accountId:)` | `POST` same path; `{origin: string}` | `EmbedOrigin` |
| `workspaces.updateEmbedOrigin(originId:origin:accountId:)` | `PUT /accounts/{accountId}/embed-origins/{originId}`; `{origin: string}` | `EmbedOrigin` |
| `workspaces.deleteEmbedOrigin(originId:accountId:)` | `DELETE` same ID path; no body | Empty data; `Void` |
| `assignments.createEmbedSession(documentId:assignmentId:signerId:)` | `POST /documents/{documentId}/assignments/{assignmentId}/signers/{signerId}/embed-sessions`; no body | `EmbedSession` |

`UpdateNotificationPolicyPayload(events:ownersReceiveAll:)` defaults both values
to nil; its optional `NSNumber` encodes a Boolean. An empty update is rejected
locally. Changes merge; omitted events retain their values. The server rejects
unknown codes, and only workspace owners may write policy. `editable` indicates
this permission. A disabled workspace event overrides personal email and push
preferences; identity-review email is always delivered. `ownersReceiveAll`
controls owner push alerts for other members' documents. Push preferences affect
all of the user's workspaces and do not change email settings. Preserve unknown
response keys for future server event additions.

Origins are exact `https://host[:port]` values, at most ten. The server also
accepts HTTP for `localhost` and `127.0.0.1`; paths, queries, credentials,
fragments and wildcards are invalid. Removing the last origin makes minting fail
with `409/embed_origins_missing`. Embedded signers require Email or Whatsapp
verification; certificate and biometric capture use hosted signing.
Set `CreateAssignmentPayload.embeddedSignerIds`,
`CreateEnvelopePayload.embeddedSignerIds`, or `TemplateSigner.embedded`.
Mint a URL per opening and load it within five minutes on a registered origin.
Minting needs the direct credential of a workspace owner or organizer. Each signer
of an assignment allows 30 sessions an hour; `429` carries `retryAfter`.
The URL is single-use and sensitive; do not persist or log it. `POST /embed/sessions/{token}/exchange` belongs to Assinafy's iframe;
SDK consumers load the session URL instead of exchanging it themselves.

`EmbedOrigin` contains `id`, `origin`, optional `createdAt`. `EmbedSession`
contains `url` and optional `expiresAt`. `NotificationPolicy` contains `editable`,
`ownersReceiveAll`, `events`. `WorkspaceUsage` contains optional `plan`,
`type` (`plan` or `custom_contract`) and `documentsRenewalDate`, plus
`features: [WorkspaceFeature]` with optional `id`, `code` and `name`, and
`balances: [String: WorkspaceBalance]`. Each balance
has optional exact `NSDecimalNumber` values `balance`, `limit`, `spent`.
A null balance or limit means unlimited/unbounded, not zero.
Origin add and update reject non-origin values before I/O: HTTPS is required except
for HTTP on `localhost` and `127.0.0.1`; paths, queries, fragments, credentials and
wildcards are not allowed.
[Full JSON examples](PAYLOADS.md#workspace-settings-and-embedded-signing) show every field.

Main-queue completion selectors:

```text
getWithWorkspaceId:expand:completion:
usageWithAccountId:completion:
notificationPolicyWithAccountId:completion:
updateNotificationPolicyWithPayload:accountId:completion:
getPushPreferencesWithCompletion:
updatePushPreferencesWithPreferences:completion:
listEmbedOriginsWithAccountId:completion:
addEmbedOriginWithOrigin:accountId:completion:
updateEmbedOriginWithOriginId:origin:accountId:completion:
deleteEmbedOriginWithOriginId:accountId:completion:
createEmbedSessionWithDocumentId:assignmentId:signerId:completion:
```

## Signer access and certified copies

All methods here withhold workspace credentials. Nonempty signer codes are sent
only as `signer-access-code`; download tokens occur only in their path.

| Async method on `client.signers` | Request | Response |
| --- | --- | --- |
| `getSigningDocument(signerAccessCode:hasAcceptedTerms:expand:documentId:)` | `GET /sign`; optional `has_accepted_terms`, comma-joined `expand`, `document_id`; `hasAcceptedTerms` and `documentId` default nil | `DocumentDetails`; expansion includes `envelope`, and `documentId` selects a document of the same envelope |
| `getCurrentDocument(signerId:signerAccessCode:expand:)` | `GET /signers/{signerId}/document`; comma-joined `expand` | `DocumentDetails`; supports `envelope` expansion |
| `theme(signerAccessCode:)` | `GET /sign/theme`; no body | `AccountTheme` |
| `downloadLogo(signerAccessCode:)` | `GET /sign/logo`; no body | Raw image `Data` |
| `resendCertifiedCopy(signerAccessCode:documentId:)` | `POST /sign/certified-copy`; `{}` or `{document_id: string}`; `documentId` defaults nil | `CertifiedCopy` |
| `resendCertifiedCopy(downloadToken:)` | `POST /signers/downloads/{token}/resend`; no body | `CertifiedCopy` |
| `downloadCertifiedCopy(downloadToken:pades:)` | `GET /signers/downloads/{token}`; append `/pades` if `pades: Bool = false` is true | PDF `Data`; redirects disabled, expired or unknown links throw `APIError` with status 302 |

A code remains open until its signer finishes every envelope document plus
30 minutes. After closure, general signer routes return 410; signing-document
reads, branding and copy recovery remain available. Closed reads contain a
reduced document with `is_signer_access_closed: true` and `certified_copy`.
`DocumentDetails.isSignerAccessClosed` defaults false, `certifiedCopy` is optional;
missing dates in reduced responses have empty-string compatibility values.
Do not present missing pages or assignment data as a decoder failure.

`CertifiedCopy` has `available: Bool`, optional `notificationMethod: String`,
`resendsLeft: NSNumber`, `sentTo: String` (masked). Recovery uses the original
signature-request recipient and channel, even if the signer record changed.
Email permits one request per two minutes and ten per 24 hours; WhatsApp permits
one resend per signature request. Respect `available` and server errors.
Completion links last seven days; resent links last 30 minutes. Copy-receiver
links cannot request recovery (`409`). [Payload examples](PAYLOADS.md#certified-copy-recovery)
include the closed document and full recovery result.

`AssignmentSigningURL.signingURL` is optional; `url` remains a nonoptional
compatibility string, empty for JSON null. `embedded` defaults false. Email
invitation URLs request access and are not signer access codes. WhatsApp and
embedded signers can have no URL. `documents.get(documentId:expand:)` supports
`envelope` and `envelope_id`; `DocumentDetails.envelopeId` is optional. Filter workspace documents with
`documents.list(params: ListParams(extra: ["envelope_id": envelopeId]))`.

Main-queue completion selectors:

```text
getSigningDocumentWithSignerAccessCode:hasAcceptedTerms:expand:documentId:completion:
getCurrentDocumentWithSignerId:signerAccessCode:expand:completion:
themeWithSignerAccessCode:completion:
downloadLogoWithSignerAccessCode:completion:
resendCertifiedCopyWithSignerAccessCode:documentId:completion:
resendCertifiedCopyWithDownloadToken:completion:
downloadCertifiedCopyWithDownloadToken:pades:completion:
getDocumentWithId:expand:completion:
```

## Spending ceilings and idempotency

`CreateAssignmentPayload.maxTotalCredits: Decimal?`,
`CreateEnvelopePayload.maxTotalCredits: Decimal?`,
`EnvelopeDocumentPayload.maxTotalCredits: Decimal?` and
`CreateDocumentFromTemplateOptions.maxTotalCredits: NSDecimalNumber?` encode
`max_total_credits` as an exact JSON number. Nil omits the ceiling; zero forbids
credit spending. A larger calculated charge rejects the operation before creation.
Estimate immediately before sending; estimates do not reserve balances.

These creations send an optional `Idempotency-Key` header, never a body key:

| Creation | Where to set the key |
| --- | --- |
| Envelope, team | `idempotencyKey:` argument of `envelopes.create` and `teams.create` |
| Document upload | `DocumentUploadOptions.idempotencyKey` |
| Document from a template | `CreateDocumentFromTemplateOptions.idempotencyKey` |
| Assignment | `CreateAssignmentPayload.idempotencyKey`; Objective-C `createAssignmentForDocument:payloadJSON:idempotencyKey:completion:` |
| Workspace, signer, field, tag | `idempotencyKey` on `CreateWorkspacePayload`, `CreateSignerPayload`, `CreateFieldPayload`, `CreateTagPayload` |

A repeated key answers what the first request created and creates nothing. While that
request is still running the API answers `409 IdempotencyKeyInUse`. An OAuth token
without the matching `read` scope has its key ignored.
Persist the key and exact body before the first call, then reuse both to recover
from an uncertain response. The transport does not retry. `APIRequest.withIdempotencyKey(_:)`
returns a copy, rejects blank/control-character values, and retains credential
scope; `idempotencyKey` is readable. Changing credential scope preserves this header.

## Scheduled sends

Scheduling saves the same assignment or envelope payload used for immediate creation,
plus `send_at`. No document is reserved, notification
sent, or credit charged at scheduling time. The server validates the request now
and executes it as the original member at current prices when due.

| SDK method | Request | Response data |
| --- | --- | --- |
| `assignments.schedule(documentId:payload:sendAt:)` | `POST /documents/{documentId}/scheduled-sends`; assignment body plus ISO-8601 `send_at`. `signers` is required for `virtual` and `collect` | `ScheduledSend` |
| `envelopes.schedule(payload:sendAt:accountId:)` | `POST /accounts/{accountId}/scheduled-sends`; envelope body plus ISO-8601 `send_at` | `ScheduledSend` |
| `assignments.listScheduledSends(params:accountId:)` | `GET /accounts/{accountId}/scheduled-sends`; `page`, `per-page`, optional `document_id` | `[ScheduledSend]` with pagination headers -> `PaginatedResult<ScheduledSend>` |
| `assignments.cancelScheduledSend(scheduledSendId:accountId:)` | `PUT /accounts/{accountId}/scheduled-sends/{scheduledSendId}/cancel`; no body | Cancelled `ScheduledSend` |
| `assignments.sendScheduledSend(scheduledSendId:accountId:)` | `PUT /accounts/{accountId}/scheduled-sends/{scheduledSendId}/send`; no body | Sent `ScheduledSend`, with `assignment_id` or `envelope_id` |

All calls carry the workspace credential. OAuth requires `documents:write`,
including listing. Swift takes `Date` for `sendAt` and encodes it in UTC. Objective-C
uses `NSDate`, `payloadJSON` for creation, and `query: [String: String]` for listing.
Every method has an explicit completion form delivered on the main queue.

The send time must be one hour to 90 days ahead. Assignment/document expiry must be
at least two hours later. A document can have only one pending or processing send.
The worker checks due sends every five minutes. Only `pending` sends can be cancelled
or sent immediately; other states return 409. A refused immediate send stays pending,
including a 409 `CreditCeilingExceeded`; cancel it if it must not run later. Background
failure records `failure_reason` and notifies the author (or active owners if the
author has left). Idempotency keys are not supported for scheduling. Reconcile an
uncertain creation by listing before creating another; the SDK never retries.

`ScheduledSend` properties map to `id`, `type`, `document_ids`, `status`, `send_at`,
`next_attempt_at`, `assignment_id`, `envelope_id`, `failure_reason`, `created_at`, and `processed_at`.
Type is `assignment` or `envelope`; status is `pending`, `processing`, `sent`,
`cancelled`, or `failed`. The two result IDs, reason and processing time are nullable.
`next_attempt_at` is nullable and marks a postponed attempt. Times are ISO-8601 strings;
future type/status strings remain readable.

Complete requests and results: [scheduled-send payloads](PAYLOADS.md#scheduled-sends).

## Document watchers, signer capacities, and delivery history

These routes and `sign_as` use the normal `{status, message, data}` envelope.
Every operation has a main-queue completion form.

| SDK method | Request | Response data / authorization |
| --- | --- | --- |
| `documents.watchers(documentId:)` | `GET /documents/{documentId}/watchers`; no body | `[Signer]`; direct workspace credential, OAuth refused |
| `documents.setWatchers(documentId:watcherIds:)` | `PUT /documents/{documentId}/watchers`; `{"watcher_ids":["signer_example_001"]}` | Updated `[Signer]`; direct workspace credential, OAuth refused |
| `documents.signerCapacities(documentId:)` | `GET /documents/{documentId}/signer-capacities`; no body | `[SignerCapacity]`; OAuth `documents:read` |
| `documents.notificationHistory(documentId:)` | `GET /documents/{documentId}/notification-history`; no body | `[DocumentNotificationHistory]`; OAuth `documents:read` |

Watchers are up to ten workspace contacts with email addresses. An empty list clears
them; duplicate IDs count once on the server. They follow the outcome without signing.
The queued outcome email includes the document name and sender, never a link or file.
The workspace notification policy does not suppress it. Watchers may change until the
document ends; a closed document refuses updates. Deleted contacts are omitted on reads.

Set `CreateAssignmentPayload.signerCapacities` to a dictionary of signer ID to exact
capacity code. Assignment creation, estimation, scheduling and the JSON completion
adapter forward these as `signers[].sign_as`. Omission or JSON null uses `Sign`.
For two capacities, list the signer once in Swift and set both `signerCapacities`
and `secondSignerCapacities` under that ID. The SDK sends the same ID twice,
with distinct codes and identical delivery, embedding and step settings. The JSON
adapter accepts [both entries](PAYLOADS.md#dualcapacityassignment). The contact
is priced, invited and verified once. In collect mode set `AssignmentField.signAs`
on every field of that signer and assign at least one field to each capacity.

Use `CreateEnvelopePayload.signerCapacities` for one capacity per signer across
the envelope and `TemplateSigner.signAs` for a role. Estimates retain the code. Read capacities through the
separate route; they are not included in ordinary assignment responses or webhooks.
They are the sender's statement, printed on the certificate, not the invitation or
signing page. Supported codes are:

`Sign`, `Approve`, `Acknowledge`, `Party`, `Witness`, `Intervening`, `Receipt`,
`IssuerEndorserGuarantor`, `IssuerEndorserGuarantorSurety`, `Surety`, `PartySurety`,
`JointDebtor`, `PartyJointDebtor`, `ContractingParty`, `ContractedParty`, `Landlord`,
`Tenant`, `Buyer`, `Seller`, `AttorneyInFact`, `LegalRepresentative`, `Employer`, `Employee`.

`SignerCapacity` exposes `signerId` and `signAs`. `DocumentNotificationHistory` exposes
`signerId` and `notificationHistory: [SignerNotificationHistory]`. Each history item
keeps its existing event, status, error and send/failure times and adds nullable
`deliveredAt` and `openedAt` ISO-8601 strings. Opens include automated mail-client or
link-scanner activity and are not proof of a person reading. Both routes return []
before assignment. See [complete examples](PAYLOADS.md#document-delivery-details).

## Envelope reminder estimates and webhook tests

`envelopes.estimateResendCost(envelopeId:signerId:accountId:)` mirrors
`POST /accounts/{accountId}/envelopes/{envelopeId}/signers/{signerId}/estimate-resend-cost`.
It sends no body and returns `CostEstimate` using `total`, `breakdown`,
`credit_balance` and `has_sufficient_credits`. It prices one message per notification
method for the whole envelope without sending, charging, or checking cooldowns.
The real reminder may still refuse closed envelopes (409) or ineligible signers (400).
OAuth requires `documents:write`. Its completion form adds `completion` to the same labels.

`webhooks.testEndpoint(endpointId:accountId:)` mirrors
`POST /accounts/{accountId}/webhooks/endpoints/{endpointId}/test`, with no body. It sends
one signed `webhook_test` event, even to an inactive or held endpoint, without changing
that state. It returns `WebhookDispatch`, with `kind: manual`, `will_retry: false` and
nullable `durationMilliseconds` (`duration_ms`). The nested event payload has no document
or member data. The event cannot be subscribed to. Up to ten tests per user per ten
minutes are allowed; the receiver has ten seconds to answer. OAuth requires
`webhooks:write`; the completion form delivers the result on the main queue.

Full results: [reminder estimate](PAYLOADS.md#resendcostestimate) and
[test delivery](PAYLOADS.md#webhooktestdelivery).

Signature and initial uploads accept PNG and JPEG data. Other formats throw
`ValidationError` before network I/O through every upload overload and completion adapter.

### Completion selectors for scheduled sends and delivery controls

Use the explicit `completion:` selectors below for main-queue delivery. The compiler's
async `completionHandler:` bridges do not provide that guarantee. `payloadJSON` is
`NSData`, `sendAt` is `NSDate`, and `query` is `NSDictionary<NSString *, NSString *>`.

| Resource | Objective-C selector |
| --- | --- |
| assignments | `scheduleWithDocumentId:payloadJSON:sendAt:completion:` |
| assignments | `listScheduledSendsWithQuery:accountId:completion:` |
| assignments | `cancelScheduledSendWithScheduledSendId:accountId:completion:` |
| assignments | `sendScheduledSendWithScheduledSendId:accountId:completion:` |
| envelopes | `scheduleWithPayloadJSON:sendAt:accountId:completion:` |
| envelopes | `estimateResendCostWithEnvelopeId:signerId:accountId:completion:` |
| documents | `watchersWithDocumentId:completion:` |
| documents | `setWatchersWithDocumentId:watcherIds:completion:` |
| documents | `signerCapacitiesWithDocumentId:completion:` |
| documents | `notificationHistoryWithDocumentId:completion:` |
| webhooks | `testEndpointWithEndpointId:accountId:completion:` |
| webhooks | `rotateWebhookSigningSecretWithEndpointId:keepPrevious:accountId:completion:` |

## Teams and workspace identity

`AccountIdentityAddress` has optional `line1`, `line2`, `houseNumber`, `neighborhood`,
`city`, `state` and `postalCode`. The wire keys for the two compound names are
`house_number` and `postal_code`.

All methods in this section use account authentication. An optional `accountId`
overrides the client default. [Complete JSON bodies and responses](PAYLOADS.md#teams-and-workspace-identity)
include the member grant flags and identity address fields.

### Team membership and visibility

Use `client.teams`. For OAuth pass `OAuthScope.teamsRead` or `OAuthScope.teamsWrite`
to `scopeStrings`. Listing requires `teams:read`. Changes require an owner and
`teams:write`. The two credential access operations require a direct owner credential.
An unavailable plan feature returns 403 `PlanRestricted`. Losing the feature preserves
existing restrictions and still permits owners to remove them.

In the table, `T` means `/accounts/{accountId}/teams` and `M` means
`/accounts/{accountId}/members/{userId}/credentials`.

| Swift method | Route and request | Result |
| --- | --- | --- |
| `list(accountId:)` | `GET T`, no body | `[Team]` ordered by name |
| `create(name:visibility:accountId:)` | `POST T`, name of 1–64 characters, optional visibility | `Team` |
| `update(teamId:name:visibility:accountId:)` | `PUT T/{teamId}`, name or visibility or both | `Team` |
| `delete(teamId:destinationTeamId:accountId:)` | `DELETE T/{teamId}`, optional query `team_id`, no body | `Void` after `{"deleted":true}` |
| `moveContents(teamId:destinationTeamId:accountId:)` | `PUT T/{teamId}/move`, required `team_id` string or null | `TeamMoveResult` with integer `documents`, `envelopes` and `templates` counts |
| `addMembers(teamId:userIds:accountId:)` | `POST T/{teamId}/members`, nonempty `user_ids` array of existing workspace member IDs | `TeamMembership` with `team` and per-member `credentials`. OAuth returns an empty credentials array. |
| `removeMember(teamId:userId:accountId:)` | `DELETE T/{teamId}/members/{userId}`, no body | Updated `Team` |
| `credentialReach(userId:accountId:)` | `GET M`, no body | `TeamCredentialReach` |
| `updateCredentialReach(userId:apiKey:oauthGrants:accountId:)` | `PUT M`, optional Boolean `api_key` as NSNumber and optional `oauth_grants` map from grant ID to Boolean. Supply at least one setting. | Updated `TeamCredentialReach` |

`Team` carries `id`, `name`, `visibility`, `memberIds`, `createdAt` and `updatedAt`.
Visibility defaults to `team` for member access. With `sender`, each member sees
only their sends. Owners see every team. Hidden documents and envelopes return 404
and are absent from lists. `TeamCredentialReach.apiKey` and each
`TeamGrant.workspaceWide` in `oauthGrants` indicate all-team access. False follows
the member's own visibility. The grant also exposes `id` and nullable `client`.
Only the membership response includes `userId`. Never send a key or token as a flag.

**Destination semantics matter.** On delete, nil omits the query and protects
nonempty teams with 409. An empty string sends `?team_id=` and shares their content
with the workspace. A destination ID transfers it before deletion. On move, nil
sends JSON null and shares the content workspace-wide. Empty strings are rejected.
Moving documents does not reschedule pending sends.

### Filing documents and envelopes

Set `teamId` on `DocumentUploadOptions`, `AssinafyClient.UploadOptions` or
`CreateDocumentFromTemplateOptions` before creation to restrict visibility from
the start. Upload sends a multipart field and template creation sends a JSON
string, both named `team_id`. Omission inherits the template team if present. Otherwise the document is workspace-wide.
`DocumentUploadResponse`, `DocumentListItem`, `DocumentDetails`, `PublicDocumentInfo`
and `DocumentEnvelope` decode an optional `teamId`.

- `documents.moveToTeam(documentId:teamId:)` sends `PUT /documents/{documentId}/team`
  and returns `DocumentDetails`. Move envelope documents with their group.
- `envelopes.moveToTeam(envelopeId:teamId:accountId:)` sends
  `PUT /accounts/{accountId}/envelopes/{envelopeId}/team` and returns
  `DocumentEnvelope`. A sender must own every document ever in the group,
  including removed documents.

Both moves send `{"team_id":"team_example_001"}` or `{"team_id":null}`.
Only owners can clear a team. Senders can move their content to teams they belong to.

### Workspace identity

`workspaces.identity(accountId:)` reads `GET /accounts/{accountId}/customer`
without a body. `workspaces.updateIdentity(payload:accountId:)` sends
`UpdateAccountIdentityPayload` to `PUT` on the same path. Both return
`AccountIdentity` and require a direct owner credential. Before setup, all fields
including the address fields can be null. The first save requires `name`,
`taxpayerId` (CPF or CNPJ, including alphanumeric CNPJ), `phoneNumber`, `email`
and `address` with `line1`, `houseNumber`, `neighborhood` and `postalCode`.
Optional fields include `company`, `municipalInscription`, `stateInscription`,
and address `line2`, `city`, `state`. Later updates omit nil fields. The response
also includes `id`, `createdAt` and `updatedAt` when available.

### Objective-C completion selectors

The following selectors deliver results on the main queue.

| Resource | Selectors |
| --- | --- |
| Teams | `listWithAccountId:completion:`, `createWithName:visibility:accountId:completion:`, `createWithName:visibility:idempotencyKey:accountId:completion:`, `updateWithTeamId:name:visibility:accountId:completion:`, `deleteWithTeamId:destinationTeamId:accountId:completion:`, `moveContentsWithTeamId:destinationTeamId:accountId:completion:` |
| Team members | `addMembersWithTeamId:userIds:accountId:completion:`, `removeMemberWithTeamId:userId:accountId:completion:`, `credentialReachWithUserId:accountId:completion:`, `updateCredentialReachWithUserId:apiKey:oauthGrants:accountId:completion:` |
| Workspaces | `identityWithAccountId:completion:`, `updateIdentityWithPayload:accountId:completion:` |
| Documents | `moveToTeamWithDocumentId:teamId:completion:`, `deleteDocumentWithId:unassignedOnly:completion:` |
| Envelopes | `moveToTeamWithEnvelopeId:teamId:accountId:completion:` |
| Signers | `setLanguage:signerAccessCode:completion:` |
