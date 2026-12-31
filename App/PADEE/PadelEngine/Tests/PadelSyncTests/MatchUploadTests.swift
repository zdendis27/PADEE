// Testy převodu dokončeného zápasu na data pro Supabase a pro WatchConnectivity.

import Foundation
import Testing
import PadelEngine
@testable import PadelSync

@Suite("Zápas z hodinek → Supabase")
struct MatchUploadTests {

    let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Zápas, ve kterém tým vyhraje `points` bodů za sebou.
    func match(rules: MatchRules = .standard, points: [Team]) -> PadelMatch {
        PadelMatch(rules: rules, firstServer: .team1, replaying: points)!
    }

    /// Dokončený zápas s časy bodů po 30 sekundách.
    func completed(_ match: PadelMatch, times: Bool = true) -> CompletedMatch {
        let pointTimes = times
            ? match.points.indices.map { start.addingTimeInterval(Double($0 + 1) * 30) }
            : []
        return CompletedMatch(
            id: UUID(), match: match, startedAt: start,
            endedAt: start.addingTimeInterval(3600), pointTimes: pointTimes
        )
    }

    @Test("Dohraný zápas 6:0 6:0 má status finished, vítěze a dva sety")
    func finishedMatch() {
        // 2 sety × 6 gemů × 4 body = 48 bodů pro nás.
        let upload = MatchUpload(completed(match(points: Array(repeating: .team1, count: 48))))
        #expect(upload.status == "finished")
        #expect(upload.winnerTeam == 1)
        #expect(upload.plannedSets == 3)
        #expect(upload.deuceRule == "golden_point")
        #expect(upload.finalSet == "full_set")
        #expect(upload.tiebreak)
        #expect(upload.sets.map(\.setNumber) == [1, 2])
        #expect(upload.sets.allSatisfy { $0.team1Games == 6 && $0.team2Games == 0 && $0.team1Tiebreak == nil })
        #expect(upload.points.count == 48)
        #expect(upload.points.map(\.seq) == Array(1...48))
    }

