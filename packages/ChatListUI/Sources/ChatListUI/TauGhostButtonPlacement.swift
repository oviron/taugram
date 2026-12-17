import CoreGraphics

struct TauGhostButtonPlacement: Equatable {
    static let side: CGFloat = 30
    static let defaultX: CGFloat = 14
    static let windowControlsGap: CGFloat = 8
    static let titleGap: CGFloat = 4

    let x: CGFloat
    let titleLeadingReserve: CGFloat

    init(windowButtonsInset: CGFloat, openAppsTitleReserve: CGFloat, isVisible: Bool) {
        let afterWindowControls = windowButtonsInset > 0 ? windowButtonsInset + TauGhostButtonPlacement.windowControlsGap : 0
        let leading = max(afterWindowControls, openAppsTitleReserve)
        x = max(TauGhostButtonPlacement.defaultX, leading)
        titleLeadingReserve = isVisible && leading > 0 ? x + TauGhostButtonPlacement.side + TauGhostButtonPlacement.titleGap : 0
    }

    func titleWidthLimit(titleRowTrailingX: CGFloat, storiesWidth: CGFloat) -> CGFloat? {
        guard titleLeadingReserve > 0 else {
            return nil
        }
        return max(0, titleRowTrailingX - titleLeadingReserve - storiesWidth)
    }
}
