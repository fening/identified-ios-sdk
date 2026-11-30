import Foundation

// CocoaPods does not generate SwiftPM's Bundle.module accessor. This file is
// compiled only by the local podspec; SwiftPM keeps its generated accessor.
private final class IdentifiedResourcesMarker {}

extension Bundle {
    static var module: Bundle {
        let framework = Bundle(for: IdentifiedResourcesMarker.self)
        if let url = framework.url(forResource: "IdentifiedResources", withExtension: "bundle"),
           let resources = Bundle(url: url) {
            return resources
        }
        return framework
    }
}
