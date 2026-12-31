import Foundation

// MARK: - HTTPMethod

/// HTTP verbs used internally by the SDK.
@objc public enum HTTPMethod: Int, Sendable {
    case get, post, put, patch, delete

    var httpValue: String {
        switch self {
        case .get: return "GET"
        case .post: return "POST"
        case .put: return "PUT"
        case .patch: return "PATCH"
        case .delete: return "DELETE"
        }
    }
}

// MARK: - APIRequest

/// An immutable value describing a single HTTP request.
///
/// Construct instances using the static factory methods
/// (`get(_:)`, `post(_:body:)`, `put(_:body:)`, `patch(_:body:)`, `delete(_:)`).
public struct APIRequest: Sendable {
    /// The credential a request is allowed to carry.
    ///
    /// The Assinafy API splits its routes into three authentication classes.
    /// Most routes accept a workspace credential (`X-Api-Key` or
    /// `Authorization: Bearer`). The remainder are either public or
    /// authenticated solely by the `signer-access-code` query parameter, and
    /// must not receive the workspace credential.
    public enum Credential: Sendable {
        /// Send the client's configured workspace credential.
        case workspace
        /// Send no workspace credential.
        case withheld
    }

    public let method: HTTPMethod
    public let path: String
    public let queryItems: [URLQueryItem]?
    public let body: Data?
    public let contentType: String
    /// The credential class of this request. Defaults to ``Credential/workspace``.
    public private(set) var credential: Credential
    /// `false` for a request that must reach the server at most once, such as
    /// the OAuth token and revocation requests: a `307` or `308` repeats the
    /// body, and with it a refresh token the first attempt may have retired.
    /// `URLSessionHTTPClient` then refuses every redirect and throws the `3xx`
    /// as an ``APIError``.
    var followsRedirects = true
    /// Optional key for supported creation endpoints; the SDK still never retries.
    public private(set) var idempotencyKey: String?

    /// Creates an HTTP request.
    /// - Parameters:
    ///   - method: HTTP verb.
    ///   - path: API-relative path.
    ///   - queryItems: Optional URL query parameters.
    ///   - body: Optional encoded request body.
    ///   - contentType: Request body media type.
    public init(
        method: HTTPMethod,
        path: String,
        queryItems: [URLQueryItem]? = nil,
        body: Data? = nil,
        contentType: String = "application/json"
    ) {
        self.init(
            method: method,
            path: path,
            queryItems: queryItems,
            body: body,
            contentType: contentType,
            credential: .workspace
        )
    }

    /// Creates an HTTP request with an explicit credential class.
    /// - Parameters:
    ///   - method: HTTP verb.
    ///   - path: API-relative path.
    ///   - queryItems: Optional URL query parameters.
    ///   - body: Optional encoded request body.
    ///   - contentType: Request body media type.
    ///   - credential: Whether the transport may attach the workspace credential.
    public init(
        method: HTTPMethod,
        path: String,
        queryItems: [URLQueryItem]? = nil,
        body: Data? = nil,
        contentType: String = "application/json",
        credential: Credential
    ) {
        self.method = method
        self.path = path
        self.queryItems = queryItems
        self.body = body
        self.contentType = contentType
        self.credential = credential
    }

    /// Returns a copy of the request that carries no workspace credential.
    ///
    /// Apply this to every route the API documents with `security: []` or
    /// `security: [signerAccessCode]`, so a client configured with an API key
    /// or bearer token never transmits it to a route that cannot use it.
    public func withoutWorkspaceCredential() -> APIRequest {
        var copy = self
        copy.credential = .withheld
        return copy
    }

    /// Adds an Idempotency-Key to a creation request. Reuse the key after an uncertain result.
    public func withIdempotencyKey(_ key: String?) throws -> APIRequest {
        if let key, key.isBlank || key.rangeOfCharacter(from: .controlCharacters) != nil {
            throw ValidationError("Idempotency key must be nonblank and contain no control characters")
        }
        var copy = self
        copy.idempotencyKey = key
        return copy
    }

    /// Creates a GET request for `path` with optional query parameters.
    public static func get(_ path: String, queryItems: [URLQueryItem]? = nil) -> APIRequest {
        APIRequest(method: .get, path: path, queryItems: queryItems)
    }

    /// Creates a DELETE request for `path` with optional query parameters.
    public static func delete(_ path: String, queryItems: [URLQueryItem]? = nil) -> APIRequest {
        APIRequest(method: .delete, path: path, queryItems: queryItems)
    }

