import Foundation
import UIKit
import Display
import SGSimpleSettings

// MARK: zxcgram
extension ChatMessageTextFonts {
    /// Correction Tape, when it is switched on. nil without the font: only the app itself bundles it, not extensions.
    static func zxcCorrectionTape(baseFontSize: CGFloat) -> ChatMessageTextFonts? {
        guard SGSimpleSettings.shared.zxcCorrectionTapeFont, let regular = UIFont(name: "CorrectionTape", size: baseFontSize) else {
            return nil
        }
        // The font has one style: italic is slanted, and bold stays in the system font to be told apart.
        let slant = CGAffineTransform(a: 1.0, b: 0.0, c: 0.2, d: 1.0, tx: 0.0, ty: 0.0)
        return ChatMessageTextFonts(
            regular: regular,
            bold: Font.bold(baseFontSize),
            italic: UIFont(descriptor: regular.fontDescriptor.withMatrix(slant), size: baseFontSize),
            boldItalic: Font.semiboldItalic(baseFontSize)
        )
    }
}
