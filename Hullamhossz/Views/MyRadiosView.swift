import SwiftUI

/// Főoldal: csak a te kedvenc csatornáid, sűrűn, hogy sok látsszon egyszerre.
struct MyRadiosView: View {
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var audioAddict: AudioAddictService
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("radiosLayout") private var layout = "grid"
    var openSettings: () -> Void

    @State private var showBrowse = false
    @State private var showReorder = false
    @State private var showFavoriteTracks = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                if store.radios.isEmpty {
                    emptyCard
                } else if layout == "list" {
                    LazyVStack(spacing: 0) {
                        ForEach(store.radios) { channel in
                            Button { play(channel) } label: {
                                RadioRow(channel: channel,
                                         nowText: nowText(for: channel),
                                         isCurrent: player.current?.id == channel.id,
                                         isPlaying: player.isPlaying)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { menu(for: channel) }
                        }
                    }
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(store.radios) { channel in
                            Button { play(channel) } label: {
                                RadioTile(channel: channel,
                                          isCurrent: player.current?.id == channel.id,
                                          isPlaying: player.isPlaying)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { menu(for: channel) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 170)
        }
        .task(id: scenePhase) {
            // Csak akkor kérdezzük le, mi szól, ha az app látszik – és csak azokat a szolgáltatókat,
            // amelyekből van kedvenced.
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                let used = Array(Set(store.radios.filter { $0.isAudioAddict }.map { $0.network }))
                if !used.isEmpty { await audioAddict.refreshNowPlaying(networks: used) }
                try? await Task.sleep(nanoseconds: 45_000_000_000)
            }
        }
        .sheet(isPresented: $showBrowse) { BrowseView() }
        .sheet(isPresented: $showReorder) { ReorderView() }
        .sheet(isPresented: $showFavoriteTracks) { FavoriteTracksView() }
    }

    @ViewBuilder
    private func menu(for channel: Channel) -> some View {
        Button { play(channel) } label: { Label("Lejátszás", systemImage: "play") }
        if !channel.isAudioAddict {
            Button {
                var moved = channel
                moved.kind = .video
                if player.current?.id == channel.id { player.stop() }
                store.upsert(moved)
            } label: {
                Label("Áthelyezés a videókhoz", systemImage: "tv")
            }
        }
        Button(role: .destructive) {
            if player.current?.id == channel.id { player.stop() }
            store.delete(channel)
        } label: {
            Label("Eltávolítás a kedvencek közül", systemImage: "minus.circle")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(AppInfo.name.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                Spacer()
                Text("BÉTA")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xE8C56A), in: RoundedRectangle(cornerRadius: 4))
            }
            HStack(alignment: .center, spacing: 8) {
                Text("Kedvencek")
                    .font(.system(size: 28, weight: .bold))
                Text("\(store.radios.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Nézet", selection: $layout) {
                    Image(systemName: "square.grid.2x2").tag("grid")
                    Image(systemName: "list.bullet").tag("list")
                }
                .pickerStyle(.segmented)
                .frame(width: 92)
                Menu {
                    Button { showBrowse = true } label: { Label("Csatorna hozzáadása", systemImage: "plus") }
                    Button { showReorder = true } label: { Label("Sorrend szerkesztése", systemImage: "arrow.up.arrow.down") }
                    Button { showFavoriteTracks = true } label: { Label("Kedvenc számok", systemImage: "heart") }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .accessibilityLabel("Hozzáadás és egyebek")
            }
        }
        .padding(.top, 6)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Válogasd össze a kedvenceidet")
                .font(.title3.bold())
            Text(audioAddict.hasKey
                 ? "Böngészd a prémium rádiók csatornáit, vagy töltsd be azokat, amiket a hivatalos appokban csillaggal jelöltél."
                 : "Add meg a Listen Key-t a Beállításokban, és a teljes csatornacsalád (DI.FM, RadioTunes, ZenRadio, ClassicalRadio, JazzRadio, RockRadio) elérhető lesz. Saját linkeket is importálhatsz.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                if audioAddict.hasKey {
                    Button { showBrowse = true } label: { Label("Böngészés", systemImage: "magnifyingglass") }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { openSettings() } label: { Label("Kulcs megadása", systemImage: "key") }
                        .buttonStyle(.borderedProminent)
                }
                ImportMenu {
                    Label("Importálás", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(16)
    }

    private func nowText(for channel: Channel) -> String {
        if player.current?.id == channel.id && player.hasTrack {
            return player.trackText
        }
        if channel.isAudioAddict, let now = audioAddict.nowPlaying[channel.nowPlayingKey] {
            return now.text
        }
        if !channel.info.isEmpty { return channel.info }
        return channel.group.isEmpty ? "Rádió" : channel.group
    }

    private func play(_ channel: Channel) {
        player.channelList = store.radios
        player.play(channel)
    }
}

/// Kis négyzetes csempe a rácsban (4 oszlop).
struct RadioTile: View {
    let channel: Channel
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { ChannelArt(channel: channel) }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if isCurrent {
                        EqualizerBadge(animating: isPlaying).scaleEffect(0.8).padding(3)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary, lineWidth: isCurrent ? 2 : 0)
                )
            Text(channel.name)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 27, alignment: .topLeading)
        }
        .contentShape(Rectangle())
    }
}

/// Egy sor a lista nézetben.
struct RadioRow: View {
    let channel: Channel
    let nowText: String
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 12) {
            Color.clear
                .frame(width: 42, height: 42)
                .overlay { ChannelArt(channel: channel) }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(nowText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if isCurrent {
                EqualizerBadge(animating: isPlaying).scaleEffect(0.8)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isCurrent ? Color.primary.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A Kedvencek sorrendjének szerkesztése.
struct ReorderView: View {
    @EnvironmentObject var store: ChannelStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.radios) { channel in
                    HStack(spacing: 12) {
                        ChannelArt(channel: channel)
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(channel.name)
                    }
                }
                .onMove(perform: store.moveRadios)
                .onDelete(perform: store.deleteRadios)
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Sorrend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kész") { dismiss() }
                }
            }
        }
    }
}

/// A szívvel mentett számok.
struct FavoriteTracksView: View {
    @EnvironmentObject var tracks: TrackStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if tracks.tracks.isEmpty {
                    Text("Még nincs kedvenc számod. A lejátszóban a szívvel mentheted el, ami épp szól.")
                        .foregroundStyle(.secondary)
                }
                ForEach(tracks.tracks) { track in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title).font(.body.weight(.semibold))
                        Text("\(track.artist) · \(track.channelName) · \(track.date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            if let url = TrackLinks.appleMusicSearch(track.display) {
                                Link(destination: url) { Label("Apple Music", systemImage: "music.note") }
                            }
                            if let url = TrackLinks.youtubeSearch(track.display) {
                                Link(destination: url) { Label("YouTube", systemImage: "play.rectangle") }
                            }
                            Button {
                                UIPasteboard.general.string = track.display
                            } label: {
                                Label("Másolás", systemImage: "doc.on.doc")
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete(perform: tracks.delete)
            }
            .navigationTitle("Kedvenc számok")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kész") { dismiss() }
                }
            }
        }
    }
}
