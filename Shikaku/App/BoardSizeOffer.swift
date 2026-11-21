import SwiftUI
#if os(iOS)
import UIKit
#endif

extension BoardSize {
    /// Which sizes the size picker and Stats show. 15×15 needs a big window
    /// (an iPad, an iPhone Duo open): on a
    /// 375pt phone its cells would be 25pt, below the ~27pt that `docs/RULES.md`
    /// set as the phone ceiling at 12×12.
    ///
    /// By device, not by size class: the size picker is a sheet, and a sheet's
    /// size class on iPad is not the window's.
    static func offered(onPad: Bool) -> [BoardSize] {
        onPad ? allCases : allCases.filter { $0 != .fifteen }
    }

    /// A Mac window, a television and a Vision Pro window are all big
    /// enough for 15×15, so they count as a pad here. So does an iPhone
    /// whose window is (an iPhone Duo open: 669pt across, 44pt cells).
    static var offeredOnThisDevice: [BoardSize] {
        #if os(iOS)
        offered(onPad: UIDevice.current.userInterfaceIdiom == .pad || windowHasRoomForFifteen)
        #else
        offered(onPad: true)
        #endif
    }

    #if os(iOS)
    /// A foreground window at least 600pt on its short side. A 15×15 begun
    /// there and continued on a closed iPhone Duo still plays, at about 25pt
    /// cells on the outer display (the ceiling above is for choosing a size).
    private static var windowHasRoomForFifteen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .contains { scene in
                let size = scene.coordinateSpace.bounds.size
                return min(size.width, size.height) >= 600
            }
    }
    #endif
}
