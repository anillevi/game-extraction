import Foundation
import simd

public enum SurfaceMaterialKind: Sendable {
    case asphalt
    case sidewalk
    case concrete
    case interior
    case metal
    case wood
    case solid
    case hazard
    case roadStripe
    case emissive
}

public struct StaticPropBox: Sendable {
    public let position: SIMD3<Float>
    public let size: SIMD3<Float>
    public let yaw: Float
    public let material: SurfaceMaterialKind
    public let color: SIMD3<Float>
    public let emissive: SIMD3<Float>
    public let roughness: Float
    public let metallic: Float
    public let clearcoat: Float
    public let uvScale: Float
    public let castsShadow: Bool
}

public struct BoxCollider: Sendable {
    public let minX: Float
    public let maxX: Float
    public let minZ: Float
    public let maxZ: Float
    public let height: Float
    public let blocksBullets: Bool
}

public struct BuildingZone: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let minX: Float
    public let maxX: Float
    public let minZ: Float
    public let maxZ: Float
    public let wallH: Float
    public let accentColor: SIMD3<Float>
    public var roofOpacity: Float
}

public struct ExtractZone: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let x: Float
    public let z: Float
    public let radius: Float
}

public struct LoreTerminal: Sendable, Identifiable {
    public let id: String
    public let loreId: String
    public let label: String
    public let x: Float
    public let z: Float
}

public struct MapPointLight: Sendable {
    public let position: SIMD3<Float>
    public let radius: Float
    public let color: SIMD3<Float>
    public let baseIntensity: Float
    public let strobeSpeed: Float
    public let strobePhase: Float
}

public enum EnemyArchetype: String, Sendable {
    case scav
    case syndicate
    case blackops
    case boss
}

public struct EnemySpawnPoint: Sendable {
    public let x: Float
    public let z: Float
    public let archetype: EnemyArchetype
    public let patrolRadius: Float
    public let zoneName: String
}

public struct RaycastHit: Sendable {
    public let x: Float
    public let z: Float
    public let nx: Float
    public let nz: Float
    public let dist: Float
}

public final class Sector09Map: @unchecked Sendable {
    public let bounds: Float = 64.0
    public var staticBoxes: [StaticPropBox] = []
    public var colliders: [BoxCollider] = []
    public var buildings: [BuildingZone] = []
    public var extracts: [ExtractZone] = []
    public var loreTerminals: [LoreTerminal] = []
    public var lootContainers: [LootContainerData] = []
    public var lights: [MapPointLight] = []
    public var streetLampTips: [SIMD3<Float>] = []
    public var enemySpawns: [EnemySpawnPoint] = []

    public init() {
        buildSector09()
    }

    private func addCollider(cx: Float, cz: Float, w: Float, d: Float, h: Float, blocksBullets: Bool = true) {
        colliders.append(BoxCollider(
            minX: cx - w * 0.5, maxX: cx + w * 0.5,
            minZ: cz - d * 0.5, maxZ: cz + d * 0.5,
            height: h, blocksBullets: blocksBullets
        ))
    }

    private func addBox(
        pos: SIMD3<Float>,
        size: SIMD3<Float>,
        yaw: Float = 0,
        material: SurfaceMaterialKind = .concrete,
        color: SIMD3<Float> = SIMD3(1, 1, 1),
        emissive: SIMD3<Float> = .zero,
        roughness: Float = 0.72,
        metallic: Float = 0.12,
        clearcoat: Float = 0.0,
        uvScale: Float = 1.0,
        castsShadow: Bool = true
    ) {
        staticBoxes.append(StaticPropBox(
            position: pos, size: size, yaw: yaw, material: material,
            color: color, emissive: emissive, roughness: roughness,
            metallic: metallic, clearcoat: clearcoat, uvScale: uvScale,
            castsShadow: castsShadow
        ))
    }

    private func addWall(cx: Float, cz: Float, w: Float, d: Float, h: Float, collider: Bool = true) {
        addBox(
            pos: SIMD3(cx, h * 0.5, cz),
            size: SIMD3(w, h, d),
            material: .concrete,
            color: SIMD3(0.68, 0.72, 0.78),
            roughness: 0.8,
            metallic: 0.08,
            uvScale: max(1.0, max(w, d) / 6.0),
            castsShadow: true
        )
        // Dark rooftop parapet cap for crisp top-down silhouette readability
        addBox(
            pos: SIMD3(cx, h + 0.07, cz),
            size: SIMD3(w + 0.14, 0.14, d + 0.14),
            material: .solid,
            color: SIMD3(0.11, 0.14, 0.18),
            roughness: 0.65,
            metallic: 0.35,
            castsShadow: false
        )
        if collider {
            addCollider(cx: cx, cz: cz, w: w, d: d, h: h, blocksBullets: true)
        }
    }

