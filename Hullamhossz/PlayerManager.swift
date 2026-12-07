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
    @Published private(set) var artworkImage: UIImage? {
        didSet {
            // Kicsinyített másolat a háttérhez (az elmosás így sokkal olcsóbb), és jelzés a borítónak.
            backgroundImage = artworkImage.map { Self.thumbnail($0, side: 80) }
            artworkVersion &+= 1
        }
    }
    @Published private(set) var backgroundImage: UIImage?
    @Published private(set) var artworkVersion = 0
    @Published private(set) var appleMusicURL: URL?
    @Published private(set) var albumInfo = ""
    @Published private(set) var history: [TrackInfo] = []
    /// Mikor kezdődött a most szóló szám, és milyen hosszú (másodperc, 0 = nem ismert).
    @Published private(set) var trackStart: Date?
    @Published private(set) var trackDuration: Double = 0
    /// Ha egy "rádióként" indított linkről kiderül, hogy kép is van benne.
    @Published private(set) var videoDetectedFor: UUID?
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
    private var nowPlayingTask: Task<Void, Never>?
    private var sizeObservation: NSKeyValueObservation?
    /// A felhasználó szólni akarja-e (szünet után nem csatlakozunk újra magunktól).
    private var wantsToPlay = false
    private var retryCount = 0
    private var retryTask: Task<Void, Never>?

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        configureRemoteCommands()
        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.syncPlaybackState() }
        }
        let center = NotificationCenter.default
        // Telefonhívás / másik app után folytatás
        center.addObserver(self, selector: #selector(handleInterruption(_:)),
                           name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance())
        // Akadozás, megszakadt stream: automatikus újracsatlakozás
        center.addObserver(self, selector: #selector(handleStreamProblem(_:)),
                           name: .AVPlayerItemPlaybackStalled, object: nil)
        center.addObserver(self, selector: #selector(handleStreamProblem(_:)),
                           name: .AVPlayerItemFailedToPlayToEndTime, object: nil)
    }

    // MARK: - Stabilitás

    @objc nonisolated private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        var shouldResume = false
        if type == .ended, let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt {
            shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
        }
        let ended = type == .ended
        Task { @MainActor in
            if ended && shouldResume && self.wantsToPlay { self.resume() }
        }
    }

    @objc nonisolated private func handleStreamProblem(_ note: Notification) {
        Task { @MainActor in self.scheduleReconnect() }
    }

    /// Ha a stream megakad vagy megszakad, pár másodperc múlva újracsatlakozunk (legfeljebb 3-szor egymás után).
    private func scheduleReconnect() {
        guard wantsToPlay, let channel = current, retryCount < 3 else { return }
        retryCount += 1
        retryTask?.cancel()
        let token = playToken
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, !Task.isCancelled, self.playToken == token, self.wantsToPlay else { return }
            if self.player.timeControlStatus != .playing {
                self.play(channel, isRetry: true)
            }
        }
    }

    private static func thumbnail(_ image: UIImage, side: CGFloat) -> UIImage {
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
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
        play(channel, isRetry: false)
    }

    private func play(_ channel: Channel, isRetry: Bool) {
        wantsToPlay = true
        if !isRetry { retryCount = 0 }
        retryTask?.cancel()
        let sameChannel = current?.id == channel.id
        current = channel
        if !(isRetry || sameChannel) {
            artist = ""
            title = ""
            artworkURL = nil
            artworkImage = nil
            appleMusicURL = nil
            albumInfo = ""
            trackStart = nil
            trackDuration = 0
            artworkTask?.cancel()
        }
        errorMessage = nil
        nowPlayingTask?.cancel()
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
                    self.startNowPlayingPolling(for: channel, token: token)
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
        sizeObservation = item.observe(\.presentationSize, options: [.new]) { [weak self] observed, _ in
            let size = observed.presentationSize
            Task { @MainActor in self?.checkForVideo(size) }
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
        wantsToPlay = false
        retryTask?.cancel()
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
        wantsToPlay = false
        retryTask?.cancel()
        playToken = UUID()
        nowPlayingTask?.cancel()
        trackStart = nil
        trackDuration = 0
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
        if status == .playing {
            isBuffering = false
            retryCount = 0
        }
        if status == .waitingToPlayAtSpecifiedRate { isBuffering = true }
        updateNowPlaying()
    }

    private func checkItemStatus() {
        guard let item = player.currentItem, item.status == .failed else { return }
        isBuffering = false
        if wantsToPlay && retryCount < 3 {
            scheduleReconnect()
            return
        }
        let reason = item.error?.localizedDescription ?? "ismeretlen hiba"
        errorMessage = "Nem sikerült lejátszani: \(reason)"
    }

    // MARK: - Videó felismerése

    private func checkForVideo(_ size: CGSize) {
        guard size.width > 0, size.height > 0, let channel = current, channel.kind == .audio else { return }
        videoDetectedFor = channel.id
    }

    /// A felület hívja, ha a csatornát átrakta a videók közé.
    func markCurrentAsVideo() {
        guard var channel = current else { return }
        channel.kind = .video
        current = channel
        videoDetectedFor = nil
    }

    // MARK: - Mi szól most (a DI.FM adatából)

    private func startNowPlayingPolling(for channel: Channel, token: UUID) {
        nowPlayingTask?.cancel()
        nowPlayingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.playToken == token, let service = self.audioAddict else { return }
                await service.refreshNowPlaying(networks: [channel.network])
                guard !Task.isCancelled, self.playToken == token else { return }
                var delay: Double = 15
                if let now = service.nowPlaying[channel.nowPlayingKey] {
                    self.handleMetadata(artist: now.artist, title: now.title, start: now.start, duration: now.duration)
                    if let start = now.start, now.duration > 0 {
                        // Pont a szám vége után kérdezünk rá újra (min. 4, max. 30 másodperc).
                        let remaining = start.addingTimeInterval(now.duration).timeIntervalSinceNow
                        delay = min(max(remaining + 2, 4), 30)
                    }
                }
                if !self.wantsToPlay { delay = 30 }
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }

    // MARK: - Számcím, borító, Apple Music

    fileprivate func handleMetadata(artist rawArtist: String, title rawTitle: String,
                                    start: Date? = nil, duration: Double = 0) {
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
        if newArtist == artist && newTitle == title {
            if let start, start != trackStart {
                trackStart = start
                trackDuration = duration
            }
            return
        }

        artist = newArtist
        title = newTitle
        trackStart = start ?? Date()
        trackDuration = duration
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
            // A DI.FM-csatornáknál a pontosabb adatot a DI.FM-től kérjük le, a streamben jövőt kihagyjuk.
            guard self.current?.isAudioAddict != true else { return }
            self.handleMetadata(artist: artist, title: title)
        }
    }
}
