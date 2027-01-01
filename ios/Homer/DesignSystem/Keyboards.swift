import SwiftUI

extension View {
    /// The keyboard a field opens. Every field chooses it here, never with `keyboardType`.
    ///
    /// On iPad the three pads aren't pads but the whole keyboard showing its digits, and once something is typed
    /// it closes at the next touch. A page's window then slides down from under the finger and the button that was
    /// touched isn't pressed (seen on iOS 26.5 and 27). The numbers and punctuation keyboard shows the same keys
    /// and stays.
    func keyboard(_ kind: UIKeyboardType) -> some View {
        let pads: [UIKeyboardType] = [.numberPad, .decimalPad, .phonePad]
        let closes = UIDevice.current.userInterfaceIdiom == .pad && pads.contains(kind)
        return keyboardType(closes ? .numbersAndPunctuation : kind)
    }
}
