import SwiftUI

/// Nagy lejátszó: lapozható borító, kijelölhető cím, Apple Music gomb.
struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var audioAddict: AudioAddictService
    @EnvironmentObject var tracks: TrackStore
    @Environment(\.dismiss) private var dismiss

    @State private var dragOffset: CGFloat = 0
    @State private var copied = false

    var body: some View {
        ZStack {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    coverCarousel
                    titleBlock
                    if player.hasTrack {
                        appleMusicButton
                        actionRow
                    }
                    controls
                    volumeRow
                    otherChannels
                    if !player.history.isEmpty {
                        historyList
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
    }

    // MARK: - Részek

    private var header: some View {
        HStack {
            CircleIconButton(symbol: "chevron.down", label: "Bezárás") { dismiss() }
            Spacer()
            VStack(spacing: 2) {
                Text(player.current?.name ?? "")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle().fill(Color.red).frame(width: 6, height: 6)
                    Text(["ÉLŐ", player.current?.group ?? "", player.positionText]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · "))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            RoutePicker()
                .frame(width: 44, height: 44)
                .glass(22)
        }
    }

    private var coverCarousel: some View {
        ZStack {
            if let previous = player.neighbor(-1) {
                ChannelArt(channel: previous)
                    .frame(width: 170, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .opacity(0.55)
                    .offset(x: -205 + dragOffset)
            }
            if let next = player.neighbor(1) {
                ChannelArt(channel: next)
                    .frame(width: 170, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .opacity(0.55)
                    .offset(x: 205 + dragOffset)
            }
            CoverView(size: 250, radius: 28)
                .shadow(color: .black.opacity(0.4), radius: 24, y: 14)
                .offset(x: dragOffset)
        }
        .frame(height: 260)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 15)
                .onChanged { value in dragOffset = value.translation.width }
                .onEnded { value in
                    if value.translation.width < -80 {
                        player.playNext(offset: 1)
                    } else if value.translation.width > 80 {
                        player.playNext(offset: -1)
                    }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragOffset = 0 }
                }
        )
        .accessibilityHint("Húzd oldalra a csatornaváltáshoz")
    }

    private var titleBlock: some View {
        VStack(spacing: 6) {
            SelectableText(title: player.title.isEmpty ? (player.current?.name ?? "") : player.title,
                           subtitle: player.artist)
            if let error = player.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            } else if player.hasTrack {
                Text("Ujjal rátartva kijelölheted és másolhatod")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if player.isBuffering {
                ProgressView()
            }
        }
    }

    private var appleMusicButton: some View {
        Group {
            if let url = player.appleMusicLink {
                Link(destination: url) {
                    HStack(spacing: 12) {
                        Image(systemName: "music.note")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 42, height: 42)
                            .background(Color.white.opacity(0.22), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(player.appleMusicURL != nil ? "Megnyitás Apple Musicban" : "Keresés Apple Musicban")
                                .font(.body.weight(.bold))
                            Text(player.appleMusicURL != nil
                                 ? (player.albumInfo.isEmpty ? "Megtalálva" : "Megtalálva · \(player.albumInfo)")
                                 : "Előadó és cím beírva")
                                .font(.caption)
                                .opacity(0.85)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.body.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 8)
                    .padding(.trailing, 16)
                    .frame(height: 58)
                    .background(Color.appleMusicRed, in: Capsule())
                }
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                UIPasteboard.general.string = player.trackText
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    copied = false
                }
            } label: {
                Label(copied ? "Másolva" : "Másolás", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .glass(22)
            }
            if let url = player.youtubeLink {
                Link(destination: url) {
                    Label("YouTube", systemImage: "play.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .glass(22)
                }
            }
            let saved = tracks.contains(artist: player.artist, title: player.title)
            CircleIconButton(symbol: saved ? "heart.fill" : "heart",
                             label: saved ? "Törlés a kedvenc számokból" : "Kedvenc számokhoz",
                             tint: .pink) {
                tracks.toggle(artist: player.artist, title: player.title, channelName: player.current?.name ?? "")
            }
        }
        .buttonStyle(.plain)
    }

    private var controls: some View {
        HStack(spacing: 44) {
            Button { player.playNext(offset: -1) } label: {
                Image(systemName: "backward.fill").font(.title)
            }
            .accessibilityLabel("Előző csatorna")
            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying || player.isBuffering ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .frame(width: 76, height: 76)
                    .background(Color.primary, in: Circle())
                    .foregroundStyle(Color(uiColor: .systemBackground))
            }
            .accessibilityLabel(player.isPlaying ? "Szünet" : "Lejátszás")
            Button { player.playNext(offset: 1) } label: {
                Image(systemName: "forward.fill").font(.title)
            }
            .accessibilityLabel("Következő csatorna")
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }

    private var volumeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            VolumeSlider().frame(height: 30)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
    }

    private var otherChannels: some View {
        let others = store.radios.filter { $0.id != player.current?.id }
        return Group {
            if !others.isEmpty && player.current?.kind == .audio {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Mi szól máshol?")
                        .font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(others) { channel in
                                Button {
                                    player.channelList = store.radios
                                    player.play(channel)
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        ChannelArt(channel: channel)
                                            .frame(width: 130, height: 100)
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        Text(channel.name)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        Text(audioAddict.nowPlaying[channel.nowPlayingKey] ?? channel.group)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 130)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
                .glass(24)
            }
        }
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Korábban szólt")
                .font(.headline)
            ForEach(player.history) { track in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title.isEmpty ? track.artist : track.title)
                            .font(.subheadline)
                        Text("\(track.artist) · \(track.channelName) · \(track.date.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let url = TrackLinks.appleMusicSearch(track.display) {
                        Link(destination: url) {
                            Image(systemName: "music.note")
                                .frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Keresés Apple Musicban")
                    }
                }
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = track.display
                    } label: {
                        Label("Másolás", systemImage: "doc.on.doc")
                    }
                }
                Divider().opacity(0.4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(24)
    }
}
