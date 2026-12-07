import SwiftUI

struct RootView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case radios, video, m3, settings

        var id: String { rawValue }

        var title: String {
            switch self {
            case .radios: return "Kedvencek"
            case .video: return "Videó"
            case .m3: return "M3"
            case .settings: return "Beállítások"
            }
        }

        var symbol: String {
            switch self {
            case .radios: return "star"
            case .video: return "play.rectangle"
            case .m3: return "tv"
            case .settings: return "gearshape"
            }
        }
    }

    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var store: ChannelStore
    @AppStorage("theme") private var themeRaw = AppTheme.aurora.rawValue
    @State private var tab: Tab = .radios
    @State private var showNowPlaying = false
    @State private var showVideo = false
    @State private var alertMessage: String?

    var body: some View {
        ZStack(alignment: .bottom) {
            ThemeBackground(m3: tab == .m3)

            Group {
                switch tab {
                case .radios:
                    MyRadiosView(openSettings: { tab = .settings })
                case .video:
                    VideoListView(onPlayVideo: { showVideo = true })
                case .m3:
                    M3View()
                case .settings:
                    SettingsView()
                }
            }

            VStack(spacing: 8) {
                if player.current != nil {
                    MiniPlayer {
                        if player.current?.kind == .video {
                            showVideo = true
                        } else {
                            showNowPlaying = true
                        }
                    }
                    .padding(.horizontal, 10)
                }
                TabBar(tab: $tab)
            }
        }
        .preferredColorScheme(AppTheme(rawValue: themeRaw) == .frost ? .light : .dark)
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView()
        }
        .fullScreenCover(isPresented: $showVideo) {
            VideoScreen()
        }
        .onChange(of: player.videoDetectedFor) { id in
            // Egy "rádióként" mentett linkről kiderült, hogy videó: átrakjuk a videók közé és képpel mutatjuk.
            guard let id, var channel = store.channels.first(where: { $0.id == id }) else { return }
            channel.kind = .video
            store.upsert(channel)
            player.markCurrentAsVideo()
            alertMessage = "„\(channel.name)” videó, ezért átkerült a Videó fülre."
            if showNowPlaying {
                showNowPlaying = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showVideo = true }
            } else {
                showVideo = true
            }
        }
        .onOpenURL { url in
            if let result = try? store.importFile(at: url) {
                alertMessage = result.message
            }
        }
        .alert(alertMessage ?? "", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        }
    }
}

// MARK: - Alsó menüsor (egyszerű, teljes szélességű)

struct TabBar: View {
    @Binding var tab: RootView.Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootView.Tab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab == item ? item.symbol + ".fill" : item.symbol)
                            .font(.system(size: 19, weight: .regular))
                            .frame(height: 22)
                        Text(item.title)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 2)
                    .foregroundStyle(tab == item ? Color.primary : Color.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(alignment: .top) {
            Rectangle()
                .fill(.bar)
                .overlay(alignment: .top) { Divider() }
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: - Mini lejátszó

struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var tracks: TrackStore
    @Environment(\.openURL) private var openURL
    var onTap: () -> Void

    var body: some View {
        if let channel = player.current {
            HStack(spacing: 12) {
                CoverView(size: 46, radius: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.title.isEmpty ? channel.name : player.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(subtitle(for: channel))
                        .font(.caption)
                        .foregroundStyle(player.errorMessage == nil ? Color.secondary : Color.red)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if player.isBuffering {
                    ProgressView()
                }
                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying || player.isBuffering ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 46, height: 46)
                        .background(Color.primary, in: Circle())
                        .foregroundStyle(Color(uiColor: .systemBackground))
                }
                .accessibilityLabel(player.isPlaying ? "Szünet" : "Lejátszás")
                Button {
                    player.stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 46)
                }
                .accessibilityLabel("Leállítás")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .bottom) { MiniProgressLine().padding(.horizontal, 14) }
            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .contextMenu {
                if player.hasTrack {
                    TrackMenuItems(channelName: channel.name)
                }
            }
        }
    }

    private func subtitle(for channel: Channel) -> String {
        if let error = player.errorMessage { return error }
        if player.artist.isEmpty { return channel.name }
        return "\(player.artist) · \(channel.name)"
    }
}

/// Vékony folyamatcsík a mini lejátszó alján (csak ha ismert a szám hossza).
struct MiniProgressLine: View {
    @EnvironmentObject var player: PlayerManager

    var body: some View {
        if let start = player.trackStart, player.trackDuration > 0 {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                let ratio = min(1, max(0, context.date.timeIntervalSince(start) / player.trackDuration))
                GeometryReader { geo in
                    Capsule().fill(Color.primary.opacity(0.6))
                        .frame(width: geo.size.width * ratio, height: 2)
                }
                .frame(height: 2)
            }
        }
    }
}

/// A szám menüje (hosszan nyomva): másolás, Apple Music, YouTube, kedvenc.
struct TrackMenuItems: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var tracks: TrackStore
    @Environment(\.openURL) private var openURL
    let channelName: String

    var body: some View {
        Button {
            UIPasteboard.general.string = player.trackText
        } label: {
            Label("Másolás (előadó – cím)", systemImage: "doc.on.doc")
        }
        if let url = player.appleMusicLink {
            Button {
                openURL(url)
            } label: {
                Label(player.appleMusicURL != nil ? "Megnyitás Apple Musicban" : "Keresés Apple Musicban", systemImage: "music.note")
            }
        }
        if let url = player.youtubeLink {
            Button {
                openURL(url)
            } label: {
                Label("Keresés YouTube-on", systemImage: "play.rectangle")
            }
        }
        Button {
            tracks.toggle(artist: player.artist, title: player.title, channelName: channelName)
        } label: {
            let saved = tracks.contains(artist: player.artist, title: player.title)
            Label(saved ? "Törlés a kedvenc számokból" : "Kedvenc számokhoz", systemImage: saved ? "heart.slash" : "heart")
        }
    }
}
