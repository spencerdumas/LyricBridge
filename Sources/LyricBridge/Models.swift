import Foundation

struct MusicTrack: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let locationPath: String?
    var lyrics: String?
    var syncedLyrics: String?
    var state: TrackState = .missing
    var detail: String = "Not searched"

    var displayArtist: String {
        artist.isEmpty ? "Unknown artist" : artist
    }

    init(
        id: String,
        name: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        locationPath: String? = nil,
        lyrics: String? = nil,
        syncedLyrics: String? = nil,
        state: TrackState = .missing,
        detail: String = "Not searched"
    ) {
        self.id = id
        self.name = name
        self.artist = artist
        self.album = album
        self.duration = duration
        self.locationPath = locationPath
        self.lyrics = lyrics
        self.syncedLyrics = syncedLyrics
        self.state = state
        self.detail = detail
    }
}

enum TrackState: String, Hashable, Sendable {
    case missing
    case searching
    case found
    case written
    case noMatch
    case failed

    var label: String {
        switch self {
        case .missing: "Missing"
        case .searching: "Searching"
        case .found: "Ready"
        case .written: "In Music"
        case .noMatch: "No match"
        case .failed: "Error"
        }
    }

    var symbol: String {
        switch self {
        case .missing: "text.badge.xmark"
        case .searching: "magnifyingglass"
        case .found: "checkmark.circle"
        case .written: "music.note"
        case .noMatch: "questionmark.circle"
        case .failed: "exclamationmark.triangle"
        }
    }
}

struct LyricMatch: Sendable {
    let plainLyrics: String
    let syncedLyrics: String?
    let sourceDescription: String
}

enum MediaSelectionState {
    case none
    case partial
    case all

    var symbol: String {
        switch self {
        case .none: "square"
        case .partial: "minus.square.fill"
        case .all: "checkmark.square.fill"
        }
    }
}

struct MusicAlbumGroup: Identifiable {
    let artist: String
    let name: String
    let tracks: [MusicTrack]

    var id: String { "\(artist)\u{1F}\(name)" }
    var displayName: String { name.isEmpty ? "Unknown Album" : name }
}

struct MusicArtistGroup: Identifiable {
    let name: String
    let albums: [MusicAlbumGroup]

    var id: String { name }
    var displayName: String { name.isEmpty ? "Unknown Artist" : name }
    var tracks: [MusicTrack] { albums.flatMap(\.tracks) }
}
