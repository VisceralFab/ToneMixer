import SwiftUI

struct GlassAction: ViewModifier {
    var prominent: Bool = false

    @ViewBuilder func body(content: Content) -> some View {
        if prominent { content.buttonStyle(.glassProminent) }
        else { content.buttonStyle(.glass) }
    }
}
