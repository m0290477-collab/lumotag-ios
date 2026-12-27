import Foundation
import MultipeerConnectivity

struct FoundRoom: Identifiable, Equatable {
    let id: String
    let peer: MCPeerID
    let code: String
    let host: String
    let mode: GameMode
    let count: Int
}

/// Thin wrapper around MultipeerConnectivity: direct, encrypted, phone-to-phone. No server, no internet.
final class PeerLink: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    static let serviceType = "lumotag"

    let me: MCPeerID
    let session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var foundInfo: [MCPeerID: [String: String]] = [:]

    var onData: ((Data, MCPeerID) -> Void)?
    var onState: ((MCPeerID, MCSessionState) -> Void)?
    var onRooms: (([FoundRoom]) -> Void)?
    /// Build 23: the inviting peer is passed so the host can refuse kicked / blocked players.
    var shouldAccept: ((MCPeerID) -> Bool)?

    init(displayName: String) {
        let clean = String(displayName.prefix(40))
        me = MCPeerID(displayName: clean.isEmpty ? "Player" : clean)
        session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        session.delegate = self
    }

    var connected: [MCPeerID] { session.connectedPeers }

    func host(code: String, hostName: String, mode: GameMode, count: Int) {
        advertiser?.stopAdvertisingPeer()
        let info = ["code": code, "host": String(hostName.prefix(24)), "mode": mode.rawValue, "n": "\(count)"]
        let a = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: info, serviceType: Self.serviceType)
        a.delegate = self
        a.startAdvertisingPeer()
        advertiser = a
    }

    func updateAdvert(code: String, hostName: String, mode: GameMode, count: Int) {
        host(code: code, hostName: hostName, mode: mode, count: count)
    }

    func stopAdvertising() { advertiser?.stopAdvertisingPeer(); advertiser = nil }

    func browse() {
        browser?.stopBrowsingForPeers()
        foundInfo = [:]
        let b = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
        publishRooms()
    }

    func stopBrowsing() { browser?.stopBrowsingForPeers(); browser = nil }

    func join(_ room: FoundRoom) {
        browser?.invitePeer(room.peer, to: session, withContext: nil, timeout: 20)
    }

    func send(_ data: Data, reliable: Bool, to peers: [MCPeerID]? = nil) {
        let targets = peers ?? session.connectedPeers
        guard !targets.isEmpty else { return }
        try? session.send(data, toPeers: targets, with: reliable ? .reliable : .unreliable)
    }

    func shutdown() {
        stopAdvertising()
        stopBrowsing()
        session.disconnect()
    }

    private func publishRooms() {
        let rooms = foundInfo.compactMap { (peer, info) -> FoundRoom? in
            guard let code = info["code"], RoomCode.isValid(code) else { return nil }
            return FoundRoom(id: peer.displayName + code, peer: peer, code: code, host: info["host"] ?? peer.displayName,
                             mode: GameMode(rawValue: info["mode"] ?? "") ?? .ffa, count: Int(info["n"] ?? "") ?? 1)
        }.sorted { $0.code < $1.code }
        DispatchQueue.main.async { self.onRooms?(rooms) }
    }

    // MARK: MCSessionDelegate
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { self.onState?(peerID, state) }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.onData?(data, peerID) }
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: Advertiser
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            let ok = self.shouldAccept?(peerID) ?? false
            invitationHandler(ok, ok ? self.session : nil)
        }
    }

    // MARK: Browser
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            self.foundInfo[peerID] = info ?? [:]
            self.publishRooms()
        }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            self.foundInfo[peerID] = nil
            self.publishRooms()
        }
    }
}
