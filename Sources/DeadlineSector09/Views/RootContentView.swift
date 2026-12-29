import DeadlineCore
import SwiftUI

struct RootContentView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        ZStack {
            // Live 120Hz Hardware-Accelerated Metal 3 Viewport
            MetalGameView(controller: controller)
                .ignoresSafeArea()

            if !controller.inRaid {
                HideoutHubView(controller: controller)
                    .transition(.opacity)
            } else {
                RaidHUDView(controller: controller)
                    .allowsHitTesting(controller.activeModal == .none && controller.activeTransition == nil)
            }

            if controller.activeModal != .none {
                RaidModalsView(controller: controller)
                    .transition(.opacity)
            }

            // Nano Banana 3 Stylistic Graphic-Novel Transitional Plate Overlay
            if let plate = controller.activeTransition {
                TransitionPlateView(kind: plate, startedAt: controller.transitionStartedAt) {
                    controller.dismissTransitionNow()
                }
                .zIndex(50)
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1100, minHeight: 700)
    }
}