    /// Creates a DELETE request with a JSON-encoded body.
    /// - Throws: An encoding error when `body` cannot be encoded.
    public static func delete<B: Encodable>(_ path: String, body: B) throws -> APIRequest {
        let data = try JSONEncoder.assinafy.encode(body)
        return APIRequest(method: .delete, path: path, body: data)
    }

    /// Creates a POST request with a JSON-encoded body.
    /// - Throws: An encoding error when `body` cannot be encoded.
    public static func post<B: Encodable>(_ path: String, body: B) throws -> APIRequest {
        let data = try JSONEncoder.assinafy.encode(body)
        return APIRequest(method: .post, path: path, body: data)
    }

    /// Creates a POST request without a body.
    public static func post(_ path: String) -> APIRequest {
        APIRequest(method: .post, path: path)
    }

    /// Creates a PUT request with a JSON-encoded body.
    /// - Throws: An encoding error when `body` cannot be encoded.
    public static func put<B: Encodable>(_ path: String, body: B) throws -> APIRequest {
        let data = try JSONEncoder.assinafy.encode(body)
        return APIRequest(method: .put, path: path, body: data)
    }

    /// Creates a PUT request without a body.
    public static func put(_ path: String) -> APIRequest {
        APIRequest(method: .put, path: path)
    }

    /// Creates a PUT request with a JSON body and query parameters.
    /// - Throws: An encoding error when `body` cannot be encoded.
    public static func put<B: Encodable>(_ path: String, body: B, queryItems: [URLQueryItem]) throws -> APIRequest {
        let data = try JSONEncoder.assinafy.encode(body)
        return APIRequest(method: .put, path: path, queryItems: queryItems, body: data)
    }

    /// Creates a PATCH request with a JSON-encoded body.
    /// - Throws: An encoding error when `body` cannot be encoded.
    public static func patch<B: Encodable>(_ path: String, body: B) throws -> APIRequest {
        let data = try JSONEncoder.assinafy.encode(body)
        return APIRequest(method: .patch, path: path, body: data)
    }

    /// Creates a PATCH request without a body.
    public static func patch(_ path: String) -> APIRequest {
        APIRequest(method: .patch, path: path)
    }
}

// MARK: - APIResponse

/// Carries the raw body, headers, and status code of a successful HTTP response.
public struct APIResponse: @unchecked Sendable {
    /// Raw response body.
    public let data: Data
    /// All response headers, keyed by `AnyHashable`.
    public let headers: [AnyHashable: Any]
    /// HTTP status code (2xx when returned from the client).
    public let statusCode: Int

    /// Creates a transport response. Primarily useful for custom transports and tests.
    public init(data: Data, headers: [AnyHashable: Any] = [:], statusCode: Int) {
        self.data = data
        self.headers = headers
        self.statusCode = statusCode
    }
}

// MARK: - HTTPClientProtocol

/// Abstraction over the HTTP transport layer, enabling mock injection in tests.
public protocol HTTPClientProtocol: AnyObject {
    /// Sends `request` and returns the raw response.
    ///
    /// - Throws: ``APIError`` for non-2xx status codes,
    ///           ``NetworkError`` for transport-level failures.
    func perform(_ request: APIRequest) async throws -> APIResponse
}

// MARK: - URLSessionHTTPClient

/// Production HTTP client backed by `URLSession`.
///
/// Instantiated internally by ``AssinafyClient`` and not intended for direct use.
public final class URLSessionHTTPClient: NSObject, HTTPClientProtocol, URLSessionTaskDelegate, @unchecked Sendable {
    let session: URLSession
    private let baseURL: URL
    private let defaultHeaders: [String: String]
    private let configurationError: ValidationError?
    private let responseCollector: BoundedResponseCollector

    /// Creates a URL-session transport.
    /// - Parameters:
    ///   - baseURL: Base URL against which request paths are resolved.
    ///   - defaultHeaders: Headers included with every request.
    ///   - timeout: Per-request timeout in seconds.
    public convenience init(
        baseURL: URL,
        defaultHeaders: [String: String] = [:],
        timeout: TimeInterval = 30
    ) {
        self.init(
            baseURL: baseURL,
            defaultHeaders: defaultHeaders,
            timeout: timeout,
            maximumResponseSize: AssinafyClientConfiguration.defaultMaximumResponseSize
        )
    }

