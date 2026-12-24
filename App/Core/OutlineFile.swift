import CoreTransferable
import UniformTypeIdentifiers

/// One of the user's own outlines as a normal picture file that other apps can open.
struct OutlineFile: Transferable, Identifiable {
    let pose: Pose
    var id: String { pose.id }

    var svg: String {
        let w = Int(pose.w.rounded(.up)), h = Int(pose.h.rounded(.up)), edge = 12
        return """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="\(-edge) \(-edge) \(w + edge * 2) \(h + edge * 2)" \
        width="\(w + edge * 2)" height="\(h + edge * 2)">\
        <path d="\(pose.outline)" fill="none" stroke="black" stroke-width="10" stroke-linejoin="round"/></svg>
        """
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .svg) { Data($0.svg.utf8) }
            .suggestedFileName { $0.pose.title + ".svg" }
    }
}
