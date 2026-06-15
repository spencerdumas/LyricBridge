import SwiftUI

struct MediaPickerView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: PickerTab = .artists

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if model.isLoadingMediaPicker {
                Spacer()
                VStack(spacing: 14) {
                    ProgressView()
                        .controlSize(.large)
                    Text(model.mediaPickerLoadingText)
                        .font(.headline)
                    Text("Loading lightweight title, artist, album, and duration metadata only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            } else if model.mediaPickerTracks.isEmpty {
                ContentUnavailableView(
                    "No Tracks Available",
                    systemImage: "checkmark.circle",
                    description: Text("No local song tracks were found in Music.")
                )
            } else {
                tabContent
            }
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .frame(minWidth: 760, minHeight: 580)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Choose Music to Import")
                        .font(.title2.bold())
                    Text("Select the tracks you want LyricBridge to process.")
                        .foregroundStyle(.secondary)
                    if !model.mediaPickerDiscoveryText.isEmpty {
                        Text(model.mediaPickerDiscoveryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !model.isLoadingMediaPicker {
                    Button(model.selectedMediaIDs.count == model.mediaPickerTracks.count ? "Deselect All" : "Select All") {
                        model.toggleMediaSelection(for: model.mediaPickerTracks)
                    }
                }
            }

            Picker("Browse by", selection: $tab) {
                ForEach(PickerTab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.symbol).tag(tab)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding()
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .artists:
            List(model.mediaPickerArtists) { artist in
                DisclosureGroup {
                    ForEach(artist.albums) { album in
                        albumDisclosure(album)
                    }
                } label: {
                    SelectionRow(
                        title: artist.displayName,
                        subtitle: "\(artist.tracks.count) tracks",
                        symbol: "person.crop.circle",
                        state: model.mediaSelectionState(for: artist.tracks)
                    ) {
                        model.toggleMediaSelection(for: artist.tracks)
                    }
                }
            }
        case .albums:
            List(model.mediaPickerAlbums) { album in
                albumDisclosure(album, showsArtist: true)
            }
        case .songs:
            List(model.filteredMediaPickerTracks) { track in
                songRow(track)
            }
            .searchable(text: $model.mediaPickerSearchText, prompt: "Songs, artists, albums")
        }
    }

    private func albumDisclosure(_ album: MusicAlbumGroup, showsArtist: Bool = false) -> some View {
        DisclosureGroup {
            ForEach(album.tracks) { track in
                songRow(track)
                    .padding(.leading, 10)
            }
        } label: {
            SelectionRow(
                title: album.displayName,
                subtitle: showsArtist ? "\(album.artist.isEmpty ? "Unknown Artist" : album.artist) · \(album.tracks.count) tracks" : "\(album.tracks.count) tracks",
                symbol: "square.stack",
                state: model.mediaSelectionState(for: album.tracks)
            ) {
                model.toggleMediaSelection(for: album.tracks)
            }
        }
    }

    private func songRow(_ track: MusicTrack) -> some View {
        SelectionRow(
            title: track.name,
            subtitle: "\(track.displayArtist) · \(track.album.isEmpty ? "Unknown Album" : track.album)",
            symbol: "music.note",
            state: model.mediaSelectionState(for: [track])
        ) {
            model.toggleMediaSelection(for: [track])
        }
    }

    private var actionBar: some View {
        HStack {
            Button("Cancel") {
                model.cancelMediaSelection()
            }
            .keyboardShortcut(.cancelAction)

            Spacer()

            Text("\(model.selectedMediaIDs.count) of \(model.mediaPickerTracks.count) tracks selected")
                .foregroundStyle(.secondary)

            Button("Import Selected (\(model.selectedMediaIDs.count) Tracks)") {
                Task { await model.startSelectedImport() }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isLoadingMediaPicker || model.selectedMediaIDs.isEmpty)
        }
        .padding()
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

private struct SelectionRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let state: MediaSelectionState
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: action) {
                Image(systemName: state.symbol)
                    .font(.title3)
                    .foregroundStyle(state == .none ? Color.secondary : Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state == .all ? "Deselect \(title)" : "Select \(title)")

            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(.quaternary)
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

private enum PickerTab: String, CaseIterable, Identifiable {
    case artists = "Artists"
    case albums = "Albums"
    case songs = "Songs"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .artists: "person.2"
        case .albums: "square.stack"
        case .songs: "music.note.list"
        }
    }
}
