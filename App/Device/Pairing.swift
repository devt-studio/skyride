import Foundation
import Security

enum Pairing {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Sonkkeut") + ".runner",
         kSecAttrAccount as String: "iCTRL-loopback"]
    }

    static func load() -> RunnerCredentials? {
        var q = query
        q[kSecReturnData as String] = true
        var output: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &output) == errSecSuccess, let data = output as? Data else { return nil }
        return try? JSONDecoder().decode(RunnerCredentials.self, from: data)
    }

    static func save(_ credentials: RunnerCredentials) throws {
        var q = query
        q[kSecValueData as String] = try JSONEncoder().encode(credentials)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        try remove()
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
            throw ControlIssue("페어링 정보를 키체인에 저장하지 못했어요.")
        }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard [errSecSuccess, errSecItemNotFound].contains(status) else {
            throw ControlIssue("저장된 연결을 지우지 못했어요.")
        }
    }
}
