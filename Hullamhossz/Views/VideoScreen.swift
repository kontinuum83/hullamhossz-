import AVKit
import SwiftUI

/// Az Apple saját videólejátszója (teljes képernyő, kép a képben, AirPlay).
struct VideoPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.entersFullScreenWhenPlaybackBegins = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}

struct VideoScreen: View {
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.current?.name ?? "")
                        .font(.headline)
                        .lineLimit(1)
                    if !player.title.isEmpty {
                        Text([player.artist, player.title].filter { !$0.isEmpty }.joined(separator: " - "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Button { player.playNext(offset: -1) } label: {
                    Image(systemName: "backward.fill")
                }
                Button { player.playNext(offset: 1) } label: {
                    Image(systemName: "forward.fill")
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal)
            .padding(.vertical, 8)

            VideoPlayerView(player: player.player)

            if let error = player.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding()
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}