    /// Creates a URL-session transport with a custom response-size ceiling.
    public convenience init(
        baseURL: URL,
        defaultHeaders: [String: String] = [:],
        timeout: TimeInterval = 30,
        maximumResponseSize: Int
    ) {
        let normalisedURL = AssinafyClientConfiguration.normalisedBaseURL(baseURL.absoluteString)
        let configurationError: ValidationError?
        if normalisedURL == nil {
            configurationError = ValidationError(
                "Base URL must be an absolute HTTPS URL without credentials, query, or fragment"
            )
        } else if !timeout.isFinite || timeout <= 0 {
            configurationError = ValidationError("Timeout must be a finite positive interval")
        } else if maximumResponseSize <= 0 {
            configurationError = ValidationError("Maximum response size must be positive")
        } else {
            configurationError = nil
        }
        self.init(
            baseURL: normalisedURL
                ?? URL(string: AssinafyClientConfiguration.productionBaseURL)!,
            defaultHeaders: defaultHeaders,
            sessionConfiguration: Self.makeSessionConfiguration(
                timeout: configurationError == nil ? timeout : 30
            ),
            maximumResponseSize: maximumResponseSize > 0
                ? maximumResponseSize
                : AssinafyClientConfiguration.defaultMaximumResponseSize,
            configurationError: configurationError
        )
    }

    convenience init(
        baseURL: URL,
        defaultHeaders: [String: String],
        timeout: TimeInterval,
        maximumResponseSize: Int,
        configurationError: ValidationError?
    ) {
        self.init(
            baseURL: baseURL,
            defaultHeaders: defaultHeaders,
            sessionConfiguration: Self.makeSessionConfiguration(timeout: timeout),
            maximumResponseSize: maximumResponseSize,
            configurationError: configurationError
        )
    }

