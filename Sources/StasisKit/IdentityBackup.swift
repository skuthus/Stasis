import _CryptoExtras
import Foundation
import os
import SwiftASN1
import X509

/// Backups are password-protected PKCS#12 files, the format Apple Configurator imports and exports,
/// so a backup also works there. macOS's own `openssl` does the PKCS#12 packaging.
extension Identity {
    static let openssl = URL(filePath: "/usr/bin/openssl")

    /// Writes a password-protected backup. With it, another Mac can manage this identity's phones without an erase.
    public func exportBackup(to destination: URL, password: String) throws {
        let certificate = try Certificate(derEncoded: Array(Data(contentsOf: certificate)))
        let key = try _RSA.Signing.PrivateKey(derRepresentation: Data(contentsOf: privateKey))

        let folder = FileManager.default.temporaryDirectory.appending(path: "stasis-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let certPEM = folder.appending(path: "cert.pem"), keyPEM = folder.appending(path: "key.pem")
        guard FileManager.default.createFile(atPath: keyPEM.path, contents: Data(key.pemRepresentation.utf8), attributes: [.posixPermissions: 0o600])
        else { throw IdentityError.writeFailed(keyPEM.path) }
        try certificate.serializeAsPEM().pemString.write(to: certPEM, atomically: true, encoding: .utf8)

        try Self.openssl([
            "pkcs12", "-export", "-name", "Stasis Supervision",
            "-inkey", keyPEM.path, "-in", certPEM.path, "-out", destination.path, "-passout", "env:STASIS_PASSWORD",
        ], password: password)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }

    /// Puts a backup in place. Refuses when an identity already exists, so nothing gets replaced by accident.
    public func restore(from backup: URL, password: String) throws {
        guard !exists else { throw IdentityError.alreadyExists(certificate.deletingLastPathComponent().path) }
        // `-nodes` prints the key unencrypted; it stays in memory, never on disk.
        let pem = String(decoding: try Self.openssl(
            ["pkcs12", "-in", backup.path, "-nodes", "-passin", "env:STASIS_PASSWORD"], password: password), as: UTF8.self)
        guard let certBlock = Self.block(in: pem, labels: ["CERTIFICATE"]),
              let keyBlock = Self.block(in: pem, labels: ["PRIVATE KEY", "RSA PRIVATE KEY"]),
              let certificate = try? Certificate(pemEncoded: certBlock),
              let key = try? _RSA.Signing.PrivateKey(pemRepresentation: keyBlock),
              certificate.publicKey == Certificate.PublicKey(key.publicKey)
        else { throw IdentityError.notABackup }

        var serializer = DER.Serializer()
        try serializer.serialize(certificate)
        try write(certificate: Data(serializer.serializedBytes), privateKey: key.derRepresentation)
    }

    /// The first PEM block with one of these labels.
    static func block(in pem: String, labels: [String]) -> String? {
        for label in labels {
            let begin = "-----BEGIN \(label)-----", end = "-----END \(label)-----"
            if let start = pem.range(of: begin), let stop = pem.range(of: end, range: start.upperBound..<pem.endIndex) {
                return String(pem[start.lowerBound..<stop.upperBound])
            }
        }
        return nil
    }

    /// Runs openssl with the password in its environment, never in its arguments.
    @discardableResult
    static func openssl(_ arguments: [String], password: String) throws -> Data {
        let process = Process()
        process.executableURL = openssl
        process.arguments = arguments
        process.environment = ["STASIS_PASSWORD": password]
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        try process.run()
        // Drain stderr concurrently so neither pipe buffer can fill and deadlock.
        let errBox = OSAllocatedUnfairLock(initialState: Data())
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            let errData = err.fileHandleForReading.readDataToEndOfFile()
            errBox.withLock { $0 = errData }
            group.leave()
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        let errors = String(decoding: errBox.withLock { $0 }, as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw errors.localizedCaseInsensitiveContains("mac verify") || errors.localizedCaseInsensitiveContains("password")
                ? IdentityError.wrongPassword : IdentityError.notABackup
        }
        return data
    }
}
