import Foundation
import GameController
import simd

public struct InputState: Sendable {
    public var moveX: Float = 0
    public var moveZ: Float = 0
    public var sprint: Bool = false
    public var fireHeld: Bool = false
    public var fireJustPressed: Bool = false
    public var katanaJustPressed: Bool = false
    public var reloadJustPressed: Bool = false
    public var swapJustPressed: Bool = false
    public var flashlightJustPressed: Bool = false
    public var grenadeJustPressed: Bool = false
    public var bandageJustPressed: Bool = false
    public var ifakJustPressed: Bool = false
    public var stimJustPressed: Bool = false
    public var interactJustPressed: Bool = false
    public var overdriveJustPressed: Bool = false
    public var mouseNDC: SIMD2<Float> = SIMD2(0, 0)
    public var usingGamepadAim: Bool = false
    public var gamepadAimDir: SIMD2<Float> = SIMD2(0, -1)
    public var zoomDelta: Float = 0

    public init() {}
}

/// Unifies macOS Keyboard/Mouse events with native Apple GameController (DualSense / Xbox controllers).
public final class NativeInputManager: @unchecked Sendable {
    private let lock = NSLock()
    private var pressedKeys = Set<UInt16>()
    private var state = InputState()
    private var prevGamepadShoot = false
    private var prevGamepadKatana = false

    public init() {
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    public func keyDown(_ keyCode: UInt16) {
        lock.lock()
        let firstPress = !pressedKeys.contains(keyCode)
        pressedKeys.insert(keyCode)
        if firstPress {
            switch keyCode {
            case 15: state.reloadJustPressed = true       // R
            case 12: state.swapJustPressed = true         // Q
            case 3:  state.flashlightJustPressed = true   // F
            case 5:  state.grenadeJustPressed = true      // G
            case 9:  state.katanaJustPressed = true       // V
            case 14: state.interactJustPressed = true     // E
            case 11: state.overdriveJustPressed = true    // B
            case 21: state.bandageJustPressed = true      // 4
            case 23: state.ifakJustPressed = true         // 5
            case 22: state.stimJustPressed = true         // 6
            default: break
            }
        }
        lock.unlock()
    }

    public func keyUp(_ keyCode: UInt16) {
        lock.lock()
        pressedKeys.remove(keyCode)
        lock.unlock()
    }

    public func setShiftHeld(_ held: Bool) {
        lock.lock()
        state.sprint = held
        lock.unlock()
    }

    public func setMouseNDC(_ ndc: SIMD2<Float>) {
        lock.lock()
        state.mouseNDC = ndc
        state.usingGamepadAim = false
        lock.unlock()
    }

    public func mouseDown(rightButton: Bool) {
        lock.lock()
        if rightButton {
            state.katanaJustPressed = true
        } else {
            state.fireHeld = true
            state.fireJustPressed = true
        }
        lock.unlock()
    }

    public func mouseUp(rightButton: Bool) {
        lock.lock()
        if !rightButton { state.fireHeld = false }
        lock.unlock()
    }

    public func addScrollZoom(_ deltaY: Float) {
        lock.lock()
        state.zoomDelta += deltaY
        lock.unlock()
    }

    public func clearAll() {
        lock.lock()
        pressedKeys.removeAll()
        state.fireHeld = false
        state.sprint = false
        lock.unlock()
    }

    public func pollFrameInput() -> InputState {
        lock.lock()
        var out = state

        // Keyboard WASD + Arrow keys
        var mx: Float = 0
        var mz: Float = 0
        if pressedKeys.contains(13) || pressedKeys.contains(126) { mz -= 1 } // W / Up
        if pressedKeys.contains(1)  || pressedKeys.contains(125) { mz += 1 } // S / Down
        if pressedKeys.contains(0)  || pressedKeys.contains(123) { mx -= 1 } // A / Left
        if pressedKeys.contains(2)  || pressedKeys.contains(124) { mx += 1 } // D / Right

        // Native Apple GameController twin-stick polling!
        if let pad = GCController.controllers().first?.extendedGamepad {
            let lx = pad.leftThumbstick.xAxis.value
            let ly = pad.leftThumbstick.yAxis.value
            if hypotf(lx, ly) > 0.18 {
                mx = lx
                mz = -ly
            }
            let rx = pad.rightThumbstick.xAxis.value
            let ry = pad.rightThumbstick.yAxis.value
            if hypotf(rx, ry) > 0.22 {
                out.usingGamepadAim = true
                out.gamepadAimDir = normalize(SIMD2<Float>(rx, -ry))
            }
            if pad.leftThumbstickButton?.isPressed == true { out.sprint = true }
            let rt = pad.rightTrigger.value > 0.35
            if rt {
                out.fireHeld = true
                if !prevGamepadShoot { out.fireJustPressed = true }
            }
            prevGamepadShoot = rt

            let lt = pad.leftTrigger.value > 0.45
            if lt && !prevGamepadKatana { out.katanaJustPressed = true }
            prevGamepadKatana = lt

            if pad.buttonX.isPressed { out.reloadJustPressed = true }
            if pad.buttonA.isPressed { out.interactJustPressed = true }
            if pad.buttonY.isPressed { out.swapJustPressed = true }
            if pad.rightShoulder.isPressed { out.grenadeJustPressed = true }
            if pad.leftShoulder.isPressed { out.overdriveJustPressed = true }
        }

        out.moveX = mx
        out.moveZ = mz

        // Reset one-shot edge triggers
        state.fireJustPressed = false
        state.katanaJustPressed = false
        state.reloadJustPressed = false
        state.swapJustPressed = false
        state.flashlightJustPressed = false
        state.grenadeJustPressed = false
        state.bandageJustPressed = false
        state.ifakJustPressed = false
        state.stimJustPressed = false
        state.interactJustPressed = false
        state.overdriveJustPressed = false
        state.zoomDelta = 0

        lock.unlock()
        return out
    }
}