    private func buildSector09() {
        // Sidewalks flanking Deadlock Avenue
        addBox(pos: SIMD3(-38, 0.08, 0), size: SIMD3(48, 0.16, 128), material: .sidewalk,
               color: SIMD3(0.45, 0.49, 0.54), roughness: 0.5, metallic: 0.08, clearcoat: 0.35, uvScale: 10.0, castsShadow: false)
        addBox(pos: SIMD3(38, 0.08, 0), size: SIMD3(48, 0.16, 128), material: .sidewalk,
               color: SIMD3(0.45, 0.49, 0.54), roughness: 0.5, metallic: 0.08, clearcoat: 0.35, uvScale: 10.0, castsShadow: false)

        // Crosswalk stripes on Deadlock Avenue
        for zPos: Float in [-24, 24] {
            var x: Float = -10
            while x <= 10 {
                addBox(pos: SIMD3(x, 0.015, zPos), size: SIMD3(1.3, 0.01, 3.6), material: .solid,
                       color: SIMD3(0.55, 0.58, 0.62), roughness: 0.4, clearcoat: 0.5, castsShadow: false)
                x += 2.6
            }
        }

        // Perimeter Quarantine Walls
        addWall(cx: 0, cz: -65, w: 132, d: 2.0, h: 5.4)
        addWall(cx: 0, cz: 65, w: 132, d: 2.0, h: 5.4)
        addWall(cx: -65, cz: 0, w: 2.0, d: 132, h: 5.4)
        addWall(cx: 65, cz: 0, w: 2.0, d: 132, h: 5.4)

        // 4 Enterable Landmark Buildings with Roof Cutaway
        buildBuilding(
            id: "clinic", name: "MERIDIAN BIOTECH CLINIC",
            minX: -46, maxX: -18, minZ: -16, maxZ: 16, wallH: 4.4,
            accent: SIMD3(0.10, 0.85, 0.96),
            interiorLight: SIMD3(0.40, 0.92, 1.0),
            doors: [("east", 0, 4.8), ("south", -6, 4.2), ("west", -4, 4.2)]
        )
        addWall(cx: -32, cz: 0, w: 0.6, d: 12, h: 2.6)
        addCrateProp(cx: -39, cz: -9, w: 2.4, d: 1.4, h: 1.1, mat: .metal)
        addCrateProp(cx: -24, cz: 9, w: 3.0, d: 1.2, h: 1.0, mat: .concrete)

        buildBuilding(
            id: "kurogane", name: "KUROGANE CLUB // CRAZY 88",
            minX: 18, maxX: 48, minZ: -18, maxZ: 14, wallH: 4.6,
            accent: SIMD3(1.0, 0.14, 0.28),
            interiorLight: SIMD3(1.0, 0.20, 0.34),
            doors: [("west", 2, 5.2), ("south", 4, 4.4), ("north", -4, 4.2)]
        )
        // Classic Kill Bill House of Blue Leaves pillar layout!
        for (px, pz): (Float, Float) in [(27, -8), (39, -8), (27, 4), (39, 4)] {
            addWall(cx: px, cz: pz, w: 1.5, d: 1.5, h: 4.4)
        }
        addCrateProp(cx: 43, cz: -2, w: 1.6, d: 10.0, h: 1.15, mat: .wood)

        buildBuilding(
            id: "armory", name: "SECTOR 09 CHECKPOINT ARMORY",
            minX: -48, maxX: -18, minZ: -54, maxZ: -26, wallH: 4.6,
            accent: SIMD3(1.0, 0.62, 0.08),
            interiorLight: SIMD3(1.0, 0.68, 0.24),
            doors: [("east", 0, 5.0), ("south", 2, 4.4)]
        )
        addCrateProp(cx: -38, cz: -42, w: 3.6, d: 1.6, h: 1.4, mat: .metal)
        addCrateProp(cx: -30, cz: -34, w: 1.6, d: 4.5, h: 1.3, mat: .concrete)

        buildBuilding(
            id: "bank", name: "DEADLOCK RESERVE VAULT",
            minX: 18, maxX: 48, minZ: -54, maxZ: -26, wallH: 4.8,
            accent: SIMD3(0.98, 0.80, 0.14),
            interiorLight: SIMD3(1.0, 0.88, 0.32),
            doors: [("west", 2, 5.0), ("south", -4, 4.4)]
        )
        addWall(cx: 36, cz: -45, w: 0.8, d: 14, h: 4.2)
        addCrateProp(cx: 26, cz: -38, w: 1.4, d: 8.0, h: 1.1, mat: .concrete)

        // Streetlamps lining Deadlock Avenue (warm sodium-vapor glow reflecting in wet puddles!)
        let lampCoords: [(Float, Float)] = [
            (-14.5, 44), (14.5, 44),
            (-14.5, 22), (14.5, 22),
            (-14.5, 0),  (14.5, 0),
            (-14.5, -22), (14.5, -22),
            (-14.5, -44), (14.5, -44),
        ]
        for (lx, lz) in lampCoords {
            buildStreetLamp(x: lx, z: lz, armDir: lx < 0 ? 1 : -1)
        }

        // Jackknifed SWAT Armored Van + Police Cruiser + Abandoned Street Vehicles
        buildVehicle(x: -2.2, z: 2.5, yaw: 0.34, type: .swat)
        buildVehicle(x: 5.6, z: -24.5, yaw: -0.45, type: .police)
        buildVehicle(x: 5.2, z: 33.5, yaw: 0.12, type: .van)
        buildVehicle(x: -6.4, z: 21.0, yaw: -0.18, type: .sedan)
        buildVehicle(x: -5.4, z: -39.0, yaw: 0.25, type: .van)
        buildVehicle(x: 6.4, z: -10.5, yaw: -0.08, type: .sedan)

        // Shipping Containers
        buildContainer(x: -34, z: 34, yaw: 0, tint: SIMD3(0.22, 0.34, 0.42))
        buildContainer(x: -24, z: 42, yaw: .pi * 0.5, tint: SIMD3(0.48, 0.20, 0.20))
        buildContainer(x: 34, z: 32, yaw: 0.15, tint: SIMD3(0.26, 0.36, 0.26))
        buildContainer(x: 48, z: 22, yaw: .pi * 0.5, tint: SIMD3(0.42, 0.28, 0.18))
        buildContainer(x: -55, z: -28, yaw: .pi * 0.5, tint: SIMD3(0.25, 0.30, 0.38))

        // Concrete Jersey Barriers
        let barriers: [(Float, Float, Float)] = [
            (-6.5, 46, 0), (6.5, 46, 0),
            (-8.5, 10, 0.2), (7.8, 14, -0.25),
            (2.5, -14, 0.15), (-9.0, -18, -0.12),
            (-4.2, -31, 0), (6.0, -49, 0.18),
            (-12, -52, .pi * 0.5), (12, -52, .pi * 0.5),
            (28, 19, 0), (-28, 21, 0),
        ]
        for (bx, bz, rot) in barriers {
            buildJerseyBarrier(x: bx, z: bz, yaw: rot)
        }

        // 3 Active Emerald Flare Extraction Zones
        extracts = [
            ExtractZone(id: "ext_north", name: "NORTH TUNNEL EXTRACT", x: 0, z: -58.5, radius: 4.5),
            ExtractZone(id: "ext_east", name: "EAST ALLEY HELIPAD", x: 55.5, z: 36, radius: 4.5),
            ExtractZone(id: "ext_west", name: "WEST SEWER GATE", x: -56, z: -4, radius: 4.5),
        ]
        for ext in extracts {
            lights.append(MapPointLight(
                position: SIMD3(ext.x, 1.8, ext.z), radius: 19,
                color: SIMD3(0.08, 1.0, 0.55), baseIntensity: 16.0,
                strobeSpeed: 3.5, strobePhase: 0
            ))
        }

        // 4 Environmental Storytelling Lore Terminals
        loreTerminals = [
            LoreTerminal(id: "term_convoy", loreId: "lore_convoy", label: "CONVOY BLACKBOX TERMINAL", x: -0.4, z: 7.2),
            LoreTerminal(id: "term_club", loreId: "lore_club", label: "KUROGANE SECURITY LOG", x: 41.2, z: 8.8),
            LoreTerminal(id: "term_clinic", loreId: "lore_clinic", label: "MERIDIAN LAB CONSOLE", x: -40.5, z: -11.5),
            LoreTerminal(id: "term_armory", loreId: "lore_armory", label: "WARDEN COMMAND DISPATCH", x: -42.5, z: -48.5),
        ]
        for term in loreTerminals {
            addBox(pos: SIMD3(term.x, 0.6, term.z), size: SIMD3(0.75, 1.2, 0.55),
                   material: .solid, color: SIMD3(0.12, 0.16, 0.22), roughness: 0.45, metallic: 0.7)
            addBox(pos: SIMD3(term.x, 1.28, term.z), size: SIMD3(0.62, 0.36, 0.16),
                   material: .emissive, color: SIMD3(0.22, 0.78, 1.0), emissive: SIMD3(0.4, 1.6, 2.2), castsShadow: false)
        }

        // Initial World Loot Containers
        spawnInitialLootContainers()

        // Enemy Patrol & Boss Spawns
        enemySpawns = [
            EnemySpawnPoint(x: 4, z: 26, archetype: .scav, patrolRadius: 9, zoneName: "DEADLOCK AVE SOUTH"),
            EnemySpawnPoint(x: -7, z: 14, archetype: .scav, patrolRadius: 8, zoneName: "DEADLOCK AVE SOUTH"),
            EnemySpawnPoint(x: -28, z: 28, archetype: .scav, patrolRadius: 9, zoneName: "WEST LOADING BAY"),
            EnemySpawnPoint(x: 30, z: 24, archetype: .scav, patrolRadius: 9, zoneName: "EAST ALLEY"),

            EnemySpawnPoint(x: 25, z: -2, archetype: .syndicate, patrolRadius: 7, zoneName: "KUROGANE CLUB"),
            EnemySpawnPoint(x: 35, z: -11, archetype: .syndicate, patrolRadius: 8, zoneName: "KUROGANE CLUB"),
            EnemySpawnPoint(x: 36, z: 7, archetype: .syndicate, patrolRadius: 7, zoneName: "KUROGANE CLUB"),
            EnemySpawnPoint(x: 42, z: -6, archetype: .syndicate, patrolRadius: 6, zoneName: "KUROGANE CLUB"),

            EnemySpawnPoint(x: -28, z: -6, archetype: .syndicate, patrolRadius: 8, zoneName: "MERIDIAN CLINIC"),
            EnemySpawnPoint(x: -39, z: 7, archetype: .blackops, patrolRadius: 7, zoneName: "MERIDIAN CLINIC"),

            EnemySpawnPoint(x: 3, z: -6, archetype: .blackops, patrolRadius: 10, zoneName: "CONVOY WRECKAGE"),
            EnemySpawnPoint(x: -6, z: -25, archetype: .blackops, patrolRadius: 9, zoneName: "NORTH INTERSECTION"),
            EnemySpawnPoint(x: 8, z: -42, archetype: .blackops, patrolRadius: 10, zoneName: "DEADLOCK AVE NORTH"),

            EnemySpawnPoint(x: 28, z: -34, archetype: .blackops, patrolRadius: 7, zoneName: "RESERVE BANK"),
            EnemySpawnPoint(x: 42, z: -42, archetype: .blackops, patrolRadius: 6, zoneName: "RESERVE BANK"),

            EnemySpawnPoint(x: -26, z: -44, archetype: .blackops, patrolRadius: 7, zoneName: "CHECKPOINT ARMORY"),
            EnemySpawnPoint(x: -35, z: -36, archetype: .boss, patrolRadius: 9, zoneName: "CHECKPOINT ARMORY"),
        ]
    }

