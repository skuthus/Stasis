import _CryptoExtras
import Foundation
import SwiftASN1
import Testing
import X509
@testable import StasisKit

@Suite struct IdentityGeneration {
    @Test func certificateMirrorsConfiguratorAndKeyIsPKCS1() throws {
        let (certData, keyData) = try Identity.make(organization: "Stasis")
        let cert = try Certificate(derEncoded: Array(certData))
        #expect(cert.issuer == cert.subject)
        #expect(cert.signatureAlgorithm == .sha256WithRSAEncryption)
        #expect(cert.notValidAfter.timeIntervalSince(cert.notValidBefore) > 19 * 365 * 24 * 3600)
        let usage = try #require(try cert.extensions.keyUsage)
        #expect(usage.digitalSignature && usage.keyEncipherment)
        #expect(try cert.extensions.extendedKeyUsage?.contains(.codeSigning) == true)

        // PKCS#1 parses as an RSA key and matches the certificate.
        let key = try _RSA.Signing.PrivateKey(derRepresentation: keyData)
        #expect(Certificate.PublicKey(key.publicKey) == cert.publicKey)
        #expect(key.derRepresentation != key.pkcs8DERRepresentation)
    }

    @Test func generateRefusesToOverwrite() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "stasis-id-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let identity = Identity(certificate: folder.appending(path: "c.der"), privateKey: folder.appending(path: "k.der"))
        try identity.generate()
        #expect(identity.exists)
        let perms = try FileManager.default.attributesOfItem(atPath: identity.privateKey.path)[.posixPermissions] as? Int
        #expect(perms == 0o600)
        #expect(throws: IdentityError.self) { try identity.generate() }
    }
}
