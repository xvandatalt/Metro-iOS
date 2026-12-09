import Foundation

final class HiddenSongsStore: ObservableObject {
    static let shared = HiddenSongsStore()

    private let defaults: UserDefaults
    private let key = "hidden_songs_records"

    @Published private(set) var hiddenRecords: [HiddenSongRecord] = []

    var hiddenSongIds: Set<String> {
        Set(hiddenRecords.map(\.songId))
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([HiddenSongRecord].self, from: data) {
            hiddenRecords = decoded
        }
    }

    func hide(_ song: Song) {
        guard !hiddenRecords.contains(where: { $0.songId == song.id }) else { return }
        hiddenRecords.append(HiddenSongRecord(songId: song.id, title: song.title, artist: song.artistName))
        persist()
    }

    func restore(songId: String) {
        hiddenRecords.removeAll { $0.songId == songId }
        persist()
    }

    func restoreAll() {
        hiddenRecords.removeAll()
        persist()
    }

    func isHidden(_ songId: String) -> Bool {
        hiddenRecords.contains { $0.songId == songId }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(hiddenRecords) {
            defaults.set(data, forKey: key)
        }
    }
}
