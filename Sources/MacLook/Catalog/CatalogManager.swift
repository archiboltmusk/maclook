import Foundation

@MainActor
final class CatalogManager: ObservableObject {
    static let shared = CatalogManager()
    
    @Published var items: [CatalogItem] = []
    @Published var downloadingIDs: Set<String> = []
    @Published var searchQuery: String = ""
    @Published var selectedCategory: String = "All"
    
    var filteredItems: [CatalogItem] {
        items.filter { item in
            let matchesCategory = selectedCategory == "All" || item.category.caseInsensitiveCompare(selectedCategory) == .orderedSame
            let matchesQuery = searchQuery.isEmpty ||
                item.title.localizedCaseInsensitiveContains(searchQuery) ||
                item.tags.contains { $0.localizedCaseInsensitiveContains(searchQuery) }
            return matchesCategory && matchesQuery
        }
    }
    
    var categories: [String] {
        let unique = Set(items.map(\.category))
        return ["All"] + unique.sorted()
    }
    
    func loadFeed(from urlString: String) async {
        guard let url = URL(string: urlString) else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode([CatalogItem].self, from: data)
            self.items = decoded
        } catch {
            print("Feed fetch skipped: \(error.localizedDescription)")
        }
    }
    
    func localFileURL(for item: CatalogItem) -> URL {
        let moviesDir = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first!
        let folder = moviesDir.appendingPathComponent("MacLook", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("\(item.id).mp4")
    }
    
    func downloadAndApply(_ item: CatalogItem) async {
        let destination = localFileURL(for: item)
        if FileManager.default.fileExists(atPath: destination.path) {
            DesktopWallpaperEngine.shared.applyVideo(url: destination)
            return
        }
        
        downloadingIDs.insert(item.id)
        defer { downloadingIDs.remove(item.id) }
        
        do {
            let (tempURL, _) = try await URLSession.shared.download(from: item.videoURL)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: tempURL, to: destination)
            DesktopWallpaperEngine.shared.applyVideo(url: destination)
        } catch {
            print("Download failed: \(error.localizedDescription)")
        }
    }
}
