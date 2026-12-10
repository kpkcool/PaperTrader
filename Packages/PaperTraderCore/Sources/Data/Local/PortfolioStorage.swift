import Domain
import Foundation
import SwiftData

/// Creates the SwiftData-backed `PortfolioRepository`.
public enum PortfolioStorage {
    public enum Location: Sendable {
        /// `Application Support/PaperTrader.store`. Survives restarts.
        case standard
        /// Nothing written to disk. For tests and previews.
        case inMemory
        /// A specific file. Used by the "survives a restart" test.
        case file(URL)
    }

    public static func makeRepository(location: Location = .standard) throws -> any PortfolioRepository {
        let schema = Schema(versionedSchema: PortfolioSchemaV1.self)
        let configuration: ModelConfiguration
        switch location {
        case .standard:
            configuration = ModelConfiguration(schema: schema, url: try standardStoreURL(), cloudKitDatabase: .none)
        case .inMemory:
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        case .file(let url):
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        }
        let container = try ModelContainer(
            for: schema,
            migrationPlan: PortfolioMigrationPlan.self,
            configurations: configuration
        )
        return SwiftDataPortfolioStore(modelContainer: container)
    }

    /// Application Support does not exist on a fresh install. If SwiftData has to create the store there,
    /// Core Data (which SwiftData uses underneath) first fails, logs hundreds of lines of file-system
    /// diagnostics, then recovers. Creating the folder up front avoids that noise.
    private static func standardStoreURL() throws -> URL {
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "PaperTrader.store")
    }
}