    private func buildBuilding(
        id: String, name: String,
        minX: Float, maxX: Float, minZ: Float, maxZ: Float, wallH: Float,
        accent: SIMD3<Float>, interiorLight: SIMD3<Float>,
        doors: [(side: String, offset: Float, width: Float)]
    ) {
        let w = maxX - minX
        let d = maxZ - minZ
        let cx = (minX + maxX) * 0.5
        let cz = (minZ + maxZ) * 0.5
        let t: Float = 0.78

        // Interior tiled floor
        addBox(
            pos: SIMD3(cx, 0.14, cz), size: SIMD3(w - t * 0.5, 0.08, d - t * 0.5),
            material: .interior, color: SIMD3(0.66, 0.70, 0.76), roughness: 0.44, metallic: 0.12,
            clearcoat: 0.25, uvScale: 5.0, castsShadow: false
        )

        for side in ["north", "south", "east", "west"] {
            let door = doors.first { $0.side == side }
            let horiz = (side == "north" || side == "south")
            let totalLen = horiz ? w : d
            let fixedPos: Float = side == "north" ? minZ : (side == "south" ? maxZ : (side == "west" ? minX : maxX))
            let centerAxis = horiz ? cx : cz

            guard let dr = door else {
                if horiz { addWall(cx: cx, cz: fixedPos, w: w + t, d: t, h: wallH) }
                else { addWall(cx: fixedPos, cz: cz, w: t, d: d + t, h: wallH) }
                continue
            }

            let halfT = totalLen * 0.5
            let seg1 = (dr.offset - dr.width * 0.5) + halfT
            let seg2 = halfT - (dr.offset + dr.width * 0.5)

            if seg1 > 0.4 {
                let c1 = centerAxis - halfT + seg1 * 0.5
                if horiz { addWall(cx: c1, cz: fixedPos, w: seg1, d: t, h: wallH) }
                else { addWall(cx: fixedPos, cz: c1, w: t, d: seg1, h: wallH) }
            }
            if seg2 > 0.4 {
                let c2 = centerAxis + halfT - seg2 * 0.5
                if horiz { addWall(cx: c2, cz: fixedPos, w: seg2, d: t, h: wallH) }
                else { addWall(cx: fixedPos, cz: c2, w: t, d: seg2, h: wallH) }
            }

            // Glowing threshold strip so entrances read sharply in pouring rain
            let sx = horiz ? centerAxis + dr.offset : fixedPos
            let sz = horiz ? fixedPos : centerAxis + dr.offset
            addBox(
                pos: SIMD3(sx, 0.19, sz),
                size: SIMD3(horiz ? dr.width : 0.45, 0.04, horiz ? 0.45 : dr.width),
                material: .emissive, color: accent, emissive: accent * 1.35, castsShadow: false
            )
        }

        // Exterior glowing neon facade sign facing Deadlock Avenue
        let facingEast = cx < 0
        let neonX = facingEast ? maxX + 0.45 : minX - 0.45
        addBox(
            pos: SIMD3(neonX, wallH - 0.85, cz),
            size: SIMD3(0.22, 0.46, min(13.0, d * 0.45)),
            material: .emissive, color: accent, emissive: accent * 2.6, castsShadow: false
        )

        // Neon spill light onto wet boulevard + interior ambient light
        lights.append(MapPointLight(
            position: SIMD3(facingEast ? maxX + 2.2 : minX - 2.2, wallH - 0.6, cz),
            radius: 20, color: accent, baseIntensity: 14.0, strobeSpeed: 0, strobePhase: 0
        ))
        lights.append(MapPointLight(
            position: SIMD3(cx, wallH - 0.4, cz),
            radius: 25, color: interiorLight, baseIntensity: 14.5, strobeSpeed: 0, strobePhase: 0
        ))

        buildings.append(BuildingZone(
            id: id, name: name, minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ,
            wallH: wallH, accentColor: accent, roofOpacity: 0.92
        ))
    }

