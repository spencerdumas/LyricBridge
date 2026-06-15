# LyricBridge

LyricBridge is a native SwiftUI app for Apple silicon Macs. It:

- imports selected local file tracks from Music;
- opens a hierarchical Artists, Albums, and Songs picker before importing;
- supports cascading and partial selections and song search;
- keeps picker discovery lightweight by deferring lyrics and file artwork reads;
- reads the Music database through Apple's native iTunesLibrary framework, with a
  timeout-protected, large-output-safe automation fallback;
- searches LRCLIB using song title, artist, album, and duration;
- shows and lets you edit the best match before changing Music;
- batch-searches and batch-writes reviewed matches;
- provides a confirmed one-click full-library workflow that finds and immediately
  writes successful lyric matches;
- displays a timestamped, auto-scrolling song-by-song process log during imports,
  lyric lookups, and Music write-back;
- calculates a rolling ETA from the average time taken by completed songs;
- includes a custom macOS app icon based on LyricBridge's music-note list symbol;
- writes lyrics back through Music's supported AppleScript `lyrics` property.

## Important limitation

Apple does not expose an API for third-party apps to install the synchronized lyric
format used by Music's auto-scrolling lyric view. LyricBridge detects when LRCLIB has
a timed match, but writes the plain text version into Music. Those lyrics appear as
editable custom lyrics rather than Apple's synchronized lyrics.

Streaming-only Apple Music catalog tracks cannot be edited. LyricBridge imports local
`file track` items only.

## Build and run

Requires macOS 14 or newer.

```sh
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/LyricBridge.app
```

On first import or write, macOS asks for permission to control Music. Allow it in
**System Settings → Privacy & Security → Automation**.

If the build reports that the SDK is not supported by the compiler, update or reinstall
Xcode Command Line Tools so the installed Swift compiler and macOS SDK versions match.

Lyric lookup uses the public [LRCLIB](https://lrclib.net) service. Review matches before
writing them, particularly for remixes, live versions, and similarly named songs.
