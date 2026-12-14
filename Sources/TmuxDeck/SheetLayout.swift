import SwiftUI

/// Shared title, content spacing and trailing actions for the app's sheets.
struct SheetLayout<Content: View, Actions: View>: View {
    enum Width {
        case small, wide

        var points: CGFloat {
            switch self {
            case .small: 380
            case .wide: 620
            }
        }
    }

    let title: String
    let secondary: String
    let width: Width
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.bold())
                Text(secondary).font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            content()
            HStack {
                Spacer()
                actions()
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 20)
        .frame(width: width.points)
    }
}