    private func buildStreetLamp(x: Float, z: Float, armDir: Float) {
        addBox(pos: SIMD3(x, 3.1, z), size: SIMD3(0.24, 6.2, 0.24),
               material: .solid, color: SIMD3(0.16, 0.19, 0.24), roughness: 0.45, metallic: 0.8)
        addBox(pos: SIMD3(x + armDir * 1.1, 6.1, z), size: SIMD3(2.3, 0.14, 0.14),
               material: .solid, color: SIMD3(0.16, 0.19, 0.24), roughness: 0.45, metallic: 0.8, castsShadow: false)
        let bulbX = x + armDir * 2.1
        addBox(pos: SIMD3(bulbX, 5.95, z), size: SIMD3(0.65, 0.18, 0.36),
               material: .emissive, color: SIMD3(1.0, 0.78, 0.40), emissive: SIMD3(2.8, 1.85, 0.75), castsShadow: false)

        lights.append(MapPointLight(
            position: SIMD3(bulbX, 5.6, z), radius: 26,
            color: SIMD3(1.0, 0.62, 0.24), baseIntensity: 19.0,
            strobeSpeed: 0, strobePhase: 0
        ))
        streetLampTips.append(SIMD3(bulbX, 5.8, z))
        addCollider(cx: x, cz: z, w: 0.4, d: 0.4, h: 6.0)
    }

