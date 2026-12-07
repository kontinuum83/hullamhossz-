import SwiftUI

extension Color {
    /// Az app fő színe (lila, mint a rádióhullám).
    static let brand = Color(red: 0.66, green: 0.49, blue: 1.0)
    static let appleMusicRed = Color(red: 0.98, green: 0.18, blue: 0.28)

    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum AppInfo {
    static let name = "Wavelength"
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.4"
    }
    /// pl. "v0.4 béta"
    static var label: String { "v\(version) béta" }
}

/// A három üveges kinézet.
enum AppTheme: String, CaseIterable, Identifiable {
    case aurora
    case frost
    case vinyl

    var id: String { rawValue }

    var name: String {
        switch self {
        case .aurora: return "Sötét"
        case .frost: return "Világos"
        case .vinyl: return "Borító"
        }
    }

    var subtitle: String {
        switch self {
        case .aurora: return "Egyszerű, sötét"
        case .frost: return "Egyszerű, világos"
        case .vinyl: return "A háttér a borítóból"
        }
    }
}

/// Rádió (csak hang) vagy videó (kép + hang).
enum ChannelKind: String, Codable, CaseIterable, Identifiable {
    case audio
    case video

    var id: String { rawValue }
    var label: String { self == .audio ? "Rádió" : "Videó" }
    var symbol: String { self == .audio ? "radio" : "tv" }
}

/// Egy csatorna: saját link, vagy a DI.FM-hálózat egyik csatornája.
struct Channel: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var url: String
    var kind: ChannelKind = .audio
    var group: String = ""
    var logoURL: String = ""
    var isFavorite: Bool = false
    /// A DI.FM-hálózat neve (pl. "di", "zenradio"). Üres = saját link.
    var network: String = ""
    var aaID: Int = 0
    var aaKey: String = ""
    var info: String = ""

    var isAudioAddict: Bool { !network.isEmpty }
    var nowPlayingKey: String { "\(network):\(aaID)" }
}

extension Channel {
    enum CodingKeys: String, CodingKey {
        case id, name, url, kind, group, logoURL, isFavorite, network, aaID, aaKey, info
    }

    /// A v0.1-ben mentett listák is betölthetők maradjanak.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        kind = try c.decodeIfPresent(ChannelKind.self, forKey: .kind) ?? .audio
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? ""
        logoURL = try c.decodeIfPresent(String.self, forKey: .logoURL) ?? ""
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        network = try c.decodeIfPresent(String.self, forKey: .network) ?? ""
        aaID = try c.decodeIfPresent(Int.self, forKey: .aaID) ?? 0
        aaKey = try c.decodeIfPresent(String.self, forKey: .aaKey) ?? ""
        info = try c.decodeIfPresent(String.self, forKey: .info) ?? ""
    }
}

/// Egy szám (előzmények és kedvenc számok).
struct TrackInfo: Identifiable, Codable, Hashable {
    var id = UUID()
    var artist: String
    var title: String
    var channelName: String
    var date: Date

    var display: String {
        [artist, title].filter { !$0.isEmpty }.joined(separator: " – ")
    }
}

/// Linkek a számhoz: Apple Music és YouTube.
enum TrackLinks {
    static func appleMusicSearch(_ text: String) -> URL? {
        var c = URLComponents(string: "https://music.apple.com/hu/search")
        c?.queryItems = [URLQueryItem(name: "term", value: text)]
        return c?.url
    }

    static func youtubeSearch(_ text: String) -> URL? {
        var c = URLComponents(string: "https://www.youtube.com/results")
        c?.queryItems = [URLQueryItem(name: "search_query", value: text)]
        return c?.url
    }
}

/// Weboldal megnyitása az appon belül.
struct WebLink: Identifiable {
    let id = UUID()
    let url: URL
}
