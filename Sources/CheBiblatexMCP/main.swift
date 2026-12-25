import Foundation
import CheBiblatexMCPCore

do {
    let server = try await CheBiblatexMCPServer()
    try await server.run()
} catch {
    // When the client is gone, nobody reads this either. The signal would end the process before `exit`.
    signal(SIGPIPE, SIG_IGN)
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
