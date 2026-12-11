import AVFoundation
import Contacts
import CoreLocation
import Testing
import UserNotifications
@testable import Bridgekit

@MainActor
struct PermissionsTests {
    @Test func notificationsReadLikePush() {
        #expect(Permissions.status(of: UNAuthorizationStatus.authorized) == "granted")
        #expect(Permissions.status(of: UNAuthorizationStatus.provisional) == "granted")
        #expect(Permissions.status(of: UNAuthorizationStatus.denied) == "denied")
        #expect(Permissions.status(of: UNAuthorizationStatus.notDetermined) == "undetermined")
    }

    @Test func contactsCanBeLimited() {
        #expect(Permissions.status(of: CNAuthorizationStatus.authorized) == "granted")
        #expect(Permissions.status(of: CNAuthorizationStatus.denied) == "denied")
        #expect(Permissions.status(of: CNAuthorizationStatus.restricted) == "denied")
        #expect(Permissions.status(of: CNAuthorizationStatus.notDetermined) == "undetermined")
        if #available(iOS 18.0, *) {
            #expect(Permissions.status(of: CNAuthorizationStatus.limited) == "limited")
        }
    }

    @Test func aRestrictedCameraIsDenied() {
        #expect(Permissions.status(of: AVAuthorizationStatus.authorized) == "granted")
        #expect(Permissions.status(of: AVAuthorizationStatus.restricted) == "denied")
        #expect(Permissions.status(of: AVAuthorizationStatus.notDetermined) == "undetermined")
    }

    @Test func anApproximateLocationIsLimited() {
        #expect(Permissions.status(of: .authorizedWhenInUse, accuracy: .fullAccuracy) == "granted")
        #expect(Permissions.status(of: .authorizedAlways, accuracy: .fullAccuracy) == "granted")
        #expect(Permissions.status(of: .authorizedWhenInUse, accuracy: .reducedAccuracy) == "limited")
        #expect(Permissions.status(of: .denied, accuracy: .fullAccuracy) == "denied")
        #expect(Permissions.status(of: .notDetermined, accuracy: .fullAccuracy) == "undetermined")
    }
}
