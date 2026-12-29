import Metal
import simd

public struct MeshVertex {
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>
    public var uv: SIMD2<Float>

    public init(position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float>) {
        self.position = position
        self.normal = normal
        self.uv = uv
    }
}

public struct GPUMesh: @unchecked Sendable {
    public let vertexBuffer: MTLBuffer
    public let indexBuffer: MTLBuffer
    public let indexCount: Int
}

public enum ProceduralMeshBuilder {
    public static func makeVertexDescriptor() -> MTLVertexDescriptor {
        let desc = MTLVertexDescriptor()
        // position: SIMD3<Float> at offset 0 (stride 48 due to SIMD3 alignment)
        desc.attributes[0].format = .float3
        desc.attributes[0].offset = MemoryLayout<MeshVertex>.offset(of: \.position) ?? 0
        desc.attributes[0].bufferIndex = 0

        desc.attributes[1].format = .float3
        desc.attributes[1].offset = MemoryLayout<MeshVertex>.offset(of: \.normal) ?? 16
        desc.attributes[1].bufferIndex = 0

        desc.attributes[2].format = .float2
        desc.attributes[2].offset = MemoryLayout<MeshVertex>.offset(of: \.uv) ?? 32
        desc.attributes[2].bufferIndex = 0

        desc.layouts[0].stride = MemoryLayout<MeshVertex>.stride
        return desc
    }

    public static func buildMesh(device: MTLDevice, vertices: [MeshVertex], indices: [UInt32]) -> GPUMesh {
        let vb = device.makeBuffer(
            bytes: vertices,
            length: MemoryLayout<MeshVertex>.stride * vertices.count,
            options: .storageModeShared
        )!
        let ib = device.makeBuffer(
            bytes: indices,
            length: MemoryLayout<UInt32>.stride * indices.count,
            options: .storageModeShared
        )!
        return GPUMesh(vertexBuffer: vb, indexBuffer: ib, indexCount: indices.count)
    }