    private static func makeSessionConfiguration(timeout: TimeInterval) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        // The API rejects TLS 1.0 and 1.1; ATS does not cover command-line tools.
        config.tlsMinimumSupportedProtocolVersion = .TLSv12
        config.timeoutIntervalForRequest = timeout
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return config
    }

    static func makeSession(timeout: TimeInterval) -> URLSession {
        URLSession(configuration: makeSessionConfiguration(timeout: timeout))
    }

    convenience init(
        baseURL: URL,
        defaultHeaders: [String: String],
        session: URLSession,
        maximumResponseSize: Int = AssinafyClientConfiguration.defaultMaximumResponseSize,
        configurationError: ValidationError? = nil
    ) {
        self.init(
            baseURL: baseURL,
            defaultHeaders: defaultHeaders,
            sessionConfiguration: session.configuration,
            maximumResponseSize: maximumResponseSize,
            configurationError: configurationError
        )
    }

    private init(
        baseURL: URL,
        defaultHeaders: [String: String],
        sessionConfiguration: URLSessionConfiguration,
        maximumResponseSize: Int,
        configurationError: ValidationError?
    ) {
        self.baseURL = baseURL
        self.defaultHeaders = defaultHeaders
        self.configurationError = configurationError
        let responseCollector = BoundedResponseCollector(
            maximumResponseSize: maximumResponseSize,
            baseURL: baseURL
        )
        self.responseCollector = responseCollector
        self.session = URLSession(
            configuration: sessionConfiguration,
            delegate: responseCollector,
            delegateQueue: nil
        )
        super.init()
    }

    deinit {
        // A session keeps itself and its delegate alive until it is invalidated.
        session.finishTasksAndInvalidate()
    }

    /// Sends `request` over `URLSession` and returns the raw response.
    ///
    /// The workspace credential headers are attached only when
    /// ``APIRequest/credential`` is ``APIRequest/Credential/workspace``.
    ///
    /// - Parameter request: The request to send.
    /// - Returns: The response body, headers, and 2xx status code.
    /// - Throws: ``ValidationError`` when the client was built from an invalid
    ///   configuration, ``APIError`` for non-2xx statuses, ``NetworkError`` for
    ///   transport failures, and `CancellationError` when the task is cancelled.
    public func perform(_ request: APIRequest) async throws -> APIResponse {
        if let configurationError { throw configurationError }
        let urlRequest = try buildURLRequest(from: request)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await responseCollector.data(
                for: urlRequest,
                using: session,
                followsRedirects: request.followsRedirects
            )
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError {
            throw NetworkError(
                "Network request failed: \(error.localizedDescription)",
                underlyingError: error
            )
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError("Invalid response from server")
        }
        if httpResponse.statusCode < 200 || httpResponse.statusCode >= 300 {
            let parsed: Any?
            if data.isEmpty {
                parsed = nil
            } else if let json = try? JSONSerialization.jsonObject(with: data) {
                parsed = json
            } else {
                parsed = String(data: data, encoding: .utf8)
            }
            var error = APIError.from(statusCode: httpResponse.statusCode, responseData: parsed)
            error.wwwAuthenticate = httpResponse.value(forHTTPHeaderField: "WWW-Authenticate")
            func intHeader(_ name: String) -> Int? {
                httpResponse.value(forHTTPHeaderField: name).flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            }
            error.rateLimitLimit = intHeader("X-Rate-Limit-Limit")
            error.rateLimitRemaining = intHeader("X-Rate-Limit-Remaining")
            error.rateLimitReset = intHeader("X-Rate-Limit-Reset")
            error.retryAfter = intHeader("Retry-After")
            throw error
        }
        return APIResponse(
            data: data,
            headers: httpResponse.allHeaderFields,
            statusCode: httpResponse.statusCode
        )
    }

    func buildURLRequest(from request: APIRequest) throws -> URLRequest {
        guard var components = try resolvedComponents(for: request.path) else {
            throw ValidationError("Invalid URL path: \(request.path)")
        }

        if let items = request.queryItems, !items.isEmpty {
            components.queryItems = items
            // Form query decoders treat an unescaped plus as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }

        guard let url = components.url else {
            throw ValidationError("Failed to construct URL for path: \(request.path)")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.httpValue
        urlRequest.httpBody = request.body

        // A credential leaves this process only when the request asked for it
        // *and* the URL it is about to travel to shares the base URL's origin.
        // OAuth discovery targets the API host root and the authorization
        // server, so origin is no longer implied by the path being relative.
        let mayCarryCredential = request.credential == .workspace && sameOrigin(url, baseURL)
        for (key, value) in defaultHeaders
        where mayCarryCredential || !Self.isCredentialHeader(key) {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        if let key = request.idempotencyKey {
            urlRequest.setValue(key, forHTTPHeaderField: "Idempotency-Key")
        }
        if request.body != nil || request.method != .get {
            urlRequest.setValue(request.contentType, forHTTPHeaderField: "Content-Type")
        }

        return urlRequest
    }

    /// Resolves an ``APIRequest/path`` to URL components.
    ///
    /// A path starting with `https://` is an absolute URL and is used as-is —
    /// this is how OAuth discovery reaches `/.well-known/…` at the API host
    /// root, outside the `/v1` base path, and the authorization server on its
    /// own host. Every other path stays relative to the base URL.
    private func resolvedComponents(for path: String) throws -> URLComponents? {
        // Anything carrying a scheme, or a protocol-relative `//host`, is an
        // absolute reference rather than a path under the base URL. Recognise
        // the whole class, then require HTTPS — otherwise an `http://` value
        // would silently resolve as a relative path and produce a request to
        // the wrong URL instead of a clear rejection.
        let isAbsoluteReference =
            path.hasPrefix("//")
            || path.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil
        if isAbsoluteReference {
            guard let absolute = AssinafyClientConfiguration.normalisedBaseURL(path) else {
                throw ValidationError("Absolute request URLs must be HTTPS and carry no credentials: \(path)")
            }
            return URLComponents(url: absolute, resolvingAgainstBaseURL: false)
        }
        let base =
            baseURL.absoluteString.hasSuffix("/")
            ? baseURL
            : URL(string: baseURL.absoluteString + "/")!
        let stripped = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return URLComponents(string: base.appendingPathComponent(stripped).absoluteString)
    }

    /// Header names that carry an Assinafy workspace credential.
    ///
    /// These are omitted from any request whose ``APIRequest/credential`` is
    /// ``APIRequest/Credential/withheld``. Cross-origin redirects drop them
    /// too, via the stricter allowlist in ``redirectedRequest(_:)``.
    static func isCredentialHeader(_ name: String) -> Bool {
        name.caseInsensitiveCompare("Authorization") == .orderedSame
            || name.caseInsensitiveCompare("X-Api-Key") == .orderedSame
    }

    /// Allows safe download redirects without forwarding Assinafy credentials
    /// to another origin. Non-HTTPS and cross-origin body redirects are refused.
    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(redirectedRequest(request))
    }

    func redirectedRequest(_ request: URLRequest) -> URLRequest? {
        safeRedirect(request, baseURL: baseURL)
    }

}

private final class BoundedResponseCollector: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private final class Pending: @unchecked Sendable {
        let continuation: CheckedContinuation<(Data, URLResponse), Error>
        let followsRedirects: Bool
        var data = Data()
        var response: URLResponse?
        var terminalError: Error?

        init(
            continuation: CheckedContinuation<(Data, URLResponse), Error>,
            followsRedirects: Bool
        ) {
            self.continuation = continuation
            self.followsRedirects = followsRedirects
        }
    }

    private final class TaskHandle: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionTask?
        private var isCancelled = false

        func set(_ task: URLSessionTask) {
            let shouldCancel = lock.withLock {
                self.task = task
                return isCancelled
            }
            if shouldCancel { task.cancel() }
        }

        func cancel() {
            let task = lock.withLock {
                isCancelled = true
                return self.task
            }
            task?.cancel()
        }
    }

    private let maximumResponseSize: Int
    private let baseURL: URL
    private let lock = NSLock()
    private var pending: [Int: Pending] = [:]

    init(maximumResponseSize: Int, baseURL: URL) {
        self.maximumResponseSize = maximumResponseSize
        self.baseURL = baseURL
    }

    func data(
        for request: URLRequest,
        using session: URLSession,
        followsRedirects: Bool
    ) async throws -> (Data, URLResponse) {
        let handle = TaskHandle()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request)
                lock.withLock {
                    pending[task.taskIdentifier] = Pending(
                        continuation: continuation,
                        followsRedirects: followsRedirects
                    )
                }
                handle.set(task)
                task.resume()
            }
        } onCancel: {
            handle.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        let shouldCancel = lock.withLock {
            guard let state = pending[dataTask.taskIdentifier] else { return true }
            state.response = response
            if response.expectedContentLength > Int64(maximumResponseSize) {
                state.terminalError = URLError(.dataLengthExceedsMaximum)
                return true
            }
            if response.expectedContentLength > 0 {
                state.data.reserveCapacity(Int(response.expectedContentLength))
            }
            return false
        }
        completionHandler(shouldCancel ? .cancel : .allow)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        let shouldCancel = lock.withLock {
            guard let state = pending[dataTask.taskIdentifier], state.terminalError == nil else {
                return false
            }
            guard data.count <= maximumResponseSize - state.data.count else {
                state.terminalError = URLError(.dataLengthExceedsMaximum)
                return true
            }
            state.data.append(data)
            return false
        }
        if shouldCancel { dataTask.cancel() }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let state = lock.withLock({ pending.removeValue(forKey: task.taskIdentifier) }) else {
            return
        }
        if let terminalError = state.terminalError {
            state.continuation.resume(throwing: terminalError)
        } else if let error {
            state.continuation.resume(throwing: error)
        } else if let response = state.response {
            state.continuation.resume(returning: (state.data, response))
        } else {
            state.continuation.resume(throwing: URLError(.badServerResponse))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let followsRedirects = lock.withLock {
            pending[task.taskIdentifier]?.followsRedirects ?? false
        }
        completionHandler(followsRedirects ? safeRedirect(request, baseURL: baseURL) : nil)
    }
}

