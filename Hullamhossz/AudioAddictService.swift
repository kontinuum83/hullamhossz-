import Foundation

/// A DI.FM-hálózat egyik szolgáltatója.
struct AANetwork: Identifiable, Hashable {
    let id: String
    let name: String
    let domain: String

    var listenBase: String { "https://listen.\(domain)" }

    static let all: [AANetwork] = [
        AANetwork(id: "di", name: "DI.FM", domain: "di.fm"),
        AANetwork(id: "radiotunes", name: "RadioTunes", domain: "radiotunes.com"),
        AANetwork(id: "zenradio", name: "ZenRadio", domain: "zenradio.com"),
        AANetwork(id: "classicalradio", name: "ClassicalRadio", domain: "classicalradio.com"),
        AANetwork(id: "jazzradio", name: "JazzRadio", domain: "jazzradio.com"),
        AANetwork(id: "rockradio", name: "RockRadio", domain: "rockradio.com"),
    ]

    static func named(_ id: String) -> AANetwork? {
        all.first { $0.id == id }
    }
}

/// Egy csatorna a hálózat katalógusából.
struct AAChannel: Identifiable, Codable, Hashable {
    var network: String
    var aaID: Int
    var key: String
    var name: String
    var playlist: String
    var info: String = ""
    var imageURL: String = ""

    var id: String { "\(network):\(aaID)" }
}

/// Ami épp szól egy csatornán (a DI.FM adatából), kezdési idővel és hosszal.
struct AANow: Hashable {
    var artist: String
    var title: String
    var start: Date?
    var duration: Double

    var text: String { [artist, title].filter { !$0.isEmpty }.joined(separator: " – ") }
}

/// A DI.FM-hálózat elérése a személyes kulccsal (listen key).
@MainActor
final class AudioAddictService: ObservableObject {
    @Published private(set) var listenKey: String = ""
    @Published private(set) var enabled: Set<String> = []
    @Published private(set) var catalog: [AAChannel] = []
    @Published private(set) var nowPlaying: [String: AANow] = [:]
    @Published private(set) var isLoading = false
    @Published var lastError: String?

    private var streamCache: [String: URL] = [:]
    private let cacheURL: URL

    enum AAError: LocalizedError {
        case http(Int)
        case noStream
        case noKey

        var errorDescription: String? {
            switch self {
            case .http(let code): return "A szerver hibát adott (\(code))."
            case .noStream: return "Nem találtam stream linket ehhez a csatornához."
            case .noKey: return "Előbb add meg a Listen Key-t a Beállítások → Prémium rádiók részben."
            }
        }
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        cacheURL = docs.appendingPathComponent("aa_katalogus.json")
        listenKey = Keychain.load("listenKey") ?? ""
        if let saved = UserDefaults.standard.array(forKey: "aaNetworks") as? [String] {
            enabled = Set(saved)
        } else {
            enabled = ["di", "radiotunes", "zenradio", "classicalradio"]
        }
        if let data = try? Data(contentsOf: cacheURL),
           let list = try? JSONDecoder().decode([AAChannel].self, from: data) {
            catalog = list
        }
    }

    var hasKey: Bool { !listenKey.isEmpty }

    var enabledNetworks: [AANetwork] {
        AANetwork.all.filter { enabled.contains($0.id) }
    }

    func channels(in network: String) -> [AAChannel] {
        catalog.filter { $0.network == network }
    }

    func saveKey(_ key: String) {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        listenKey = clean
        Keychain.save(clean, key: "listenKey")
        streamCache.removeAll()
    }

    func setNetwork(_ id: String, on: Bool) {
        if on { enabled.insert(id) } else { enabled.remove(id) }
        UserDefaults.standard.set(Array(enabled), forKey: "aaNetworks")
    }

    func makeChannel(_ c: AAChannel) -> Channel {
        Channel(name: c.name,
                url: c.playlist,
                kind: .audio,
                group: AANetwork.named(c.network)?.name ?? "",
                logoURL: c.imageURL,
                network: c.network,
                aaID: c.aaID,
                aaKey: c.key,
                info: c.info)
    }

    // MARK: - Letöltés