    @Test("Nedohraný zápas: abandoned, bez vítěze, s rozehraným setem")
    func abandonedMatch() {
        // Jeden gem pro nás (4 body) a bod pro soupeře → 1:0 v gemech.
        let points: [Team] = [.team1, .team1, .team1, .team1, .team2]
        let upload = MatchUpload(completed(match(points: points)))
        #expect(upload.status == "abandoned")
        #expect(upload.winnerTeam == nil)
        #expect(upload.sets == [
            .init(setNumber: 1, team1Games: 1, team2Games: 0, team1Tiebreak: nil, team2Tiebreak: nil),
        ])
    }

    @Test("Zápas bez jediného bodu nemá žádný set")
    func emptyMatch() {
        let upload = MatchUpload(completed(match(points: [])))
        #expect(upload.sets.isEmpty)
        #expect(upload.points.isEmpty)
    }

    @Test("Nový set bez bodu se neukládá")
    func freshSetIsSkipped() {
        // Set 6:0 a dál nic.
        let upload = MatchUpload(completed(match(points: Array(repeating: .team1, count: 24))))
        #expect(upload.status == "abandoned")
        #expect(upload.sets.count == 1)
    }

    @Test("Rozehraný tiebreak uloží i body tiebreaku")
    func tiebreakInProgress() {
        // Střídáme gemy do 6:6, pak 2 body tiebreaku pro soupeře.
        var points: [Team] = []
        for _ in 0..<6 {
            points += Array(repeating: .team1, count: 4)
            points += Array(repeating: .team2, count: 4)
        }
        points += [.team2, .team2]
        let upload = MatchUpload(completed(match(points: points)))
        #expect(upload.sets == [
            .init(setNumber: 1, team1Games: 6, team2Games: 6, team1Tiebreak: 0, team2Tiebreak: 2),
        ])
        #expect(upload.points.last?.isTiebreak == true)
        #expect(upload.points.last?.gameNumber == 13)
    }

    @Test("Pravidla se převedou na hodnoty enumů v databázi")
    func rulesMapping() {
        let rules = MatchRules(bestOf: .five, deuceRule: .starPoint, tiebreakAtSixAll: false, finalSet: .superTiebreak)
        let upload = MatchUpload(completed(match(rules: rules, points: [])))
        #expect(upload.plannedSets == 5)
        #expect(upload.deuceRule == "star_point")
        #expect(upload.tiebreak == false)
        #expect(upload.finalSet == "super_tiebreak")
        #expect(MatchUpload(completed(match(rules: .init(deuceRule: .advantage), points: []))).deuceRule == "advantage")
    }

    @Test("Časy bodů se použijí, jen když sedí jejich počet")
    func pointTimes() {
        let played = match(points: [.team1, .team2])
        let withTimes = MatchUpload(completed(played))
        #expect(withTimes.points.map(\.scoredAt) == [
            MatchUpload.timestamp(start.addingTimeInterval(30)),
            MatchUpload.timestamp(start.addingTimeInterval(60)),
        ])

        let wrongCount = CompletedMatch(id: UUID(), match: played, startedAt: start, endedAt: start, pointTimes: [start])
        #expect(MatchUpload(wrongCount).points.allSatisfy { $0.scoredAt == nil })
    }

    @Test("Čas je ISO 8601 v UTC s milisekundami")
    func timestampFormat() {
        #expect(MatchUpload.timestamp(Date(timeIntervalSince1970: 0.25)) == "1970-01-01T00:00:00.250Z")
    }

    @Test("Konec zápasu nikdy není před začátkem")
    func endNotBeforeStart() {
        let c = CompletedMatch(id: UUID(), match: PadelMatch(), startedAt: start, endedAt: start.addingTimeInterval(-60), pointTimes: [])
        #expect(c.endedAt == start)
    }

    @Test("JSON pro databázi má názvy sloupců")
    func jsonKeys() throws {
        let upload = MatchUpload(completed(match(points: [.team1])))
        let json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(upload)) as? [String: Any]
        )
        for key in ["id", "status", "planned_sets", "deuce_rule", "tiebreak", "final_set",
                    "first_server_team", "started_at", "ended_at", "sets", "points"] {
            #expect(json[key] != nil, "chybí klíč \(key)")
        }
        let point = try #require((json["points"] as? [[String: Any]])?.first)
        #expect(point["is_golden_point"] as? Bool == false)
        #expect(point["winner_team"] as? Int == 1)
    }

    @Test("Zápas projde přes WatchConnectivity tam i zpět beze změny")
    func roundTrip() throws {
        let original = completed(match(points: [.team1, .team2, .team2]))
        let decoded = try CompletedMatch.decoded(from: original.encoded())
        #expect(decoded == original)
    }

    @Test("Podvržený zápas s body po konci se nenačte")
    func corruptedDataIsRejected() throws {
        // Ručně poskládaný JSON: zápas na 1 set a 30 bodů pro nás (set končí po 24).
        let json = """
        {"id":"\(UUID().uuidString)","startedAt":0,"endedAt":10,"pointTimes":[],
         "match":{"rules":{"bestOf":1,"deuceRule":"goldenPoint","tiebreakAtSixAll":true,"finalSet":"fullSet"},
                  "firstServer":1,"pointWinners":\(Array(repeating: 1, count: 30))}}
        """
        #expect(throws: (any Error).self) {
            try CompletedMatch.decoded(from: Data(json.utf8))
        }
    }

    @Test("Tep a kalorie jdou do databáze, nesmyslné hodnoty se vynechají")
    func healthData() {
        func upload(_ heartRate: Int?, _ calories: Int?) -> MatchUpload {
            MatchUpload(CompletedMatch(
                id: UUID(), match: match(points: [.team1]), startedAt: start, endedAt: start,
                pointTimes: [], averageHeartRate: heartRate, activeCalories: calories
            ))
        }
        #expect(upload(142, 610).avgHeartRate == 142)
        #expect(upload(142, 610).activeCalories == 610)
        #expect(upload(nil, nil).avgHeartRate == nil)
        // Databáze má na tep podmínku 30–250; celý zápas by jinak odmítla.
        #expect(upload(0, -5).avgHeartRate == nil)
        #expect(upload(0, -5).activeCalories == nil)
    }

    @Test("Zápas ze starší verze hodinek bez tepu a kalorií jde načíst")
    func decodesWithoutHealthData() throws {
        let original = completed(match(points: [.team1, .team2]))
        var json = try #require(JSONSerialization.jsonObject(with: original.encoded()) as? [String: Any])
        json["averageHeartRate"] = nil
        json["activeCalories"] = nil
        let decoded = try CompletedMatch.decoded(from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.id == original.id)
        #expect(decoded.averageHeartRate == nil)
    }
}
