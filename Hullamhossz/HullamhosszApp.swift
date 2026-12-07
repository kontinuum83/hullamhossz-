import SwiftUI

@main
struct HullamhosszApp: App {
    @StateObject private var store = ChannelStore()
    @StateObject private var player = PlayerManager()
    @StateObject private var audioAddict = AudioAddictService()
    @StateObject private var tracks = TrackStore()

    init() {
        // A csatornalogók és borítók gyorsítótára: kevesebb letöltés, gyorsabb görgetés.
        URLCache.shared = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 150 * 1024 * 1024)
    }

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