    private func get(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Mozilla/5.0 (iPhone) Hullamhossz", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AAError.http(http.statusCode)
        }
        return data
    }

    /// A kulcsot kétféle formában is megpróbáljuk (?listen_key=KULCS és ?KULCS).
    private func getWithKey(_ base: String) async -> Data? {
        let separator = base.contains("?") ? "&" : "?"
        for suffix in ["listen_key=\(listenKey)", listenKey] {
            if let data = try? await get(base + separator + suffix),
               Self.plsFirstFile(String(decoding: data, as: UTF8.self)) != nil {
                return data
            }
        }
        return nil
    }

    /// Az összes csatorna letöltése a bekapcsolt szolgáltatóktól.
    func refreshCatalog() async {
        isLoading = true
        lastError = nil
        defer { isLoading = false }

        var result: [AAChannel] = []
        var failed: [String] = []

        for net in enabledNetworks {
            do {
                let data = try await get("\(net.listenBase)/premium_high")
                guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
                    failed.append(net.name)
                    continue
                }
                var list: [AAChannel] = array.compactMap { item in
                    guard let id = (item["id"] as? NSNumber)?.intValue,
                          let key = item["key"] as? String,
                          let name = item["name"] as? String else { return nil }
                    let playlist = (item["playlist"] as? String) ?? "\(net.listenBase)/premium_high/\(key).pls"
                    return AAChannel(network: net.id, aaID: id, key: key, name: name, playlist: playlist)
                }

                // Logók és leírások (ha nem sikerül, a lista enélkül is jó).
                if let extra = try? await get("https://api.audioaddict.com/v1/\(net.id)/channels"),
                   let details = (try? JSONSerialization.jsonObject(with: extra)) as? [[String: Any]] {
                    var byID: [Int: [String: Any]] = [:]
                    for item in details {
                        if let id = (item["id"] as? NSNumber)?.intValue { byID[id] = item }
                    }
                    for index in list.indices {
                        guard let item = byID[list[index].aaID] else { continue }
                        list[index].info = (item["description_short"] as? String)
                            ?? (item["description"] as? String) ?? ""
                        if let images = item["images"] as? [String: Any],
                           let raw = (images["square"] as? String) ?? (images["default"] as? String) {
                            list[index].imageURL = Self.cleanImageURL(raw)
                        }
                    }
                }

                list.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                result += list
            } catch {
                failed.append(net.name)
            }
        }

        if !result.isEmpty {
            catalog = result
            if let data = try? JSONEncoder().encode(result) {
                try? data.write(to: cacheURL, options: .atomic)
            }
        }
        if !failed.isEmpty {
            lastError = "Nem sikerült betölteni: " + failed.joined(separator: ", ")
        }
    }

    /// A fiókodban megjelölt kedvencek (ugyanaz, mint a "Favorite Channels" pls).
    func importFavorites() async throws -> [AAChannel] {
        guard hasKey else { throw AAError.noKey }
        if catalog.isEmpty { await refreshCatalog() }

        var found: [AAChannel] = []
        for net in enabledNetworks {
            guard let data = await getWithKey("\(net.listenBase)/premium_high/favorites.pls") else { continue }
            let text = String(decoding: data, as: UTF8.self)
            let available = channels(in: net.id)
            for title in Self.plsTitles(text) {
                let name = (title.range(of: " - ").map { String(title[$0.upperBound...]) } ?? title)
                    .trimmingCharacters(in: .whitespaces)
                if let match = available.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    found.append(match)
                }
            }
        }
        return found
    }

    /// A lejátszható stream link előállítása a kulccsal.
    func streamURL(for channel: Channel) async throws -> URL {
        guard hasKey else { throw AAError.noKey }
        if let cached = streamCache[channel.nowPlayingKey] { return cached }

        let net = AANetwork.named(channel.network)
        let playlist = channel.url.isEmpty
            ? "\(net?.listenBase ?? "")/premium_high/\(channel.aaKey).pls"
            : channel.url

        var resolved: URL?
        if let data = await getWithKey(playlist),
           let file = Self.plsFirstFile(String(decoding: data, as: UTF8.self)) {
            let full = file.contains("?") ? file : file + "?" + listenKey
            resolved = URL(string: full)
        }
        // Tartalék: a szokásos prémium szerver-minta.
        if resolved == nil, let net {
            resolved = URL(string: "http://prem2.\(net.domain):80/\(channel.aaKey)_hi?\(listenKey)")
        }
        guard let url = resolved else { throw AAError.noStream }
        streamCache[channel.nowPlayingKey] = url
        return url
    }

    /// Mi szól most a csatornákon (a kártyákra és a lejátszóba).
    func refreshNowPlaying(networks: [String]? = nil) async {
        var map = nowPlaying
        let ids = networks ?? enabledNetworks.map { $0.id }
        for netID in ids {
            guard let data = try? await get("https://api.audioaddict.com/v1/\(netID)/currently_playing"),
                  let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { continue }
            for item in array {
                guard let id = (item["channel_id"] as? NSNumber)?.intValue,
                      let track = item["track"] as? [String: Any] else { continue }
                let artist = (track["display_artist"] as? String) ?? ""
                let title = (track["display_title"] as? String) ?? ""
                guard !artist.isEmpty || !title.isEmpty else { continue }
                let duration = (track["duration"] as? NSNumber)?.doubleValue ?? 0
                let startText = (track["start_time"] as? String) ?? (item["start_time"] as? String) ?? ""
                map["\(netID):\(id)"] = AANow(artist: artist, title: title,
                                              start: Self.parseDate(startText), duration: duration)
            }
        }
        nowPlaying = map
    }

    private static func parseDate(_ text: String) -> Date? {
        guard !text.isEmpty else { return nil }
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    // MARK: - Segédek

    static func cleanImageURL(_ raw: String) -> String {
        var s = raw
        if let brace = s.range(of: "{") { s = String(s[..<brace.lowerBound]) }
        if s.hasPrefix("//") { s = "https:" + s }
        return s + "?size=300x300"
    }

    private static func plsEntries(_ text: String, prefix: String) -> [(Int, String)] {
        var entries: [(Int, String)] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).lowercased()
            guard key.hasPrefix(prefix), let n = Int(String(key.dropFirst(prefix.count))) else { continue }
            entries.append((n, String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)))
        }
        return entries.sorted { $0.0 < $1.0 }
    }

    static func plsTitles(_ text: String) -> [String] {
        plsEntries(text, prefix: "title").map { $0.1 }
    }

    static func plsFirstFile(_ text: String) -> String? {
        plsEntries(text, prefix: "file").first?.1
    }
}
