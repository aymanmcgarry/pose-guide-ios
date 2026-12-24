/// Short tips for the person in the photo. Each pose names the ones that fit it.
enum Tip: String, Codable, CaseIterable {
    case weight, shoulders, gap, soft, chin, past, lens, ankle, slow, again, tall, knee, edge, back, lean, over, light, breathe, laugh, close, each, together, step, down, hold

    var text: String {
        switch self {
        case .weight: "Put your weight on one leg."
        case .shoulders: "Drop your shoulders."
        case .gap: "Leave a gap between arm and body."
        case .soft: "Keep your fingers loose."
        case .chin: "Lift your chin a little."
        case .past: "Look past the camera."
        case .lens: "Look into the camera."
        case .ankle: "Cross one ankle in front of the other."
        case .slow: "Move slowly and keep moving."
        case .again: "Do it three or four times."
        case .tall: "Stretch as tall as you can."
        case .knee: "Bend the front knee a little."
        case .edge: "Sit near the front of the seat."
        case .back: "Keep your back straight."
        case .lean: "Lean forward a little."
        case .over: "Turn your head over your shoulder."
        case .light: "Touch lightly, without pressing."
        case .breathe: "Breathe out just before the photo."
        case .laugh: "Say something silly and laugh."
        case .close: "Stand closer than feels normal."
        case .each: "Look at each other."
        case .together: "Count to three and go together."
        case .step: "Take a long, slow step."
        case .down: "Look down and smile."
        case .hold: "Hold still for a moment."
        }
    }
}

extension PoseGroup {
    /// One tip for whoever holds the phone.
    var photographer: String {
        switch self {
        case .standing: "Hold the phone at waist height and keep the feet in the picture."
        case .sitting: "Crouch down until the phone is level with their chest."
        case .moving: "Keep the phone still and take several photos."
        case .two: "Step back until both of them fit, feet included."
        }
    }
}
