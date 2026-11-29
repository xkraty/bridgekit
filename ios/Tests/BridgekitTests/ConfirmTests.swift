import Foundation
import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct ConfirmTests {
    @Test func decodesTheShowMessage() throws {
        let request = try #require(message("confirm", "show", #"{"title":"¿Borrar a Rita?","description":"No se puede deshacer.","confirm":"Borrar","destructive":true,"metadata":{"url":"https://example.test"}}"#).data() as Confirm.Request?)

        #expect(request == Confirm.Request(title: "¿Borrar a Rita?", description: "No se puede deshacer.", confirm: "Borrar", destructive: true))
    }

    @Test func destructiveIsOptional() throws {
        let request = try #require(message("confirm", "show", #"{"title":"¿Seguro?"}"#).data() as Confirm.Request?)

        #expect(request.destructive == false)
        #expect(request.cancel == nil)
    }

    @Test func aDestructiveConfirmIsAnActionSheetOnIPhoneAndAnAlertOnIPad() {
        let destructive = Confirm.Request(title: "¿Borrar?", destructive: true)

        #expect(Confirm.style(for: destructive, idiom: .phone) == .actionSheet)
        #expect(Confirm.style(for: destructive, idiom: .pad) == .alert)
        #expect(Confirm.style(for: Confirm.Request(title: "¿Seguro?"), idiom: .phone) == .alert)
    }

    @Test func theDialogCarriesThePagesTextAndLabels() {
        let alert = Confirm.controller(for: Confirm.Request(title: "¿Borrar?", description: "Para siempre.", confirm: "Borrar",
                                                            cancel: "No", destructive: true), idiom: .phone) { _ in }

        #expect(alert.title == "¿Borrar?")
        #expect(alert.message == "Para siempre.")
        #expect(alert.actions.map(\.title) == ["Borrar", "No"])
        #expect(alert.actions.map(\.style) == [.destructive, .cancel])
        #expect(alert.preferredAction == nil)
    }

    @Test func labelsThePageLeftOutAreThePackagesOwn() {
        let alert = Confirm.controller(for: Confirm.Request(title: "¿Seguro?"), idiom: .phone) { _ in }

        #expect(alert.actions.map(\.title) == [Strings.ok, Strings.cancel])
        #expect(alert.actions.map(\.style) == [.default, .cancel])
        #expect(alert.preferredAction === alert.actions[0])
    }

    @Test func thePackagesLabelsComeInEnglishAndSpanish() throws {
        let spanish = try #require(Strings.bundle.path(forResource: "es", ofType: "lproj").flatMap(Bundle.init(path:)))
        let english = try #require(Strings.bundle.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:)))

        #expect(spanish.localizedString(forKey: "confirm.ok", value: nil, table: nil) == "Aceptar")
        #expect(spanish.localizedString(forKey: "confirm.cancel", value: nil, table: nil) == "Cancelar")
        #expect(english.localizedString(forKey: "confirm.ok", value: nil, table: nil) == "OK")
        #expect(english.localizedString(forKey: "confirm.cancel", value: nil, table: nil) == "Cancel")
    }

    @Test func eachButtonAnswers() {
        var answers: [Bool] = []
        let alert = Confirm.controller(for: Confirm.Request(title: "¿Seguro?"), idiom: .phone) { answers.append($0) }

        alert.actions.forEach(tap)

        #expect(answers == [true, false])
    }

    @Test func aScreenOffScreenCantPresent() {
        let screen = FakeScreen()
        #expect(Confirm.topmost(from: screen) === screen)
        #expect(Confirm.canPresent(from: screen) == false)
    }

    @Test func anUnreadableShowAnswersNo() async throws {
        let screen = FakeScreen()
        let bridge = FakeBridge(destination: screen)
        let component = ConfirmComponent(destination: screen, delegate: bridge)

        component.didReceive(message: message("confirm", "show", #"{"description":"no title"}"#))
        try await Task.sleep(for: .milliseconds(50))

        #expect(bridge.replies.last?.jsonData == #"{"confirmed":false}"#)
    }

    @Test func onAMacTooADestructiveConfirmIsAnAlert() {
        #expect(Confirm.style(for: Confirm.Request(title: "¿Borrar?", destructive: true), idiom: .mac) == .alert)
    }

    @Test func aScreenThatCantPresentAnswersNo() async throws {
        let bridge = FakeBridge(destination: FakeScreen())
        let component = ConfirmComponent(destination: FakeScreen(), delegate: bridge)
        bridge.destination = nil

        component.didReceive(message: message("confirm", "show", #"{"title":"¿Seguro?"}"#))
        try await Task.sleep(for: .milliseconds(50))

        #expect(bridge.replies.last?.event == "show")
        #expect(bridge.replies.last?.jsonData == #"{"confirmed":false}"#)
    }
}

/// UIAlertAction keeps its handler private; tests reach it to tap a button.
@MainActor
func tap(_ action: UIAlertAction) {
    typealias Handler = @convention(block) (UIAlertAction) -> Void
    guard let block = action.value(forKey: "handler") else { return }
    unsafeBitCast(block as AnyObject, to: Handler.self)(action)
}
