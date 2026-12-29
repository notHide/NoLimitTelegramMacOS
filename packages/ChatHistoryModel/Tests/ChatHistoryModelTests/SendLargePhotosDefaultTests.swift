import InAppSettings
import XCTest

final class SendLargePhotosDefaultTests: XCTestCase {
    func testLargePhotosAreTheDefaultAndOneSendCanOverrideThem() {
        let defaults = UserDefaults.standard
        let keys = ["kPhotoSize", "kPhotoSizeLargeByDefault"]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(false, forKey: "kPhotoSize")
        defaults.removeObject(forKey: "kPhotoSizeLargeByDefault")

        XCTAssertTrue(FastSettings.sendLargePhotos)
        XCTAssertEqual(FastSettings.photoDimension(largePhotos: nil), 2560)
        XCTAssertEqual(FastSettings.photoDimension(largePhotos: false), 1280)
        XCTAssertTrue(FastSettings.sendLargePhotos)
    }
}
