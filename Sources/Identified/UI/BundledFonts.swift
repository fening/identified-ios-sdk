import CoreText
import Foundation

/// Static registration is lazy and thread safe. Font resources belong to the
/// SDK bundle, so integrators do not need UIAppFonts entries in their app.
enum BundledFonts {
    static let names = [
        "IdentifiedFigtree-Light", "IdentifiedFigtree-Regular", "IdentifiedFigtree-Medium",
        "IdentifiedFigtree-SemiBold", "IdentifiedFigtree-Bold",
    ]

    static let register: Void = {
        for name in names {
            if let url = Bundle.module.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()
}
