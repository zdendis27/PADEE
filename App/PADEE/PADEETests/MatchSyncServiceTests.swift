// Testy fronty a nahrávání zápasů z hodinek (bez sítě a bez Supabase).

import Foundation
import Testing
import PadelEngine
import PadelSync
@testable import PADEE

/// Falešné nahrávání: zápasy si zapíše, nebo hodí chybu (jako bez internetu).
// `@MainActor`: typy aplikace jsou na hlavním vlákně (výchozí izolace projektu),
// testovací target ne, proto to u pomocníků píšeme výslovně.
@MainActor
final class FakeUploader: MatchUploading {
    var canUpload = true
    var failing = false
    private(set) var uploaded: [MatchUpload] = []

    struct Offline: Error {}

    func upload(_ match: MatchUpload) async throws {
        if failing { throw Offline() }
        uploaded.append(match)
    }
}

/// Každý test má vlastní soubor fronty v dočasné složce.
@MainActor
func makeOutbox() -> MatchOutbox {
    MatchOutbox(fileURL: URL.temporaryDirectory.appending(path: "outbox-\(UUID().uuidString).json"))
}

/// Oddělené UserDefaults pro každý test.
func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: "PADEETests.\(UUID().uuidString)")!
}

func makeMatch(points: [Team] = [.team1]) -> CompletedMatch {
    CompletedMatch(
        id: UUID(),
        match: PadelMatch(rules: .standard, firstServer: .team1, replaying: points)!,
        startedAt: .now, endedAt: .now, pointTimes: []
    )
}

@MainActor
struct MatchSyncServiceTests {

    @Test func prijatyZapasSeNahrajeASmazeZFronty() async {
        let outbox = makeOutbox()
        let uploader = FakeUploader()
        let sync = MatchSyncService(outbox: outbox, uploader: uploader, defaults: makeDefaults())
        let match = makeMatch()

        outbox.add(match)
        await sync.uploadPending()

        #expect(uploader.uploaded.map(\.id) == [match.id])
        #expect(outbox.load().isEmpty)
        #expect(sync.pendingCount == 0)
        #expect(sync.lastUploadAt != nil)
    }

    @Test func bezInternetuZapasZustaneVeFronte() async {
        let outbox = makeOutbox()
        let uploader = FakeUploader()
        uploader.failing = true
        let sync = MatchSyncService(outbox: outbox, uploader: uploader, defaults: makeDefaults())

        outbox.add(makeMatch())
        await sync.uploadPending()
        #expect(sync.pendingCount == 1)
        #expect(sync.errorMessage != nil)

        // Internet je zpátky → příští pokus projde.
        uploader.failing = false
        await sync.uploadPending()
        #expect(sync.pendingCount == 0)
        #expect(sync.errorMessage == nil)
    }

    @Test func neprihlasenyNicNenahrava() async {
        let outbox = makeOutbox()
        let uploader = FakeUploader()
        uploader.canUpload = false
        let sync = MatchSyncService(outbox: outbox, uploader: uploader, defaults: makeDefaults())

        outbox.add(makeMatch())
        await sync.uploadPending()
        #expect(uploader.uploaded.isEmpty)
        #expect(outbox.load().count == 1)
    }

    @Test func dvakratDorucenyZapasJeVeFronteJednou() {
        let outbox = makeOutbox()
        let match = makeMatch()
        outbox.add(match)
        outbox.add(match)
        #expect(outbox.load().count == 1)
    }

    @Test func frontaPrezijeRestartAplikace() {
        let outbox = makeOutbox()
        outbox.add(makeMatch())
        outbox.add(makeMatch(points: [.team2, .team2]))
        // Nová instance se stejným souborem = jako po novém spuštění aplikace.
        let reopened = MatchOutbox(fileURL: outbox.fileURL)
        #expect(reopened.load().count == 2)
        #expect(MatchSyncService(outbox: reopened, uploader: FakeUploader(), defaults: makeDefaults()).pendingCount == 2)
    }

    @Test func casPoslednihoNahraniPrezijeRestart() async {
        let defaults = makeDefaults()
        let outbox = makeOutbox()
        let sync = MatchSyncService(outbox: outbox, uploader: FakeUploader(), defaults: defaults)
        outbox.add(makeMatch())
        await sync.uploadPending()

        // Nová instance = jako po novém spuštění aplikace.
        let restarted = MatchSyncService(outbox: outbox, uploader: FakeUploader(), defaults: defaults)
        #expect(restarted.lastUploadAt != nil)
        #expect(restarted.lastUploadAt == sync.lastUploadAt)
    }
}
