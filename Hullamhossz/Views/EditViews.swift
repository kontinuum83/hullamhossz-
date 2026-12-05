import SwiftUI

/// Csatorna szerkesztése vagy új hozzáadása kézzel.
struct EditChannelView: View {
    @EnvironmentObject var store: ChannelStore
    @Environment(\.dismiss) private var dismiss
    @State private var channel: Channel

    init(channel: Channel) {
        _channel = State(initialValue: channel)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Csatorna") {
                    TextField("Név (ha üres, a linkből lesz)", text: $channel.name)
                    TextField("Stream link", text: $channel.url, axis: .vertical)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote.monospaced())
                }
                Section("Típus") {
                    Picker("Típus", selection: $channel.kind) {
                        ForEach(ChannelKind.allCases) { kind in
                            Label(kind.label, systemImage: kind.symbol).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Egyéb") {
                    TextField("Csoport (pl. DI.FM)", text: $channel.group)
                    TextField("Logó link (nem kötelező)", text: $channel.logoURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("Kedvenc", isOn: $channel.isFavorite)
                }
            }
            .navigationTitle(store.contains(channel) ? "Szerkesztés" : "Új csatorna")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Mégse") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Mentés") { save() }
                        .disabled(!PlaylistParser.isURL(channel.url.trimmingCharacters(in: .whitespaces)))
                }
            }
        }
    }

    private func save() {
        var result = channel
        result.url = result.url.trimmingCharacters(in: .whitespacesAndNewlines)
        result.name = result.name.trimmingCharacters(in: .whitespaces)
        if result.name.isEmpty { result.name = PlaylistParser.nameFromURL(result.url) }
        if result.group.isEmpty { result.group = PlaylistParser.groupFromURL(result.url) }
        store.upsert(result)
        dismiss()
    }
}

/// Linkek bemásolása szövegként (pl. e-mailből, jegyzetből).
struct PasteImportView: View {
    @EnvironmentObject var store: ChannelStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var resultMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Soronként egy csatorna:  Név | link\nCsoport fejléc:  [DI.FM]   ·   videónál a sor végére:  | videó")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                TextEditor(text: $text)
                    .font(.system(.footnote, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                if let resultMessage {
                    Text(resultMessage)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.brand)
                }

                HStack {
                    Button {
                        if let pasted = UIPasteboard.general.string { text = pasted }
                    } label: {
                        Label("Beillesztés", systemImage: "doc.on.clipboard")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button {
                        resultMessage = store.importText(text).message
                    } label: {
                        Label("Importálás", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
            .navigationTitle("Beillesztés szövegből")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kész") { dismiss() }
                }
            }
        }
    }
}
