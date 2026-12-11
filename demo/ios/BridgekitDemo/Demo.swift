import Foundation

/// The demo's settings, from Info.plist, which takes them from
/// Config/Demo.xcconfig and Config/Local.xcconfig.
enum Demo {
    /// The Rails demo server (demo/rails).
    static let url: URL = {
        let value = Bundle.main.object(forInfoDictionaryKey: "BridgekitDemoURL") as? String ?? ""
        return URL(string: value.trimmingCharacters(in: .whitespaces)).flatMap { $0.host == nil ? nil : $0 }
            ?? URL(string: "http://localhost:3000")!
    }()

    /// An iOS OAuth client id for Google sign-in, if one is set.
    static let googleClientID: String? = {
        let value = (Bundle.main.object(forInfoDictionaryKey: "BridgekitDemoGoogleClientID") as? String)?
            .trimmingCharacters(in: .whitespaces)
        return value?.isEmpty == false ? value : nil
    }()
}
