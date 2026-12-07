import SwiftUI

struct ImportResult {
    var found = 0
    var added = 0
    var skipped = 0

    var message: String {
        if found == 0 { return "Nem találtam linket a szövegben." }
        return "\(found) csatornát találtam: \(added) új, \(skipped) már megvolt."
    }

    static func + (lhs: ImportResult, rhs: ImportResult) -> ImportResult {
        ImportResult(found: lhs.found + rhs.found, added: lhs.added + rhs.added, skipped: lhs.skipped + rhs.skipped)
    }
}

/// A saját csatornáid (Rádióim + videók), a telefonon tárolva.
@MainActor
final class ChannelStore: ObservableObject {
    @Published var channels: [Channel] = [] {
        didSet { save() }
    }

    private let fileURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("csatornak.json")
        load()
    }

    var radios: [Channel] { channels.filter { $0.kind == .audio } }
    var videos: [Channel] { channels.filter { $0.kind == .video } }

    // MARK: - Mentés / betöltés

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Channel].self, from: data) else { return }
        channels = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(channels) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - DI.FM-hálózat csatornái

    func containsAA(network: String, id: Int) -> Bool {
        channels.contains { $0.network == network && $0.aaID == id }
    }

    func toggleAA(_ channel: Channel) {
        if let index = channels.firstIndex(where: { $0.network == channel.network && $0.aaID == channel.aaID }) {
            channels.remove(at: index)
        } else {
            channels.append(channel)
        }
    }

    @discardableResult
    func addAA(_ list: [Channel]) -> Int {
        var updated = channels
        var added = 0
        for channel in list where !updated.contains(where: { $0.network == channel.network && $0.aaID == channel.aaID }) {
            updated.append(channel)
            added += 1
        }
        if added > 0 { channels = updated }
        return added
    }

    // MARK: - Importálás (txt, m3u, pls)

    func importText(_ text: String) -> ImportResult {
        let parsed = PlaylistParser.parse(text)
        var existing = Set(channels.map { $0.url.lowercased() })
        var toAdd: [Channel] = []
        var result = ImportResult(found: parsed.count)
        for channel in parsed {
            let key = channel.url.lowercased()
            if existing.contains(key) {
                result.skipped += 1
                continue
            }
            existing.insert(key)
            toAdd.append(channel)
            result.added += 1
        }
        if !toAdd.isEmpty { channels.append(contentsOf: toAdd) }
        return result
    }

    func importFile(at url: URL) throws -> ImportResult {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1250)
            ?? String(decoding: data, as: UTF8.self)
        return importText(text)
    }

    // MARK: - Szerkesztés

    func upsert(_ channel: Channel) {
        if let index = channels.firstIndex(where: { $0.id == channel.id }) {
            channels[index] = channel
        } else {
            channels.append(channel)
        }
    }

    func delete(_ channel: Channel) {
        channels.removeAll { $0.id == channel.id }
    }

    func deleteAll() {
        channels.removeAll()
    }

    func contains(_ channel: Channel) -> Bool {
        channels.contains { $0.id == channel.id }
    }

    func moveRadios(from offsets: IndexSet, to destination: Int) {
        var list = radios
        list.move(fromOffsets: offsets, toOffset: destination)
        channels = list + videos
    }

    func deleteRadios(at offsets: IndexSet) {
        let ids = offsets.map { radios[$0].id }
        channels.removeAll { ids.contains($0.id) }
    }

    // MARK: - Exportálás (biztonsági mentés txt-be)

    func exportText() -> String {
        var out = "# Wavelength csatornalista\n# Formátum: Név | link | (videó/rádió) | (logó link)\n"
        out += "# A prémium rádiók csatornái a kulccsal töltődnek be, ide csak a saját linkek kerülnek.\n"
        let own = channels.filter { !$0.isAudioAddict }
        var groupOrder: [String] = []
        for channel in own where !groupOrder.contains(channel.group) {
            groupOrder.append(channel.group)
        }
        groupOrder.sort { lhs, rhs in lhs.isEmpty && !rhs.isEmpty }
        for group in groupOrder {
            out += "\n"
            if !group.isEmpty { out += "[\(group)]\n" }
            for channel in own where channel.group == group {
                var parts = [channel.name, channel.url]
                if channel.kind != PlaylistParser.guessKind(channel.url) {
                    parts.append(channel.kind == .video ? "videó" : "rádió")
                }
                if !channel.logoURL.isEmpty { parts.append(channel.logoURL) }
                out += parts.joined(separator: " | ") + "\n"
            }
        }
        return out
    }
}

/// Kedvenc számok (a szív gombbal mentve).
@MainActor
final class TrackStore: ObservableObject {
    @Published private(set) var tracks: [TrackInfo] = []

    private let key = "kedvencSzamok"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([TrackInfo].self, from: data) {
            tracks = list
        }
    }

    func contains(artist: String, title: String) -> Bool {
        tracks.contains { $0.artist == artist && $0.title == title }
    }

    func toggle(artist: String, title: String, channelName: String) {
        if let index = tracks.firstIndex(where: { $0.artist == artist && $0.title == title }) {
            tracks.remove(at: index)
        } else {
            tracks.insert(TrackInfo(artist: artist, title: title, channelName: channelName, date: Date()), at: 0)
        }
        save()
    }

    func delete(at offsets: IndexSet) {
        tracks.remove(atOffsets: offsets)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tracks) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
