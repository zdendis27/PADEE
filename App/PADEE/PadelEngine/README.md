# PadelEngine

Čistá logika padelového skóre (bez UI), sdílená aplikací pro iPhone i Apple Watch.

## Co umí
- Body 0 / 15 / 30 / 40 / AD, gemy, sety, zápas na 1, 3 nebo 5 setů.
- Shoda 40:40 podle `MatchRules.DeuceRule`: **Golden Point**, **výhody**, nebo **Star Point** (2× výhody, pak rozhodující bod).
- Tiebreak při 6:6 do 7 bodů (nebo set na rozdíl dvou gemů, když je tiebreak vypnutý).
- Rozhodující set jako celý set, nebo **super tiebreak** do 10.
- Kdo podává (i střídání po dvou bodech v tiebreaku).
- Gamebol / brejkbol / setbol / mečbol (`situation(for:)`) pro haptiku na hodinkách.
- **Undo** libovolného počtu bodů a záznam bodů (`PointRecord`) ve tvaru tabulky `points` v Supabase.
- `PadelMatch` je `Codable`: ukládá jen pravidla a vítěze bodů a při načtení zápas přehraje, takže poškozená data nevytvoří nemožné skóre.

## Soubory
| Soubor | Co obsahuje |
|---|---|
| `Team.swift` | `Team` (tým 1/2) a `TeamScore` (dvojice čísel) |
| `MatchRules.swift` | Nastavení pravidel zápasu |
| `MatchState.swift` | Stav skóre a pravidla, jak se změní po jednom bodu |
| `PadelMatch.swift` | Celý zápas: undo a seznam odehraných bodů |

## PadelSync (druhá knihovna v balíčku)
Dokončený zápas na cestě hodinky → iPhone → Supabase.

| Soubor | Co obsahuje |
|---|---|
| `CompletedMatch.swift` | Zápas, který hodinky pošlou přes WatchConnectivity (id, `PadelMatch`, časy) |
| `MatchUpload.swift` | Převod na JSON pro databázovou funkci `save_watch_match` (zápas, sety, body) |

## Použití
```swift
var match = PadelMatch(rules: MatchRules(deuceRule: .goldenPoint), firstServer: .team1)
match.scorePoint(for: .team1)
match.state.pointLabel(for: .team1)   // "15"
match.undo()
```

## Testy
```bash
cd App/PADEE/PadelEngine && swift test
```
