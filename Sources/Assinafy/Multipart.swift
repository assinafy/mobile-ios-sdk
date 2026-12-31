import Foundation

// MARK: - MultipartFormData

/// Incrementally builds a `multipart/form-data` request body with a unique boundary.
///
/// Shared by the document and template upload paths so both produce identical,
/// well-formed multipart payloads.
struct MultipartFormData {
    private var body = Data()

    /// The generated multipart boundary token.
    let boundary: String

    init() {
        boundary = "AssinafyBoundary-\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
    }

    /// The `Content-Type` header value to send alongside ``finalized()``.
    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    /// Appends a simple text field part.
    mutating func addField(name: String, value: String) {
        body.append("--\(boundary)\r\n".utf8Data)
        body.append("Content-Disposition: form-data; name=\"\(quoted(name))\"\r\n\r\n".utf8Data)
        body.append(value.utf8Data)
        body.append("\r\n".utf8Data)
    }

    /// Appends a binary file part.
    mutating func addFile(name: String, filename: String, contentType: String, data: Data) {
        body.append("--\(boundary)\r\n".utf8Data)
        body.append(
            "Content-Disposition: form-data; name=\"\(quoted(name))\"; filename=\"\(quoted(filename))\"\r\n".utf8Data)
        body.append("Content-Type: \(safeContentType(contentType))\r\n\r\n".utf8Data)
        body.append(data)
        body.append("\r\n".utf8Data)
    }

    /// Returns the complete body, terminated with the closing boundary.
    func finalized() -> Data {
        var out = body
        out.append("--\(boundary)--\r\n".utf8Data)
        return out
    }
}

private func quoted(_ value: String) -> String {
    value
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\r", with: "")
        .replacingOccurrences(of: "\n", with: "")
}

private func safeContentType(_ value: String) -> String {
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$&^_.+-/")
    return value.rangeOfCharacter(from: allowed.inverted) == nil && value.contains("/")
        ? value
        : "application/octet-stream"
}

/// Document formats accepted by the upload endpoint. The service converts text documents to PDF.
@objc public enum DocumentUploadFormat: Int, Sendable {
    case pdf, doc, docx, odt

    func fileInfo(for data: Data) throws -> UploadFile {
        guard data.count <= 25 * 1024 * 1024 else { throw ValidationError("File size must not exceed 25 MB") }
        let header: [UInt8]
        let fileExtension: String
        let contentType: String
        switch self {
        case .pdf:
            header = Array("%PDF".utf8)
            fileExtension = "pdf"
            contentType = "application/pdf"
        case .doc:
            header = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]
            fileExtension = "doc"
            contentType = "application/msword"
        case .docx, .odt:
            header = [0x50, 0x4B, 0x03, 0x04]
            fileExtension = self == .docx ? "docx" : "odt"
            contentType =
                self == .docx
                ? "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                : "application/vnd.oasis.opendocument.text"
        }
        guard data.count > header.count, data.starts(with: header) else {
            throw ValidationError("File header does not match the selected document format")
        }
        return UploadFile(fileExtension: fileExtension, contentType: contentType)
    }
}

struct UploadFile {
    let fileExtension: String
    let contentType: String

    /// The API takes the document's name from the uploaded file name.
    func named(_ name: String?) -> String {
        guard let name, !name.isBlank else { return "document.\(fileExtension)" }
        return name.lowercased().hasSuffix(".\(fileExtension)") ? name : "\(name).\(fileExtension)"
    }
}
