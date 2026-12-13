import Foundation
import Testing

@testable import LighthouseCore

@Suite("Adresse, code d'appairage, rafraîchissement")
struct FeedTests {
    @Test func onlyTheLoopbackAddressIsAllowed() throws {
        let url = try #require(LHEndpoint.url(path: "/api/lh/tiroir"))
        #expect(url.absoluteString == "http://127.0.0.1:8765/api/lh/tiroir")
        #expect(LHEndpoint.isAllowed(url))
        for bad in [
            "http://localhost:8765/api/lh/tiroir", "http://127.0.0.1:9999/api/lh/tiroir",
            "https://127.0.0.1:8765/api/lh/tiroir", "http://192.168.1.2:8765/api/lh/tiroir",
            "http://127.0.0.1.evil.example:8765/x", "http://user:pw@127.0.0.1:8765/x", "http://[::1]:8765/x",
            "file:///etc/passwd",
        ] {
            #expect(!LHEndpoint.isAllowed(URL(string: bad)!), "\(bad)")
        }
    }

    /// Le jeton voyage dans l'en-tête que lit Portal (`X-Portal-Jeton`), pas dans `Authorization` : un autre nom
    /// et Portal ne voit aucun jeton (401, « Jeton refusé » à l'écran).
    @Test func tokenTravelsInPortalHeader() {
        #expect(LHEndpoint.tokenHeader == "X-Portal-Jeton")
    }

    @Test func onlyApiPathsBuildAnURL() {
        #expect(LHEndpoint.url(path: "/admin") == nil)
        #expect(LHEndpoint.url(path: "api/lh/tiroir") == nil)
        #expect(LHEndpoint.url(path: "/api/../admin") == nil)
        #expect(LHEndpoint.url(path: "/api/lh/tiroir?x=1") == nil)
    }

    @Test func pairingCodeIsNormalized() {
        #expect(PairingCode.normalize("abcd 1234") == "ABCD1234")
        #expect(PairingCode.normalize("ab-cd-12-34") == "ABCD1234")
        #expect(PairingCode.normalize(" K7M2 9QXP ") == "K7M29QXP")
        #expect(PairingCode.normalize("ABC") == nil)
        #expect(PairingCode.normalize("ABCD12345") == nil)
        #expect(PairingCode.normalize("ABCD123é") == nil)
        #expect(PairingCode.normalize("") == nil)
    }

    @Test func firstSuccessThenNotModifiedKeepsThePhoto() throws {
        var feed = FeedState(paired: true)
        #expect(feed.status == .loading && feed.ifNoneMatch == nil)
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: "\"abc\""), now: Clock.now)
        #expect(feed.status == .live)
        #expect(feed.snapshot?.today.dueCount == 2)
        #expect(feed.ifNoneMatch == "\"abc\"")
        let later = Clock.now.addingTimeInterval(60)
        feed.apply(.notModified, now: later)
        #expect(feed.status == .live && feed.lastSeen == later)
        #expect(feed.snapshot?.today.dueCount == 2)
    }

    @Test func aNotModifiedWithoutPhotoIsAFailure() {
        var feed = FeedState(paired: true)
        feed.apply(.notModified, now: Clock.now)
        #expect(feed.status == .unreachable)
    }

    @Test func offlineKeepsTheLastPhotoAndRecovers() throws {
        var feed = FeedState(paired: true)
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: "\"a\""), now: Clock.now)
        feed.apply(.unreachable, now: Clock.now.addingTimeInterval(60))
        #expect(feed.status == .offline(lastSeen: Clock.now))
        #expect(feed.snapshot != nil)
        feed.apply(.serverError(500), now: Clock.now.addingTimeInterval(120))
        #expect(feed.status == .offline(lastSeen: Clock.now))
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: "\"b\""), now: Clock.now.addingTimeInterval(180))
        #expect(feed.status == .live && feed.ifNoneMatch == "\"b\"")
    }

    @Test func unreachableWithoutPhoto() {
        var feed = FeedState(paired: true)
        feed.apply(.unreachable, now: Clock.now)
        #expect(feed.status == .unreachable)
        feed.apply(.unreadable, now: Clock.now)
        #expect(feed.status == .unreachable)
    }

    @Test func unauthorizedAndPairingTransitions() throws {
        var feed = FeedState(paired: false)
        #expect(feed.status == .notPaired)
        feed.setPaired(true)
        #expect(feed.status == .loading)
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: nil), now: Clock.now)
        feed.apply(.unauthorized, now: Clock.now)
        #expect(feed.status == .unauthorized)
        // « Oublier » : plus rien en mémoire.
        feed.setPaired(false)
        #expect(feed.status == .notPaired && feed.snapshot == nil && feed.ifNoneMatch == nil)
    }

    @Test func garbageIsAFailureAndKeepsThePhoto() throws {
        var feed = FeedState(paired: true)
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: "\"a\""), now: Clock.now)
        feed.apply(.fresh(Data("<html>".utf8), etag: "\"x\""), now: Clock.now.addingTimeInterval(60))
        #expect(feed.snapshot?.today.dueCount == 2)
        #expect(feed.ifNoneMatch == "\"a\"")
        #expect(feed.status == .offline(lastSeen: Clock.now))
    }

    @Test func aServerThatDropsTheVersionIsIncompatible() throws {
        var feed = FeedState(paired: true)
        feed.apply(server: LHServerState(servedVersions: [2, 3], pages: []))
        #expect(feed.status == .incompatible)
        feed.apply(.fresh(try Fixture.data("tiroir"), etag: nil), now: Clock.now)
        #expect(feed.status == .incompatible)
    }

    @Test func pagesNotServedAreSkipped() {
        var feed = FeedState(paired: true)
        #expect(feed.serves(page: "courrier"))
        feed.apply(server: LHServerState(servedVersions: [1], pages: ["aujourdhui"]))
        #expect(!feed.serves(page: "courrier") && feed.serves(page: "aujourdhui"))
    }
}
