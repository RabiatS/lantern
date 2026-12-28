import Foundation
import Testing
@testable import Lantern

/// Apple refuses a build whose privacy file gives a reason it does not know,
/// and only says so once the build is sent for review.
struct PrivacyManifestTests {
    /// Apple's list, read on 27 Dec 2026.
    private static let known: [String: Set<String>] = [
        "NSPrivacyAccessedAPICategoryFileTimestamp": ["DDA9.1", "C617.1", "3B52.1", "0A2A.1"],
        "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1", "8FFB.1", "3D61.1"],
        "NSPrivacyAccessedAPICategoryDiskSpace": ["85F4.1", "E174.1", "7D9E.1", "B728.1"],
        "NSPrivacyAccessedAPICategoryActiveKeyboards": ["3EC4.1", "54BD.1"],
        "NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1", "1C8F.1", "C56D.1", "AC6B.1"],
    ]

    @Test func everyReasonIsOneAppleKnows() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let file = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        let types = try #require(file["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(!types.isEmpty)
        for type in types {
            let category = try #require(type["NSPrivacyAccessedAPIType"] as? String)
            let reasons = try #require(type["NSPrivacyAccessedAPITypeReasons"] as? [String])
            let known = try #require(Self.known[category], "unknown category \(category)")
            #expect(!reasons.isEmpty && known.isSuperset(of: reasons), "\(category): \(reasons)")
        }
    }
}
