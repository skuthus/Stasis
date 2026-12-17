import _CryptoExtras
import Foundation
import SwiftASN1
import X509

/// The supervision identity: a self-signed certificate and its PKCS#1 private key, both DER.
/// The phone trusts it at supervision time; cfgutil needs it to install profiles silently.
public struct Identity: Sendable {
    public var certificate: URL
    public var privateKey: URL

    public init(certificate: URL, privateKey: URL) {
        self.certificate = certificate
        self.privateKey = privateKey
    }

    public static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".stasis", directoryHint: .isDirectory)
    }

    public static var standard: Identity {
        Identity(
            certificate: directory.appending(path: "stasis.cert.der"),
            privateKey: directory.appending(path: "stasis.key.der"))
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: certificate.path) && FileManager.default.fileExists(atPath: privateKey.path)
    }

    /// Creates a new identity, mirroring the certificate Apple Configurator makes:
    /// RSA 2048, SHA-256, 20 years, digital signature + key encipherment, code signing.
    /// Refuses to overwrite: losing the old identity means a full erase to change the phone.
    public func generate(organization: String = "Stasis") throws {
        guard !exists else { throw IdentityError.alreadyExists(certificate.deletingLastPathComponent().path) }
        let (cert, key) = try Self.make(organization: organization)
        try write(certificate: cert, privateKey: key)
    }

    /// Writes both files owner-only, in an owner-only folder.
    func write(certificate cert: Data, privateKey key: Data) throws {
        let fm = FileManager.default
        let folder = certificate.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for (data, url) in [(cert, certificate), (key, privateKey)] {
            guard fm.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw IdentityError.writeFailed(url.path)
            }
        }
    }

    static func make(organization: String, now: Date = Date()) throws -> (certificate: Data, privateKey: Data) {
        let key = try _RSA.Signing.PrivateKey(keySize: .bits2048)
        let publicKey = Certificate.PublicKey(key.publicKey)
        let name = try DistinguishedName {
            CommonName("\(organization) Supervision (\(UUID().uuidString))")
            OrganizationName(organization)
            CountryName("US")
        }
        let certificate = try Certificate(
            version: .v3,
            serialNumber: Certificate.SerialNumber(),
            publicKey: publicKey,
            notValidBefore: now.addingTimeInterval(-60),
            notValidAfter: now.addingTimeInterval(20 * 365 * 24 * 3600),
            issuer: name,
            subject: name,
            signatureAlgorithm: .sha256WithRSAEncryption,
            extensions: try Certificate.Extensions {
                Critical(KeyUsage(digitalSignature: true, keyEncipherment: true))
                Critical(try ExtendedKeyUsage([.codeSigning]))
                SubjectKeyIdentifier(hash: publicKey)
                BasicConstraints.notCertificateAuthority
            },
            issuerPrivateKey: Certificate.PrivateKey(key))
        var serializer = DER.Serializer()
        try serializer.serialize(certificate)
        // `derRepresentation` is PKCS#1 (RSAPrivateKey); cfgutil rejects PKCS#8.
        return (Data(serializer.serializedBytes), key.derRepresentation)
    }
}

public enum IdentityError: Error, LocalizedError, CustomStringConvertible {
    case alreadyExists(String)
    case writeFailed(String)
    case wrongPassword
    case notABackup

    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .alreadyExists(let path):
            "A supervision identity already exists in \(path). Stasis won't replace it: phones supervised with it would need a full erase."
        case .writeFailed(let path): "Couldn't write \(path)."
        case .wrongPassword: "That password doesn't open this backup."
        case .notABackup: "This file isn't a supervision identity backup."
        }
    }
}
