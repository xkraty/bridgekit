import CoreLocation
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct LocationTests {
    @Test func decodesTheLocateMessage() throws {
        let request = try #require(message("location", "locate", #"{"precise":false}"#).data() as Locator.Request?)
        #expect(request.precise == false)
    }

    @Test func onlyWhileUsingOrAlwaysIsAllowed() {
        #expect(Locator.allowed(.authorizedWhenInUse))
        #expect(Locator.allowed(.authorizedAlways))
        #expect(!Locator.allowed(.denied))
        #expect(!Locator.allowed(.restricted))
        #expect(!Locator.allowed(.notDetermined))
    }

    @Test func repliesWithThePosition() {
        let location = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 28.1235, longitude: -15.4363),
                                  altitude: 0, horizontalAccuracy: 12, verticalAccuracy: -1, timestamp: Date())
        #expect(Locator.reply(for: location) == Locator.Reply(status: "located", latitude: 28.1235, longitude: -15.4363, accuracy: 12))
    }

    @Test func aDeniedErrorIsDenied() {
        #expect(Locator.reply(for: CLError(.denied)).status == "denied")
        #expect(Locator.reply(for: CLError(.locationUnknown)).status == "unavailable")
    }
}
