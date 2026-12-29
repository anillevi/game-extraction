import AVFoundation
import Foundation

/// Low-latency native macOS CoreAudio procedural sound synthesizer.
/// Generates multi-layered weapon reports, wet arterial splatters, katana ring, explosions,
/// footsteps, UI foley, and continuous rain + brooding noir drone with zero external audio files.
public final class SpatialAudioEngine: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private let lock = NSLock()

    private struct Voice {
        var samples: [Float]
        var cursor: Int = 0
        var gain: Float
    }

    private var activeVoices: [Voice] = []
    private var prebaked: [String: [Float]] = [:]
    private var isRunning = false
    private var ambienceActive = false
    private var masterVolume: Float = 0.78
    private var muted = false

    // Continuous ambience oscillator/filter state
    private var rainNoiseState: UInt64 = 0x1234_5678_9ABC_DEF0
    private var rainLP: Float = 0
    private var rainHP: Float = 0
    private var dronePhase: Float = 0

    public init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        prebakeAllSounds()
        configureEngine()
    }

    public func setVolume(_ volume: Float, muted: Bool) {
        lock.lock()
        self.masterVolume = max(0, min(1, volume))
        self.muted = muted
        lock.unlock()
    }

    public func startAmbience() {
        ensureStarted()
        lock.lock()
        ambienceActive = true
        lock.unlock()
    }

    public func stopAmbience() {
        lock.lock()
        ambienceActive = false
        lock.unlock()
    }

    public func shutdown() {
        stopAmbience()
        if engine.isRunning {
            engine.stop()
        }
        isRunning = false
    }

    private func ensureStarted() {
        guard !isRunning else { return }
        do {
            try engine.start()
            isRunning = true
        } catch {
            // Headless / CI macOS hosts without an audio output device degrade cleanly
            isRunning = false
        }
    }

    private func configureEngine() {
        let srcNode = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            guard abl.count >= 2,
                  let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }

            self.lock.lock()
            let vol = self.muted ? 0.0 : self.masterVolume
            let ambOn = self.ambienceActive

            for i in 0..<frames {
                var mix: Float = 0.0

                // Continuous rain + brooding urban sub-drone when in raid
                if ambOn {
                    self.rainNoiseState = self.rainNoiseState &* 6364136223846793005 &+ 1442695040888963407
                    let raw = Float(Int32(truncatingIfNeeded: self.rainNoiseState >> 32)) / Float(Int32.max)
                    // Band-shaped rain hiss
                    self.rainLP += 0.24 * (raw - self.rainLP)
                    self.rainHP += 0.06 * (self.rainLP - self.rainHP)
                    let rainSample = (self.rainLP - self.rainHP) * 0.16

                    self.dronePhase += 44.0 / 44_100.0
                    if self.dronePhase >= 1.0 { self.dronePhase -= 1.0 }
                    let drone = sinf(self.dronePhase * .pi * 2) * 0.032 + sinf(self.dronePhase * .pi * 4) * 0.012
                    mix += rainSample + drone
                }

                // Active one-shot voices
                var vIdx = self.activeVoices.count - 1
                while vIdx >= 0 {
                    let c = self.activeVoices[vIdx].cursor
                    if c < self.activeVoices[vIdx].samples.count {
                        mix += self.activeVoices[vIdx].samples[c] * self.activeVoices[vIdx].gain
                        self.activeVoices[vIdx].cursor = c + 1
                    } else {
                        self.activeVoices.remove(at: vIdx)
                    }
                    vIdx -= 1
                }

                // Soft clip limiter
                let out = tanhf(mix * vol) * 0.85
                left[i] = out
                right[i] = out
            }
            self.lock.unlock()
            return noErr
        }

        engine.attach(srcNode)
        engine.connect(srcNode, to: engine.mainMixerNode, format: format)
        engine.prepare()
    }

    private func trigger(_ key: String, gain: Float = 1.0) {
        ensureStarted()
        guard let buf = prebaked[key] else { return }
        lock.lock()
        if activeVoices.count < 28 {
            activeVoices.append(Voice(samples: buf, cursor: 0, gain: gain))
        }
        lock.unlock()
    }

    public func playGunshot(_ weaponId: WeaponId, attenuation: Float = 1.0) {
        trigger("gun_\(weaponId.rawValue)", gain: max(0.08, min(1.0, attenuation)))
    }

    public func playFleshImpact(brutal: Bool) {
        trigger(brutal ? "flesh_brutal" : "flesh_hit", gain: brutal ? 0.95 : 0.65)
    }

    public func playKatanaSlash() {
        trigger("katana", gain: 0.92)
    }

    public func playExplosion() {
        trigger("explosion", gain: 1.0)
    }

    public func playFootstep(indoors: Bool, sprinting: Bool) {
        trigger(indoors ? "step_in" : "step_wet", gain: sprinting ? 0.42 : 0.24)
    }

    public func playReload(done: Bool) {
        trigger(done ? "reload_done" : "reload_start", gain: 0.55)
    }

    public func playUiClick() {
        trigger("ui_click", gain: 0.42)
    }

    public func playLootPickup() {
        trigger("loot", gain: 0.55)
    }

    public func playHealComplete() {
        trigger("heal", gain: 0.6)
    }

    public func playExtractPing() {
        trigger("extract_ping", gain: 0.55)
    }

    public func playOverdriveTrigger() {
        trigger("overdrive", gain: 0.85)
    }

    private func prebakeAllSounds() {
        let sr: Float = 44_100
        var seed: UInt64 = 0xCAFE_BABE_1234_5678
        func rand() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(Int32(truncatingIfNeeded: seed >> 32)) / Float(Int32.max)
        }

        // Weapons
        let gunSpecs: [(WeaponId, Float, Float, Float)] = [
            (.m4a1, 0.20, 128, 0.55),
            (.mp7, 0.14, 175, 0.42),
            (.spas12, 0.46, 66, 0.95),
            (.mk18, 0.34, 86, 0.78),
            (.deagle, 0.28, 108, 0.72),
        ]
        for (id, dur, basePitch, punch) in gunSpecs {
            let n = Int(dur * sr)
            var out = [Float](repeating: 0, count: n)
            var lp: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr
                let env = expf(-t / (dur * 0.28))
                let crack = rand() * expf(-t * 28.0)
                lp += (id == .spas12 ? 0.18 : 0.35) * (crack - lp)
                let thump = sinf(2 * .pi * (basePitch * expf(-t * 14.0) + 28) * t) * expf(-t * 18.0)
                out[i] = (lp * 1.1 + thump * 0.85) * punch * env
            }
            prebaked["gun_\(id.rawValue)"] = out
        }

        // Flesh impacts (standard + Crazy 88 wet arterial hiss)
        for (key, dur, brutal) in [("flesh_hit", Float(0.14), false), ("flesh_brutal", Float(0.30), true)] {
            let n = Int(dur * sr)
            var out = [Float](repeating: 0, count: n)
            var lp: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr
                let r = rand()
                lp += 0.22 * (r - lp)
                let splat = lp * expf(-t * 18.0) * (brutal ? 1.15 : 0.7)
                let hiss = brutal ? (r - lp) * expf(-max(0, t - 0.02) * 11.0) * 0.45 : 0
                out[i] = splat + hiss
            }
            prebaked[key] = out
        }

        // Katana slash (steel ring + air whoosh)
        do {
            let n = Int(0.28 * sr)
            var out = [Float](repeating: 0, count: n)
            var lp: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr
                let whooshEnv = sinf(min(1, t / 0.18) * .pi)
                lp += 0.28 * (rand() - lp)
                let ring = sinf(2 * .pi * (2850 - t * 2400) * t) * expf(-t * 14.0) * 0.28
                out[i] = lp * whooshEnv * 0.85 + ring
            }
            prebaked["katana"] = out
        }

        // Grenade Explosion
        do {
            let n = Int(0.95 * sr)
            var out = [Float](repeating: 0, count: n)
            var lp: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr
                lp += 0.08 * (rand() - lp)
                let sub = sinf(2 * .pi * (78 * expf(-t * 4.5) + 22) * t) * expf(-t * 3.8)
                out[i] = (lp * 1.4 * expf(-t * 3.2) + sub * 0.95)
            }
            prebaked["explosion"] = out
        }

        // Footsteps
        for (key, cut) in [("step_wet", Float(0.32)), ("step_in", Float(0.14))] {
            let n = Int(0.09 * sr)
            var out = [Float](repeating: 0, count: n)
            var lp: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr
                lp += cut * (rand() - lp)
                out[i] = lp * expf(-t * 32.0) * 0.7
            }
            prebaked[key] = out
        }

        // Reloads & UI tones
        func makeChime(_ freqs: [Float], stepDur: Float, tail: Float) -> [Float] {
            let total = Int((Float(freqs.count) * stepDur + tail) * sr)
            var out = [Float](repeating: 0, count: total)
            for (idx, f) in freqs.enumerated() {
                let start = Int(Float(idx) * stepDur * sr)
                let len = Int((stepDur + tail) * sr)
                for j in 0..<len where start + j < total {
                    let t = Float(j) / sr
                    out[start + j] += sinf(2 * .pi * f * t) * expf(-t * 14.0) * 0.35
                }
            }
            return out
        }

        prebaked["reload_start"] = makeChime([310, 210], stepDur: 0.04, tail: 0.06)
        prebaked["reload_done"] = makeChime([520, 840], stepDur: 0.04, tail: 0.07)
        prebaked["ui_click"] = makeChime([720], stepDur: 0.01, tail: 0.05)
        prebaked["loot"] = makeChime([540, 810], stepDur: 0.055, tail: 0.12)
        prebaked["heal"] = makeChime([440, 554, 659], stepDur: 0.06, tail: 0.18)
        prebaked["extract_ping"] = makeChime([880, 1174], stepDur: 0.075, tail: 0.20)
        prebaked["overdrive"] = makeChime([110, 220, 440, 660], stepDur: 0.045, tail: 0.42)
    }
}
