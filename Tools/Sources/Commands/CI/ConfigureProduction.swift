import ArgumentParser
import Foundation

struct ConfigureProduction: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Configures the project for a production build.")
    
    func run() async throws {
        // See docs/FORKING.md — renders Components/Secrets/Secrets.swift from env vars.
        try await CI.run(.name("pkl"),
                         ["eval", "-o", "Components/Secrets/Secrets.swift", "Components/Secrets/Secrets.pkl"])
        try await CI.run(.name("xcodegen"))
    }
}
