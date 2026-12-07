import SwiftUI

// Shared adaptive palette for the redesign.
enum AppTheme {
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 168/255, green: 230/255, blue: 181/255, alpha: 1) : UIColor(red: 36/255, green: 79/255, blue: 53/255, alpha: 1)
    })
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 16/255, green: 21/255, blue: 18/255, alpha: 1) : UIColor(red: 245/255, green: 247/255, blue: 244/255, alpha: 1)
    })
    static let surface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 28/255, green: 38/255, blue: 32/255, alpha: 1) : .white
    })
    static let buttonText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 21/255, green: 60/255, blue: 36/255, alpha: 1) : .white
    })
    static let orbGlow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.40, green: 0.95, blue: 0.64, alpha: 1) : UIColor(red: 0.24, green: 0.69, blue: 0.43, alpha: 1)
    })
    static var orbGradient: AngularGradient {
        AngularGradient(colors: [orbGlow, accent, orbGlow, accent], center: .center)
    }

    // Semantic system colors retain the existing appearance.
    static let success = Color.green
    static let destructive = Color.red
    static let warning = Color.orange
    static let favorite = Color.pink
    static let ai = Color.purple
    static let information = Color.blue
    static let badgeText = Color.white
    static let buttonRadius: CGFloat = 16
    static let thumbnailRadius: CGFloat = 6
    static let detailRadius: CGFloat = 12
    static let completionDuration: Duration = .milliseconds(650)
    static let cardRadius: CGFloat = 20
    static let padding: CGFloat = 20
}
