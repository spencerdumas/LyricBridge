import Foundation
import iTunesLibrary

enum MusicLibraryError: LocalizedError {
    case scriptFailed(String)
    case trackNotFound
    case timedOut
    case libraryUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .scriptFailed(let message): message
        case .trackNotFound: "The track could not be found in Music."
        case .timedOut: "Music did not respond within 45 seconds. Quit and reopen Music, then try again."
        case .libraryUnavailable(let message): "The Music library could not be read: \(message)"
        }
    }
}

struct MusicLibraryService: Sendable {
    private let fieldSeparator = "\u{1F}"
    private let recordSeparator = "\u{1E}"

    func selectableTracks() async throws -> MusicLibraryDiscovery {
        let startedAt = Date()
        do {
            let tracks = try await nativeSelectableTracks()
            return MusicLibraryDiscovery(tracks: tracks, source: "native Music database", elapsed: Date().timeIntervalSince(startedAt))
        } catch {
            let tracks = try await appleScriptSelectableTracks()
            return MusicLibraryDiscovery(tracks: tracks, source: "Music automation fallback", elapsed: Date().timeIntervalSince(startedAt))
        }
    }

    private func nativeSelectableTracks() async throws -> [MusicTrack] {
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[MusicTrack], Error>) in
            let lock = NSLock()
            var hasResumed = false

            func resume(_ result: Result<[MusicTrack], Error>) {
                lock.lock()
                defer { lock.unlock() }
                guard !hasResumed else { return }
                hasResumed = true
                continuation.resume(with: result)
            }

            DispatchQueue.global(qos: .userInitiated).async {
                guard let library = try? ITLibrary(apiVersion: "1.0", options: .lazyLoadData) else {
                    resume(.failure(MusicLibraryError.libraryUnavailable("The native Music database reader was unavailable.")))
                    return
                }

                let tracks = library.allMediaItems.compactMap { item -> MusicTrack? in
                    guard item.mediaKind == .kindSong, item.locationType == .file else { return nil }
                    return MusicTrack(
                        id: String(format: "%016llX", item.persistentID.uint64Value),
                        name: item.title,
                        artist: item.artist?.name ?? "",
                        album: item.album.title ?? "",
                        duration: TimeInterval(item.totalTime) / 1_000,
                        locationPath: item.location?.path
                    )
                }
                resume(.success(tracks))
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + 20) {
                resume(.failure(MusicLibraryError.timedOut))
            }
        }
    }

    private func appleScriptSelectableTracks() async throws -> [MusicTrack] {
        let script = """
        set fieldSeparator to ASCII character 31
        set recordSeparator to ASCII character 30
        set outputRows to {}

        tell application "Music"
            set sourceTracks to every file track of library playlist 1
            repeat with aTrack in sourceTracks
                try
                    set trackID to persistent ID of aTrack
                    set trackName to my cleanText(name of aTrack)
                    set trackArtist to my cleanText(artist of aTrack)
                    set trackAlbum to my cleanText(album of aTrack)
                    set trackDuration to duration of aTrack as text
                    set end of outputRows to trackID & fieldSeparator & trackName & fieldSeparator & trackArtist & fieldSeparator & trackAlbum & fieldSeparator & trackDuration
                end try
            end repeat
        end tell

        set oldDelimiters to AppleScript's text item delimiters
        set AppleScript's text item delimiters to recordSeparator
        set output to outputRows as text
        set AppleScript's text item delimiters to oldDelimiters
        return output

        on cleanText(valueToClean)
            set oldDelimiters to AppleScript's text item delimiters
            set AppleScript's text item delimiters to {ASCII character 31, ASCII character 30, return, linefeed, tab}
            set pieces to text items of valueToClean
            set AppleScript's text item delimiters to " "
            set cleaned to pieces as text
            set AppleScript's text item delimiters to oldDelimiters
            return cleaned
        end cleanText
        """

        let output = try await runAppleScript(script, timeout: 45)
        return output
            .components(separatedBy: recordSeparator)
            .compactMap { row in
                let fields = row.components(separatedBy: fieldSeparator)
                guard fields.count == 5, !fields[0].isEmpty else { return nil }
                return MusicTrack(
                    id: fields[0],
                    name: fields[1],
                    artist: fields[2],
                    album: fields[3],
                    duration: TimeInterval(fields[4]) ?? 0
                )
            }
    }

    func writeLyrics(_ lyrics: String, to trackID: String) async throws {
        let script = """
        on run argv
            set targetID to item 1 of argv
            set newLyrics to item 2 of argv
            tell application "Music"
                set matches to every file track of library playlist 1 whose persistent ID is targetID
                if (count of matches) is 0 then error "The track could not be found in Music."
                set lyrics of item 1 of matches to newLyrics
            end tell
        end run
        """
        _ = try await runAppleScript(script, arguments: [trackID, lyrics])
    }

    private func runAppleScript(_ script: String, arguments: [String] = [], timeout: TimeInterval? = nil) async throws -> String {
        let temporaryDirectory = FileManager.default.temporaryDirectory
        let outputURL = temporaryDirectory.appendingPathComponent("LyricBridge-\(UUID().uuidString).out")
        let errorURL = temporaryDirectory.appendingPathComponent("LyricBridge-\(UUID().uuidString).err")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: outputURL)
        let errorHandle = try FileHandle(forWritingTo: errorURL)

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let process = Process()
            let lock = NSLock()
            var hasResumed = false

            func resume(_ result: Result<String, Error>) {
                lock.lock()
                defer { lock.unlock() }
                guard !hasResumed else { return }
                hasResumed = true
                continuation.resume(with: result)
            }

            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script, "--"] + arguments
            process.standardOutput = outputHandle
            process.standardError = errorHandle

            process.terminationHandler = { process in
                try? outputHandle.close()
                try? errorHandle.close()
                let output = (try? String(contentsOf: outputURL, encoding: .utf8)) ?? ""
                let error = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
                try? FileManager.default.removeItem(at: outputURL)
                try? FileManager.default.removeItem(at: errorURL)
                if process.terminationStatus == 0 {
                    resume(.success(output.trimmingCharacters(in: .newlines)))
                } else {
                    resume(.failure(MusicLibraryError.scriptFailed(error.trimmingCharacters(in: .whitespacesAndNewlines))))
                }
            }

            do {
                try process.run()
                if let timeout {
                    DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                        guard process.isRunning else { return }
                        process.terminate()
                        resume(.failure(MusicLibraryError.timedOut))
                    }
                }
            } catch {
                try? outputHandle.close()
                try? errorHandle.close()
                try? FileManager.default.removeItem(at: outputURL)
                try? FileManager.default.removeItem(at: errorURL)
                resume(.failure(error))
            }
        }
    }
}

struct MusicLibraryDiscovery: Sendable {
    let tracks: [MusicTrack]
    let source: String
    let elapsed: TimeInterval
}
