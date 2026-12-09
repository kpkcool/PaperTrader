import Domain
import Foundation
import SwiftData

/// Creates the SwiftData-backed `PortfolioRepository`.
public enum PortfolioStorage {
    public enum Location: Sendable {
        /// The app's default store in Application Support. Survives restarts.
        case standard
        /// Nothing written to disk. For tests and previews.
        case inMemory
        /// A specific file. Used by the "survives a restart" test.
        case file(URL)
    }

    public static func makeRepository(location: Location = .standard) throws -> any PortfolioRepository {
        let schema = Schema(versionedSchema: PortfolioSchemaV1.self)
        let configuration = switch location {
        case .standard:
            ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        case .inMemory:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        case .file(let url):
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        }
        let container = try ModelContainer(
            for: schema,
            migrationPlan: PortfolioMigrationPlan.self,
            configurations: configuration
        )
        return SwiftDataPortfolioStore(modelContainer: container)
    }
}