    private enum VehicleType { case swat, police, van, sedan }

    private func buildVehicle(x: Float, z: Float, yaw: Float, type: VehicleType) {
        let (w, l, h, tint): (Float, Float, Float, SIMD3<Float>) = switch type {
        case .swat: (2.8, 6.4, 2.35, SIMD3(0.12, 0.15, 0.20))
        case .police: (2.1, 4.9, 1.5, SIMD3(0.13, 0.17, 0.24))
        case .van: (2.3, 5.4, 2.1, SIMD3(0.28, 0.30, 0.33))
        case .sedan: (2.0, 4.5, 1.38, SIMD3(0.26, 0.20, 0.20))
        }

        // Main chassis
        addBox(pos: SIMD3(x, h * 0.38, z), size: SIMD3(w, h * 0.62, l), yaw: yaw,
               material: .solid, color: tint, roughness: 0.30, metallic: 0.65, clearcoat: 0.8)
        // Upper glass cabin
        addBox(pos: SIMD3(x, h * 0.82, z), size: SIMD3(w * 0.86, h * 0.44, l * (type == .sedan || type == .police ? 0.52 : 0.78)),
               yaw: yaw, material: .solid, color: SIMD3(0.06, 0.08, 0.12), roughness: 0.12, metallic: 0.85, clearcoat: 1.0)

        let fwd = SIMD3<Float>(sinf(yaw), 0, cosf(yaw))
        let right = SIMD3<Float>(cosf(yaw), 0, -sinf(yaw))

        // Glowing headlights & crimson tail lights
        for side: Float in [-0.32, 0.32] {
            let hlPos = SIMD3(x, 0.68, z) + fwd * (l * 0.51) + right * (w * side)
            addBox(pos: hlPos, size: SIMD3(0.36, 0.16, 0.14), yaw: yaw,
                   material: .emissive, color: SIMD3(1, 0.94, 0.8), emissive: SIMD3(2.4, 2.1, 1.5), castsShadow: false)
            let tlPos = SIMD3(x, 0.72, z) - fwd * (l * 0.51) + right * (w * side)
            addBox(pos: tlPos, size: SIMD3(0.42, 0.16, 0.14), yaw: yaw,
                   material: .emissive, color: SIMD3(1, 0.12, 0.18), emissive: SIMD3(2.6, 0.25, 0.35), castsShadow: false)
        }

        // Flashing SWAT & Police emergency strobe lightbars!
        if type == .swat || type == .police {
            let phase: Float = type == .swat ? 0.0 : 1.7
            let p1 = SIMD3(x, h + 0.22, z) - right * 0.45
            let p2 = SIMD3(x, h + 0.22, z) + right * 0.45
            addBox(pos: p1, size: SIMD3(0.62, 0.18, 0.28), yaw: yaw,
                   material: .emissive, color: SIMD3(1, 0.12, 0.18), emissive: SIMD3(3.0, 0.2, 0.3), castsShadow: false)
            let c2 = type == .swat ? SIMD3<Float>(1.0, 0.56, 0.06) : SIMD3<Float>(0.18, 0.72, 1.0)
            addBox(pos: p2, size: SIMD3(0.62, 0.18, 0.28), yaw: yaw,
                   material: .emissive, color: c2, emissive: c2 * 2.8, castsShadow: false)

            lights.append(MapPointLight(position: p1 + SIMD3(0, 0.5, 0), radius: 17, color: SIMD3(1, 0.10, 0.18),
                                        baseIntensity: 18, strobeSpeed: 6.8, strobePhase: phase))
            lights.append(MapPointLight(position: p2 + SIMD3(0, 0.5, 0), radius: 17, color: c2,
                                        baseIntensity: 18, strobeSpeed: 6.8, strobePhase: phase + .pi))
        }

        let c = abs(cosf(yaw))
        let s = abs(sinf(yaw))
        addCollider(cx: x, cz: z, w: (w * c + l * s) * 0.9, d: (w * s + l * c) * 0.9, h: h)
    }

