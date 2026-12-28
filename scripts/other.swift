import SwiftUI
import UIKit

/// Not part of the app. Turns a value into another one of the same kind, for finding places where a wrong value would go unnoticed.
/// every_line.py and every_if.py put a copy of it into a throwaway copy of the app.
enum Other {
    /// Off for the screens: how large something is drawn is looked at in the pictures.
    static let sizes = true
    /// Read here once more, because the app's own list may be the one that is being changed.
    static let all = try! JSONDecoder().decode([Pose].self, from: Data(contentsOf: Bundle.main.url(forResource: "poses", withExtension: "json")!))

    /// Nil when there is no other value to give, for example for yes and no, which are turned around elsewhere.
    static func value<T>(_ value: T, turned: Bool = false) -> T? {
        var new: Any?
        func next(_ pose: Pose) -> Pose { pose == all[1] ? all[2] : all[1] }
        /// Something too much, or the same in another order.
        func list(_ poses: [Pose]) -> [Pose]? {
            if turned { return poses.count > 1 ? poses.reversed() : nil }
            let more = (all.reversed() + all).first { !poses.contains($0) }
            return more.map { poses + [$0] } ?? Array(poses.dropLast())
        }
        if let list = value as? [Any], turned, !(value is [Pose]) {
            if list.count > 1 { new = Array(list.reversed()) }
        } else {
            switch value as Any {
            case let v as [Pose]: new = list(v)
            case let v as [OutlineFile]: new = list(v.map(\.pose)).map { $0.map { OutlineFile(pose: $0) } }
            case let v as [[PoseCard]]: new = Array(v.dropLast())
            case let v as [PoseCard]: new = Array(v.dropLast())
            case let v as [PoseSet]: new = Array(v.dropLast())
            case let v as [Any]: new = v.isEmpty ? nil : Array(v.dropLast())
            case _ where turned: break
            case let v as Pose: new = next(v)
            case let v as OutlineFile: new = OutlineFile(pose: next(v.pose))
            case let v as PoseCard: new = PoseCard(pose: next(v.pose), index: v.index)
            case let v as PoseGroup: new = PoseGroup.allCases[(PoseGroup.allCases.firstIndex(of: v)! + 1) % PoseGroup.allCases.count]
            case let v as LineColor: new = LineColor.allCases[(LineColor.allCases.firstIndex(of: v)! + 1) % LineColor.allCases.count]
            // The way "4.99" is wrong for "$4.99".
            case let v as String: new = v.isEmpty ? nil : String(v.dropFirst())
            case let v as URL: new = v.deletingLastPathComponent().appendingPathComponent("other")
            case let v as Data: new = Data(v.dropLast())
            case let v as Date: new = v.addingTimeInterval(86_400)
            case let v as Placement: var p = v; p.flipped.toggle(); new = p
            case let v as Int: new = v + 1
            case let v as Double where sizes: new = v * 1.3 + 1
            case let v as CGFloat where sizes: new = v * 1.3 + 1
            case let v as CGSize where sizes: new = CGSize(width: v.width * 1.3 + 1, height: v.height)
            case let v as CGPoint where sizes: new = CGPoint(x: v.x * 1.3 + 1, y: v.y)
            default: break
            }
        }
        return new.flatMap { $0 as? T }
    }
}
