import Foundation

/// Amit az Apple zenei adatbázisában a számról találtunk.
struct TrackLookup {
    var artworkURL: URL?
    var appleMusicURL: URL?
    var album: String = ""
    var year: String = ""
}

/// Borító és Apple Music link keresése (iTunes Search, ingyenes).
actor ArtworkService {
    static let shared = ArtworkService()

    private var cache: [String: TrackLookup] = [:]

    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            let artworkUrl100: String?
            let trackViewUrl: String?
            let collectionName: String?
            let releaseDate: String?
        }
        let results: [Item]
    }

    func lookup(artist: String, title: String) async -> TrackLookup? {
        let term = [Self.clean(artist), Self.clean(title)].filter { !$0.isEmpty }.joined(separator: " ")
        guard !term.isEmpty else { return nil }
        let key = term.lowercased()
        if let cached = cache[key] { return cached }
        if cache.count > 300 { cache.removeAll() } // ne nőjön a végtelenségig

        // Először a magyar Apple Musicban, aztán az amerikaiban keresünk.
        for country in ["hu", "us"] {
            if let found = await search(term: term, country: country) {
                cache[key] = found
                return found
            }
        }
        return nil
    }

    private func search(term: String, country: String) async -> TrackLookup? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1"),
            URLQueryItem(name: "country", value: country),
        ]
        guard let url = components?.url,
              let fetched = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(SearchResponse.self, from: fetched.0),
              let item = response.results.first else { return nil }

        var result = TrackLookup()
        if let art = item.artworkUrl100 {
            result.artworkURL = URL(string: art.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
        }
        if let link = item.trackViewUrl {
            result.appleMusicURL = URL(string: link)
        }
        result.album = item.collectionName ?? ""
        result.year = String((item.releaseDate ?? "").prefix(4))
        return result
    }

    /// "(Original Mix)", "[Remix]" és hasonlók levágása a jobb találatért.
    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s*[\\(\\[][^\\)\\]]*[\\)\\]]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
