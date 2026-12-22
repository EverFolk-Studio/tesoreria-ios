import Foundation
import Security

enum JWTError: LocalizedError, Equatable {
    case emptyApplicationId
    case invalidPEM
    case unsupportedKeyFormat
    case keyCreationFailed(String)
    case signingFailed(String)
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .emptyApplicationId:
            return "Falta el Application ID de Enable Banking."
        case .invalidPEM:
            return "El archivo .pem no es una clave privada válida."
        case .unsupportedKeyFormat:
            return "La clave está cifrada o en un formato no soportado. Usa una clave RSA PKCS#8 o PKCS#1 sin cifrar."
        case .keyCreationFailed(let message):
            return "No se pudo cargar la clave RSA: \(message)"
        case .signingFailed(let message):
            return "No se pudo firmar el JWT: \(message)"
        case .encodingFailed:
            return "No se pudo codificar el JWT."
        }
    }
}

/// Firma local de JWT RS256 para Enable Banking usando `Security` (`SecKey`).
/// La clave privada nunca sale del dispositivo.
struct JWTGenerator: Sendable {
    static let issuer = "enablebanking.com"
    static let audience = "api.enablebanking.com"

    struct Header: Codable, Equatable, Sendable {
        let alg: String
        let typ: String
        let kid: String
    }

    struct Payload: Codable, Equatable, Sendable {
        let iss: String
        let aud: String
        let iat: Int
        let exp: Int
    }

    /// Genera un JWT firmado (RS256) con `kid` = Application ID.
    static func generateJWT(
        applicationId: String,
        privateKeyPEM: String,
        issuedAt: Date = Date(),
        lifetime: TimeInterval = 3600
    ) throws -> String {
        let appId = applicationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appId.isEmpty else { throw JWTError.emptyApplicationId }

        let header = Header(alg: "RS256", typ: "JWT", kid: appId)
        let issuedAtSeconds = Int(issuedAt.timeIntervalSince1970)
        let payload = Payload(
            iss: issuer,
            aud: audience,
            iat: issuedAtSeconds,
            exp: issuedAtSeconds + Int(lifetime)
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let headerData = try? encoder.encode(header),
              let payloadData = try? encoder.encode(payload) else {
            throw JWTError.encodingFailed
        }

        let signingInput = "\(base64URLEncode(headerData)).\(base64URLEncode(payloadData))"
        guard let signingData = signingInput.data(using: .utf8) else { throw JWTError.encodingFailed }
        let signature = try sign(signingData, privateKeyPEM: privateKeyPEM)
        return "\(signingInput).\(base64URLEncode(signature))"
    }

    /// Firma `data` con RSA PKCS#1 v1.5 + SHA-256.
    static func sign(_ data: Data, privateKeyPEM: String) throws -> Data {
        let key = try makePrivateKey(fromPEM: privateKeyPEM)
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            key,
            .rsaSignatureMessagePKCS1v15SHA256,
            data as CFData,
            &error
        ) else {
            let message = error?.takeRetainedValue().localizedDescription ?? "Error desconocido"
            throw JWTError.signingFailed(message)
        }
        return signature as Data
    }

    /// Crea la `SecKey` privada a partir de una clave PEM PKCS#8 o PKCS#1.
    static func makePrivateKey(fromPEM pem: String) throws -> SecKey {
        let pkcs1Data = try extractPKCS1(fromPEM: pem)
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(pkcs1Data as CFData, attributes as CFDictionary, &error) else {
            let message = error?.takeRetainedValue().localizedDescription ?? "Clave RSA no válida"
            throw JWTError.keyCreationFailed(message)
        }
        return key
    }

    /// Extrae el DER PKCS#1 desde el PEM. Para PKCS#8 desenvuelve el `OCTET STRING` interno.
    static func extractPKCS1(fromPEM pem: String) throws -> Data {
        let lines = pem
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let beginLine = lines.first(where: { $0.hasPrefix("-----BEGIN") }),
              let endLine = lines.last(where: { $0.hasPrefix("-----END") }),
              beginLine.contains("PRIVATE KEY"),
              endLine.contains("END") else {
            throw JWTError.invalidPEM
        }
        if beginLine.contains("ENCRYPTED") {
            throw JWTError.unsupportedKeyFormat
        }

        let base64Body = lines
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let der = Data(base64Encoded: base64Body), !der.isEmpty else {
            throw JWTError.invalidPEM
        }

        // PKCS#1: la propia clave RSA (SEQUENCE ...).
        if beginLine.contains("RSA PRIVATE KEY") {
            return der
        }

        // PKCS#8 PrivateKeyInfo: SEQUENCE { version INTEGER, algorithm SEQUENCE, privateKey OCTET STRING, ... }
        do {
            let outer = try DERNode.parse(der)
            guard outer.tag == 0x30, case .constructed(let children) = outer.value, children.count >= 3 else {
                // Algunos .pem etiquetados como PRIVATE KEY contienen PKCS#1 directamente.
                return der
            }
            let octet = children[2]
            guard octet.tag == 0x04, case .primitive(let keyData) = octet.value else {
                return der
            }
            let inner = try DERNode.parse(keyData)
            guard inner.tag == 0x30 else { throw JWTError.invalidPEM }
            return keyData
        } catch let error as JWTError {
            throw error
        } catch {
            throw JWTError.invalidPEM
        }
    }

    /// Base64 URL-safe sin padding (RFC 7515).
    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Decodifica un segmento Base64 URL-safe (útil para diagnóstico y tests).
    static func base64URLDecode(_ string: String) -> Data? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }
}

/// Parser DER mínimo para desenvolver claves PKCS#8.
private struct DERNode {
    enum Value {
        case primitive(Data)
        case constructed([DERNode])
    }

    let tag: UInt8
    let value: Value

    static func parse(_ data: Data) throws -> DERNode {
        var offset = 0
        let node = try parseNode(data, offset: &offset)
        guard offset == data.count else { throw JWTError.invalidPEM }
        return node
    }

    private static func parseNode(_ data: Data, offset: inout Int) throws -> DERNode {
        guard offset < data.count else { throw JWTError.invalidPEM }
        let tag = data[offset]
        offset += 1
        guard offset < data.count else { throw JWTError.invalidPEM }
        let lengthByte = data[offset]
        offset += 1

        var length = 0
        if lengthByte & 0x80 == 0 {
            length = Int(lengthByte)
        } else {
            let byteCount = Int(lengthByte & 0x7F)
            guard byteCount > 0, byteCount <= 4, offset + byteCount <= data.count else {
                throw JWTError.invalidPEM
            }
            for _ in 0..<byteCount {
                length = (length << 8) | Int(data[offset])
                offset += 1
            }
        }

        guard length >= 0, offset + length <= data.count else { throw JWTError.invalidPEM }
        let contentRange = offset..<(offset + length)
        offset += length

        if tag & 0x20 != 0 {
            var childOffset = contentRange.lowerBound
            var children: [DERNode] = []
            while childOffset < contentRange.upperBound {
                let child = try parseNode(data, offset: &childOffset)
                children.append(child)
            }
            return DERNode(tag: tag, value: .constructed(children))
        }
        return DERNode(tag: tag, value: .primitive(data.subdata(in: contentRange)))
    }
}
