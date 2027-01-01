import HomerContracts

extension VendorRegistrationSource {
    /// Whether a record came from FMCSA itself. A source this version of the app doesn't know never
    /// counts, and a new one doesn't compile until somebody decides here.
    var isFederal: Bool {
        switch self {
        case .fmcsaQcmobile, .fmcsaOpenData: true
        case .unrecognized: false
        }
    }
}
