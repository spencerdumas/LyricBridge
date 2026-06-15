import Foundation

enum LyricsError: LocalizedError {
    case invalidResponse
    case noMatch

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The lyrics service returned an invalid response."
        case .noMatch: "No suitable lyrics match was found."
        }
    }
}

struct LyricsService: Sendable {
    func findLyrics(for track: MusicTrack) async throws -> LyricMatch {
        guard var components = URLComponents(string: "https://lrclib.net/api/search") else {
            throw LyricsError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track.name),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]

        guard let url = components.url else {
            throw LyricsError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.setValue("LyricBridge/1.0 (macOS lyric metadata utility)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw LyricsError.invalidResponse
        }

        let candidates = try JSONDecoder().decode([LRCLIBResult].self, from: data)
        guard let best = candidates
            .filter({ $0.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false })
            .max(by: { score($0, for: track) < score($1, for: track) }),
              let plainLyrics = best.plainLyrics else {
            throw LyricsError.noMatch
        }

        return LyricMatch(
            plainLyrics: plainLyrics.trimmingCharacters(in: .whitespacesAndNewlines),
            syncedLyrics: best.syncedLyrics,
            sourceDescription: best.syncedLyrics == nil ? "LRCLIB plain lyrics" : "LRCLIB synchronized match"
        )
    }

    private func score(_ result: LRCLIBResult, for track: MusicTrack) -> Int {
        var value = 0
        if normalize(result.trackName) == normalize(track.name) { value += 5 }
        if normalize(result.artistName) == normalize(track.artist) { value += 5 }
        if !track.album.isEmpty, normalize(result.albumName) == normalize(track.album) { value += 2 }
        if track.duration > 0, abs(result.duration - track.duration) < 3 { value += 3 }
        if result.syncedLyrics != nil { value += 1 }
        return value
    }

    private func normalize(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: #"[^a-zA-Z0-9]+"#, with: "", options: .regularExpression)
    }
}

private struct LRCLIBResult: Decodable {
    let trackName: String
    let artistName: String
    let albumName: String
    let duration: TimeInterval
    let plainLyrics: String?
    let syncedLyrics: String?
}
