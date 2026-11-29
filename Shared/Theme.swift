import SwiftUI
import UIKit

extension Color {
    /// The warm yellow Apple Notes uses for its tint.
    static let notesAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.00, green: 0.84, blue: 0.04, alpha: 1)
            : UIColor(red: 0.89, green: 0.66, blue: 0.00, alpha: 1)
    })

    /// Graphite colour for the pencil lines.
    static let pencil = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.78, alpha: 1)
            : UIColor(red: 0.27, green: 0.27, blue: 0.30, alpha: 1)
    })
}

extension NoteColor {
    /// Paper colour of the sticky note. Notes stay pastel in dark mode, like real paper.
    var fill: Color {
        switch self {
        case .yellow: return Color(red: 1.00, green: 0.92, blue: 0.55)
        case .orange: return Color(red: 1.00, green: 0.80, blue: 0.58)
        case .pink: return Color(red: 1.00, green: 0.77, blue: 0.85)
        case .purple: return Color(red: 0.86, green: 0.81, blue: 1.00)
        case .blue: return Color(red: 0.75, green: 0.88, blue: 1.00)
        case .green: return Color(red: 0.79, green: 0.93, blue: 0.73)
        }
    }
}