    public static func makeUnitBox(device: MTLDevice) -> GPUMesh {
        let h: Float = 0.5
        let faces: [(SIMD3<Float>, [SIMD3<Float>])] = [
            // +Z
            (SIMD3(0, 0, 1), [SIMD3(-h, -h, h), SIMD3(h, -h, h), SIMD3(h, h, h), SIMD3(-h, h, h)]),
            // -Z
            (SIMD3(0, 0, -1), [SIMD3(h, -h, -h), SIMD3(-h, -h, -h), SIMD3(-h, h, -h), SIMD3(h, h, -h)]),
            // +X
            (SIMD3(1, 0, 0), [SIMD3(h, -h, h), SIMD3(h, -h, -h), SIMD3(h, h, -h), SIMD3(h, h, h)]),
            // -X
            (SIMD3(-1, 0, 0), [SIMD3(-h, -h, -h), SIMD3(-h, -h, h), SIMD3(-h, h, h), SIMD3(-h, h, -h)]),
            // +Y
            (SIMD3(0, 1, 0), [SIMD3(-h, h, h), SIMD3(h, h, h), SIMD3(h, h, -h), SIMD3(-h, h, -h)]),
            // -Y
            (SIMD3(0, -1, 0), [SIMD3(-h, -h, -h), SIMD3(h, -h, -h), SIMD3(h, -h, h), SIMD3(-h, -h, h)]),
        ]
        let uvs = [SIMD2<Float>(0, 1), SIMD2<Float>(1, 1), SIMD2<Float>(1, 0), SIMD2<Float>(0, 0)]
        var verts: [MeshVertex] = []
        var idx: [UInt32] = []
        for (n, corners) in faces {
            let base = UInt32(verts.count)
            for i in 0..<4 {
                verts.append(MeshVertex(position: corners[i], normal: n, uv: uvs[i]))
            }
            idx.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
        return buildMesh(device: device, vertices: verts, indices: idx)
    }

    public static func makeUnitPlaneXZ(device: MTLDevice) -> GPUMesh {
        let h: Float = 0.5
        let n = SIMD3<Float>(0, 1, 0)
        let verts = [
            MeshVertex(position: SIMD3(-h, 0, h), normal: n, uv: SIMD2(0, 1)),
            MeshVertex(position: SIMD3(h, 0, h), normal: n, uv: SIMD2(1, 1)),
            MeshVertex(position: SIMD3(h, 0, -h), normal: n, uv: SIMD2(1, 0)),
            MeshVertex(position: SIMD3(-h, 0, -h), normal: n, uv: SIMD2(0, 0)),
        ]
        return buildMesh(device: device, vertices: verts, indices: [0, 1, 2, 0, 2, 3])
    }

    public static func makeCylinder(device: MTLDevice, segments: Int = 16) -> GPUMesh {
        var verts: [MeshVertex] = []
        var idx: [UInt32] = []
        let r: Float = 0.5
        let h: Float = 0.5

        for i in 0...segments {
            let u = Float(i) / Float(segments)
            let ang = u * .pi * 2
            let cx = cosf(ang)
            let cz = sinf(ang)
            let n = SIMD3<Float>(cx, 0, cz)
            verts.append(MeshVertex(position: SIMD3(cx * r, -h, cz * r), normal: n, uv: SIMD2(u, 1)))
            verts.append(MeshVertex(position: SIMD3(cx * r, h, cz * r), normal: n, uv: SIMD2(u, 0)))
        }
        for i in 0..<segments {
            let b = UInt32(i * 2)
            idx.append(contentsOf: [b, b + 2, b + 3, b, b + 3, b + 1])
        }

        // Top & bottom caps
        let topCenter = UInt32(verts.count)
        verts.append(MeshVertex(position: SIMD3(0, h, 0), normal: SIMD3(0, 1, 0), uv: SIMD2(0.5, 0.5)))
        for i in 0...segments {
            let ang = Float(i) / Float(segments) * .pi * 2
            verts.append(MeshVertex(position: SIMD3(cosf(ang) * r, h, sinf(ang) * r), normal: SIMD3(0, 1, 0), uv: SIMD2(0.5, 0.5)))
        }
        for i in 0..<segments {
            idx.append(contentsOf: [topCenter, topCenter + UInt32(i + 2), topCenter + UInt32(i + 1)])
        }

        return buildMesh(device: device, vertices: verts, indices: idx)
    }

    public static func makeSphere(device: MTLDevice, stacks: Int = 10, slices: Int = 14) -> GPUMesh {
        var verts: [MeshVertex] = []
        var idx: [UInt32] = []
        for s in 0...stacks {
            let v = Float(s) / Float(stacks)
            let phi = v * .pi
            for sl in 0...slices {
                let u = Float(sl) / Float(slices)
                let theta = u * .pi * 2
                let x = sinf(phi) * cosf(theta)
                let y = cosf(phi)
                let z = sinf(phi) * sinf(theta)
                let n = SIMD3<Float>(x, y, z)
                verts.append(MeshVertex(position: n * 0.5, normal: n, uv: SIMD2(u, v)))
            }
        }
        let stride = slices + 1
        for s in 0..<stacks {
            for sl in 0..<slices {
                let a = UInt32(s * stride + sl)
                let b = UInt32((s + 1) * stride + sl)
                idx.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }
        return buildMesh(device: device, vertices: verts, indices: idx)
    }

    public static func makeRingXZ(device: MTLDevice, innerRadius: Float, outerRadius: Float, segments: Int = 36, arcSpan: Float = .pi * 2) -> GPUMesh {
        var verts: [MeshVertex] = []
        var idx: [UInt32] = []
        let n = SIMD3<Float>(0, 1, 0)
        let start = -arcSpan * 0.5
        for i in 0...segments {
            let t = Float(i) / Float(segments)
            let ang = start + t * arcSpan
            let c = cosf(ang)
            let s = sinf(ang)
            verts.append(MeshVertex(position: SIMD3(s * innerRadius, 0, c * innerRadius), normal: n, uv: SIMD2(t, 0)))
            verts.append(MeshVertex(position: SIMD3(s * outerRadius, 0, c * outerRadius), normal: n, uv: SIMD2(t, 1)))
        }
        for i in 0..<segments {
            let b = UInt32(i * 2)
            idx.append(contentsOf: [b, b + 1, b + 3, b, b + 3, b + 2])
        }
        return buildMesh(device: device, vertices: verts, indices: idx)
    }

    /// Volumetric flashlight beam cone pointing along +Z from origin (apex at 0, base at z = 1, radius = 1)
    public static func makeForwardCone(device: MTLDevice, segments: Int = 20) -> GPUMesh {
        var verts: [MeshVertex] = []
        var idx: [UInt32] = []
        verts.append(MeshVertex(position: SIMD3(0, 0, 0), normal: SIMD3(0, 1, 0), uv: SIMD2(0.5, 0)))
        for i in 0...segments {
            let t = Float(i) / Float(segments)
            let ang = t * .pi * 2
            let x = cosf(ang)
            let y = sinf(ang)
            verts.append(MeshVertex(position: SIMD3(x, y, 1.0), normal: normalize(SIMD3(x, y, -0.3)), uv: SIMD2(t, 1)))
        }
        for i in 0..<segments {
            idx.append(contentsOf: [0, UInt32(i + 1), UInt32(i + 2)])
        }
        return buildMesh(device: device, vertices: verts, indices: idx)
    }
}
