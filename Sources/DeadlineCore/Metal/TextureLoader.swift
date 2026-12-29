import CoreGraphics
import Foundation
import ImageIO
import Metal

public struct MaterialTexturePack: @unchecked Sendable {
    public let albedo: MTLTexture
    public let normal: MTLTexture
    public let roughness: MTLTexture
}

public struct TextureLibrary: @unchecked Sendable {
    public let asphalt: MaterialTexturePack
    public let concrete: MaterialTexturePack
    public let interior: MaterialTexturePack
    public let metal: MaterialTexturePack
    public let flatWhite: MTLTexture
    public let flatNormal: MTLTexture
    public let midRoughness: MTLTexture
    public let bloodPool: MTLTexture
    public let bloodSplatter: MTLTexture
    public let roadStripe: MTLTexture
    public let hazard: MTLTexture
}

public enum TextureLoader {
    public static func buildLibrary(device: MTLDevice) -> TextureLibrary {
        let flatWhite = makeSolidTexture(device: device, r: 255, g: 255, b: 255, a: 255, srgb: true)
        let flatNormal = makeSolidTexture(device: device, r: 128, g: 128, b: 255, a: 255, srgb: false)
        let midRoughness = makeSolidTexture(device: device, r: 165, g: 165, b: 165, a: 255, srgb: false)

        let asphalt = loadPBRPack(device: device, filename: "asphalt.jpg", normalStrength: 2.1, wetPuddles: true, fallback: (34, 38, 46))
        let concrete = loadPBRPack(device: device, filename: "concrete_wall.jpg", normalStrength: 2.4, wetPuddles: false, fallback: (95, 102, 114))
        let interior = loadPBRPack(device: device, filename: "interior_floor.jpg", normalStrength: 1.8, wetPuddles: false, fallback: (68, 74, 84))
        let metal = loadPBRPack(device: device, filename: "metal_industrial.jpg", normalStrength: 2.5, wetPuddles: false, fallback: (74, 84, 92))

        return TextureLibrary(
            asphalt: asphalt,
            concrete: concrete,
            interior: interior,
            metal: metal,
            flatWhite: flatWhite,
            flatNormal: flatNormal,
            midRoughness: midRoughness,
            bloodPool: makeBloodTexture(device: device, isPool: true),
            bloodSplatter: makeBloodTexture(device: device, isPool: false),
            roadStripe: makeRoadStripeTexture(device: device),
            hazard: makeHazardTexture(device: device)
        )
    }

    private static func loadPBRPack(
        device: MTLDevice,
        filename: String,
        normalStrength: Float,
        wetPuddles: Bool,
        fallback: (UInt8, UInt8, UInt8)
    ) -> MaterialTexturePack {
        let size = 512
        guard let url = ResourceLocator.artURL(named: filename),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return MaterialTexturePack(
                albedo: makeSolidTexture(device: device, r: fallback.0, g: fallback.1, b: fallback.2, a: 255, srgb: true),
                normal: makeSolidTexture(device: device, r: 128, g: 128, b: 255, a: 255, srgb: false),
                roughness: makeSolidTexture(device: device, r: 160, g: 160, b: 160, a: 255, srgb: false)
            )
        }

        var rgba = [UInt8](repeating: 255, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        rgba.withUnsafeMutableBytes { ptr in
            if let ctx = CGContext(
                data: ptr.baseAddress,
                width: size,
                height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .high
                ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
            }
        }

        let albedoTex = makeTexture(device: device, width: size, height: size, pixels: rgba, srgb: true)

        // Synthesize heightfield -> Sobel Normal Map + Wetness Roughness Map
        var height = [Float](repeating: 0, count: size * size)
        for i in 0..<(size * size) {
            let r = Float(rgba[i * 4])
            let g = Float(rgba[i * 4 + 1])
            let b = Float(rgba[i * 4 + 2])
            height[i] = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        }

        var normalPixels = [UInt8](repeating: 255, count: size * size * 4)
        var roughPixels = [UInt8](repeating: 255, count: size * size * 4)

        @inline(__always)
        func sampleH(_ x: Int, _ y: Int) -> Float {
            let wx = ((x % size) + size) % size
            let wy = ((y % size) + size) % size
            return height[wy * size + wx]
        }

        for y in 0..<size {
            for x in 0..<size {
                let tl = sampleH(x - 1, y - 1)
                let t = sampleH(x, y - 1)
                let tr = sampleH(x + 1, y - 1)
                let l = sampleH(x - 1, y)
                let r = sampleH(x + 1, y)
                let bl = sampleH(x - 1, y + 1)
                let b = sampleH(x, y + 1)
                let br = sampleH(x + 1, y + 1)

                let dx = (tr + 2 * r + br - (tl + 2 * l + bl)) * normalStrength
                let dy = (bl + 2 * b + br - (tl + 2 * t + tr)) * normalStrength
                let dz: Float = 1.0
                let invLen = 1.0 / sqrtf(dx * dx + dy * dy + dz * dz)

                let idx = (y * size + x) * 4
                normalPixels[idx] = UInt8(max(0, min(255, Int((-dx * invLen * 0.5 + 0.5) * 255))))
                normalPixels[idx + 1] = UInt8(max(0, min(255, Int((-dy * invLen * 0.5 + 0.5) * 255))))
                normalPixels[idx + 2] = UInt8(max(0, min(255, Int((dz * invLen * 0.5 + 0.5) * 255))))

                let hVal = height[y * size + x]
                let roughVal: Float
                if wetPuddles {
                    let u = Float(x) / Float(size) * .pi * 2
                    let v = Float(y) / Float(size) * .pi * 2
                    let wave = sinf(u * 2 + cosf(v * 2)) * 0.35 + cosf(v * 3 - sinf(u * 2)) * 0.35 + sinf((u + v) * 2) * 0.3
                    let puddle = wave + (0.45 - hVal) * 0.75 > 0.24
                    roughVal = puddle ? 0.06 : 0.26 + hVal * 0.34
                } else {
                    roughVal = 0.42 + hVal * 0.45
                }
                let rv = UInt8(max(0, min(255, Int(roughVal * 255))))
                roughPixels[idx] = rv
                roughPixels[idx + 1] = rv
                roughPixels[idx + 2] = rv
            }
        }

        return MaterialTexturePack(
            albedo: albedoTex,
            normal: makeTexture(device: device, width: size, height: size, pixels: normalPixels, srgb: false),
            roughness: makeTexture(device: device, width: size, height: size, pixels: roughPixels, srgb: false)
        )
    }

