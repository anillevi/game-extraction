import CoreGraphics
import Foundation
import Metal
import MetalKit
import simd

// ============================================================
// GPU UNIFORM STRUCTS (must match ShaderSource.swift exactly)
// ============================================================

struct PointLightGPU {
    var positionAndRadius: SIMD4<Float> = .zero
    var colorAndIntensity: SIMD4<Float> = .zero
}

struct SpotLightGPU {
    var positionAndRange: SIMD4<Float> = .zero
    var directionAndCos: SIMD4<Float> = .zero
    var colorAndIntensity: SIMD4<Float> = .zero
    var extra: SIMD4<Float> = .zero
}

struct FrameUniformsGPU {
    var viewProj: simd_float4x4 = matrix_identity_float4x4
    var moonViewProj: simd_float4x4 = matrix_identity_float4x4
    var flashlightViewProj: simd_float4x4 = matrix_identity_float4x4
    var cameraPosAndTime: SIMD4<Float> = .zero
    var fogColorAndDensity: SIMD4<Float> = SIMD4(0.025, 0.038, 0.062, 0.0145)
    var moonDirAndIntensity: SIMD4<Float> = SIMD4(-0.48, 0.78, 0.39, 1.15)
    var styleParams: SIMD4<Float> = SIMD4(0, 0, 0, 0.65)
    var pointLightCount: Int32 = 0
    var spotLightCount: Int32 = 0
    var pad0: Int32 = 0
    var pad1: Int32 = 0
    var pointLights: (
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU,
        PointLightGPU, PointLightGPU, PointLightGPU, PointLightGPU
    ) = (
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU(),
        PointLightGPU(), PointLightGPU(), PointLightGPU(), PointLightGPU()
    )
    var spotLights: (
        SpotLightGPU, SpotLightGPU, SpotLightGPU,
        SpotLightGPU, SpotLightGPU, SpotLightGPU
    ) = (
        SpotLightGPU(), SpotLightGPU(), SpotLightGPU(),
        SpotLightGPU(), SpotLightGPU(), SpotLightGPU()
    )
}

struct InstanceDrawUniformsGPU {
    var model: simd_float4x4
    var baseColor: SIMD4<Float>
    var emissive: SIMD4<Float>
    var materialParams: SIMD4<Float>
}

struct ShadowUniformsGPU {
    var lightViewProj: simd_float4x4
    var model: simd_float4x4
}

struct GPUParticleStruct {
    var posAndSize: SIMD4<Float> = .zero
    var velAndLife: SIMD4<Float> = .zero
    var colorAndMaxLife: SIMD4<Float> = .zero
    var meta: SIMD4<Float> = .zero
}

struct RainStreakStruct {
    var posAndSpeed: SIMD4<Float> = .zero
    var meta: SIMD4<Float> = .zero
}

struct ParticleSimParamsGPU {
    var dt: Float
    var time: Float
    var playerX: Float
    var playerZ: Float
    var count: UInt32
    var rainEnabled: Float
    var pad0: Float = 0
    var pad1: Float = 0
}

public final class MetalRenderer: NSObject, MTKViewDelegate, @unchecked Sendable {
    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue
    public let simulation: CombatSimulation
    public let input: NativeInputManager

    public var onFrameHudUpdate: (@Sendable (RaidHudSnapshot) -> Void)?

    private let textures: TextureLibrary
    private let boxMesh: GPUMesh
    private let planeMesh: GPUMesh
    private let cylinderMesh: GPUMesh
    private let sphereMesh: GPUMesh
    private let ringMesh: GPUMesh
    private let arcMesh: GPUMesh
    private let coneMesh: GPUMesh

    private let shadowPipeline: MTLRenderPipelineState
    private let pbrOpaquePipeline: MTLRenderPipelineState
    private let pbrAlphaPipeline: MTLRenderPipelineState
    private let pbrAdditivePipeline: MTLRenderPipelineState
    private let particlePipeline: MTLRenderPipelineState
    private let rainPipeline: MTLRenderPipelineState
    private let bloomExtractPipeline: MTLRenderPipelineState
    private let bloomBlurPipeline: MTLRenderPipelineState
    private let postCompositePipeline: MTLRenderPipelineState

    private let computeRainPipeline: MTLComputePipelineState
    private let computeParticlesPipeline: MTLComputePipelineState

    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let linearSampler: MTLSamplerState
    private let shadowSampler: MTLSamplerState

    // Shadow maps
    private let moonShadowMap: MTLTexture
    private let flashShadowMap: MTLTexture

    // Offscreen HDR + Bloom targets (resized dynamically)
    private var hdrColorTex: MTLTexture!
    private var hdrDepthTex: MTLTexture!
    private var bloomTexA: MTLTexture!
    private var bloomTexB: MTLTexture!
    private var renderWidth = 0
    private var renderHeight = 0

    // GPU Compute buffers
    private let maxRainStreaks = 6144
    private let maxGPUParticles = 4096
    private let rainBuffer: MTLBuffer
    private let particleBuffer: MTLBuffer
    private var particleWriteCursor = 0

    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var hudPushAccum: Float = 0
    private var fpsAccum: Float = 0
    private var fpsFrames = 0

    public init(simulation: CombatSimulation, input: NativeInputManager) throws {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue() else {
            throw NSError(domain: "MetalRenderer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Metal 3 GPU unavailable"])
        }
        self.device = dev
        self.commandQueue = queue
        self.simulation = simulation
        self.input = input

        self.textures = TextureLoader.buildLibrary(device: dev)
        self.boxMesh = ProceduralMeshBuilder.makeUnitBox(device: dev)
        self.planeMesh = ProceduralMeshBuilder.makeUnitPlaneXZ(device: dev)
        self.cylinderMesh = ProceduralMeshBuilder.makeCylinder(device: dev, segments: 14)
        self.sphereMesh = ProceduralMeshBuilder.makeSphere(device: dev, stacks: 8, slices: 12)
        self.ringMesh = ProceduralMeshBuilder.makeRingXZ(device: dev, innerRadius: 0.88, outerRadius: 1.0, segments: 36)
        self.arcMesh = ProceduralMeshBuilder.makeRingXZ(device: dev, innerRadius: 0.45, outerRadius: 1.0, segments: 24, arcSpan: .pi * 0.85)
        self.coneMesh = ProceduralMeshBuilder.makeForwardCone(device: dev, segments: 20)

        let library = try dev.makeLibrary(source: MetalShaderSource.source, options: nil)
        let vDesc = ProceduralMeshBuilder.makeVertexDescriptor()

        // 1. Shadow pipeline
        let sDesc = MTLRenderPipelineDescriptor()
        sDesc.vertexFunction = library.makeFunction(name: "shadow_vertex")
        sDesc.vertexDescriptor = vDesc
        sDesc.depthAttachmentPixelFormat = .depth32Float
        self.shadowPipeline = try dev.makeRenderPipelineState(descriptor: sDesc)

