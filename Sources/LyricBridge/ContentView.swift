import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            trackList
        } detail: {
            lyricDetail
        }
        .toolbar { toolbar }
        .sheet(isPresented: $model.isMediaPickerPresented) {
            MediaPickerView()
                .environmentObject(model)
        }
        .alert("LyricBridge", isPresented: errorIsPresented) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert("Process Entire Music Library?", isPresented: $model.isFullLibraryConfirmationPresented) {
            Button("Cancel", role: .cancel) {}
            Button("Find and Write Lyrics", role: .destructive) {
                Task { await model.processEntireLibrary() }
            }
        } message: {
            Text("LyricBridge will search every local song and immediately write each successful match into Music. Existing custom lyrics may be replaced. This can take a while.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("LyricBridge", systemImage: "music.note.list")
                .font(.title2.bold())

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Task { await model.importLibrary() }
                } label: {
                    Label("Import from Music", systemImage: "arrow.down.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isWorking)

                Button {
                    model.requestFullLibraryProcessing()
                } label: {
                    Label("Process Entire Library", systemImage: "music.note.house.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.isWorking)

                if model.isImportLogVisible {
                    LiveProcessLog(
                        lines: model.importLogLines,
                        etaText: model.etaText,
                        progress: model.processProgress,
                        isActive: model.isWorking
                    )
                        .frame(minHeight: 130, idealHeight: 180, maxHeight: 230)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: model.isImportLogVisible)

            VStack(alignment: .leading, spacing: 8) {
                stat("Missing", count: model.tracks.filter { $0.state == .missing }.count)
                stat("Ready to write", count: model.tracks.filter { $0.state == .found }.count)
                stat("Written", count: model.tracks.filter { $0.state == .written }.count)
                stat("No match", count: model.tracks.filter { $0.state == .noMatch }.count)
            }

            Divider()

            Text("How it works")
                .font(.headline)
            Text("Imports selected local Music tracks, finds matches on LRCLIB, and writes reviewed plain lyrics into Music.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Text("Music does not allow third-party apps to install its synchronized scrolling format. Timed matches are identified here, but Music receives editable plain lyrics.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Text(model.progressText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .navigationSplitViewColumnWidth(min: 275, ideal: 320)
    }

    private var trackList: some View {
        VStack(spacing: 0) {
            if model.tracks.isEmpty {
                ContentUnavailableView {
                    Label("No Tracks Imported", systemImage: "music.note")
                } description: {
                    Text("Choose local tracks from Music to begin.")
                } actions: {
                    Button("Import from Music") {
                        Task { await model.importLibrary() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                List(model.filteredTracks, selection: $model.selectedTrackID) { track in
                    TrackRow(track: track)
                        .tag(track.id)
                }
                .searchable(text: $model.searchText, prompt: "Songs, artists, albums")
            }
        }
        .navigationSplitViewColumnWidth(min: 320, ideal: 390)
    }

    @ViewBuilder
    private var lyricDetail: some View {
        if let track = model.selectedTrack {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.name)
                        .font(.title.bold())
                    Text(track.displayArtist)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    if !track.album.isEmpty {
                        Text(track.album)
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    }
                }

                HStack {
                    Label(track.state.label, systemImage: track.state.symbol)
                    Text(track.detail)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if track.syncedLyrics != nil {
                        Label("Timed source found", systemImage: "timer")
                            .foregroundStyle(.green)
                    }
                }
                .font(.caption)

                TextEditor(text: lyricsBinding)
                    .font(.body.monospaced())
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))

                HStack {
                    Button("Find Lyrics") {
                        Task { await model.findLyricsForSelection() }
                    }
                    Button("Write to Music") {
                        Task { await model.writeSelectionToMusic() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(track.lyrics?.isEmpty != false)
                    Spacer()
                }
            }
            .padding()
        } else {
            ContentUnavailableView("Select a Track", systemImage: "text.quote")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Image(systemName: "music.note.list")
                .accessibilityLabel("LyricBridge")
        }

        ToolbarItemGroup {
            Button {
                Task { await model.importLibrary() }
            } label: {
                Label("Import", systemImage: "arrow.down.circle")
            }
            .disabled(model.isWorking)

            Button {
                Task { await model.findLyricsForAll() }
            } label: {
                Label("Find All", systemImage: "magnifyingglass")
            }
            .disabled(model.isWorking || model.tracks.isEmpty)

            Button {
                Task { await model.writeAllReadyToMusic() }
            } label: {
                Label("Write All Ready", systemImage: "square.and.arrow.down")
            }
            .disabled(model.isWorking || !model.tracks.contains(where: { $0.state == .found }))

            Button {
                model.requestFullLibraryProcessing()
            } label: {
                Label("Process Entire Library", systemImage: "music.note.house.fill")
            }
            .disabled(model.isWorking)

            if model.isWorking {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private var lyricsBinding: Binding<String> {
        Binding(
            get: { model.selectedTrack?.lyrics ?? "" },
            set: { model.updateSelectedLyrics($0) }
        )
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    private func stat(_ label: String, count: Int) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(count, format: .number)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}

private struct LiveProcessLog: View {
    let lines: [String]
    let etaText: String
    let progress: Double
    let isActive: Bool
    private let bottomID = "import-log-bottom"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isActive ? .green : .secondary)
                    .frame(width: 7, height: 7)
                Text("LIVE PROCESS LOG")
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text(etaText)
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }

            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(.green)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if lines.isEmpty {
                            Text("Waiting for import activity...")
                                .foregroundStyle(.white.opacity(0.4))
                        }
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .textSelection(.enabled)
                                .foregroundStyle(.white.opacity(0.88))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear
                            .frame(height: 1)
                            .id(bottomID)
                    }
                }
                .onAppear {
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
                .onChange(of: lines.count) {
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(bottomID, anchor: .bottom)
                    }
                }
            }
            .font(.caption2.monospaced())
        }
        .padding(10)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.08))
        .background(Color(red: 0.035, green: 0.045, blue: 0.065))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .stroke(.white.opacity(0.12))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Live Process Log")
    }
}

private struct TrackRow: View {
    let track: MusicTrack

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: track.state.symbol)
                .foregroundStyle(color)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.name)
                    .lineLimit(1)
                Text(track.displayArtist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if track.syncedLyrics != nil {
                Image(systemName: "timer")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }

    private var color: Color {
        switch track.state {
        case .found, .written: .green
        case .failed: .red
        case .noMatch: .orange
        default: .secondary
        }
    }
}
