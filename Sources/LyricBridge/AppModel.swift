import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published var tracks: [MusicTrack] = []
    @Published var selectedTrackID: MusicTrack.ID?
    @Published var searchText = ""
    @Published var isWorking = false
    @Published var progressText = "Import your Music library to begin."
    @Published var errorMessage: String?
    @Published var importLogLines: [String] = []
    @Published var isImportLogVisible = false
    @Published var etaText = "ETA: Inactive"
    @Published var processProgress = 0.0
    @Published var isMediaPickerPresented = false
    @Published var isLoadingMediaPicker = false
    @Published var mediaPickerTracks: [MusicTrack] = []
    @Published var selectedMediaIDs: Set<MusicTrack.ID> = []
    @Published var mediaPickerSearchText = ""
    @Published var mediaPickerLoadingText = "Connecting to Music…"
    @Published var mediaPickerArtists: [MusicArtistGroup] = []
    @Published var mediaPickerAlbums: [MusicAlbumGroup] = []
    @Published var mediaPickerSortedTracks: [MusicTrack] = []
    @Published var mediaPickerDiscoveryText = ""
    @Published var isFullLibraryConfirmationPresented = false

    private let musicLibrary = MusicLibraryService()
    private let lyricsService = LyricsService()
    private var mediaPickerLoadID = UUID()

    var selectedTrack: MusicTrack? {
        guard let selectedTrackID else { return nil }
        return tracks.first(where: { $0.id == selectedTrackID })
    }

    var filteredTracks: [MusicTrack] {
        guard !searchText.isEmpty else { return tracks }
        return tracks.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.artist.localizedCaseInsensitiveContains(searchText)
                || $0.album.localizedCaseInsensitiveContains(searchText)
        }
    }

    func importLibrary() async {
        isMediaPickerPresented = true
        isLoadingMediaPicker = true
        mediaPickerTracks = []
        mediaPickerArtists = []
        mediaPickerAlbums = []
        mediaPickerSortedTracks = []
        selectedMediaIDs = []
        mediaPickerSearchText = ""
        mediaPickerLoadingText = "Connecting to Music…"
        mediaPickerDiscoveryText = ""
        errorMessage = nil
        let loadID = UUID()
        mediaPickerLoadID = loadID
        let startedAt = Date()
        let statusTask = Task { @MainActor in
            while self.mediaPickerLoadID == loadID, self.isLoadingMediaPicker {
                let elapsed = Int(Date().timeIntervalSince(startedAt))
                self.mediaPickerLoadingText = elapsed < 20
                    ? "Reading the native Music database… \(elapsed)s"
                    : "Using compatibility fallback… \(elapsed)s"
                try? await Task.sleep(for: .seconds(1))
            }
        }

        do {
            let discovery = try await musicLibrary.selectableTracks()
            guard mediaPickerLoadID == loadID else { return }
            mediaPickerLoadingText = "Organizing artists and albums…"
            mediaPickerTracks = discovery.tracks
            buildMediaPickerGroups()
            selectedMediaIDs = Set(discovery.tracks.map(\.id))
            mediaPickerDiscoveryText = "Loaded \(discovery.tracks.count) tracks in \(discovery.elapsed.formatted(.number.precision(.fractionLength(1))))s using \(discovery.source)."
        } catch {
            guard mediaPickerLoadID == loadID else { return }
            isMediaPickerPresented = false
            show(error)
        }
        statusTask.cancel()
        isLoadingMediaPicker = false
    }

    func cancelMediaSelection() {
        mediaPickerLoadID = UUID()
        isMediaPickerPresented = false
        isLoadingMediaPicker = false
        mediaPickerTracks = []
        mediaPickerArtists = []
        mediaPickerAlbums = []
        mediaPickerSortedTracks = []
        selectedMediaIDs = []
        mediaPickerSearchText = ""
        mediaPickerDiscoveryText = ""
    }

    func startSelectedImport() async {
        let chosenTracks = mediaPickerTracks.filter { selectedMediaIDs.contains($0.id) }
        isMediaPickerPresented = false
        mediaPickerTracks = []
        mediaPickerArtists = []
        mediaPickerAlbums = []
        mediaPickerSortedTracks = []
        selectedMediaIDs = []
        mediaPickerSearchText = ""
        mediaPickerDiscoveryText = ""

        isWorking = true
        errorMessage = nil
        isImportLogVisible = true
        importLogLines = []
        logImport("Initializing connection to Music library...")
        etaText = "ETA: Calculating..."
        processProgress = 0
        progressText = "Importing selected tracks…"
        logImport("Selection confirmed. Importing \(chosenTracks.count) tracks. Existing lyrics will only be replaced after review.")

        tracks = []
        let importStartedAt = Date()
        for (offset, track) in chosenTracks.enumerated() {
            tracks.append(track)
            logImport("Importing track \(offset + 1) of \(chosenTracks.count): '\(track.name)' by \(track.displayArtist)...")
            updateETA(startedAt: importStartedAt, completed: offset + 1, total: chosenTracks.count)
            await Task.yield()
        }

        selectedTrackID = tracks.first?.id
        progressText = "Imported \(tracks.count) selected tracks."
        logImport("Import complete. \(tracks.count) selected tracks are ready for lyric matching.")
        finishETA()
        isWorking = false
    }

    func requestFullLibraryProcessing() {
        isFullLibraryConfirmationPresented = true
    }

    func processEntireLibrary() async {
        isFullLibraryConfirmationPresented = false
        isWorking = true
        errorMessage = nil
        isImportLogVisible = true
        importLogLines = []
        processProgress = 0
        etaText = "ETA: Loading library..."
        progressText = "Loading the entire Music library…"
        logImport("Starting full-library lyric search and write-back.")
        logImport("Loading all local songs from the Music library...")

        do {
            let discovery = try await musicLibrary.selectableTracks()
            tracks = discovery.tracks
            selectedTrackID = tracks.first?.id
            logImport("Loaded \(tracks.count) songs in \(discovery.elapsed.formatted(.number.precision(.fractionLength(1))))s using \(discovery.source).")

            let IDs = tracks.map(\.id)
            let startedAt = Date()
            var writtenCount = 0
            var noMatchCount = 0
            var failedCount = 0

            for (offset, id) in IDs.enumerated() {
                guard let index = tracks.firstIndex(where: { $0.id == id }) else { continue }
                let track = tracks[index]
                progressText = "Processing \(offset + 1) of \(IDs.count): \(track.name)"
                logImport("Full-library song \(offset + 1) of \(IDs.count): '\(track.name)' by \(track.displayArtist).")

                await findLyrics(for: id, managesWorkingState: false)

                guard let currentIndex = tracks.firstIndex(where: { $0.id == id }) else { continue }
                if tracks[currentIndex].state == .found {
                    await writeToMusic(trackID: id, managesWorkingState: false)
                    if tracks[currentIndex].state == .written {
                        writtenCount += 1
                    } else {
                        failedCount += 1
                    }
                } else if tracks[currentIndex].state == .noMatch {
                    noMatchCount += 1
                } else {
                    failedCount += 1
                }

                updateETA(startedAt: startedAt, completed: offset + 1, total: IDs.count)
            }

            progressText = "Full-library processing complete."
            logImport("Full-library process complete: \(writtenCount) written, \(noMatchCount) without matches, \(failedCount) failed.")
            finishETA()
        } catch {
            etaText = "ETA: Stopped"
            logImport("Full-library process failed: \(error.localizedDescription)")
            show(error)
        }

        isWorking = false
    }

    private func buildMediaPickerGroups() {
        mediaPickerSortedTracks = mediaPickerTracks.sorted(by: trackSort)
        mediaPickerArtists = Dictionary(grouping: mediaPickerTracks, by: \.artist)
            .map { artist, tracks in
                let albums = Dictionary(grouping: tracks, by: \.album)
                    .map { MusicAlbumGroup(artist: artist, name: $0.key, tracks: $0.value.sorted(by: trackSort)) }
                    .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
                return MusicArtistGroup(name: artist, albums: albums)
            }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        mediaPickerAlbums = mediaPickerArtists.flatMap(\.albums).sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    var filteredMediaPickerTracks: [MusicTrack] {
        guard !mediaPickerSearchText.isEmpty else { return mediaPickerSortedTracks }
        return mediaPickerSortedTracks.filter {
            $0.name.localizedCaseInsensitiveContains(mediaPickerSearchText)
                || $0.artist.localizedCaseInsensitiveContains(mediaPickerSearchText)
                || $0.album.localizedCaseInsensitiveContains(mediaPickerSearchText)
        }
    }

    func mediaSelectionState(for tracks: [MusicTrack]) -> MediaSelectionState {
        let selectedCount = tracks.reduce(into: 0) { count, track in
            if selectedMediaIDs.contains(track.id) { count += 1 }
        }
        if selectedCount == 0 { return .none }
        if selectedCount == tracks.count { return .all }
        return .partial
    }

    func toggleMediaSelection(for tracks: [MusicTrack]) {
        if mediaSelectionState(for: tracks) == .all {
            tracks.forEach { selectedMediaIDs.remove($0.id) }
        } else {
            tracks.forEach { selectedMediaIDs.insert($0.id) }
        }
    }

    private func trackSort(_ lhs: MusicTrack, _ rhs: MusicTrack) -> Bool {
        lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }

    private func logImport(_ message: String) {
        importLogLines.append("[\(Self.logTimestamp.string(from: Date()))] \(message)")
    }

    private static let logTimestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    func findLyricsForSelection() async {
        guard let selectedTrackID else { return }
        prepareProcessLog("Starting lyric lookup for selected song...")
        etaText = "ETA: Calculating..."
        await findLyrics(for: selectedTrackID)
        finishETA()
    }

    func findLyricsForAll() async {
        isWorking = true
        errorMessage = nil
        let IDs = tracks.filter { $0.state != .written }.map(\.id)
        prepareProcessLog("Starting lyric lookup for \(IDs.count) songs...")
        let startedAt = Date()
        for (offset, id) in IDs.enumerated() {
            progressText = "Searching \(offset + 1) of \(IDs.count)…"
            await findLyrics(for: id, managesWorkingState: false)
            updateETA(startedAt: startedAt, completed: offset + 1, total: IDs.count)
        }
        progressText = "Finished searching \(IDs.count) tracks."
        logImport("Lyric lookup complete for \(IDs.count) songs.")
        finishETA()
        isWorking = false
    }

    func writeSelectionToMusic() async {
        guard let selectedTrackID else { return }
        prepareProcessLog("Starting Music write-back for selected song...")
        etaText = "ETA: Calculating..."
        await writeToMusic(trackID: selectedTrackID)
        finishETA()
    }

    func writeAllReadyToMusic() async {
        isWorking = true
        errorMessage = nil
        let IDs = tracks.filter { $0.state == .found && $0.lyrics?.isEmpty == false }.map(\.id)
        prepareProcessLog("Starting Music write-back for \(IDs.count) songs...")
        let startedAt = Date()
        for (offset, id) in IDs.enumerated() {
            progressText = "Writing \(offset + 1) of \(IDs.count) to Music…"
            await writeToMusic(trackID: id, managesWorkingState: false)
            updateETA(startedAt: startedAt, completed: offset + 1, total: IDs.count)
        }
        progressText = "Wrote lyrics to \(IDs.count) tracks."
        logImport("Music write-back complete for \(IDs.count) songs.")
        finishETA()
        isWorking = false
    }

    func updateSelectedLyrics(_ value: String) {
        guard let index = selectedIndex else { return }
        tracks[index].lyrics = value
        if tracks[index].state == .written {
            tracks[index].state = .found
            tracks[index].detail = "Edited locally; ready to write again"
        }
    }

    private var selectedIndex: Int? {
        guard let selectedTrackID else { return nil }
        return tracks.firstIndex(where: { $0.id == selectedTrackID })
    }

    private func findLyrics(for id: MusicTrack.ID, managesWorkingState: Bool = true) async {
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        if managesWorkingState { isWorking = true }
        tracks[index].state = .searching
        tracks[index].detail = "Searching LRCLIB"
        let track = tracks[index]
        logImport("Searching lyrics: '\(track.name)' by \(track.displayArtist)...")

        do {
            let match = try await lyricsService.findLyrics(for: track)
            guard let currentIndex = tracks.firstIndex(where: { $0.id == id }) else { return }
            tracks[currentIndex].lyrics = match.plainLyrics
            tracks[currentIndex].syncedLyrics = match.syncedLyrics
            tracks[currentIndex].state = .found
            tracks[currentIndex].detail = match.sourceDescription
            progressText = "Lyrics ready for “\(track.name)”."
            logImport("Lyrics found: '\(track.name)' by \(track.displayArtist) (\(match.sourceDescription)).")
        } catch LyricsError.noMatch {
            tracks[index].state = .noMatch
            tracks[index].detail = "No suitable LRCLIB match"
            logImport("No lyrics match: '\(track.name)' by \(track.displayArtist).")
        } catch {
            tracks[index].state = .failed
            tracks[index].detail = error.localizedDescription
            logImport("Lyrics lookup failed: '\(track.name)' by \(track.displayArtist) — \(error.localizedDescription)")
            if managesWorkingState { show(error) }
        }
        if managesWorkingState { isWorking = false }
    }

    private func writeToMusic(trackID: MusicTrack.ID, managesWorkingState: Bool = true) async {
        guard let index = tracks.firstIndex(where: { $0.id == trackID }),
              let lyrics = tracks[index].lyrics,
              !lyrics.isEmpty else { return }
        if managesWorkingState { isWorking = true }
        let track = tracks[index]
        logImport("Writing lyrics to Music: '\(track.name)' by \(track.displayArtist)...")

        do {
            try await musicLibrary.writeLyrics(lyrics, to: trackID)
            guard let currentIndex = tracks.firstIndex(where: { $0.id == trackID }) else { return }
            tracks[currentIndex].state = .written
            tracks[currentIndex].detail = "Written to Music"
            progressText = "Lyrics written to “\(tracks[currentIndex].name)”."
            logImport("Written successfully: '\(track.name)' by \(track.displayArtist).")
        } catch {
            tracks[index].state = .failed
            tracks[index].detail = error.localizedDescription
            logImport("Write failed: '\(track.name)' by \(track.displayArtist) — \(error.localizedDescription)")
            if managesWorkingState { show(error) }
        }
        if managesWorkingState { isWorking = false }
    }

    private func show(_ error: Error) {
        errorMessage = error.localizedDescription
        progressText = "Something needs attention."
    }

    private func prepareProcessLog(_ message: String) {
        isImportLogVisible = true
        processProgress = 0
        etaText = "ETA: Calculating..."
        logImport(message)
    }

    private func updateETA(startedAt: Date, completed: Int, total: Int) {
        guard total > 0, completed > 0 else {
            etaText = "ETA: Calculating..."
            processProgress = 0
            return
        }

        processProgress = min(Double(completed) / Double(total), 1)
        let elapsed = Date().timeIntervalSince(startedAt)
        let remaining = (elapsed / Double(completed)) * Double(total - completed)
        etaText = completed == total ? "ETA: Complete" : "ETA: \(Self.durationFormatter.string(from: remaining) ?? "Calculating...")"
    }

    private func finishETA() {
        processProgress = 1
        etaText = "ETA: Complete"
    }

    private static let durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        formatter.zeroFormattingBehavior = .dropAll
        return formatter
    }()
}
