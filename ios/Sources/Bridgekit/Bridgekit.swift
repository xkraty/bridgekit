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

import HotwireNative
import OSLog
import UIKit

@MainActor
public enum Bridgekit {
    /// The same string as the gem's and the Android library's: one tag of
    /// this repository is one message protocol.
    public static let version = "0.19.1"

    /// Every component in the package.
    public static let components: [BridgeComponent.Type] = [
        TitleMenuComponent.self,
        SegmentsComponent.self,
        SegmentsBarComponent.self,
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
        ShareComponent.self,
        ThemeComponent.self,
        PushComponent.self,
        PermissionsComponent.self,
        ScanComponent.self,
        SignInComponent.self,
        VerifyComponent.self,
        DatePickerComponent.self,
        AutocompleteComponent.self,
        AddContactComponent.self,
        SaveContactComponent.self,
        DocumentScanComponent.self,
        LocationComponent.self,
        MapsComponent.self,
        PreviewComponent.self,
        ShortcutsComponent.self,
        AppUpdateComponent.self,
        CalendarEventComponent.self,
        SubtitleComponent.self,
        TabBadgeComponent.self,
        TabsComponent.self,
        OverscrollComponent.self,
        SectionIndexComponent.self,
        PagerComponent.self,
        SwipeGestureComponent.self,
        StripeLinkComponent.self
    ]

    /// Where app-shipped icons are looked up before SF Symbols. The app's
    /// main bundle unless the app keeps its icons elsewhere.
    public static var iconBundle: Bundle = .main

    /// The app-wide colour of bridgekit's buttons (nav-button, toolbar, fab)
    /// where the page gives none. Nil: the colour set "BridgekitTint" in
    /// `iconBundle` if the app ships one, else the system tint.
    public static var tint: UIColor?

    /// The colour a button is drawn in: the page's (`color:`), else the
    /// app's (`tint`, "BridgekitTint"), else nil for the system's.
    static func tint(_ name: String?, in bundle: Bundle? = nil) -> UIColor? {
        color(named: name, in: bundle) ?? tint ?? UIColor(named: "BridgekitTint", in: bundle ?? iconBundle, compatibleWith: nil)
    }

    /// A page's colour: "#RGB", "#RRGGBB" or "#RRGGBBAA", or the name of a
    /// colour set the app ships (so it can differ by day and night). Nil for
    /// no name, or one that is neither.
    public static func color(named name: String?, in bundle: Bundle? = nil) -> UIColor? {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        if name.hasPrefix("#") { return hexColor(String(name.dropFirst())) }
        return UIColor(named: name, in: bundle ?? iconBundle, compatibleWith: nil)
    }

    static func hexColor(_ hex: String) -> UIColor? {
        let digits = hex.count == 3 ? hex.map { "\($0)\($0)" }.joined() : hex
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        let rgba = digits.count == 6 ? value << 8 | 0xff : value
        return UIColor(red: CGFloat(rgba >> 24 & 0xff) / 255, green: CGFloat(rgba >> 16 & 0xff) / 255,
                       blue: CGFloat(rgba >> 8 & 0xff) / 255, alpha: CGFloat(rgba & 0xff) / 255)
    }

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
