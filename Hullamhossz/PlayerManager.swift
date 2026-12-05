import AVFoundation
import MediaPlayer
import UIKit

/// A lejátszó: stream indítása, számcím figyelése, borító, Apple Music link, zárolt képernyő.
@MainActor
final class PlayerManager: NSObject, ObservableObject {
    @Published private(set) var current: Channel?
    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published private(set) var artist = ""
    @Published private(set) var title = ""
    @Published private(set) var artworkURL: URL?
    @Published private(set) var artworkImage: UIImage?
    @Published private(set) var appleMusicURL: URL?
    @Published private(set) var albumInfo = ""
    @Published private(set) var history: [TrackInfo] = []
    @Published var errorMessage: String?

    let player = AVPlayer()

    /// A lista, amiben lapozunk (általában a Rádióim sorrendje).
    var channelList: [Channel] = []
    weak var audioAddict: AudioAddictService?

    private var metadataOutput: AVPlayerItemMetadataOutput?
    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var artworkTask: Task<Void, Never>?
    private var playToken = UUID()

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        configureRemoteCommands()
        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.syncPlaybackState() }
        }
    }

    // MARK: - Szám adatai

    var hasTrack: Bool { !title.isEmpty || !artist.isEmpty }

    var trackText: String {
        [artist, title].filter { !$0.isEmpty }.joined(separator: " – ")
    }

    /// Ha megtaláltuk a számot: pontos link, különben Apple Music keresés.
    var appleMusicLink: URL? {
        appleMusicURL ?? TrackLinks.appleMusicSearch(trackText)
    }

    var youtubeLink: URL? { TrackLinks.youtubeSearch(trackText) }

    /// Az azonos típusú csatornák listája, amiben lapozunk.
    var browseList: [Channel] {
        let kind = current?.kind ?? .audio
        return channelList.filter { $0.kind == kind }
    }

    func neighbor(_ offset: Int) -> Channel? {
        let list = browseList
        guard list.count > 1, let index = list.firstIndex(where: { $0.id == current?.id }) else { return nil }
        let next = (index + offset + list.count) % list.count
        return list[next]
    }

    var positionText: String {
        let list = browseList
        guard let index = list.firstIndex(where: { $0.id == current?.id }) else { return "" }
        return "\(index + 1) / \(list.count)"
    }

    // MARK: - Vezérlés

    func play(_ channel: Channel) {
        current = channel
        artist = ""
        title = ""
        artworkURL = nil
        artworkImage = nil
        appleMusicURL = nil
        albumInfo = ""
        errorMessage = nil
        artworkTask?.cancel()
        let token = UUID()
        playToken = token
        updateNowPlaying()

        if channel.isAudioAddict {
            isBuffering = true
            Task {
                do {
                    guard let service = audioAddict else { throw AudioAddictService.AAError.noKey }
                    let url = try await service.streamURL(for: channel)
                    guard self.playToken == token else { return }
                    self.start(url)
                } catch {
                    guard self.playToken == token else { return }
                    self.isBuffering = false
                    self.errorMessage = error.localizedDescription
                }
            }
        } else {
            let trimmed = channel.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed) else {
                errorMessage = "Hibás link: \(channel.url)"
                return
            }
            start(url)
        }
    }

    private func start(_ url: URL) {
        try? AVAudioSession.sharedInstance().setActive(true)

        let item = AVPlayerItem(url: url)
        let output = AVPlayerItemMetadataOutput(identifiers: nil)
        output.setDelegate(self, queue: .main)
        item.add(output)
        metadataOutput = output

        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.checkItemStatus() }
        }

        player.replaceCurrentItem(with: item)
        player.play()
        updateNowPlaying()
    }

    func togglePlayPause() {
        if player.timeControlStatus == .paused && !isBuffering {
            resume()
        } else {
            pause()
        }
    }

    func pause() {
        player.pause()
        isBuffering = false
        updateNowPlaying()
    }

    /// Élő adásnál szünet után újracsatlakozunk, hogy ne a régi pufferből szóljon.
    func resume() {
        guard let channel = current else { return }
        play(channel)
    }

    func stop() {
        playToken = UUID()
        player.pause()
        player.replaceCurrentItem(with: nil)
        artworkTask?.cancel()
        current = nil
        artist = ""
        title = ""
        artworkURL = nil
        artworkImage = nil
        appleMusicURL = nil
        albumInfo = ""
        errorMessage = nil
        isBuffering = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// offset: +1 = következő, -1 = előző csatorna.
    func playNext(offset: Int) {
        if let next = neighbor(offset) {
            play(next)
        }
    }

    // MARK: - Állapot

    private func syncPlaybackState() {
        let status = player.timeControlStatus
        isPlaying = status != .paused
        if status == .playing { isBuffering = false }
        if status == .waitingToPlayAtSpecifiedRate { isBuffering = true }
        updateNowPlaying()
    }

    private func checkItemStatus() {
        guard let item = player.currentItem, item.status == .failed else { return }
        isBuffering = false
        let reason = item.error?.localizedDescription ?? "ismeretlen hiba"
        errorMessage = "Nem sikerült lejátszani: \(reason)"
    }

    // MARK: - Számcím, borító, Apple Music

    fileprivate func handleMetadata(artist rawArtist: String, title rawTitle: String) {
        var newArtist = rawArtist.trimmingCharacters(in: .whitespacesAndNewlines)
        var newTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        // Az internetes rádiók általában "Előadó - Cím" formában küldik.
        if newArtist.isEmpty {
            let parts = newTitle.components(separatedBy: " - ")
            if parts.count >= 2 {
                newArtist = parts[0]
                newTitle = parts.dropFirst().joined(separator: " - ")
            }
        }
        guard !newTitle.isEmpty || !newArtist.isEmpty else { return }
        if newArtist == artist && newTitle == title { return }

        artist = newArtist
        title = newTitle
        history.insert(TrackInfo(artist: newArtist, title: newTitle, channelName: current?.name ?? "", date: Date()), at: 0)
        if history.count > 30 { history.removeLast() }

        artworkURL = nil
        artworkImage = nil
        appleMusicURL = nil
        albumInfo = ""
        updateNowPlaying()

        artworkTask?.cancel()
        let channelID = current?.id
        artworkTask = Task { [weak self] in
            guard let found = await ArtworkService.shared.lookup(artist: newArtist, title: newTitle) else { return }
            guard let self, !Task.isCancelled, self.current?.id == channelID, self.title == newTitle else { return }
            self.appleMusicURL = found.appleMusicURL
            self.albumInfo = [found.album, found.year].filter { !$0.isEmpty }.joined(separator: " · ")
            self.artworkURL = found.artworkURL
            if let url = found.artworkURL,
               let fetched = try? await URLSession.shared.data(from: url),
               let image = UIImage(data: fetched.0),
               !Task.isCancelled, self.title == newTitle {
                self.artworkImage = image
                self.updateNowPlaying()
            }
        }
    }

    // MARK: - Zárolt képernyő / Vezérlőközpont

    private func updateNowPlaying() {
        guard let channel = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title.isEmpty ? channel.name : title,
            MPMediaItemPropertyArtist: artist.isEmpty ? channel.name : artist,
            MPMediaItemPropertyAlbumTitle: channel.name,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: player.timeControlStatus == .paused ? 0.0 : 1.0,
        ]
        if let image = artworkImage {
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNext(offset: 1) }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNext(offset: -1) }
            return .success
        }
    }
}

// MARK: - A streamben érkező számcím (ICY / ID3 metaadat)

extension PlayerManager: AVPlayerItemMetadataOutputPushDelegate {
    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput,
                                    didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                                    from track: AVPlayerItemTrack?) {
        var foundTitle = ""
        var foundArtist = ""
        for group in groups {
            for item in group.items {
                guard let value = item.stringValue, !value.isEmpty else { continue }
                let identifier = item.identifier?.rawValue.lowercased() ?? ""
                if identifier.contains("streamtitle") || identifier.contains("tit2") || item.commonKey == .commonKeyTitle {
                    foundTitle = value
                } else if identifier.contains("tpe1") || item.commonKey == .commonKeyArtist {
                    foundArtist = value
                }
            }
        }
        guard !foundTitle.isEmpty || !foundArtist.isEmpty else { return }
        let artist = foundArtist
        let title = foundTitle
        Task { @MainActor in
            self.handleMetadata(artist: artist, title: title)
        }
    }
}