    private func buildContainer(x: Float, z: Float, yaw: Float, tint: SIMD3<Float>) {
        addBox(pos: SIMD3(x, 1.4, z), size: SIMD3(2.8, 2.8, 6.8), yaw: yaw,
               material: .metal, color: tint, roughness: 0.45, metallic: 0.72, uvScale: 2.0)
        let c = abs(cosf(yaw))
        let s = abs(sinf(yaw))
        addCollider(cx: x, cz: z, w: 2.8 * c + 6.8 * s, d: 2.8 * s + 6.8 * c, h: 2.8)
    }

    private func buildJerseyBarrier(x: Float, z: Float, yaw: Float) {
        addBox(pos: SIMD3(x, 0.54, z), size: SIMD3(3.4, 1.08, 0.72), yaw: yaw,
               material: .concrete, color: SIMD3(0.62, 0.65, 0.70), roughness: 0.85, uvScale: 1.0)
        addBox(pos: SIMD3(x, 0.90, z), size: SIMD3(3.44, 0.22, 0.75), yaw: yaw,
               material: .hazard, color: SIMD3(1, 1, 1), roughness: 0.6, uvScale: 2.0, castsShadow: false)
        let c = abs(cosf(yaw))
        let s = abs(sinf(yaw))
        addCollider(cx: x, cz: z, w: 3.4 * c + 0.72 * s, d: 3.4 * s + 0.72 * c, h: 1.1)
    }

