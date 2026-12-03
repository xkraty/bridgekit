//
//  Bridgekit.swift
//  Bridgekit
//
//  bridgekit's native components for iOS, registered in one line next to the
//  app's own:
//
//      Hotwire.registerBridgeComponents(Bridgekit.components + [
//          AuthenticationComponent.self
//      ])
//
//  Each component's web half is a Stimulus controller in the bridgekit gem;
//  the messages they exchange are in docs/components/ in this repository.
//

// The components copied from bridge-components, with Bridgework.observe and
// its events, come with `import Bridgekit`.
@_exported import Bridgework
import HotwireNative
import OSLog
import UIKit

@MainActor
public enum Bridgekit {
    /// The same string as the gem's and the Android library's: one tag of
    /// this repository is one message protocol.
    public static let version = "0.9.0"

    /// Every component in the package.
    public static let components: [BridgeComponent.Type] = [
        TitleMenuComponent.self,
        SegmentsComponent.self,
        ConfirmComponent.self,
        ContactPickerComponent.self,
        ContactsComponent.self,
        ToastComponent.self,
        HapticComponent.self,
        MenuComponent.self,
        NavButtonComponent.self,
        FabComponent.self,
        TabActionComponent.self,
        ReviewComponent.self,
        KeyboardComponent.self,
        LogoComponent.self,
        LockComponent.self,
        ToolbarComponent.self,
        SearchComponent.self,
        // From joemasilotti/bridge-components, in ios/Sources/Bridgework.
        AlertComponent.self,
        ButtonComponent.self,
        FormComponent.self,
        ReviewPromptComponent.self,
        ShareComponent.self,
        ThemeComponent.self
    ]

    /// Where app-shipped icons are looked up before SF Symbols. The app's
    /// main bundle unless the app keeps its icons elsewhere.
    public static var iconBundle: Bundle = .main

    /// The icon rule every component shares: an image the app ships (its
    /// asset catalog, custom SF Symbols included) wins over the SF Symbol of
    /// the same name. Nil for no name, or a name neither knows.
    public static func icon(named name: String?, in bundle: Bundle? = nil) -> UIImage? {
        guard let name, !name.isEmpty else { return nil }
        return UIImage(named: name, in: bundle ?? iconBundle, compatibleWith: nil)
            ?? UIImage(systemName: name)
    }
}

let logger = Logger(subsystem: "dev.bridgekit", category: "Bridgekit")
