import Foundation

/// Every game message sent between phones. Encoded as JSON with a 1-byte prefix (1 = JSON, 2 = AR collaboration data).
enum Wire: Codable, Equatable {
    case hello(PlayerCard)                         // guest -> host on connect, and on loadout/team change
    case lobby(LobbyState)                         // host -> all
    case teamSwap(String)                          // guest -> host: player id wants to switch team
    case start(MatchStart)                         // host -> all
    case arSession(player: String, session: String) // anyone -> all
    case go(at: Double)                            // host -> all: countdown finished, play
    case beam(shooter: String, target: String?, damage: Int, shot: Int) // anyone -> all
    case core(player: String, core: PowerCore)     // anyone -> all
    case snapshot(MatchSnapshot)                   // host -> all
    case leave(String)
    /// Build 18: thrown gear (grenade / flash / smoke) landing at a point in the shared AR world.
    case gear(player: String, kind: GearKind, x: Float, y: Float, z: Float)

    static let jsonTag: UInt8 = 1
    static let collabTag: UInt8 = 2

    func encoded() -> Data {
        var d = Data([Self.jsonTag])
        d.append((try? JSONEncoder().encode(self)) ?? Data())
        return d
    }

    /// Largest JSON message accepted from a peer (a 6-player lobby is ~3 KB).
    static let maxBytes = 16 * 1024

    static func decode(_ data: Data) -> Wire? {
        guard data.first == jsonTag, data.count <= maxBytes else { return nil }
        return try? JSONDecoder().decode(Wire.self, from: data.dropFirst())
    }
}

struct LobbyState: Codable, Equatable {
    var code: String
    var rules: MatchRules
    var players: [PlayerCard]
    var started: Bool

    /// Host-side rules for team balance and capacity.
    func canAdd() -> Bool { players.count < rules.mode.maxPlayers }

    func suggestedTeam() -> Int {
        let a = players.filter { $0.team == 0 }.count
        let b = players.filter { $0.team == 1 }.count
        return a <= b ? 0 : 1
    }

    mutating func upsert(_ card: PlayerCard) {
        if let i = players.firstIndex(where: { $0.id == card.id }) {
            var c = card
            c.team = players[i].team      // host decides teams
            c.isHost = players[i].isHost
            players[i] = c
        } else {
            var c = card
            c.team = suggestedTeam()
            players.append(c)
        }
    }

    mutating func swapTeam(_ id: String) {
        guard let i = players.firstIndex(where: { $0.id == id }) else { return }
        let target = 1 - players[i].team
        guard players.filter({ $0.team == target }).count < 3 else { return }
        players[i].team = target
    }

    mutating func rebalance() {
        // keep teams at most 3 each when switching to teams mode
        for t in 0...1 {
            while players.filter({ $0.team == t }).count > 3,
                  let i = players.lastIndex(where: { $0.team == t }) {
                players[i].team = 1 - t
            }
        }
    }

    var canStart: Bool {
        guard players.count >= 2, players.count <= rules.mode.maxPlayers else { return false }
        if rules.mode == .teams {
            let a = players.filter { $0.team == 0 }.count
            return a >= 1 && a < players.count
        }
        return true
    }
}

struct MatchStart: Codable, Equatable {
    var rules: MatchRules
    var players: [PlayerCard]
    var seed: UInt64
}