    private func addCrateProp(cx: Float, cz: Float, w: Float, d: Float, h: Float, mat: SurfaceMaterialKind) {
        let tint: SIMD3<Float> = mat == .wood ? SIMD3(0.32, 0.20, 0.14) : SIMD3(0.65, 0.70, 0.76)
        addBox(pos: SIMD3(cx, h * 0.5 + 0.16, cz), size: SIMD3(w, h, d),
               material: mat, color: tint, roughness: mat == .metal ? 0.42 : 0.78, metallic: mat == .metal ? 0.7 : 0.1)
        addCollider(cx: cx, cz: cz, w: w, d: d, h: h + 0.16)
    }

    private func spawnInitialLootContainers() {
        let specs: [(String, LootContainerKind, Float, Float, [(String, Int)])] = [
            ("CONVOY TACTICAL CASE", .weaponsCase, 1.8, 4.4, [("intel_blackbox", 1), ("ammo_pack", 2), ("ord_frag", 2), ("med_ifak", 1)]),
            ("MERIDIAN TRAUMA BAG", .medbag, -35, -10, [("med_ifak", 2), ("med_bandage", 3), ("med_stim", 2), ("val_vial", 1)]),
            ("MERIDIAN SERVER RACK", .crate, -24, -11, [("val_gpu", 1), ("intel_blackbox", 1), ("med_bandage", 2)]),
            ("KUROGANE VIP SAFE", .safe, 44, -12, [("val_crypto", 1), ("val_watch", 2), ("med_stim", 1)]),
            ("SYNDICATE STASH CRATE", .weaponsCase, 24, 10, [("wpn_spas12", 1), ("ammo_pack", 2), ("ord_frag", 2)]),
            ("ARMORY HEAVY LOCKER", .weaponsCase, -43, -33, [("wpn_mk18", 1), ("armor_ceramic", 1), ("ammo_pack", 2)]),
            ("ARMORY SUPPLY CRATE", .crate, -25, -48, [("ord_frag", 3), ("med_ifak", 2), ("val_gpu", 1)]),
            ("RESERVE VAULT BULLION SAFE", .safe, 43, -47, [("val_gold", 2), ("val_vial", 1), ("val_crypto", 1)]),
            ("ALLEY SUPPLY DROP", .crate, -28, 38, [("med_bandage", 3), ("ammo_pack", 2), ("val_watch", 1)]),
            ("EAST LOADING CRATE", .crate, 38, 28, [("wpn_mp7", 1), ("med_ifak", 1), ("val_watch", 1)]),
        ]
        for (name, kind, x, z, items) in specs {
            lootContainers.append(LootContainerData(
                id: UUID().uuidString,
                name: name,
                kind: kind,
                x: x,
                z: z,
                items: items.map { InventoryItem(defId: $0.0, qty: $0.1) },
                searched: false
            ))
        }
    }

    public func updateRoofs(dt: Float, playerX: Float, playerZ: Float) {
        for i in buildings.indices {
            let b = buildings[i]
            let inside = playerX > b.minX - 2.4 && playerX < b.maxX + 2.4 && playerZ > b.minZ - 2.4 && playerZ < b.maxZ + 2.4
            let target: Float = inside ? 0.0 : 0.92
            buildings[i].roofOpacity += (target - b.roofOpacity) * min(1.0, dt * 8.5)
        }
    }