private func safeRedirect(_ request: URLRequest, baseURL: URL) -> URLRequest? {
    guard let url = request.url,
        url.user == nil,
        url.password == nil
    else { return nil }
    if sameOrigin(url, baseURL) { return request }
    guard url.scheme?.caseInsensitiveCompare("https") == .orderedSame,
        request.httpMethod == "GET" || request.httpMethod == "HEAD",
        request.httpBody == nil,
        request.httpBodyStream == nil
    else {
        return nil
    }
    var request = request
    let allowedHeaders = Set(["accept", "accept-encoding", "accept-language", "range", "if-range", "user-agent"])
    for header in request.allHTTPHeaderFields?.keys.map({ $0 }) ?? []
    where !allowedHeaders.contains(header.lowercased()) {
        request.setValue(nil, forHTTPHeaderField: header)
    }
    return request
}

private func sameOrigin(_ lhs: URL, _ rhs: URL) -> Bool {
    lhs.scheme?.caseInsensitiveCompare(rhs.scheme ?? "") == .orderedSame
        && lhs.host?.caseInsensitiveCompare(rhs.host ?? "") == .orderedSame
        && effectivePort(lhs) == effectivePort(rhs)
}

private func effectivePort(_ url: URL) -> Int? {
    if let port = url.port { return port }
    switch url.scheme?.lowercased() {
    case "https": return 443
    case "http": return 80
    default: return nil
    }
}

// MARK: - JSON coders

extension JSONEncoder {
    static let assinafy: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()
}

extension JSONDecoder {
    static let assinafy: JSONDecoder = JSONDecoder()
}
