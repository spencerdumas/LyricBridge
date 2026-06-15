import SwiftUI

@main
struct LyricBridgeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 620)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Library") {
                Button("Import Missing Lyrics") {
                    Task { await model.importLibrary() }
                }
                .keyboardShortcut("i", modifiers: [.command])

                Button("Process Entire Music Library") {
                    model.requestFullLibraryProcessing()
                }
                .disabled(model.isWorking)

                Button("Find Lyrics for Selected Track") {
                    Task { await model.findLyricsForSelection() }
                }
                .keyboardShortcut("f", modifiers: [.command])
                .disabled(model.selectedTrackID == nil)

                Button("Write Selected Lyrics to Music") {
                    Task { await model.writeSelectionToMusic() }
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(model.selectedTrack?.lyrics?.isEmpty != false)
            }
        }
    }
}
