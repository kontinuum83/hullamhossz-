import SwiftUI

/// Egy friss feltöltés az M3 archívumból (a te m3-archiv tárolód feed.json-jából).
struct M3Item: Decodable, Identifiable, Hashable {
    let title: String
    let url: String
    let desc: String
    let firstSeen: String
    let type: String

    var id: String { url + title }

    enum CodingKeys: String, CodingKey {
        case title, url, desc, type
        case firstSeen = "first_seen"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        desc = try c.decodeIfPresent(String.self, forKey: .desc) ?? ""
        firstSeen = try c.decodeIfPresent(String.self, forKey: .firstSeen) ?? ""
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
    }
}

private struct M3Feed: Decodable {
    let items: [M3Item]
}

/// M3: élő adás és műsorújság (hivatalos oldal az appon belül) + friss feltöltések.
struct M3View: View {
    static let officialURL = URL(string: "https://nemzetiarchivum.hu/m3")!
    static let feedURL = URL(string: "https://kontinuum83.github.io/m3-archiv/feed.json")!

    @State private var items: [M3Item] = []
    @State private var loading = false
    @State private var failed = false
    @State private var search = ""
    @State private var filter = "Mind"
    @State private var web: WebLink?

    private let filters = ["Mind", "Műsor", "Sorozat"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                liveCard
                searchField
                filterChips
                Text("Legújabb feltöltések")
                    .font(.title3.bold())
                    .padding(.top, 4)
                if loading && items.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }.padding(30)
                } else if failed && items.isEmpty {
                    Text("Nem sikerült betölteni a friss feltöltéseket. Húzd le a frissítéshez.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { item in
                        Button {
                            if let url = URL(string: item.url) { web = WebLink(url: url) }
                        } label: {
                            row(item)
                        }
                        .buttonStyle(.plain)
                        Divider().opacity(0.4)
                    }
                }
                .glass(22)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 190)
        }
        .refreshable { await load() }
        .task { if items.isEmpty { await load() } }
        .sheet(item: $web) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("M3").font(.system(size: 32, weight: .heavy))
                Text("Nemzeti Archívum").font(.footnote).foregroundStyle(.secondary)
            }
            TestPatternStripe()
        }
        .padding(.top, 8)
    }

    private var liveCard: some View {
        Button {
            web = WebLink(url: Self.officialURL)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [Color(hex: 0x1E3A8A), Color(hex: 0x111827)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 52))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    HStack(spacing: 6) {
                        Circle().fill(Color.white).frame(width: 7, height: 7)
                        Text("ÉLŐ").font(.caption.weight(.heavy))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 6))
                    .padding(10)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Élő adás és műsorújság").font(.headline)
                    Text("Az M3 hivatalos lejátszója és napokra lapozható műsorújsága, az appon belül.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .glass(24)
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Keresés a friss műsorok között", text: $search)
                .textInputAutocapitalization(.never)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .accessibilityLabel("Keresés törlése")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .glass(23)
    }

    private var filterChips: some View {
        HStack(spacing: 8) {
            ForEach(filters, id: \.self) { name in
                Button {
                    filter = name
                } label: {
                    Text(name)
                        .font(.subheadline.weight(filter == name ? .bold : .regular))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(filter == name ? Color.primary : Color.clear, in: Capsule())
                        .foregroundStyle(filter == name ? Color(uiColor: .systemBackground) : Color.primary)
                        .glass(17)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var filtered: [M3Item] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return items.filter { item in
            let typeOK: Bool
            switch filter {
            case "Műsor": typeOK = item.type == "műsor"
            case "Sorozat": typeOK = item.type == "sorozat"
            default: typeOK = true
            }
            let searchOK = query.isEmpty
                || item.title.lowercased().contains(query)
                || item.desc.lowercased().contains(query)
            return typeOK && searchOK
        }
    }

    private func row(_ item: M3Item) -> some View {
        HStack(alignment: .top, spacing: 12) {
            GradientArt(seed: item.title)
                .frame(width: 72, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Text(item.type)
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(.white)
                        .padding(4)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Text(item.desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(item.firstSeen)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .contentShape(Rectangle())
    }

    private func load() async {
        loading = true
        defer { loading = false }
        var request = URLRequest(url: Self.feedURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let fetched = try? await URLSession.shared.data(for: request),
           let feed = try? JSONDecoder().decode(M3Feed.self, from: fetched.0) {
            items = feed.items
            failed = false
        } else {
            failed = true
        }
    }
}

/// A tesztábra színcsíkjai (az M3 app jele).
struct TestPatternStripe: View {
    private let colors: [UInt32] = [0xC0C0C0, 0xC0C000, 0x00C0C0, 0x00C000, 0xC000C0, 0xC00000, 0x0000C0]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(colors, id: \.self) { hex in
                Color(hex: hex)
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}
