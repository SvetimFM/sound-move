import Foundation
import PDFKit

/// Display untrusted paperwork as a reference. A link is never a command to
/// a different app. Resolve the page explicitly and navigate to it directly,
/// without passing any original actions or chained actions to a dispatcher.
public enum DocumentNavigation {
    public static func destination(for action: PDFAction, in document: PDFDocument?) -> PDFDestination? {
        guard let document, let local = action as? PDFActionGoTo else { return nil }
        let target = local.destination
        guard let page = target.page, page.document === document,
            document.index(for: page) < document.pageCount
        else { return nil }
        return target
    }
}
