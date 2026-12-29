import Foundation
import simd

public enum DecalKind: Sendable {
    case bloodPool
    case bloodSplatter
    case wallSplatter
    case scorch
}

public struct WorldDecal: Sendable {
    public let kind: DecalKind
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>
    public var yaw: Float
    public var currentScale: Float
    public var targetScale: Float
    public var growthRate: Float
}

public struct SlashArcEffect: Sendable {
    public let x: Float
    public let z: Float
    public let yaw: Float
    public var age: Float
    public let maxLife: Float
    public let isExplosion: Bool
    public let color: SIMD3<Float>
}

public struct ArterialFountain: Sendable {
    public let x: Float
    public let z: Float
    public let dirX: Float
    public let dirZ: Float
    public var remaining: Float
    public var emitAccum: Float
}

/// CPU-to-GPU particle spawn request matching Metal GPUParticle layout
public struct ParticleSpawnRequest: Sendable {
    public let position: SIMD3<Float>
    public let size: Float
    public let velocity: SIMD3<Float>
    public let color: SIMD3<Float>
    public let maxLife: Float
    public let type: Float   // 0=blood, 1=spark, 2=casing, 3=smoke, 4=gib
    public let floorY: Float
    public let bounce: Float
}
