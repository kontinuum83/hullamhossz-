import SwiftUI

/// Videós csatornák (m3u8, mp4, IPTV-listák).
struct VideoListView: View {
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var player: PlayerManager
    var onPlayVideo: () -> Void

    @State private var editing: Channel?
    @State private var search = ""

    private var videos: [Channel] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return store.videos }
        return store.videos.filter { $0.name.lowercased().contains(query) || $0.group.lowercased().contains(query) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(store.videos.count) csatorna")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("Videó")
                            .font(.system(size: 32, weight: .heavy))
                    }
                    Spacer()
                    ImportMenu {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .bold))
                            .frame(width: 44, height: 44)
                            .glass(22)
                    }
                    .accessibilityLabel("Videó hozzáadása")
                }
                .padding(.top, 8)

                if store.videos.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "play.rectangle.on.rectangle")
                            .font(.system(size: 34))
                            .foregroundStyle(Color.brand)
                        Text("Még nincs videós csatornád").font(.title3.bold())
                        Text("Importálj egy m3u / m3u8 lejátszási listát (IPTV), vagy adj meg egy linket kézzel. Ami .m3u8 vagy .mp4, az videóként kerül ide; a sor végére írt „| videó” is ide teszi.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glass(24)
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Keresés", text: $search)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .glass(22)

                    LazyVStack(spacing: 0) {
                        ForEach(videos) { channel in
                            HStack(spacing: 12) {
                                ChannelArt(channel: channel)
                                    .frame(width: 64, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(channel.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(channel.group.isEmpty ? "Videó" : channel.group)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if player.current?.id == channel.id {
                                    EqualizerBadge(animating: player.isPlaying)
                                } else {
                                    Image(systemName: "play.fill").foregroundStyle(.secondary)
                                }
                            }
                            .padding(12)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                player.channelList = store.videos
                                player.play(channel)
                                onPlayVideo()
                            }
                            .contextMenu {
                                Button { editing = channel } label: { Label("Szerkesztés", systemImage: "pencil") }
                                Button {
                                    var moved = channel
                                    moved.kind = .audio
                                    if player.current?.id == channel.id { player.stop() }
                                    store.upsert(moved)
                                } label: {
                                    Label("Áthelyezés a rádiókhoz", systemImage: "radio")
                                }
                                Button { UIPasteboard.general.string = channel.url } label: { Label("Link másolása", systemImage: "link") }
                                Button(role: .destructive) {
                                    if player.current?.id == channel.id { player.stop() }
                                    store.delete(channel)
                                } label: {
                                    Label("Törlés", systemImage: "trash")
                                }
                            }
                            Divider().opacity(0.4)
                        }
                    }
                    .glass(22)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 190)
        }
        .sheet(item: $editing) { channel in EditChannelView(channel: channel) }
    }
}
