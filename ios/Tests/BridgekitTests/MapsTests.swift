import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct MapsTests {
    let salon = Maps.Place(address: "Calle Mayor 1, Las Palmas", name: "Salon Rita")
    let pin = Maps.Place(latitude: 28.1235, longitude: -15.4363, name: "Salon")

    @Test func decodesTheOpenMessage() throws {
        let place = try #require(message("maps", "open", #"{"latitude":28.1235,"longitude":-15.4363,"directions":true,"rect":{"x":1,"y":2,"width":3,"height":4}}"#).data() as Maps.Place?)
        #expect(place.coordinate == "28.1235,-15.4363")
        #expect(place.directions == true)
        #expect(place.rect == Maps.Rect(x: 1, y: 2, width: 3, height: 4))
        #expect(place.isValid)
        #expect(!Maps.Place(name: "Nowhere").isValid)
    }

    @Test func appleMapsSearchesOrRoutes() {
        #expect(Maps.url(for: salon, in: .apple).absoluteString == "https://maps.apple.com/?q=Salon%20Rita,%20Calle%20Mayor%201,%20Las%20Palmas")
        #expect(Maps.url(for: pin, in: .apple).absoluteString == "https://maps.apple.com/?ll=28.1235,-15.4363&q=Salon")
        var route = pin
        route.directions = true
        #expect(Maps.url(for: route, in: .apple).absoluteString == "https://maps.apple.com/?daddr=28.1235,-15.4363")
    }

    @Test func googleMapsAndWaze() {
        #expect(Maps.url(for: pin, in: .google).absoluteString == "comgooglemaps://?q=28.1235,-15.4363")
        var route = salon
        route.directions = true
        #expect(Maps.url(for: route, in: .google).absoluteString == "comgooglemaps://?daddr=Calle%20Mayor%201,%20Las%20Palmas&directionsmode=driving")
        #expect(Maps.url(for: route, in: .waze).absoluteString == "https://waze.com/ul?q=Calle%20Mayor%201,%20Las%20Palmas&navigate=yes")
    }

    @Test func withOnlyAppleMapsItOpensStraightAway() {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = MapsComponent(destination: screen, delegate: bridge)
        let opened = Opened()
        component.canOpen = { _ in false }
        component.open = { opened.urls.append($0) }

        component.didReceive(message: message("maps", "open", #"{"address":"Calle Mayor 1"}"#))

        #expect(opened.urls.map(\.host) == ["maps.apple.com"])
    }
}

@MainActor
private final class Opened {
    var urls: [URL] = []
}
