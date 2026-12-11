import Foundation
import CommonCrypto

enum DecryptionError: LocalizedError {
    case failed(status: Int32)
    case emptyResult
    case notXML

    var errorDescription: String? {
        switch self {
        case .failed(let status):
            return "Couldn't decrypt the file (code \(status))."
        case .emptyResult:
            return "The file is empty or damaged."
        case .notXML:
            return "The decrypted file doesn't look like an XML project."
        }
    }
}

enum SoundvisionCrypto {
    /// Soundvision stores .xmlp projects as AES-256-CBC encrypted XML.
    /// The constants below are the ones used by Soundvision's project reader.
    private static let projectKeys: [(key: String, iv: String)] = [
        ("1A30A6E3DDD33444266BE81ABFC62722", "2FCC9B1869C112AF"),
        ("D463D421C83764CF384D49F4647E2E37", "F5EEE8E4EE2F4D11"),
        ("679281E5A112AB199F8297DD3F742AE4", "622F5005137B24CD")
    ]

    static func decryptedXML(from data: Data) throws -> Data {
        guard !data.isEmpty else { throw DecryptionError.emptyResult }

        // Some versions / files are stored as plain XML.
        if looksLikeXML(data) { return data }

        for candidate in projectKeys {
            if let decrypted = try? aes256CBCDecrypt(data: data,
                                                      key: Data(candidate.key.utf8),
                                                      iv: Data(candidate.iv.utf8)),
               looksLikeXML(decrypted) {
                return decrypted
            }
        }
        throw DecryptionError.notXML
    }

    private static func looksLikeXML(_ data: Data) -> Bool {
        guard let prefix = String(data: data.prefix(4096), encoding: .utf8) else { return false }
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("<?xml") || trimmed.hasPrefix("<project")
    }

    private static func aes256CBCDecrypt(data: Data, key: Data, iv: Data) throws -> Data {
        guard key.count == kCCKeySizeAES256, iv.count == kCCBlockSizeAES128 else {
            throw DecryptionError.failed(status: -1)
        }

        var output = Data(count: data.count + kCCBlockSizeAES128)
        var outputLength = 0

        let status = output.withUnsafeMutableBytes { outputBytes in
            data.withUnsafeBytes { inputBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(CCOperation(kCCDecrypt),
                                CCAlgorithm(kCCAlgorithmAES),
                                CCOptions(kCCOptionPKCS7Padding),
                                keyBytes.baseAddress, key.count,
                                ivBytes.baseAddress,
                                inputBytes.baseAddress, data.count,
                                outputBytes.baseAddress, outputBytes.count,
                                &outputLength)
                    }
                }
            }
        }

        guard status == kCCSuccess else {
            throw DecryptionError.failed(status: status)
        }

        output.removeSubrange(outputLength..<output.count)
        return output
    }
}
