import Foundation
import Testing
import UIKit
@testable import FPLToolkit

/// Every club the API lists has a shirt in TeamKits.xcassets (the pack of 29 Sep 2026).
struct KitAssetTests {
    @Test func everyBootstrapClubHasAShirtInBothSizes() throws {
        let bundle = Bundle(for: KitAssetBundleToken.self)
        let url = try #require(
            bundle.url(forResource: "bootstrap", withExtension: "json")
                ?? bundle.url(forResource: "bootstrap", withExtension: "json", subdirectory: "api-v1"))
        let clubs = try APIClient.decode(Envelope<Bootstrap>.self, from: Data(contentsOf: url)).data.clubs
        #expect(clubs.count == 20)
        let app = Bundle(for: AppModel.self)
        for club in clubs {
            for micro in [false, true] {
                let name = try #require(KitAsset.name(for: club, micro: micro), "no shirt for \(club.shortName)")
                #expect(UIImage(named: name, in: app, with: nil) != nil, "\(name) is not in the app bundle")
            }
        }
        #expect(UIImage(named: KitAsset.unknown, in: app, with: nil) != nil)
    }

    @Test func unknownClubsGetNoAssetName() {
        #expect(KitAsset.name(for: nil, micro: false) == nil)
        let promoted = Bootstrap.Club(id: 99, name: "Wrexham", shortName: "WRX", logo: nil, colors: nil)
        #expect(KitAsset.name(for: promoted, micro: false) == nil)
    }
}

private final class KitAssetBundleToken {}
