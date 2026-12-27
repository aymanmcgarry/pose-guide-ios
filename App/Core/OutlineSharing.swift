import CoreTransferable
import UniformTypeIdentifiers

extension OutlineFile: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .svg) { Data($0.svg.utf8) }
            .suggestedFileName { $0.pose.title + ".svg" }
    }
}
