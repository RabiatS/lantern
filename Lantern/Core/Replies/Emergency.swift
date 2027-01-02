import Foundation

/// The number to call for help, from the region set on this device. There is no
/// signal to look anything up with, so the table is here.
///
/// Only regions that differ from 112 are listed, with their medical number
/// where services are split. 112 is the default because it is the emergency
/// number across Europe and much of the world, and mobile networks elsewhere
/// commonly route it too. The number is always written on the button, so a
/// person who knows better can see it before they press.
nonisolated enum Emergency {
    static let fallback = "112"

    private static let byRegion: [String: String] = [
        "US": "911", "CA": "911", "MX": "911", "PR": "911", "GU": "911", "VI": "911", "AS": "911", "MP": "911", "PH": "911",
        "GB": "999", "IE": "999", "HK": "999", "MY": "999",
        "AU": "000", "NZ": "111", "SG": "995",
        "JP": "119", "KR": "119", "CN": "120", "BR": "192",
    ]

    static func number(region: String?) -> String {
        region.flatMap { byRegion[$0.uppercased()] } ?? fallback
    }

    static var number: String { number(region: Locale.current.region?.identifier) }

    static var url: URL { URL(string: "tel:\(number)")! }

    static let anyReason = "if anyone is hurt or in danger"

    /// When to call, for the helpers where it matters. Nil for the others.
    static func reason(for persona: Persona) -> String? {
        switch persona {
        case .roadside: anyReason
        case .outdoors: "if anyone is hurt, lost or too cold"
        default: nil
        }
    }
}
