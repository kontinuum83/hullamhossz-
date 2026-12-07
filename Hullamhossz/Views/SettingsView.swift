import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var audioAddict: AudioAddictService
    @EnvironmentObject var store: ChannelStore
    @EnvironmentObject var player: PlayerManager
    @AppStorage("theme") private var themeRaw = AppTheme.aurora.rawValue

    @State private var keyDraft = ""
    @State private var message: String?
    @State private var working = false
    @State private var showFavoriteTracks = false
    @State private var showDeleteAll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Beállítások")
                    .font(.system(size: 32, weight: .heavy))
                    .padding(.top, 8)

                section("Kinézet") {
                    HStack(spacing: 10) {
                        ForEach(AppTheme.allCases) { theme in
                            Button {
                                themeRaw = theme.rawValue
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    themeSwatch(theme)
                                        .frame(height: 70)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    Text(theme.name).font(.subheadline.weight(.bold))
                                    Text(theme.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                }
                                .padding(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(themeRaw == theme.rawValue ? Color.primary : Color.clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                section("Prémium rádiók") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("DI.FM · RadioTunes · ZenRadio · ClassicalRadio · JazzRadio · RockRadio – egy közös előfizetés, egy kulcs. A kulcsot (Listen Key) bármelyik oldal Settings menüjében megtalálod. Csak ezen a telefonon tárolódik.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            SecureField(audioAddict.hasKey ? "Kulcs elmentve – írd felül, ha változott" : "Listen Key", text: $keyDraft)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                            Button("Mentés") {
                                audioAddict.saveKey(keyDraft)
                                keyDraft = ""
                                message = "Kulcs elmentve. Most töltsd be a csatornákat."
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if audioAddict.hasKey {
                            Label("Kulcs elmentve", systemImage: "checkmark.seal.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.green)
                        }

                        Divider().opacity(0.4)
                        Text("Szolgáltatók").font(.subheadline.weight(.semibold))
                        ForEach(AANetwork.all) { net in
                            Toggle(isOn: Binding(
                                get: { audioAddict.enabled.contains(net.id) },
                                set: { audioAddict.setNetwork(net.id, on: $0) }
                            )) {
                                HStack {
                                    Text(net.name)
                                    let count = audioAddict.channels(in: net.id).count
                                    if count > 0 {
                                        Text("\(count) csatorna").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        Divider().opacity(0.4)
                        HStack {
                            Button {
                                Task {
                                    working = true
                                    await audioAddict.refreshCatalog()
                                    message = audioAddict.lastError ?? "\(audioAddict.catalog.count) csatorna betöltve."
                                    working = false
                                }
                            } label: {
                                Label("Csatornák betöltése", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.bordered)
                            Button {
                                Task {
                                    working = true
                                    do {
                                        let favorites = try await audioAddict.importFavorites()
                                        let added = store.addAA(favorites.map { audioAddict.makeChannel($0) })
                                        message = "\(favorites.count) kedvenc a fiókban, \(added) új a Kedvencek között."
                                    } catch {
                                        message = error.localizedDescription
                                    }
                                    working = false
                                }
                            } label: {
                                Label("Kedvenceim", systemImage: "star")
                            }
                            .buttonStyle(.bordered)
                            if working { ProgressView() }
                        }
                        .disabled(!audioAddict.hasKey || working)

                        if let message {
                            Text(message)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Color.brand)
                        }
                        Text("Egyszerre csak egy eszközön szólhat a fiókod: ha máshol is elindítod, az egyik leáll.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                section("Saját linkek (rádió és videó)") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("txt, m3u, m3u8 vagy pls fájlból, vagy szövegként bemásolva. A rádiók a Kedvencek közé, a videók a Videó fülre kerülnek.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            ImportMenu {
                                Label("Importálás", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(.bordered)
                            ShareLink(item: store.exportText()) {
                                Label("Mentés txt-be", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                        }
                        Button(role: .destructive) {
                            showDeleteAll = true
                        } label: {
                            Label("Összes csatorna törlése", systemImage: "trash")
                                .font(.footnote)
                        }
                    }
                }

                section("Egyéb") {
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            showFavoriteTracks = true
                        } label: {
                            Label("Kedvenc számok", systemImage: "heart")
                        }
                        Text("\(AppInfo.name) \(AppInfo.label) · saját használatra")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 190)
        }
        .sheet(isPresented: $showFavoriteTracks) { FavoriteTracksView() }
        .confirmationDialog("Biztosan törlöd az összes csatornát a Kedvencek és a Videó fülről?", isPresented: $showDeleteAll, titleVisibility: .visible) {
            Button("Összes törlése", role: .destructive) {
                player.stop()
                store.deleteAll()
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(24)
    }

    @ViewBuilder
    private func themeSwatch(_ theme: AppTheme) -> some View {
        switch theme {
        case .aurora:
            ZStack {
                Color(hex: 0x0B0A1A)
                RadialGradient(colors: [Color(hex: 0x7C3AED), .clear], center: .topLeading, startRadius: 0, endRadius: 80)
                RadialGradient(colors: [Color(hex: 0x0EA5B7), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 80)
            }
        case .frost:
            ZStack {
                Color(hex: 0xE9ECF5)
                RadialGradient(colors: [Color(hex: 0xA5B4FC), .clear], center: .topLeading, startRadius: 0, endRadius: 80)
                RadialGradient(colors: [Color(hex: 0xF9A8D4), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 80)
            }
        case .vinyl:
            ZStack {
                Color(hex: 0x1A0D06)
                RadialGradient(colors: [Color(hex: 0xEA580C), .clear], center: .topLeading, startRadius: 0, endRadius: 80)
                RadialGradient(colors: [Color(hex: 0x9F1239), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 80)
            }
        }
    }
}

/// Importálás menü: fájlból, szövegből, kézzel.
struct ImportMenu<LabelView: View>: View {
    @EnvironmentObject var store: ChannelStore
    @ViewBuilder var label: () -> LabelView

    @State private var showImporter = false
    @State private var showPaste = false
    @State private var editing: Channel?
    @State private var alertMessage: String?

    private var importTypes: [UTType] {
        var types: [UTType] = [.plainText, .m3uPlaylist]
        if let pls = UTType(filenameExtension: "pls") { types.append(pls) }
        types.append(.data)
        return types
    }

    var body: some View {
        Menu {
            Button { showImporter = true } label: {
                Label("Fájlból (txt, m3u, pls)", systemImage: "doc.badge.plus")
            }
            Button { showPaste = true } label: {
                Label("Beillesztés szövegből", systemImage: "doc.on.clipboard")
            }
            Button { editing = Channel(name: "", url: "") } label: {
                Label("Új csatorna kézzel", systemImage: "plus")
            }
        } label: {
            label()
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: importTypes, allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                var total = ImportResult()
                var failed = 0
                for url in urls {
                    do {
                        let fileResult = try store.importFile(at: url)
                        total = total + fileResult
                    } catch {
                        failed += 1
                    }
                }
                alertMessage = total.message + (failed > 0 ? "\n\(failed) fájlt nem sikerült megnyitni." : "")
            case .failure(let error):
                alertMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showPaste) { PasteImportView() }
        .sheet(item: $editing) { channel in EditChannelView(channel: channel) }
        .alert(alertMessage ?? "", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        }
    }
}
