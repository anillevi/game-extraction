import simd

public enum SimdMath {
    public static func perspective(fovYRadians: Float, aspect: Float, nearZ: Float, farZ: Float) -> simd_float4x4 {
        let ys = 1.0 / tanf(fovYRadians * 0.5)
        let xs = ys / max(aspect, 0.001)
        let zs = farZ / (nearZ - farZ)
        return simd_float4x4(
            SIMD4<Float>(xs, 0, 0, 0),
            SIMD4<Float>(0, ys, 0, 0),
            SIMD4<Float>(0, 0, zs, -1),
            SIMD4<Float>(0, 0, zs * nearZ, 0)
        )
    }

    public static func orthographic(
        left: Float, right: Float, bottom: Float, top: Float, nearZ: Float, farZ: Float
    ) -> simd_float4x4 {
        let rl = right - left
        let tb = top - bottom
        let fn = farZ - nearZ
        return simd_float4x4(
            SIMD4<Float>(2 / rl, 0, 0, 0),
            SIMD4<Float>(0, 2 / tb, 0, 0),
            SIMD4<Float>(0, 0, -1 / fn, 0),
            SIMD4<Float>(-(right + left) / rl, -(top + bottom) / tb, -nearZ / fn, 1)
        )
    }

    public static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let z = simd_normalize(eye - target)
        let x = simd_normalize(simd_cross(up, z))
        let y = simd_cross(z, x)
        return simd_float4x4(
            SIMD4<Float>(x.x, y.x, z.x, 0),
            SIMD4<Float>(x.y, y.y, z.y, 0),
            SIMD4<Float>(x.z, y.z, z.z, 0),
            SIMD4<Float>(-simd_dot(x, eye), -simd_dot(y, eye), -simd_dot(z, eye), 1)
        )
    }

    public static func translation(_ t: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4<Float>(t.x, t.y, t.z, 1)
        return m
    }

    public static func scaling(_ s: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(
            SIMD4<Float>(s.x, 0, 0, 0),
            SIMD4<Float>(0, s.y, 0, 0),
            SIMD4<Float>(0, 0, s.z, 0),
            SIMD4<Float>(0, 0, 0, 1)
        )
    }

    public static func rotationY(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(
            SIMD4<Float>(c, 0, -s, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(s, 0, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        )
    }

    public static func rotationX(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, c, s, 0),
            SIMD4<Float>(0, -s, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        )
    }

    public static func rotationZ(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(
            SIMD4<Float>(c, s, 0, 0),
            SIMD4<Float>(-s, c, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(0, 0, 0, 1)
        )
    }

    public static func trs(
        position: SIMD3<Float>,
        yaw: Float = 0,
        pitch: Float = 0,
        roll: Float = 0,
        scale: SIMD3<Float> = SIMD3<Float>(1, 1, 1)
    ) -> simd_float4x4 {
        var m = translation(position)
        if yaw != 0 { m = m * rotationY(yaw) }
        if pitch != 0 { m = m * rotationX(pitch) }
        if roll != 0 { m = m * rotationZ(roll) }
        if scale != SIMD3<Float>(1, 1, 1) { m = m * scaling(scale) }
        return m
    }

    public static func lerpAngle(_ a: Float, _ b: Float, _ t: Float) -> Float {
        var diff = b - a
        while diff < -.pi { diff += .pi * 2 }
        while diff > .pi { diff -= .pi * 2 }
        return a + diff * min(1, max(0, t))
    }

    public static func unprojectToGroundPlane(
        ndcX: Float,
        ndcY: Float,
        invViewProj: simd_float4x4,
        planeY: Float = 0.0
    ) -> SIMD3<Float> {
        let nearClip = invViewProj * SIMD4<Float>(ndcX, ndcY, 0.0, 1.0)
        let farClip = invViewProj * SIMD4<Float>(ndcX, ndcY, 1.0, 1.0)
        let nearWorld = SIMD3<Float>(nearClip.x, nearClip.y, nearClip.z) / max(abs(nearClip.w), 1e-6)
        let farWorld = SIMD3<Float>(farClip.x, farClip.y, farClip.z) / max(abs(farClip.w), 1e-6)
        let dir = farWorld - nearWorld
        guard abs(dir.y) > 1e-5 else { return SIMD3<Float>(nearWorld.x, planeY, nearWorld.z) }
        let t = (planeY - nearWorld.y) / dir.y
        return nearWorld + dir * t
    }
}
