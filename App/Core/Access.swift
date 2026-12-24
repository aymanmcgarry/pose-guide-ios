/// The free and paid rules, in one place.
struct Access: Equatable {
    var paid: Bool
    var ownOutlinesMade: Int
    static let freeOwnOutlines = 1

    func canUse(_ pose: Pose) -> Bool { paid || pose.free || pose.isOwn }
    var canMakeOwnOutline: Bool { paid || ownOutlinesMade < Self.freeOwnOutlines }
}
