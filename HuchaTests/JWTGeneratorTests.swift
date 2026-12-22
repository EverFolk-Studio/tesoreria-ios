import Foundation
import Security
import Testing
@testable import Hucha

@Suite("JWTGenerator")
struct JWTGeneratorTests {

    // MARK: - Claves de prueba

    private struct TestKey {
        let privateKey: SecKey
        let pkcs1PEM: String
        let pkcs8PEM: String
    }

    private static func makeTestKey() throws -> TestKey {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
            throw error!.takeRetainedValue()
        }
        var exportError: Unmanaged<CFError>?
        guard let pkcs1Data = SecKeyCopyExternalRepresentation(privateKey, &exportError) as Data? else {
            throw exportError!.takeRetainedValue()
        }

        let pkcs1PEM = pem(label: "RSA PRIVATE KEY", der: pkcs1Data)
        let pkcs8PEM = pem(label: "PRIVATE KEY", der: wrapPKCS8(pkcs1Data))
        return TestKey(privateKey: privateKey, pkcs1PEM: pkcs1PEM, pkcs8PEM: pkcs8PEM)
    }

    private static func pem(label: String, der: Data) -> String {
        let base64 = der.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "-----BEGIN \(label)-----\n\(base64)\n-----END \(label)-----"
    }

    /// Construye un PrivateKeyInfo PKCS#8 (RFC 5208) alrededor de la clave RSA PKCS#1.
    private static func wrapPKCS8(_ pkcs1: Data) -> Data {
        let version = derNode(tag: 0x02, content: Data([0x00]))
        let rsaAlgorithmIdentifier = Data([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01])
        let nullParameters = Data([0x05, 0x00])
        let algorithm = derNode(tag: 0x30, content: rsaAlgorithmIdentifier + nullParameters)
        let privateKeyOctet = derNode(tag: 0x04, content: pkcs1)
        return derNode(tag: 0x30, content: version + algorithm + privateKeyOctet)
    }

    private static func derNode(tag: UInt8, content: Data) -> Data {
        var result = Data([tag])
        let length = content.count
        if length < 0x80 {
            result.append(UInt8(length))
        } else if length <= 0xFF {
            result.append(0x81)
            result.append(UInt8(length))
        } else {
            result.append(0x82)
            result.append(UInt8((length >> 8) & 0xFF))
            result.append(UInt8(length & 0xFF))
        }
        result.append(content)
        return result
    }

    // MARK: - Tests

    @Test("Genera un JWT RS256 con cabecera, claims y kid correctos")
    func generatesValidJWT() throws {
        let key = try Self.makeTestKey()
        let issuedAt = Date(timeIntervalSince1970: 1_780_000_000)

        let jwt = try JWTGenerator.generateJWT(
            applicationId: "app-id-1234",
            privateKeyPEM: key.pkcs1PEM,
            issuedAt: issuedAt,
            lifetime: 3600
        )

        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        #expect(parts.count == 3)
        // Base64 URL sin padding.
        #expect(parts.allSatisfy { !$0.contains("=") && !$0.contains("+") && !$0.contains("/") })

        let headerData = try #require(JWTGenerator.base64URLDecode(parts[0]))
        let payloadData = try #require(JWTGenerator.base64URLDecode(parts[1]))
        let signature = try #require(JWTGenerator.base64URLDecode(parts[2]))

        let header = try JSONDecoder().decode(JWTGenerator.Header.self, from: headerData)
        #expect(header.alg == "RS256")
        #expect(header.typ == "JWT")
        #expect(header.kid == "app-id-1234")

        let payload = try JSONDecoder().decode(JWTGenerator.Payload.self, from: payloadData)
        #expect(payload.iss == "enablebanking.com")
        #expect(payload.aud == "api.enablebanking.com")
        #expect(payload.iat == 1_780_000_000)
        #expect(payload.exp == 1_780_003_600)

        // Verificación real de la firma con la clave pública.
        let publicKey = try #require(SecKeyCopyPublicKey(key.privateKey))
        let signingInput = try #require("\(parts[0]).\(parts[1])".data(using: .utf8))
        var error: Unmanaged<CFError>?
        let isValid = SecKeyVerifySignature(
            publicKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            signingInput as CFData,
            signature as CFData,
            &error
        )
        #expect(isValid)
        #expect(error == nil)

        // Un dato alterado no valida.
        var tampered = signingInput
        tampered.append(0x20)
        let tamperedValid = SecKeyVerifySignature(
            publicKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            tampered as CFData,
            signature as CFData,
            nil
        )
        #expect(!tamperedValid)
    }

    @Test("Acepta claves RSA en PKCS#1 y PKCS#8 sin cifrar y produce la misma firma")
    func acceptsPKCS1AndPKCS8() throws {
        let key = try Self.makeTestKey()
        let data = Data("enablebanking-test".utf8)

        let signaturePKCS1 = try JWTGenerator.sign(data, privateKeyPEM: key.pkcs1PEM)
        let signaturePKCS8 = try JWTGenerator.sign(data, privateKeyPEM: key.pkcs8PEM)
        #expect(signaturePKCS1 == signaturePKCS8)
        #expect(signaturePKCS1.count == 256) // RSA 2048

        let jwtPKCS8 = try JWTGenerator.generateJWT(applicationId: "app-pkcs8", privateKeyPEM: key.pkcs8PEM)
        let parts = jwtPKCS8.split(separator: ".").map(String.init)
        #expect(parts.count == 3)

        let header = try JSONDecoder().decode(
            JWTGenerator.Header.self,
            from: try #require(JWTGenerator.base64URLDecode(parts[0]))
        )
        #expect(header.kid == "app-pkcs8")

        let publicKey = try #require(SecKeyCopyPublicKey(key.privateKey))
        let signingInput = try #require("\(parts[0]).\(parts[1])".data(using: .utf8))
        let signature = try #require(JWTGenerator.base64URLDecode(parts[2]))
        let isValid = SecKeyVerifySignature(
            publicKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            signingInput as CFData,
            signature as CFData,
            nil
        )
        #expect(isValid)
    }

    @Test("Rechaza Application ID vacío, PEM inválido, PEM cifrado y claves públicas")
    func rejectsInvalidInput() throws {
        let key = try Self.makeTestKey()
        let issuedAt = Date(timeIntervalSince1970: 1_780_000_000)

        #expect(throws: JWTError.emptyApplicationId) {
            _ = try JWTGenerator.generateJWT(applicationId: "   ", privateKeyPEM: key.pkcs1PEM, issuedAt: issuedAt)
        }

        for invalidPEM in [
            "no es una clave",
            "-----BEGIN PUBLIC KEY-----\nAAAA\n-----END PUBLIC KEY-----",
            "-----BEGIN RSA " + "PRIVATE KEY-----\n!!!no-base64!!!\n-----END RSA " + "PRIVATE KEY-----"
        ] {
            #expect(throws: JWTError.invalidPEM) {
                _ = try JWTGenerator.generateJWT(applicationId: "app", privateKeyPEM: invalidPEM, issuedAt: issuedAt)
            }
        }

        let encryptedPEM = "-----BEGIN ENCRYPTED PRIVATE KEY-----\nAAAA\n-----END ENCRYPTED PRIVATE KEY-----"
        #expect(throws: JWTError.unsupportedKeyFormat) {
            _ = try JWTGenerator.generateJWT(applicationId: "app", privateKeyPEM: encryptedPEM, issuedAt: issuedAt)
        }

        // Un PEM bien formado pero con DER basura falla al crear la SecKey.
        do {
            _ = try JWTGenerator.makePrivateKey(fromPEM: "-----BEGIN RSA " + "PRIVATE KEY-----\nMAA=\n-----END RSA " + "PRIVATE KEY-----")
            Issue.record("Se esperaba JWTError.keyCreationFailed")
        } catch let error as JWTError {
            guard case .keyCreationFailed = error else {
                Issue.record("Error inesperado: \(error)")
                return
            }
        } catch {
            Issue.record("Error inesperado: \(error)")
        }
    }

    @Test("Utilidades Base64 URL")
    func base64URLHelpers() {
        let original = Data([0xFB, 0xFF, 0xFE, 0x00, 0x01, 0x02, 0x03])
        let encoded = JWTGenerator.base64URLEncode(original)
        #expect(!encoded.contains("+"))
        #expect(!encoded.contains("/"))
        #expect(!encoded.contains("="))
        #expect(JWTGenerator.base64URLDecode(encoded) == original)
        #expect(JWTGenerator.base64URLDecode("") == Data())
    }
}
