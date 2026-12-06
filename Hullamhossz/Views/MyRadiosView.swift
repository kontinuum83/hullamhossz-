import SwiftUI

/// Főoldal: csak a te kiválasztott rádióid.
struct MyRadiosView: View {
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var audioAddict: AudioAddictService
    var openSettings: () -> Void

    @State private var showBrowse = false
    @State private var showReorder = false
    @State private var showFavoriteTracks = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if store.radios.isEmpty {
                    emptyCard
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(store.radios) { channel in
                            RadioCard(channel: channel,
                                      nowText: nowText(for: channel),
                                      isCurrent: player.current?.id == channel.id,
                                      isPlaying: player.isPlaying)
                                .onTapGesture { play(channel) }
                                .contextMenu {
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
                                        Label("Eltávolítás a Rádióim közül", systemImage: "minus.circle")
                                    }
                                }
                        }
                    }

                    Button {
                        showBrowse = true
                    } label: {
                        Label("Csatorna hozzáadása", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .overlay(Capsule().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])).foregroundStyle(.secondary))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 190)
        }
        .task {
            while !Task.isCancelled {
                await audioAddict.refreshNowPlaying()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
        .sheet(isPresented: $showBrowse) { BrowseView() }
        .sheet(isPresented: $showReorder) { ReorderView() }
        .sheet(isPresented: $showFavoriteTracks) { FavoriteTracksView() }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(greeting) · \(store.radios.count) csatorna")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Rádióim")
                    .font(.system(size: 32, weight: .heavy))
            }
            Spacer()
            Button {
                showBrowse = true
            } label: {
                Label("Mind", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .glass(22)
            }
            .buttonStyle(.plain)
            Menu {
                Button { showReorder = true } label: { Label("Sorrend szerkesztése", systemImage: "arrow.up.arrow.down") }
                Button { showFavoriteTracks = true } label: { Label("Kedvenc számok", systemImage: "heart") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .glass(22)
            }
            .accessibilityLabel("További lehetőségek")
        }
        .padding(.top, 8)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 36))
                .foregroundStyle(Color.brand)
            Text("Válogasd össze a rádióidat")
                .font(.title3.bold())
            Text(audioAddict.hasKey
                 ? "Böngészd a DI.FM-hálózat csatornáit, vagy töltsd be a fiókodban megjelölt kedvenceket."
                 : "Add meg a DI.FM kulcsodat, és a hálózat összes csatornája elérhető lesz. Saját linkeket is importálhatsz.")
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
            .controlSize(.large)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(24)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<10: return "Jó reggelt"
        case 10..<18: return "Szép napot"
        case 18..<23: return "Jó estét"
        default: return "Jó éjszakát"
        }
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

/// Egy kártya a Rádióim rácsban.
struct RadioCard: View {
    let channel: Channel
    let nowText: String
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChannelArt(channel: channel)
                .frame(height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if isCurrent {
                        EqualizerBadge(animating: isPlaying)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(channel.name)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(nowText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(8)
        .glass(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(isCurrent ? 0.9 : 0), lineWidth: 2)
        )
        .contentShape(Rectangle())
    }
}

/// A Rádióim sorrendjének szerkesztése.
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
