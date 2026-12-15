import Foundation

/// Connection settings for the kernel's Bifrost gateway, persisted to UserDefaults.
/// Dynamic gateway traffic defaults to the local Bifrost gateway
/// (http://127.0.0.1:8787, or a LAN host the user configures in Settings).
/// Static pages/downloads are hosted on GitHub Pages:
/// https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/
struct ConnectionSettings: Equatable {
    var host: String
    var port: Int
    var useTLS: Bool

    static let defaultHost = "127.0.0.1"
    static let pagesURL = URL(string: "https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/")!

    /// Normalize a user-supplied host or full URL into (host, port, useTLS).
    init(host: String, port: Int = 8787, useTLS: Bool = false) {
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
        return comps.url!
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
            useTLS: savedTLS
        )
    }

    func save() {
        UserDefaults.standard.set(host, forKey: "sr.host")
        UserDefaults.standard.set(port, forKey: "sr.port")
        UserDefaults.standard.set(useTLS, forKey: "sr.tls")
    }
}
