/// The same PDF size ceiling applies to a generated scan and a shared file.
public enum DocumentSizeLimit {
    public static let maximumPDFBytes = 50 * 1024 * 1024

    public static func exceedsPDF(_ byteCount: Int) -> Bool {
        byteCount > maximumPDFBytes
    }
}