    public func buildingAt(x: Float, z: Float) -> BuildingZone? {
        for b in buildings where x >= b.minX && x <= b.maxX && z >= b.minZ && z <= b.maxZ {
            return b
        }
        return nil
    }

    public func isIndoors(x: Float, z: Float) -> Bool {
        buildingAt(x: x, z: z) != nil
    }

    public func floorHeight(x: Float, z: Float) -> Float {
        if isIndoors(x: x, z: z) { return 0.185 }
        if abs(x) >= 14.0 { return 0.165 }
        return 0.01
    }

    public func zoneName(x: Float, z: Float) -> String {
        if let b = buildingAt(x: x, z: z) { return b.name }
        if abs(x) < 15 {
            if z > 24 { return "DEADLOCK AVE — SOUTH INSERTION" }
            if z > -16 { return "DEADLOCK AVE — CONVOY WRECKAGE" }
            return "DEADLOCK AVE — NORTH QUARANTINE"
        }
        return x < -15 ? "WEST ALLEY — SERVICE CORRIDOR" : "EAST ALLEY — BACKSTREETS"
    }

    public func resolveCircleCollisions(x: Float, z: Float, radius: Float) -> (x: Float, z: Float) {
        var rx = max(-bounds + radius, min(bounds - radius, x))
        var rz = max(-bounds + radius, min(bounds - radius, z))

        for _ in 0..<2 {
            for c in colliders {
                let cx = max(c.minX, min(rx, c.maxX))
                let cz = max(c.minZ, min(rz, c.maxZ))
                let dx = rx - cx
                let dz = rz - cz
                let dSq = dx * dx + dz * dz
                if dSq < radius * radius {
                    if dSq > 1e-6 {
                        let d = sqrtf(dSq)
                        let push = radius - d
                        rx += (dx / d) * push
                        rz += (dz / d) * push
                    } else {
                        let left = abs(rx - c.minX)
                        let right = abs(c.maxX - rx)
                        let top = abs(rz - c.minZ)
                        let bot = abs(c.maxZ - rz)
                        let m = min(min(left, right), min(top, bot))
                        if m == left { rx = c.minX - radius }
                        else if m == right { rx = c.maxX + radius }
                        else if m == top { rz = c.minZ - radius }
                        else { rz = c.maxZ + radius }
                    }
                }
            }
        }
        return (rx, rz)
    }

    public func raycastWalls(x1: Float, z1: Float, x2: Float, z2: Float) -> RaycastHit? {
        let dx = x2 - x1
        let dz = z2 - z1
        let total = hypotf(dx, dz)
        if total < 1e-5 { return nil }

        var bestT: Float = 1.01
        var bestNx: Float = 0
        var bestNz: Float = 0

        for c in colliders where c.blocksBullets {
            var tMin: Float = 0
            var tMax: Float = 1
            var nx: Float = 0
            var nz: Float = 0

            if abs(dx) < 1e-6 {
                if x1 < c.minX || x1 > c.maxX { continue }
            } else {
                let inv = 1.0 / dx
                var t1 = (c.minX - x1) * inv
                var t2 = (c.maxX - x1) * inv
                var sNx: Float = -1
                if t1 > t2 { swap(&t1, &t2); sNx = 1 }
                if t1 > tMin { tMin = t1; nx = sNx; nz = 0 }
                tMax = min(tMax, t2)
                if tMin > tMax { continue }
            }

            if abs(dz) < 1e-6 {
                if z1 < c.minZ || z1 > c.maxZ { continue }
            } else {
                let inv = 1.0 / dz
                var t1 = (c.minZ - z1) * inv
                var t2 = (c.maxZ - z1) * inv
                var sNz: Float = -1
                if t1 > t2 { swap(&t1, &t2); sNz = 1 }
                if t1 > tMin { tMin = t1; nx = 0; nz = sNz }
                tMax = min(tMax, t2)
                if tMin > tMax { continue }
            }

            if tMin >= 0 && tMin < bestT {
                bestT = tMin
                bestNx = nx
                bestNz = nz
            }
        }

        if bestT <= 1.0 {
            return RaycastHit(x: x1 + dx * bestT, z: z1 + dz * bestT, nx: bestNx, nz: bestNz, dist: total * bestT)
        }
        return nil
    }
}
