import SwiftUI

/// Nagy lejátszó: lapozható borító, album a cím felett, kis Apple Music / YouTube / másolás gombok.
struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var audioAddict: AudioAddictService
    @EnvironmentObject var tracks: TrackStore
    @Environment(\.dismiss) private var dismiss

    @State private var dragOffset: CGFloat = 0
    @State private var copied = false

    @AppStorage("timeShowsTotal") private var timeShowsTotal = false

    var body: some View {
        ZStack {
            ThemeBackground(forPlayer: true)
            ScrollView {
                VStack(spacing: 18) {
                    header
                    coverCarousel
                    titleBlock
                    if player.hasTrack {
                        actionRow
                    }
                    progressRow
                    controls
                    volumeRow
                    if !player.history.isEmpty {
                        historyList
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
    }

    // MARK: - Részek

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bezárás")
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
        }
    }

    private var coverCarousel: some View {
        ZStack {
            CoverView(size: 300, radius: 14)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                .offset(x: dragOffset)
        }
        .frame(height: 304)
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

    /// Album (kicsi, felül) → cím → előadó, balra igazítva, mellette a szív.
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !player.albumInfo.isEmpty {
                HStack(spacing: 6) {
                    Text("ALBUM")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary, lineWidth: 1))
                    Text(player.albumInfo)
                        .font(.footnote)
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 10) {
                SelectableText(title: player.title.isEmpty ? (player.current?.name ?? "") : player.title,
                               subtitle: player.artist)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if player.hasTrack {
                    let saved = tracks.contains(artist: player.artist, title: player.title)
                    Button {
                        tracks.toggle(artist: player.artist, title: player.title, channelName: player.current?.name ?? "")
                    } label: {
                        Image(systemName: saved ? "heart.fill" : "heart")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(saved ? Color.pink : Color.primary)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(saved ? "Törlés a kedvenc számokból" : "Kedvenc számokhoz")
                }
            }
            if let error = player.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if !player.hasTrack && player.isBuffering {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Kis kerek gombok: Apple Music, YouTube, másolás.
    private var actionRow: some View {
        HStack(spacing: 12) {
            if let url = player.appleMusicLink {
                Link(destination: url) {
                    smallRound(symbol: "music.note", fill: Color.appleMusicRed, foreground: .white)
                }
                .accessibilityLabel(player.appleMusicURL != nil ? "Megnyitás Apple Musicban" : "Keresés Apple Musicban")
            }
            if let url = player.youtubeLink {
                Link(destination: url) {
                    smallRound(symbol: "play.rectangle.fill", fill: Color.primary.opacity(0.1), foreground: .primary)
                }
                .accessibilityLabel("Keresés YouTube-on")
            }
            Button {
                UIPasteboard.general.string = player.trackText
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    copied = false
                }
            } label: {
                smallRound(symbol: copied ? "checkmark" : "doc.on.doc", fill: Color.primary.opacity(0.1), foreground: .primary)
            }
            .accessibilityLabel(copied ? "Másolva" : "Előadó és cím másolása")
            if copied {
                Text("Másolva").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .buttonStyle(.plain)
    }

    private func smallRound(symbol: String, fill: Color, foreground: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: 42, height: 42)
            .background(fill, in: Circle())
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

    /// Időszámláló: balra az eltelt idő, jobbra (koppintásra váltva) a hátralévő vagy a teljes hossz.
    private var progressRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let info = progress(at: context.date)
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.18))
                        Capsule().fill(Color.primary)
                            .frame(width: geo.size.width * info.ratio)
                    }
                }
                .frame(height: 4)
                HStack {
                    Text(info.left)
                    Spacer()
                    if !info.right.isEmpty {
                        Text(info.right)
                            .padding(.leading, 30)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                            .onTapGesture { timeShowsTotal.toggle() }
                            .accessibilityHint("Koppints: hátralévő idő vagy teljes hossz")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            .opacity(player.trackStart == nil ? 0 : 1)
        }
    }

    private func progress(at now: Date) -> (ratio: CGFloat, left: String, right: String) {
        guard let start = player.trackStart else { return (0, "", "") }
        let elapsed = max(0, now.timeIntervalSince(start))
        let duration = player.trackDuration
        guard duration > 0 else { return (0, clock(elapsed), "") }
        let shown = min(elapsed, duration)
        let right = timeShowsTotal ? clock(duration) : "−" + clock(duration - shown)
        return (CGFloat(shown / duration), clock(shown), right)
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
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
        .glass(14)
    }
}