        // 2. PBR Opaque
        let pbrDesc = MTLRenderPipelineDescriptor()
        pbrDesc.vertexFunction = library.makeFunction(name: "pbr_vertex")
        pbrDesc.fragmentFunction = library.makeFunction(name: "pbr_fragment")
        pbrDesc.vertexDescriptor = vDesc
        pbrDesc.colorAttachments[0].pixelFormat = .rgba16Float
        pbrDesc.depthAttachmentPixelFormat = .depth32Float
        self.pbrOpaquePipeline = try dev.makeRenderPipelineState(descriptor: pbrDesc)

        // 3. PBR Alpha-blended (blood decals, road stripes, fading roofs)
        pbrDesc.colorAttachments[0].isBlendingEnabled = true
        pbrDesc.colorAttachments[0].rgbBlendOperation = .add
        pbrDesc.colorAttachments[0].alphaBlendOperation = .add
        pbrDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        pbrDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        pbrDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        pbrDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        self.pbrAlphaPipeline = try dev.makeRenderPipelineState(descriptor: pbrDesc)

        // 4. Additive volumetric cones, katana slash arcs, beacons
        pbrDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        pbrDesc.colorAttachments[0].destinationRGBBlendFactor = .one
        self.pbrAdditivePipeline = try dev.makeRenderPipelineState(descriptor: pbrDesc)

        // 5. GPU Particles
        let ptDesc = MTLRenderPipelineDescriptor()
        ptDesc.vertexFunction = library.makeFunction(name: "particle_vertex")
        ptDesc.fragmentFunction = library.makeFunction(name: "particle_fragment")
        ptDesc.colorAttachments[0].pixelFormat = .rgba16Float
        ptDesc.colorAttachments[0].isBlendingEnabled = true
        ptDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        ptDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        ptDesc.depthAttachmentPixelFormat = .depth32Float
        self.particlePipeline = try dev.makeRenderPipelineState(descriptor: ptDesc)

        // 6. GPU Rain streaks
        let rDesc = MTLRenderPipelineDescriptor()
        rDesc.vertexFunction = library.makeFunction(name: "rain_vertex")
        rDesc.fragmentFunction = library.makeFunction(name: "rain_fragment")
        rDesc.colorAttachments[0].pixelFormat = .rgba16Float
        rDesc.colorAttachments[0].isBlendingEnabled = true
        rDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        rDesc.colorAttachments[0].destinationRGBBlendFactor = .one
        rDesc.depthAttachmentPixelFormat = .depth32Float
        self.rainPipeline = try dev.makeRenderPipelineState(descriptor: rDesc)

        // 7. Bloom & Post Composite
        let bDesc = MTLRenderPipelineDescriptor()
        bDesc.vertexFunction = library.makeFunction(name: "fullscreen_vertex")
        bDesc.fragmentFunction = library.makeFunction(name: "bloom_extract_fragment")
        bDesc.colorAttachments[0].pixelFormat = .rgba16Float
        self.bloomExtractPipeline = try dev.makeRenderPipelineState(descriptor: bDesc)

        bDesc.fragmentFunction = library.makeFunction(name: "bloom_blur_fragment")
        self.bloomBlurPipeline = try dev.makeRenderPipelineState(descriptor: bDesc)

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.vertexFunction = library.makeFunction(name: "fullscreen_vertex")
        postDesc.fragmentFunction = library.makeFunction(name: "post_composite_fragment")
        postDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.postCompositePipeline = try dev.makeRenderPipelineState(descriptor: postDesc)

        // 8. Metal 3 GPU Compute Pipelines
        self.computeRainPipeline = try dev.makeComputePipelineState(function: library.makeFunction(name: "compute_rain")!)
        self.computeParticlesPipeline = try dev.makeComputePipelineState(function: library.makeFunction(name: "compute_particles")!)

        // Depth states
        let dsWrite = MTLDepthStencilDescriptor()
        dsWrite.depthCompareFunction = .less
        dsWrite.isDepthWriteEnabled = true
        self.depthStateWrite = dev.makeDepthStencilState(descriptor: dsWrite)!

        let dsRead = MTLDepthStencilDescriptor()
        dsRead.depthCompareFunction = .lessEqual
        dsRead.isDepthWriteEnabled = false
        self.depthStateReadOnly = dev.makeDepthStencilState(descriptor: dsRead)!

        let dsNone = MTLDepthStencilDescriptor()
        dsNone.depthCompareFunction = .always
        dsNone.isDepthWriteEnabled = false
        self.depthStateNone = dev.makeDepthStencilState(descriptor: dsNone)!

        // Samplers
        let ls = MTLSamplerDescriptor()
        ls.minFilter = .linear
        ls.magFilter = .linear
        ls.mipFilter = .linear
        ls.sAddressMode = .repeat
        ls.tAddressMode = .repeat
        ls.maxAnisotropy = 8
        self.linearSampler = dev.makeSamplerState(descriptor: ls)!

        let ss = MTLSamplerDescriptor()
        ss.minFilter = .linear
        ss.magFilter = .linear
        ss.sAddressMode = .clampToEdge
        ss.tAddressMode = .clampToEdge
        self.shadowSampler = dev.makeSamplerState(descriptor: ss)!

