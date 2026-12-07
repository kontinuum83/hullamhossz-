import SwiftUI

/// Böngészés a DI.FM-hálózat összes csatornája között.
struct BrowseView: View {
    @EnvironmentObject var audioAddict: AudioAddictService
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var network = ""
    @State private var search = ""
    @State private var message: String?
    @State private var importingFavorites = false

    var body: some View {
        NavigationStack {
            ZStack {
                ThemeBackground()
                if audioAddict.hasKey {
                    content
                } else {
                    noKey
                }
            }
            .navigationTitle("Böngészés")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "piano, techno, sleep…")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kész") { dismiss() }
                }
            }
        }
        .task {
            if network.isEmpty { network = audioAddict.enabledNetworks.first?.id ?? "di" }
            if audioAddict.hasKey && audioAddict.catalog.isEmpty {
                await audioAddict.refreshCatalog()
            }
        }
    }

    private var filtered: [AAChannel] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let base: [AAChannel] = query.isEmpty
            ? audioAddict.channels(in: network)
            : audioAddict.catalog.filter { audioAddict.enabled.contains($0.network) }
        guard !query.isEmpty else { return base }
        return base.filter { $0.name.lowercased().contains(query) || $0.info.lowercased().contains(query) }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(audioAddict.enabledNetworks) { net in
                            let count = audioAddict.channels(in: net.id).count
                            Button {
                                network = net.id
                            } label: {
                                Text(count > 0 ? "\(net.name) \(count)" : net.name)
                                    .font(.subheadline.weight(network == net.id ? .bold : .regular))
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .background(network == net.id ? Color.primary : Color.clear, in: Capsule())
                                    .foregroundStyle(network == net.id ? Color(uiColor: .systemBackground) : Color.primary)
                                    .glass(18)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                Button {
                    importFavorites()
                } label: {
                    HStack {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kedvenceim betöltése a fiókból").font(.subheadline.weight(.semibold))
                            Text("Amit a DI.FM-en csillaggal megjelöltél").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if importingFavorites { ProgressView() }
                    }
                    .padding(14)
                    .glass(18)
                }
                .buttonStyle(.plain)
                .disabled(importingFavorites)
                .padding(.horizontal, 16)

                if let message {
                    Text(message)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.brand)
                        .padding(.horizontal, 16)
                }
                if let error = audioAddict.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 16)
                }

                Text("A ＋ gombbal a csatorna a Kedvencek közé kerül. A ▶ csak belehallgat.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)

                if audioAddict.isLoading && audioAddict.catalog.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Csatornák betöltése…")
                        Spacer()
                    }
                    .padding(.top, 30)
                }

                LazyVStack(spacing: 0) {
                    ForEach(filtered) { item in
                        row(item)
                        Divider().opacity(0.4)
                    }
                }
                .glass(22)
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
            .padding(.bottom, 40)
        }
        .refreshable {
            await audioAddict.refreshCatalog()
        }
    }

    private func row(_ item: AAChannel) -> some View {
        let channel = audioAddict.makeChannel(item)
        let added = store.containsAA(network: item.network, id: item.aaID)
        let playing = player.current?.isAudioAddict == true
            && player.current?.network == item.network
            && player.current?.aaID == item.aaID
        return HStack(spacing: 12) {
            ChannelArt(channel: channel)
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.semibold))
                Text(audioAddict.nowPlaying[item.id]?.text ?? item.info)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button {
                player.channelList = filtered.map { audioAddict.makeChannel($0) }
                player.play(channel)
            } label: {
                Image(systemName: playing ? "speaker.wave.2.fill" : "play.fill")
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Belehallgatás")
            Button {
                store.toggleAA(channel)
            } label: {
                Image(systemName: added ? "checkmark" : "plus")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(added ? Color.primary : Color.primary.opacity(0.12), in: Circle())
                    .foregroundStyle(added ? Color(uiColor: .systemBackground) : Color.primary)
            }
            .accessibilityLabel(added ? "Eltávolítás a Kedvencek közül" : "Hozzáadás a Kedvencekhez")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var noKey: some View {
        VStack(spacing: 14) {
            Image(systemName: "key.horizontal")
                .font(.system(size: 40))
                .foregroundStyle(Color.brand)
            Text("Előbb add meg a DI.FM kulcsodat")
                .font(.title3.bold())
            Text("Beállítások → Prémium rádiók. A kulcsot (Listen Key) bármelyik szolgáltató oldalán, a Settings menüben találod.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(30)
    }

    private func importFavorites() {
        importingFavorites = true
        message = nil
        Task {
            do {
                let favorites = try await audioAddict.importFavorites()
                let added = store.addAA(favorites.map { audioAddict.makeChannel($0) })
                message = favorites.isEmpty
                    ? "Nem találtam kedvencet a fiókban."
                    : "\(favorites.count) kedvencet találtam, \(added) új került a Kedvencek közé."
            } catch {
                message = error.localizedDescription
            }
            importingFavorites = false
        }
    }
}
