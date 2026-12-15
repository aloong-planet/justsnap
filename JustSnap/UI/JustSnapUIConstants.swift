import CoreGraphics

public enum JustSnapUIConstants {
    public static let toolbarSelectionGap: CGFloat = 4
    public static let toolbarResultBoxGap: CGFloat = 8
    public static let compactCornerRadius: CGFloat = 6
    public static let cardCornerRadius: CGFloat = 12
    public static let attachedSheetCornerRadius: CGFloat = 8
    public static let providerMarkSize: CGFloat = 24
}

/// The capture toolbar's layout, which the native tests count positions from.
public enum CaptureToolbarMetrics {
    public static let padding: CGFloat = 4
    public static let cornerRadius: CGFloat = 11
    public static let controlHeight: CGFloat = 28
    public static let controlCornerRadius: CGFloat = 7
    /// Between two controls of a group, and between a control and a separator's own box.
    public static let controlGap: CGFloat = 2
    /// Between Extract and the Translate control, whose surfaces would read as one closer together.
    public static let operationGap: CGFloat = 4
    /// A separator's own box: the line and the space that keeps the controls beside it 5 points away.
    public static let separatorWidth: CGFloat = 7
    public static let separatorHeight: CGFloat = 16
    /// The colour button and the stroke width button: the value in use and a chevron.
    public static let menuButtonWidth: CGFloat = 44
    /// Between the toolbar and a menu opened from it.
    public static let menuGap: CGFloat = 4
}

/// The target language list's layout, which the native tests count rows from.
public enum TargetLanguageListMetrics {
    public static let width: CGFloat = 200
    public static let padding: CGFloat = 8
    public static let rowHeight: CGFloat = 28
}

public enum OnboardingMetrics {
    public static let width: CGFloat = 900
    public static let minimumHeight: CGFloat = 604
    public static let rowCornerRadius: CGFloat = 9
    public static let rowMinimumHeight: CGFloat = 94
}

public enum PermissionRecoveryMetrics {
    public static let width: CGFloat = 520
    public static let cornerRadius: CGFloat = 8
}

public enum CaptureResultBoxMetrics {
    public static let width: CGFloat = 380
    public static let maximumHeight: CGFloat = 640
    public static let edgeInset: CGFloat = 12
    public static let headerHeight: CGFloat = 37
    public static let controlHeight: CGFloat = 25
    public static let controlGap: CGFloat = 3
    public static let cornerRadius: CGFloat = 10
    public static let bodyHorizontalInset: CGFloat = 16
    public static let bodyVerticalInset: CGFloat = 14
}

public enum ManagementCenterMetrics {
    public static let defaultSize = CGSize(width: 1_200, height: 780)
    public static let sidebarWidth: CGFloat = 180
    public static let titlebarHeight: CGFloat = 46
    public static let providerContentWidth: CGFloat = 850
    public static let providerHeaderHeight: CGFloat = 54
    public static let providerMarkSize: CGFloat = 29
    public static let providerCredentialFieldHeight: CGFloat = 32
}