        // Shadow maps
        let moonDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2048, height: 2048, mipmapped: false)
        moonDesc.usage = [.renderTarget, .shaderRead]
        moonDesc.storageMode = .private
        self.moonShadowMap = dev.makeTexture(descriptor: moonDesc)!

        let flashDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1024, height: 1024, mipmapped: false)
        flashDesc.usage = [.renderTarget, .shaderRead]
        flashDesc.storageMode = .private
        self.flashShadowMap = dev.makeTexture(descriptor: flashDesc)!

        // Initialize GPU rain streaks
        var initialRain = [RainStreakStruct](repeating: RainStreakStruct(), count: maxRainStreaks)
        for i in 0..<maxRainStreaks {
            initialRain[i] = RainStreakStruct(
                posAndSpeed: SIMD4(Float.random(in: -28...28), Float.random(in: 0.2...24), Float.random(in: 28...80), Float.random(in: 26...38)),
                meta: SIMD4(Float.random(in: 0.65...1.35), Float.random(in: 0.18...0.42), 0, 0)
            )
        }
        self.rainBuffer = dev.makeBuffer(
            bytes: initialRain,
            length: MemoryLayout<RainStreakStruct>.stride * maxRainStreaks,
            options: .storageModeShared
        )!

        // Initialize GPU gore/spark/smoke particle pool
        let zeroParts = [GPUParticleStruct](repeating: GPUParticleStruct(), count: maxGPUParticles)
        self.particleBuffer = dev.makeBuffer(
            bytes: zeroParts,
            length: MemoryLayout<GPUParticleStruct>.stride * maxGPUParticles,
            options: .storageModeShared
        )!

        super.init()
        ensureOffscreenTargets(width: 1280, height: 720)
    }

    private func ensureOffscreenTargets(width: Int, height: Int) {
        let w = max(64, width)
        let h = max(64, height)
        guard w != renderWidth || h != renderHeight else { return }
        renderWidth = w
        renderHeight = h

        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .private
        hdrColorTex = device.makeTexture(descriptor: colorDesc)!

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: w, height: h, mipmapped: false)
        depthDesc.usage = [.renderTarget]
        depthDesc.storageMode = .private
        hdrDepthTex = device.makeTexture(descriptor: depthDesc)!

        let bw = max(32, w / 2)
        let bh = max(32, h / 2)
        let bDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: bw, height: bh, mipmapped: false)
        bDesc.usage = [.renderTarget, .shaderRead]
        bDesc.storageMode = .private
        bloomTexA = device.makeTexture(descriptor: bDesc)!
        bloomTexB = device.makeTexture(descriptor: bDesc)!
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        ensureOffscreenTargets(width: Int(size.width), height: Int(size.height))
    }

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(0.05, max(0.001, now - lastFrameTime)))
        lastFrameTime = now

        fpsAccum += dt
        fpsFrames += 1
        if fpsAccum >= 0.4 {
            simulation.currentFps = Int((Float(fpsFrames) / fpsAccum).rounded())
            fpsAccum = 0
            fpsFrames = 0
        }

        if simulation.active {
            let inp = input.pollFrameInput()
            simulation.step(rawDt: dt, input: inp)
            hudPushAccum += dt
            if hudPushAccum >= 0.045 {
                hudPushAccum = 0
                onFrameHudUpdate?(simulation.makeHudSnapshot())
            }
        }

        guard let drawable = view.currentDrawable else { return }
        ensureOffscreenTargets(width: Int(view.drawableSize.width), height: Int(view.drawableSize.height))
        renderFrame(dt: dt, targetTexture: drawable.texture, targetWidth: Int(view.drawableSize.width), targetHeight: Int(view.drawableSize.height), overdriveOverride: nil, presentDrawable: drawable)
    }

    /// Headless offscreen Metal 3 snapshot renderer — used by automated visual GPU tests to verify
    /// real Apple M4 rendering of Sector 09 (both Photoreal Night and Noir-Crimson Overdrive!).
    public func renderOffscreenSnapshot(width: Int = 1280, height: Int = 720, overdriveOverride: Float? = nil) -> CGImage? {
        ensureOffscreenTargets(width: width, height: height)
        let outDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        outDesc.usage = [.renderTarget, .shaderRead]
        outDesc.storageMode = .shared
        guard let outTex = device.makeTexture(descriptor: outDesc) else { return nil }

        renderFrame(dt: 1.0 / 60.0, targetTexture: outTex, targetWidth: width, targetHeight: height, overdriveOverride: overdriveOverride, presentDrawable: nil)

        var bgra = [UInt8](repeating: 0, count: width * height * 4)
        outTex.getBytes(&bgra, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)

        // Convert BGRA -> RGBA for CGImage
        for i in stride(from: 0, to: bgra.count, by: 4) {
            let b = bgra[i]
            bgra[i] = bgra[i + 2]
            bgra[i + 2] = b
        }

        let cfData = Data(bgra) as CFData
        guard let provider = CGDataProvider(data: cfData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private func flushPendingParticlesToGPU() {
        guard !simulation.pendingParticles.isEmpty else { return }
        let ptr = particleBuffer.contents().bindMemory(to: GPUParticleStruct.self, capacity: maxGPUParticles)
        for req in simulation.pendingParticles {
            ptr[particleWriteCursor] = GPUParticleStruct(
                posAndSize: SIMD4(req.position.x, req.position.y, req.position.z, req.size),
                velAndLife: SIMD4(req.velocity.x, req.velocity.y, req.velocity.z, 0),
                colorAndMaxLife: SIMD4(req.color.x, req.color.y, req.color.z, req.maxLife),
                meta: SIMD4(req.type, req.floorY, req.bounce, Float.random(in: 0...1))
            )
            particleWriteCursor = (particleWriteCursor + 1) % maxGPUParticles
        }
        simulation.pendingParticles.removeAll(keepingCapacity: true)
    }

    private func buildFrameUniforms(aspect: Float, overdriveOverride: Float?) -> FrameUniformsGPU {
        var u = FrameUniformsGPU()
        let view = SimdMath.lookAt(eye: simulation.cameraPos, target: simulation.cameraTarget, up: SIMD3(0, 1, 0))
        let proj = SimdMath.perspective(fovYRadians: 44 * .pi / 180, aspect: aspect, nearZ: 0.5, farZ: 160)
        u.viewProj = proj * view
        simulation.lastInvViewProj = simd_inverse(u.viewProj)

        // Moon orthographic shadow matrix centered on player
        let moonDir = normalize(SIMD3<Float>(-0.48, 0.78, 0.39))
        let moonEye = SIMD3(simulation.playerX, 0, simulation.playerZ) + moonDir * 55
        let moonView = SimdMath.lookAt(eye: moonEye, target: SIMD3(simulation.playerX, 0, simulation.playerZ), up: SIMD3(0, 1, 0))
        let moonProj = SimdMath.orthographic(left: -46, right: 46, bottom: -46, top: 46, nearZ: 4, farZ: 120)
        u.moonViewProj = moonProj * moonView

        // Player dynamic weapon-mounted flashlight perspective shadow matrix!
        let fwd = SIMD3<Float>(sinf(simulation.playerYaw), -0.08, cosf(simulation.playerYaw))
        let flashPos = SIMD3<Float>(simulation.playerX + fwd.x * 0.65, 1.35, simulation.playerZ + fwd.z * 0.65)
        let flashView = SimdMath.lookAt(eye: flashPos, target: flashPos + fwd * 18, up: SIMD3(0, 1, 0))
        let flashProj = SimdMath.perspective(fovYRadians: 62 * .pi / 180, aspect: 1.0, nearZ: 0.6, farZ: 40)
        u.flashlightViewProj = flashProj * flashView

        let t = simulation.raidElapsedSec
        u.cameraPosAndTime = SIMD4(simulation.cameraPos.x, simulation.cameraPos.y, simulation.cameraPos.z, t)
        u.fogColorAndDensity = SIMD4(0.022, 0.034, 0.056, 0.0138)
        u.moonDirAndIntensity = SIMD4(moonDir.x, moonDir.y, moonDir.z, 1.15)

        let ov = overdriveOverride ?? simulation.overdriveBlend
        let bleedPulse: Float = simulation.bleeding == .none ? 0 : (simulation.bleeding == .heavy ? 0.55 + 0.35 * sinf(t * 7) : 0.25 + 0.2 * sinf(t * 4))
        let bloomAmt: Float = simulation.store.profile.settings.bloomEnabled ? (0.62 + ov * 0.32) : 0.0
        u.styleParams = SIMD4(ov, simulation.damageFlash, bleedPulse, bloomAmt)

        // Populate closest 32 active dynamic point lights (muzzle flash + grenades + map lights)
        var ptList: [(dist: Float, gpu: PointLightGPU)] = []
        if simulation.muzzleLightIntensity > 0.1 {
            ptList.append((0, PointLightGPU(
                positionAndRadius: SIMD4(simulation.muzzleLightPos.x, simulation.muzzleLightPos.y, simulation.muzzleLightPos.z, 16),
                colorAndIntensity: SIMD4(1.0, 0.72, 0.30, simulation.muzzleLightIntensity)
            )))
        }
        for g in simulation.grenades {
            let pulse: Float = sinf(g.fuse * 28) > 0 ? 14 : 2
            ptList.append((1, PointLightGPU(
                positionAndRadius: SIMD4(g.x, g.y + 0.35, g.z, 7),
                colorAndIntensity: SIMD4(1.0, 0.14, 0.18, pulse)
            )))
        }
        for ml in simulation.map.lights {
            let d = hypotf(ml.position.x - simulation.playerX, ml.position.z - simulation.playerZ)
            var intensity = ml.baseIntensity
            if ml.strobeSpeed > 0 {
                intensity *= (sinf(t * ml.strobeSpeed + ml.strobePhase) > 0.2 ? 1.0 : 0.08)
            }
            ptList.append((d, PointLightGPU(
                positionAndRadius: SIMD4(ml.position.x, ml.position.y, ml.position.z, ml.radius),
                colorAndIntensity: SIMD4(ml.color.x, ml.color.y, ml.color.z, intensity)
            )))
        }
        ptList.sort { $0.dist < $1.dist }
        let pCount = min(32, ptList.count)
        u.pointLightCount = Int32(pCount)
        withUnsafeMutablePointer(to: &u.pointLights) { ptr in
            ptr.withMemoryRebound(to: PointLightGPU.self, capacity: 32) { arr in
                for i in 0..<pCount { arr[i] = ptList[i].gpu }
            }
        }

        // Populate Spot Flashlights (Slot 0 = Player shadow-casting flashlight; Slots 1..5 = Black-Ops/Boss sweeping lights!)
        var spots: [SpotLightGPU] = []
        if simulation.flashlightOn {
            spots.append(SpotLightGPU(
                positionAndRange: SIMD4(flashPos.x, flashPos.y, flashPos.z, 38),
                directionAndCos: SIMD4(fwd.x, fwd.y, fwd.z, cosf(28 * .pi / 180)),
                colorAndIntensity: SIMD4(0.95, 0.98, 1.0, 56.0),
                extra: SIMD4(cosf(16 * .pi / 180), 1.0, 0, 0)
            ))
        }
        for e in simulation.enemies where e.state != .dead && e.hasFlashlight && spots.count < 6 {
            let d = hypotf(e.x - simulation.playerX, e.z - simulation.playerZ)
            if d > 44 { continue }
            let ef = SIMD3<Float>(sinf(e.yaw), -0.09, cosf(e.yaw))
            spots.append(SpotLightGPU(
                positionAndRange: SIMD4(e.x + ef.x * 0.6, 1.3, e.z + ef.z * 0.6, 24),
                directionAndCos: SIMD4(ef.x, ef.y, ef.z, cosf(24 * .pi / 180)),
                colorAndIntensity: e.archetype == .boss ? SIMD4(1.0, 0.45, 0.25, 34) : SIMD4(1.0, 0.85, 0.65, 28),
                extra: SIMD4(cosf(13 * .pi / 180), 0.0, 0, 0)
            ))
        }
        u.spotLightCount = Int32(spots.count)
        withUnsafeMutablePointer(to: &u.spotLights) { ptr in
            ptr.withMemoryRebound(to: SpotLightGPU.self, capacity: 6) { arr in
                for i in 0..<spots.count { arr[i] = spots[i] }
            }
        }

        return u
    }

    private func renderFrame(
        dt: Float,
        targetTexture: MTLTexture,
        targetWidth: Int,
        targetHeight: Int,
        overdriveOverride: Float?,
        presentDrawable: CAMetalDrawable?
    ) {
        flushPendingParticlesToGPU()
        guard let cmd = commandQueue.makeCommandBuffer() else { return }

        var frameU = buildFrameUniforms(aspect: Float(targetWidth) / max(1, Float(targetHeight)), overdriveOverride: overdriveOverride)

        // ------------------------------------------------------------
        // 1. METAL 3 GPU COMPUTE PASS (Rain + Crazy 88 Gore Particles)
        // ------------------------------------------------------------
        if !simulation.paused, let cEnc = cmd.makeComputeCommandEncoder() {
            var rainP = ParticleSimParamsGPU(
                dt: dt, time: simulation.raidElapsedSec,
                playerX: simulation.playerX, playerZ: simulation.playerZ,
                count: UInt32(maxRainStreaks),
                rainEnabled: simulation.store.profile.settings.rainEnabled ? 1 : 0
            )
            cEnc.setComputePipelineState(computeRainPipeline)
            cEnc.setBuffer(rainBuffer, offset: 0, index: 0)
            cEnc.setBytes(&rainP, length: MemoryLayout<ParticleSimParamsGPU>.stride, index: 1)
            let tgW = min(256, computeRainPipeline.maxTotalThreadsPerThreadgroup)
            cEnc.dispatchThreads(MTLSize(width: maxRainStreaks, height: 1, depth: 1),
                                 threadsPerThreadgroup: MTLSize(width: tgW, height: 1, depth: 1))

            var partP = ParticleSimParamsGPU(
                dt: dt, time: simulation.raidElapsedSec,
                playerX: simulation.playerX, playerZ: simulation.playerZ,
                count: UInt32(maxGPUParticles), rainEnabled: 1
            )
            cEnc.setComputePipelineState(computeParticlesPipeline)
            cEnc.setBuffer(particleBuffer, offset: 0, index: 0)
            cEnc.setBytes(&partP, length: MemoryLayout<ParticleSimParamsGPU>.stride, index: 1)
            cEnc.dispatchThreads(MTLSize(width: maxGPUParticles, height: 1, depth: 1),
                                 threadsPerThreadgroup: MTLSize(width: tgW, height: 1, depth: 1))
            cEnc.endEncoding()
        }

        // ------------------------------------------------------------
        // 2. DUAL SHADOW PASSES (Moonlight + Player Weapon Flashlight)
        // ------------------------------------------------------------
        encodeShadowPass(cmd: cmd, shadowTex: moonShadowMap, lightViewProj: frameU.moonViewProj)
        if simulation.flashlightOn {
            encodeShadowPass(cmd: cmd, shadowTex: flashShadowMap, lightViewProj: frameU.flashlightViewProj)
        }

        // ------------------------------------------------------------
        // 3. MAIN HDR PBR + WET REFLECTIONS + VOLUMETRICS PASS
        // ------------------------------------------------------------
        let hdrPass = MTLRenderPassDescriptor()
        hdrPass.colorAttachments[0].texture = hdrColorTex
        hdrPass.colorAttachments[0].loadAction = .clear
        hdrPass.colorAttachments[0].clearColor = MTLClearColor(red: 0.018, green: 0.026, blue: 0.044, alpha: 1.0)
        hdrPass.colorAttachments[0].storeAction = .store
        hdrPass.depthAttachment.texture = hdrDepthTex
        hdrPass.depthAttachment.loadAction = .clear
        hdrPass.depthAttachment.clearDepth = 1.0
        hdrPass.depthAttachment.storeAction = .dontCare

        if let enc = cmd.makeRenderCommandEncoder(descriptor: hdrPass) {
            enc.setRenderPipelineState(pbrOpaquePipeline)
            enc.setDepthStencilState(depthStateWrite)
            enc.setCullMode(.none)
            enc.setVertexBytes(&frameU, length: MemoryLayout<FrameUniformsGPU>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<FrameUniformsGPU>.stride, index: 1)
            enc.setFragmentTexture(moonShadowMap, index: 3)
            enc.setFragmentTexture(flashShadowMap, index: 4)
            enc.setFragmentSamplerState(linearSampler, index: 0)
            enc.setFragmentSamplerState(shadowSampler, index: 1)

            // 3A. Wet Rain-Slicked Asphalt Boulevard Base
            bindMaterial(enc, pack: textures.asphalt)
            drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                model: SimdMath.trs(position: SIMD3(0, 0, 0), scale: SIMD3(148, 1, 148)),
                baseColor: SIMD4(0.68, 0.72, 0.78, 1),
                emissive: SIMD4(0, 0, 0, 18.0),
                materialParams: SIMD4(0.62, 0.14, 0.92, 1.0) // matType=1 => Wet Asphalt + Ripples!
            ))

            // 3B. Static City Geometry (Walls, Buildings, Cars, Barriers, Containers, Lamps, Neon)
            for box in simulation.map.staticBoxes {
                let matType: Float = box.material == .emissive ? 3.0 : 0.0
                bindSurfaceMaterial(enc, kind: box.material)
                drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: box.position, yaw: box.yaw, scale: box.size),
                    baseColor: SIMD4(box.color.x, box.color.y, box.color.z, 1.0),
                    emissive: SIMD4(box.emissive.x, box.emissive.y, box.emissive.z, box.uvScale),
                    materialParams: SIMD4(box.roughness, box.metallic, box.clearcoat, matType)
                ))
            }

            // 3C. Loot Containers
            bindFlatMaterial(enc)
            for c in simulation.map.lootContainers where c.kind != .corpse {
                let accent: SIMD3<Float> = switch c.kind {
                case .medbag: SIMD3(1.0, 0.18, 0.22)
                case .safe: SIMD3(1.0, 0.68, 0.12)
                case .weaponsCase: SIMD3(0.22, 0.64, 1.0)
                default: SIMD3(0.55, 0.62, 0.70)
                }
                let fy = simulation.map.floorHeight(x: c.x, z: c.z)
                drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(c.x, fy + 0.32, c.z), scale: SIMD3(1.15, 0.62, 0.80)),
                    baseColor: SIMD4(0.14, 0.17, 0.22, 1), emissive: SIMD4(0, 0, 0, 1),
                    materialParams: SIMD4(0.45, 0.65, 0.2, 0)
                ))
                if !c.items.isEmpty {
                    drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                        model: SimdMath.trs(position: SIMD3(c.x, fy + 0.56, c.z), scale: SIMD3(1.18, 0.10, 0.84)),
                        baseColor: SIMD4(accent.x, accent.y, accent.z, 1),
                        emissive: SIMD4(accent.x * 1.4, accent.y * 1.4, accent.z * 1.4, 1),
                        materialParams: SIMD4(0.4, 0.2, 0, 3)
                    ))
                }
            }

            // 3D. Player Operator & Enemy Tactical Units
            drawCharacter(
                enc, x: simulation.playerX, z: simulation.playerZ, yaw: simulation.playerYaw,
                walkPhase: simulation.walkPhase, dead: false, scale: 1.0,
                vest: SIMD3(0.16, 0.22, 0.28), limbs: SIMD3(0.11, 0.14, 0.18),
                visor: SIMD3(0.22, 0.86, 1.0), accent: SIMD3(1.0, 0.62, 0.10),
                weaponId: simulation.activeWeaponId, hpPct: nil
            )

            for e in simulation.enemies {
                let (vest, limbs, visor, accent): (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) = switch e.archetype {
                case .boss: (SIMD3(0.14, 0.11, 0.16), SIMD3(0.09, 0.08, 0.11), SIMD3(1.0, 0.08, 0.18), SIMD3(1.0, 0.58, 0.08))
                case .syndicate: (SIMD3(0.09, 0.09, 0.12), SIMD3(0.07, 0.07, 0.09), SIMD3(1.0, 0.16, 0.30), SIMD3(0.95, 0.08, 0.20))
                case .blackops: (SIMD3(0.14, 0.17, 0.21), SIMD3(0.10, 0.12, 0.15), SIMD3(1.0, 0.22, 0.18), SIMD3(0.95, 0.45, 0.12))
                case .scav: (SIMD3(0.28, 0.24, 0.20), SIMD3(0.18, 0.16, 0.14), SIMD3(1.0, 0.78, 0.22), SIMD3(0.55, 0.58, 0.64))
                }
                let flashBoost: SIMD3<Float> = e.hitFlashTimer > 0 ? SIMD3(0.8, 0.2, 0.2) : .zero
                let hpShow: Float? = (e.state != .dead && (e.hp < e.maxHp || e.archetype == .boss)) ? max(0.01, e.hp / e.maxHp) : nil
                drawCharacter(
                    enc, x: e.x, z: e.z, yaw: e.yaw, walkPhase: e.walkPhase,
                    dead: e.state == .dead, scale: e.scale,
                    vest: vest + flashBoost, limbs: limbs, visor: visor, accent: accent,
                    weaponId: e.weaponId, hpPct: hpShow
                )
            }

            // 3E. Glowing Bullets & Bouncing Grenades
            for b in simulation.bullets {
                let yaw = atan2f(b.vx, b.vz)
                drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(b.x, b.y, b.z), yaw: yaw, scale: SIMD3(0.06, 0.06, b.heavy ? 1.35 : 0.90)),
                    baseColor: SIMD4(b.color.x, b.color.y, b.color.z, 1),
                    emissive: SIMD4(b.color.x * 3.2, b.color.y * 3.2, b.color.z * 3.2, 1),
                    materialParams: SIMD4(0.2, 0, 0, 3)
                ))
            }
            for g in simulation.grenades {
                drawMesh(enc, mesh: sphereMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(g.x, g.y, g.z), scale: SIMD3(0.32, 0.32, 0.32)),
                    baseColor: SIMD4(0.2, 0.26, 0.18, 1),
                    emissive: SIMD4(1.8, 0.12, 0.18, 1),
                    materialParams: SIMD4(0.4, 0.6, 0, 0)
                ))
            }

            // --------------------------------------------------------
            // ALPHA-BLENDED LAYER: Road Stripes, Glossy Blood Pools, Cutaway Roofs
            // --------------------------------------------------------
            enc.setRenderPipelineState(pbrAlphaPipeline)
            enc.setDepthStencilState(depthStateReadOnly)

            // Double yellow center line down Deadlock Avenue (matType=5 repeats vertically only!)
            enc.setFragmentTexture(textures.roadStripe, index: 0)
            enc.setFragmentTexture(textures.flatNormal, index: 1)
            enc.setFragmentTexture(textures.midRoughness, index: 2)
            drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                model: SimdMath.trs(position: SIMD3(0, 0.016, 0), scale: SIMD3(3.2, 1, 130)),
                baseColor: SIMD4(1, 1, 1, 0.82),
                emissive: SIMD4(0, 0, 0, 16.0),
                materialParams: SIMD4(0.32, 0.05, 0.65, 5)
            ))

            // Persistent Wet Glossy Blood Pools, Directional Arterial Splatters, Wall Blood & Scorch!
            for d in simulation.decals {
                switch d.kind {
                case .bloodPool:
                    enc.setFragmentTexture(textures.bloodPool, index: 0)
                    enc.setFragmentTexture(textures.flatNormal, index: 1)
                    enc.setFragmentTexture(textures.midRoughness, index: 2)
                    drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                        model: SimdMath.trs(position: d.position, yaw: d.yaw, scale: SIMD3(d.currentScale, 1, d.currentScale)),
                        baseColor: SIMD4(1, 1, 1, 0.94),
                        emissive: SIMD4(0.08, 0.0, 0.01, 1),
                        materialParams: SIMD4(0.06, 0.05, 1.0, 2)
                    ))
                case .bloodSplatter:
                    enc.setFragmentTexture(textures.bloodSplatter, index: 0)
                    enc.setFragmentTexture(textures.flatNormal, index: 1)
                    enc.setFragmentTexture(textures.midRoughness, index: 2)
                    drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                        model: SimdMath.trs(position: d.position, yaw: d.yaw, scale: SIMD3(d.currentScale, 1, d.currentScale * 0.85)),
                        baseColor: SIMD4(1, 1, 1, 0.92),
                        emissive: SIMD4(0.10, 0.0, 0.01, 1),
                        materialParams: SIMD4(0.10, 0.04, 0.95, 2)
                    ))
                case .wallSplatter:
                    enc.setFragmentTexture(textures.bloodSplatter, index: 0)
                    enc.setFragmentTexture(textures.flatNormal, index: 1)
                    enc.setFragmentTexture(textures.midRoughness, index: 2)
                    drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                        model: SimdMath.trs(position: d.position, yaw: d.yaw, pitch: .pi * 0.5, scale: SIMD3(d.currentScale, 1, d.currentScale)),
                        baseColor: SIMD4(1, 1, 1, 0.90),
                        emissive: SIMD4(0.08, 0.0, 0.01, 1),
                        materialParams: SIMD4(0.14, 0.04, 0.85, 2)
                    ))
                case .scorch:
                    bindFlatMaterial(enc)
                    drawMesh(enc, mesh: planeMesh, inst: InstanceDrawUniformsGPU(
                        model: SimdMath.trs(position: d.position, scale: SIMD3(d.currentScale, 1, d.currentScale)),
                        baseColor: SIMD4(0.04, 0.04, 0.05, 0.82),
                        emissive: SIMD4(0, 0, 0, 1),
                        materialParams: SIMD4(0.9, 0, 0, 0)
                    ))
                }
            }

            // Cutaway Building Roofs (smoothly dissolve as you enter!)
            bindFlatMaterial(enc)
            for b in simulation.map.buildings where b.roofOpacity > 0.03 {
                let cx = (b.minX + b.maxX) * 0.5
                let cz = (b.minZ + b.maxZ) * 0.5
                drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(cx, b.wallH + 0.14, cz), scale: SIMD3(b.maxX - b.minX + 0.6, 0.24, b.maxZ - b.minZ + 0.6)),
                    baseColor: SIMD4(0.09, 0.11, 0.15, b.roofOpacity),
                    emissive: SIMD4(0, 0, 0, 1),
                    materialParams: SIMD4(0.82, 0.25, 0, 0)
                ))
            }

            // --------------------------------------------------------
            // ADDITIVE VOLUMETRIC LAYER: Flashlight Beams, Laser, Slash Arcs, Extract Rings
            // --------------------------------------------------------
            enc.setRenderPipelineState(pbrAdditivePipeline)
            bindFlatMaterial(enc)

            // Player Soft Volumetric Flashlight Beam Cone (matType=4 feathered mist)
            if simulation.flashlightOn {
                let fx = simulation.playerX + sinf(simulation.playerYaw) * 0.85
                let fz = simulation.playerZ + cosf(simulation.playerYaw) * 0.85
                drawMesh(enc, mesh: coneMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(fx, 1.18, fz), yaw: simulation.playerYaw, scale: SIMD3(4.2, 1.8, 17.5)),
                    baseColor: SIMD4(0.76, 0.90, 1.0, 0.24),
                    emissive: SIMD4(0.24, 0.34, 0.46, 1),
                    materialParams: SIMD4(1, 0, 0, 4)
                ))
            }

            // Enemy Black-Ops / Boss Sweeping Volumetric Flashlights!
            for e in simulation.enemies where e.state != .dead && e.hasFlashlight {
                let fx = e.x + sinf(e.yaw) * 0.75
                let fz = e.z + cosf(e.yaw) * 0.75
                let col = e.archetype == .boss ? SIMD3<Float>(1.0, 0.42, 0.22) : SIMD3<Float>(1.0, 0.82, 0.56)
                drawMesh(enc, mesh: coneMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(fx, 1.18, fz), yaw: e.yaw, scale: SIMD3(2.8, 1.3, 12.5)),
                    baseColor: SIMD4(col.x, col.y, col.z, 0.20),
                    emissive: SIMD4(col.x * 0.28, col.y * 0.28, col.z * 0.28, 1),
                    materialParams: SIMD4(1, 0, 0, 4)
                ))
            }

            // Wall-Occluded Red Tactical Laser Sight!
            let laserMidX = simulation.playerX + sinf(simulation.playerYaw) * (0.9 + simulation.laserEndDist * 0.5)
            let laserMidZ = simulation.playerZ + cosf(simulation.playerYaw) * (0.9 + simulation.laserEndDist * 0.5)
            drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                model: SimdMath.trs(position: SIMD3(laserMidX, 1.18, laserMidZ), yaw: simulation.playerYaw, scale: SIMD3(0.035, 0.035, simulation.laserEndDist)),
                baseColor: SIMD4(1.0, 0.08, 0.18, 0.85),
                emissive: SIMD4(2.8, 0.18, 0.35, 1),
                materialParams: SIMD4(1, 0, 0, 3)
            ))

            // Emerald Extraction Flare Rings
            let pulse = 0.65 + 0.30 * sinf(simulation.raidElapsedSec * 3.8)
            for ext in simulation.map.extracts {
                drawMesh(enc, mesh: ringMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(ext.x, 0.08, ext.z), scale: SIMD3(ext.radius, 1, ext.radius)),
                    baseColor: SIMD4(0.08, 1.0, 0.56, pulse),
                    emissive: SIMD4(0.25, 2.2, 1.1, 1),
                    materialParams: SIMD4(1, 0, 0, 3)
                ))
            }

            // Loot Beacon Rings on Ground (corpses & crates with items)
            for c in simulation.map.lootContainers where !c.items.isEmpty {
                let col: SIMD3<Float> = c.kind == .safe ? SIMD3(1.0, 0.72, 0.14) : (c.kind == .corpse ? SIMD3(1.0, 0.20, 0.34) : SIMD3(0.22, 0.78, 1.0))
                let fy = simulation.map.floorHeight(x: c.x, z: c.z)
                drawMesh(enc, mesh: ringMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(c.x, fy + 0.05, c.z), scale: SIMD3(0.82, 1, 0.82)),
                    baseColor: SIMD4(col.x, col.y, col.z, 0.58),
                    emissive: SIMD4(col.x * 1.4, col.y * 1.4, col.z * 1.4, 1),
                    materialParams: SIMD4(1, 0, 0, 3)
                ))
            }

            // Katana Crazy 88 Crimson Slash Arcs (matType=6 razor trail) & Explosion Shockwaves!
            for arc in simulation.slashArcs {
                let t = arc.age / max(0.01, arc.maxLife)
                let fade = max(0, 1 - t)
                let sc: Float = arc.isExplosion ? (1.0 + t * 8.2) : (2.35 + t * 2.1)
                drawMesh(enc, mesh: arc.isExplosion ? ringMesh : arcMesh, inst: InstanceDrawUniformsGPU(
                    model: SimdMath.trs(position: SIMD3(arc.x, arc.isExplosion ? 0.55 : 1.22, arc.z), yaw: arc.yaw, scale: SIMD3(sc, 1, sc)),
                    baseColor: SIMD4(arc.color.x, arc.color.y, arc.color.z, fade),
                    emissive: SIMD4(arc.color.x * 3.4 * fade, arc.color.y * 3.4 * fade, arc.color.z * 3.4 * fade, 1),
                    materialParams: SIMD4(1, 0, 0, arc.isExplosion ? 3 : 6)
                ))
            }

            // --------------------------------------------------------
            // GPU PARTICLE & RAIN DRAW (Zero CPU Copy!)
            // --------------------------------------------------------
            enc.setRenderPipelineState(particlePipeline)
            enc.setVertexBytes(&frameU, length: MemoryLayout<FrameUniformsGPU>.stride, index: 0)
            enc.setVertexBuffer(particleBuffer, offset: 0, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: maxGPUParticles)

            if simulation.store.profile.settings.rainEnabled {
                enc.setRenderPipelineState(rainPipeline)
                enc.setVertexBytes(&frameU, length: MemoryLayout<FrameUniformsGPU>.stride, index: 0)
                enc.setVertexBuffer(rainBuffer, offset: 0, index: 1)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: maxRainStreaks)
            }

            enc.endEncoding()
        }

        // ------------------------------------------------------------
        // 4. HDR BLOOM EXTRACT + SEPARABLE GAUSSIAN BLUR
        // ------------------------------------------------------------
        encodeFullscreenPass(cmd: cmd, target: bloomTexA, pipeline: bloomExtractPipeline) { enc in
            enc.setFragmentTexture(hdrColorTex, index: 0)
            enc.setFragmentSamplerState(linearSampler, index: 0)
        }
        var dirH = SIMD2<Float>(1, 0)
        encodeFullscreenPass(cmd: cmd, target: bloomTexB, pipeline: bloomBlurPipeline) { enc in
            enc.setFragmentTexture(bloomTexA, index: 0)
            enc.setFragmentBytes(&dirH, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            enc.setFragmentSamplerState(linearSampler, index: 0)
        }
        var dirV = SIMD2<Float>(0, 1)
        encodeFullscreenPass(cmd: cmd, target: bloomTexA, pipeline: bloomBlurPipeline) { enc in
            enc.setFragmentTexture(bloomTexB, index: 0)
            enc.setFragmentBytes(&dirV, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            enc.setFragmentSamplerState(linearSampler, index: 0)
        }

        // ------------------------------------------------------------
        // 5. FINAL COMPOSITE: ACES + NOIR-CRIMSON OVERDRIVE + VIGNETTE
        // ------------------------------------------------------------
        encodeFullscreenPass(cmd: cmd, target: targetTexture, pipeline: postCompositePipeline) { enc in
            enc.setFragmentBytes(&frameU, length: MemoryLayout<FrameUniformsGPU>.stride, index: 0)
            enc.setFragmentTexture(hdrColorTex, index: 0)
            enc.setFragmentTexture(bloomTexA, index: 1)
            enc.setFragmentSamplerState(linearSampler, index: 0)
        }

        if let drawable = presentDrawable {
            cmd.present(drawable)
        }
        cmd.commit()
        if presentDrawable == nil {
            cmd.waitUntilCompleted()
        }
    }

    private func encodeShadowPass(cmd: MTLCommandBuffer, shadowTex: MTLTexture, lightViewProj: simd_float4x4) {
        let rp = MTLRenderPassDescriptor()
        rp.depthAttachment.texture = shadowTex
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1.0
        rp.depthAttachment.storeAction = .store

        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(shadowPipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.none)
        enc.setVertexBuffer(boxMesh.vertexBuffer, offset: 0, index: 0)

        for box in simulation.map.staticBoxes where box.castsShadow {
            var su = ShadowUniformsGPU(
                lightViewProj: lightViewProj,
                model: SimdMath.trs(position: box.position, yaw: box.yaw, scale: box.size)
            )
            enc.setVertexBytes(&su, length: MemoryLayout<ShadowUniformsGPU>.stride, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: boxMesh.indexCount, indexType: .uint32, indexBuffer: boxMesh.indexBuffer, indexBufferOffset: 0)
        }

        // Player & live enemy shadow casters
        var pSu = ShadowUniformsGPU(
            lightViewProj: lightViewProj,
            model: SimdMath.trs(position: SIMD3(simulation.playerX, 0.95, simulation.playerZ), yaw: simulation.playerYaw, scale: SIMD3(0.65, 1.75, 0.45))
        )
        enc.setVertexBytes(&pSu, length: MemoryLayout<ShadowUniformsGPU>.stride, index: 1)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: boxMesh.indexCount, indexType: .uint32, indexBuffer: boxMesh.indexBuffer, indexBufferOffset: 0)

        for e in simulation.enemies where e.state != .dead {
            var eSu = ShadowUniformsGPU(
                lightViewProj: lightViewProj,
                model: SimdMath.trs(position: SIMD3(e.x, 0.95 * e.scale, e.z), yaw: e.yaw, scale: SIMD3(0.65 * e.scale, 1.75 * e.scale, 0.45 * e.scale))
            )
            enc.setVertexBytes(&eSu, length: MemoryLayout<ShadowUniformsGPU>.stride, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: boxMesh.indexCount, indexType: .uint32, indexBuffer: boxMesh.indexBuffer, indexBufferOffset: 0)
        }

        enc.endEncoding()
    }

    private func encodeFullscreenPass(
        cmd: MTLCommandBuffer,
        target: MTLTexture,
        pipeline: MTLRenderPipelineState,
        configure: (MTLRenderCommandEncoder) -> Void
    ) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipeline)
        enc.setDepthStencilState(depthStateNone)
        configure(enc)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    private func drawCharacter(
        _ enc: MTLRenderCommandEncoder,
        x: Float, z: Float, yaw: Float, walkPhase: Float,
        dead: Bool, scale: Float,
        vest: SIMD3<Float>, limbs: SIMD3<Float>, visor: SIMD3<Float>, accent: SIMD3<Float>,
        weaponId: WeaponId, hpPct: Float?
    ) {
        let baseY = simulation.map.floorHeight(x: x, z: z)
        let rootM: simd_float4x4
        if dead {
            rootM = SimdMath.trs(position: SIMD3(x, baseY + 0.20, z), yaw: yaw, pitch: .pi * 0.5, scale: SIMD3(repeating: scale))
        } else {
            rootM = SimdMath.trs(position: SIMD3(x, baseY, z), yaw: yaw, scale: SIMD3(repeating: scale))
        }

        let legSwing: Float = dead ? 0 : sinf(walkPhase) * 0.48
        // Legs
        drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(-0.18, 0.36, 0), pitch: legSwing, scale: SIMD3(0.22, 0.72, 0.24)),
            baseColor: SIMD4(limbs.x, limbs.y, limbs.z, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(0.75, 0.1, 0, 0)
        ))
        drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(0.18, 0.36, 0), pitch: -legSwing, scale: SIMD3(0.22, 0.72, 0.24)),
            baseColor: SIMD4(limbs.x, limbs.y, limbs.z, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(0.75, 0.1, 0, 0)
        ))
        // Armored Torso
        drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(0, 1.06, 0), scale: SIMD3(0.64, 0.72, 0.38)),
            baseColor: SIMD4(vest.x, vest.y, vest.z, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(0.58, 0.28, 0.15, 0)
        ))
        // Tactical Faction Trim / Tie
        drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(0, 1.15, 0.02), scale: SIMD3(0.68, 0.24, 0.40)),
            baseColor: SIMD4(accent.x, accent.y, accent.z, 1), emissive: SIMD4(accent.x * 0.25, accent.y * 0.25, accent.z * 0.25, 1), materialParams: SIMD4(0.5, 0.2, 0, 0)
        ))
        // Helmet + Glowing NVG Visor
        drawMesh(enc, mesh: sphereMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(0, 1.62, 0), scale: SIMD3(0.46, 0.46, 0.46)),
            baseColor: SIMD4(vest.x * 0.85, vest.y * 0.85, vest.z * 0.85, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(0.42, 0.55, 0.3, 0)
        ))
        if !dead {
            drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                model: rootM * SimdMath.trs(position: SIMD3(0, 1.64, 0.19), scale: SIMD3(0.28, 0.09, 0.14)),
                baseColor: SIMD4(visor.x, visor.y, visor.z, 1), emissive: SIMD4(visor.x * 2.2, visor.y * 2.2, visor.z * 2.2, 1),
                materialParams: SIMD4(0.2, 0, 0, 3)
            ))
        }
        // Weapon silhouette
        let gunLen: Float = weaponId == .mk18 ? 1.25 : (weaponId == .deagle ? 0.48 : (weaponId == .spas12 ? 0.96 : 0.92))
        drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
            model: rootM * SimdMath.trs(position: SIMD3(0.26, 1.14, 0.48), scale: SIMD3(0.11, 0.14, gunLen)),
            baseColor: SIMD4(0.13, 0.15, 0.18, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(0.32, 0.85, 0.2, 0)
        ))

        // World-space floating micro HP bar for wounded hostiles / boss
        if let pct = hpPct {
            let bw: Float = scale > 1.1 ? 1.55 : 0.96
            drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                model: SimdMath.trs(position: SIMD3(x, baseY + 2.4 * scale, z), scale: SIMD3(bw, 0.09, 0.09)),
                baseColor: SIMD4(0.06, 0.08, 0.12, 1), emissive: SIMD4(0, 0, 0, 1), materialParams: SIMD4(1, 0, 0, 3)
            ))
            let barCol: SIMD3<Float> = scale > 1.1 ? SIMD3(1.0, 0.62, 0.08) : SIMD3(1.0, 0.16, 0.22)
            drawMesh(enc, mesh: boxMesh, inst: InstanceDrawUniformsGPU(
                model: SimdMath.trs(position: SIMD3(x - bw * (1 - pct) * 0.5, baseY + 2.42 * scale, z), scale: SIMD3(bw * pct, 0.11, 0.11)),
                baseColor: SIMD4(barCol.x, barCol.y, barCol.z, 1),
                emissive: SIMD4(barCol.x * 1.5, barCol.y * 1.5, barCol.z * 1.5, 1),
                materialParams: SIMD4(1, 0, 0, 3)
            ))
        }
    }

    private func bindMaterial(_ enc: MTLRenderCommandEncoder, pack: MaterialTexturePack) {
        enc.setFragmentTexture(pack.albedo, index: 0)
        enc.setFragmentTexture(pack.normal, index: 1)
        enc.setFragmentTexture(pack.roughness, index: 2)
    }

    private func bindFlatMaterial(_ enc: MTLRenderCommandEncoder) {
        enc.setFragmentTexture(textures.flatWhite, index: 0)
        enc.setFragmentTexture(textures.flatNormal, index: 1)
        enc.setFragmentTexture(textures.midRoughness, index: 2)
    }

    private func bindSurfaceMaterial(_ enc: MTLRenderCommandEncoder, kind: SurfaceMaterialKind) {
        switch kind {
        case .asphalt: bindMaterial(enc, pack: textures.asphalt)
        case .concrete, .sidewalk: bindMaterial(enc, pack: textures.concrete)
        case .interior: bindMaterial(enc, pack: textures.interior)
        case .metal: bindMaterial(enc, pack: textures.metal)
        case .hazard:
            enc.setFragmentTexture(textures.hazard, index: 0)
            enc.setFragmentTexture(textures.flatNormal, index: 1)
            enc.setFragmentTexture(textures.midRoughness, index: 2)
        default:
            bindFlatMaterial(enc)
        }
    }

    private func drawMesh(_ enc: MTLRenderCommandEncoder, mesh: GPUMesh, inst: InstanceDrawUniformsGPU) {
        var copy = inst
        enc.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
        enc.setVertexBytes(&copy, length: MemoryLayout<InstanceDrawUniformsGPU>.stride, index: 2)
        enc.setFragmentBytes(&copy, length: MemoryLayout<InstanceDrawUniformsGPU>.stride, index: 2)
        enc.drawIndexedPrimitives(
            type: .triangle,
            indexCount: mesh.indexCount,
            indexType: .uint32,
            indexBuffer: mesh.indexBuffer,
            indexBufferOffset: 0
        )
    }
}
