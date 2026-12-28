import AVFoundation
import SwiftUI

/// The camera hardware and Apple's person finder, as the tests want them to be.
final class CameraEngine: @unchecked Sendable {
    let session = AVCaptureSession()
    var zooms: [Double] = [0.5, 1, 2]
    var photo: Data?
    var takes = 0
    var log: [String] = []
    func start(front: Bool) async { log.append(front ? "front" : "back"); zooms = front ? [1] : [0.5, 1, 2] }
    func stop() { log.append("stop") }
    func setZoom(_ zoom: Double) { log.append("zoom \(zoom)") }
    func capture(flash: Bool) async -> Data? { takes += 1; log.append(flash ? "flash" : "photo"); return photo }
}

enum OutlineMaker {
    nonisolated(unsafe) static var found: Result?
    nonisolated(unsafe) static var asked: CGFloat = 0
    nonisolated(unsafe) static var looked: Data?
    static func make(from data: Data) async throws -> Result {
        looked = data
        guard let found else { throw OutlineError.nobody }
        return found
    }
    /// "bad" stands for a file that is no picture, "wide" for a photo taken sideways.
    static func downsample(_ data: Data, to side: CGFloat) -> UIImage? {
        asked = side
        let text = String(decoding: data, as: UTF8.self)
        return text.hasPrefix("bad") ? nil : UIImage(size: text.hasPrefix("wide") ? CGSize(width: 1600, height: 1200) : CGSize(width: 1200, height: 1600))
    }
}

/// The files inside the app, read from the repo.
struct Bundle {
    static let main = Bundle()
    /// Another folder, for an app as it is after an update.
    var folder: URL?
    func url(forResource name: String, withExtension type: String) -> URL? {
        let file = folder?.appending(path: "\(name).\(type)") ?? URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../App/Resources/\(name).\(type)").standardized
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }
}
