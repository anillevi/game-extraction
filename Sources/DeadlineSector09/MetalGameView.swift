import AppKit
import DeadlineCore
import MetalKit
import SwiftUI

final class InteractiveMetalView: MTKView {
    var inputManager: NativeInputManager?
    var onEscapePressed: (() -> Void)?
    var onTabPressed: (() -> Void)?
    var onSpaceLootPressed: (() -> Void)?
    var isGameplayInteractive: Bool = false

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateTrackingAreas()
        window?.acceptsMouseMovedEvents = true
        window?.makeFirstResponder(self)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    private func pushMouseLocation(_ event: NSEvent) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let nx = Float((pt.x / bounds.width) * 2.0 - 1.0)
        let ny = Float((pt.y / bounds.height) * 2.0 - 1.0)
        inputManager?.setMouseNDC(SIMD2(nx, ny))
    }

    override func mouseMoved(with event: NSEvent) {
        pushMouseLocation(event)
    }

    override func mouseDragged(with event: NSEvent) {
        pushMouseLocation(event)
    }

    override func rightMouseDragged(with event: NSEvent) {
        pushMouseLocation(event)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        pushMouseLocation(event)
        if isGameplayInteractive {
            inputManager?.mouseDown(rightButton: false)
        }
    }

    override func mouseUp(with event: NSEvent) {
        inputManager?.mouseUp(rightButton: false)
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        pushMouseLocation(event)
        if isGameplayInteractive {
            inputManager?.mouseDown(rightButton: true)
        }
    }

    override func rightMouseUp(with event: NSEvent) {
        inputManager?.mouseUp(rightButton: true)
    }

    override func scrollWheel(with event: NSEvent) {
        if isGameplayInteractive {
            inputManager?.addScrollZoom(Float(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 0.12 : 1.0))
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onEscapePressed?()
            return
        }
        if event.keyCode == 48 || event.keyCode == 34 { // Tab or I
            onTabPressed?()
            return
        }
        if event.keyCode == 49 { // Space
            onSpaceLootPressed?()
            return
        }
        if isGameplayInteractive {
            inputManager?.keyDown(event.keyCode)
        }
    }

    override func keyUp(with event: NSEvent) {
        inputManager?.keyUp(event.keyCode)
    }

    override func flagsChanged(with event: NSEvent) {
        inputManager?.setShiftHeld(event.modifierFlags.contains(.shift))
    }
}

struct MetalGameView: NSViewRepresentable {
    let controller: AppController

    func makeNSView(context: Context) -> InteractiveMetalView {
        let view = InteractiveMetalView(frame: .zero, device: controller.renderer.device)
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 1.0)
        view.preferredFramesPerSecond = 120
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.delegate = controller.renderer
        view.inputManager = controller.input
        view.onEscapePressed = { [weak controller] in
            Task { @MainActor in controller?.togglePauseModal() }
        }
        view.onTabPressed = { [weak controller] in
            Task { @MainActor in controller?.toggleBackpackModal() }
        }
        view.onSpaceLootPressed = { [weak controller] in
            Task { @MainActor in
                guard let c = controller else { return }
                if c.activeTransition != nil {
                    c.dismissTransitionNow()
                } else if case .loot(let id) = c.activeModal {
                    c.lootAll(containerId: id)
                }
            }
        }
        return view
    }

    func updateNSView(_ nsView: InteractiveMetalView, context: Context) {
        let interactive = controller.inRaid && controller.activeModal == .none
        nsView.isGameplayInteractive = interactive
        if interactive, nsView.window?.firstResponder !== nsView {
            nsView.window?.makeFirstResponder(nsView)
        }
    }
}
