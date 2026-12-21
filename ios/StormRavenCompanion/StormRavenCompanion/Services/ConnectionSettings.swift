import Foundation
import Security

/// Connection settings for the kernel's Bifrost gateway, persisted to UserDefaults.
/// Dynamic gateway traffic defaults to the local Bifrost gateway
/// (http://127.0.0.1:8787, or a LAN host the user configures in Settings).
/// Static pages/downloads are hosted on GitHub Pages:
/// https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/
struct ConnectionSettings: Equatable {
    var host: String
    var port: Int
    var useTLS: Bool
    /// Per-machine Bifrost gateway token, entered by the user and kept in
    /// the Keychain only. Never hardcoded, never in UserDefaults.
    var token: String = ""

    static let defaultHost = "127.0.0.1"
    static let pagesURL = URL(string: "https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/")!

    /// Normalize a user-supplied host or full URL into (host, port, useTLS).
    init(host: String, port: Int = 8787, useTLS: Bool = false, token: String = "") {
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = min(max(port, 1), 65_535)
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = URL(string: trimmed), let parsedHost = parsed.host {
            self.host = parsedHost
            let isHttps = parsed.scheme?.lowercased() == "https" || parsed.scheme?.lowercased() == "wss"
            self.useTLS = isHttps ? true : useTLS
            self.port = parsed.port ?? (self.useTLS ? 443 : port)
        } else {
            self.host = trimmed
            self.useTLS = useTLS
            self.port = (self.useTLS && port == 8787) ? 443 : port
        }
    }

    var baseURL: URL {
        var comps = URLComponents()
        comps.scheme = useTLS ? "https" : "http"
        comps.host = host
        let isStandardPort = (useTLS && port == 443) || (!useTLS && port == 80)
        comps.port = isStandardPort ? nil : port
        return comps.url ?? URL(string: "http://\(Self.defaultHost):8787")!
    }

    var webSocketURL: URL {
        var comps = URLComponents()
        comps.scheme = useTLS ? "wss" : "ws"
        comps.host = host
        let isStandardPort = (useTLS && port == 443) || (!useTLS && port == 80)
        comps.port = isStandardPort ? nil : port
        comps.path = "/ws"
        return comps.url ?? URL(string: "ws://\(Self.defaultHost):8787/ws")!
    }

    static let loopback = ConnectionSettings(host: "127.0.0.1", port: 8787, useTLS: false)
    static let localDefault = ConnectionSettings(host: defaultHost, port: 8787, useTLS: false)

    static func load() -> ConnectionSettings {
        let d = UserDefaults.standard
        var savedHost = d.string(forKey: "sr.host") ?? defaultHost
        // Migrate installs still pointing at the retired hosted gateway.
        if savedHost.contains("sky" + "dive") { savedHost = defaultHost }
        let isCloud = savedHost.starts(with: "https://")
        let savedTLS = d.object(forKey: "sr.tls") as? Bool ?? isCloud
        let savedPort = d.object(forKey: "sr.port") as? Int ?? (savedTLS ? 443 : 8787)
        return ConnectionSettings(
            host: savedHost,
            port: savedPort,
            useTLS: savedTLS,
            token: GatewayTokenKeychain.load()
        )
    }

    func save() {
        UserDefaults.standard.set(host, forKey: "sr.host")
        UserDefaults.standard.set(port, forKey: "sr.port")
        UserDefaults.standard.set(useTLS, forKey: "sr.tls")
        GatewayTokenKeychain.save(token)
    }
}

/// Keychain storage for the user-entered gateway token (generic password,
/// this-device-only). Empty token deletes the item.
enum GatewayTokenKeychain {
    private static let service = "com.stormraven.companion.gateway"
    private static let account = "bifrost-token"

    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func load() -> String {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func save(_ token: String) {
        SecItemDelete(base as CFDictionary)
        guard !token.isEmpty else { return }
        var q = base
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}
