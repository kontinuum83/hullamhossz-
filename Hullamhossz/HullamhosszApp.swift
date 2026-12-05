import SwiftUI

@main
struct HullamhosszApp: App {
    @StateObject private var store = ChannelStore()
    @StateObject private var player = PlayerManager()
    @StateObject private var audioAddict = AudioAddictService()
    @StateObject private var tracks = TrackStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(player)
                .environmentObject(audioAddict)
                .environmentObject(tracks)
                .tint(Color.brand)
                .onAppear {
                    player.audioAddict = audioAddict
                }
        }
    }
}
