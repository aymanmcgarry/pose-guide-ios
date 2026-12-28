import AVFoundation
import Photos
import StoreKit
import XCTest
@testable import PoseStencil

/// One iPhone with the app on it. `open()` starts the app again with everything that was saved.
@MainActor final class Phone {
    let name = UUID().uuidString
    let folder: URL
    let defaults: UserDefaults

    init() {
        folder = FileManager.default.temporaryDirectory.appending(path: name)
        defaults = UserDefaults(suiteName: name)!
        Shop.reset()
        PHPhotoLibrary.status = .authorized; PHPhotoLibrary.full = false; PHPhotoLibrary.slow = false; PHPhotoLibrary.saved = []
        AVCaptureDevice.status = .authorized; AVCaptureDevice.answer = .authorized; AVCaptureDevice.asked = 0
        OutlineMaker.found = nil
        UIAccessibility.said = []
    }
    deinit { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: folder) }

    var outlines: OwnOutlines { OwnOutlines(file: folder.appending(path: "outlines.json")) }
    var waiting: WaitingPhoto { WaitingPhoto(folder: folder.appending(path: "Waiting")) }
    func open(outlines other: OwnOutlines? = nil) -> AppModel {
        let model = AppModel(defaults: defaults, ownFile: other ?? outlines, waiting: waiting)
        model.camera.engine.photo = Data("photo".utf8)
        return model
    }
}

let box = Path(CGRect(x: 100, y: 50, width: 200, height: 600))
@MainActor func outline(_ path: Path = box) -> OutlineMaker.Result { .init(photo: UIImage(size: CGSize(width: 1200, height: 1600)), path: path) }
@MainActor func photo(_ outcome: PhotoSaver.Outcome, wide: Bool = false) -> Shot {
    Shot(image: UIImage(size: wide ? CGSize(width: 40, height: 30) : CGSize(width: 30, height: 40)), file: nil, outcome: outcome, data: Data("photo".utf8))
}

func month(_ until: TimeInterval = 86400, id: UInt64 = 1, product: String = Store.productID, revoked: Bool = false) -> Transaction {
    Transaction(id: id, productID: product, until: .now + until, revoked: revoked ? .now : nil)
}
typealias Status = Product.SubscriptionInfo.Status

/// Waits until something is true, at most a few seconds.
@MainActor func until(_ seconds: Double = 3, _ done: @MainActor () -> Bool) async {
    let end = Date.now + seconds
    while !done(), Date.now < end { try? await Task.sleep(for: .milliseconds(5)) }
}
/// Everything that is on its way gets time to arrive.
func settle() async { try? await Task.sleep(for: .milliseconds(60)) }