    private static func makeSolidTexture(
        device: MTLDevice,
        r: UInt8, g: UInt8, b: UInt8, a: UInt8,
        srgb: Bool
    ) -> MTLTexture {
        makeTexture(device: device, width: 2, height: 2, pixels: [
            r, g, b, a, r, g, b, a,
            r, g, b, a, r, g, b, a,
        ], srgb: srgb)
    }

    private static func makeTexture(
        device: MTLDevice,
        width: Int,
        height: Int,
        pixels: [UInt8],
        srgb: Bool
    ) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: srgb ? .rgba8Unorm_srgb : .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        let tex = device.makeTexture(descriptor: desc)!
        pixels.withUnsafeBytes { ptr in
            tex.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: ptr.baseAddress!,
                bytesPerRow: width * 4
            )
        }
        return tex
    }

    private static func makeBloodTexture(device: MTLDevice, isPool: Bool) -> MTLTexture {
        let size = 256
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let cx = Float(size) * 0.5
        let cy = Float(size) * 0.5

        for y in 0..<size {
            for x in 0..<size {
                let dx = Float(x) - cx
                let dy = Float(y) - cy
                let dist = sqrtf(dx * dx + dy * dy)
                let ang = atan2f(dy, dx)

                var alpha: Float = 0
                if isPool {
                    let edge = 88.0 + sinf(ang * 5.0) * 14.0 + cosf(ang * 3.0) * 11.0 + sinf(ang * 9.0) * 5.0
                    alpha = max(0, min(1, (edge - dist) / 14.0))
                } else {
                    // Directional arterial splatter streaks
                    let stretchX = dx * 0.65
                    let stretchY = dy * 1.15
                    let d2 = sqrtf(stretchX * stretchX + stretchY * stretchY)
                    let streaks = sinf(ang * 13.0) * 18.0 + cosf(ang * 7.0) * 15.0 + sinf(ang * 21.0) * 8.0
                    let edge = 56.0 + streaks
                    alpha = max(0, min(1, (edge - d2) / 10.0))
                }

                if alpha > 0.01 {
                    let idx = (y * size + x) * 4
                    let core = max(0, 1.0 - dist / 110.0)
                    pixels[idx] = UInt8(min(255, Int((115 + core * 68))))
                    pixels[idx + 1] = UInt8(min(255, Int(5 + core * 6)))
                    pixels[idx + 2] = UInt8(min(255, Int(10 + core * 9)))
                    pixels[idx + 3] = UInt8(min(255, Int(alpha * 242)))
                }
            }
        }
        return makeTexture(device: device, width: size, height: size, pixels: pixels, srgb: true)
    }

    private static func makeRoadStripeTexture(device: MTLDevice) -> MTLTexture {
        let w = 128
        let h = 256
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let inLine = (x >= 52 && x <= 58) || (x >= 70 && x <= 76)
                if inLine {
                    let wear = sinf(Float(y) * 0.17 + Float(x) * 0.5) * 0.5 + 0.5
                    let a: UInt8 = wear > 0.22 ? 175 : 65
                    let idx = (y * w + x) * 4
                    pixels[idx] = 224
                    pixels[idx + 1] = 168
                    pixels[idx + 2] = 52
                    pixels[idx + 3] = a
                }
            }
        }
        return makeTexture(device: device, width: w, height: h, pixels: pixels, srgb: true)
    }

    private static func makeHazardTexture(device: MTLDevice) -> MTLTexture {
        let size = 128
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let stripe = ((x + y) / 16) % 2 == 0
                let idx = (y * size + x) * 4
                pixels[idx] = stripe ? 218 : 26
                pixels[idx + 1] = stripe ? 138 : 30
                pixels[idx + 2] = stripe ? 24 : 36
                pixels[idx + 3] = 255
            }
        }
        return makeTexture(device: device, width: size, height: size, pixels: pixels, srgb: true)
    }
}
