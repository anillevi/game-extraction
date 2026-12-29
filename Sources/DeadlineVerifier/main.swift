import CoreGraphics
import DeadlineCore
import Foundation
import ImageIO
import UniformTypeIdentifiers
import simd

struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String = "Assertion failed", file: String = #fileID, line: Int = #line) throws {
    if !condition() {
        throw TestFailure(message: "\(file):\(line) — \(message)")
    }
}

func makeTempStore(_ tag: String) -> ProfileStore {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("deadline_\(tag)_\(UUID().uuidString).json")
    return ProfileStore(storageURL: url)
}

func savePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw TestFailure(message: "Failed to create PNG destination at \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw TestFailure(message: "Failed to finalize PNG at \(url.path)")
    }
}

func computeImageStats(_ image: CGImage) -> (avgLum: Double, avgR: Double, avgG: Double, avgB: Double, nonBlack: Double) {
    let w = image.width
    let h = image.height
    var rgba = [UInt8](repeating: 0, count: w * h * 4)
    rgba.withUnsafeMutableBytes { ptr in
        if let ctx = CGContext(
            data: ptr.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }
    var lum = 0.0, rS = 0.0, gS = 0.0, bS = 0.0
    var nb = 0
    let n = w * h
    for i in 0..<n {
        let r = Double(rgba[i * 4]) / 255.0
        let g = Double(rgba[i * 4 + 1]) / 255.0
        let b = Double(rgba[i * 4 + 2]) / 255.0
        let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
        lum += l; rS += r; gS += g; bS += b
        if l > 0.03 { nb += 1 }
    }
    return (lum / Double(n), rS / Double(n), gS / Double(n), bS / Double(n), Double(nb) / Double(n))
}

var passed = 0
var failed = 0

@MainActor
func runTest(_ name: String, _ body: () throws -> Void) {
    do {
        try body()
        print("  [PASS] \(name)")
        passed += 1
    } catch {
        print("  [FAIL] \(name): \(error)")
        failed += 1
    }
}

print("=== DEADLINE: SECTOR 09 — NATIVE MACOS & METAL 3 VERIFICATION SUITE ===")

runTest("1. All 11 Nano Banana 3 art plates, textures & icon bundle cleanly") {
    let required = [
        "asphalt.jpg", "concrete_wall.jpg", "interior_floor.jpg", "metal_industrial.jpg",
        "key_art.jpg", "app_icon.jpg",
        "plate_insertion.jpg", "plate_crazy88.jpg", "plate_warden.jpg",
        "plate_extract.jpg", "plate_kia.jpg",
    ]
    for file in required {
        try expect(ResourceLocator.artURL(named: file) != nil, "Missing resource: \(file)")
    }
}

runTest("2. Sector 09 map geometry, floor heights, collisions, raycasting & cutaway roofs") {
    let map = Sector09Map()
    try expect(map.buildings.count == 4, "Expected 4 enterable buildings")
    try expect(map.extracts.count == 3, "Expected 3 extract zones")
    try expect(map.loreTerminals.count == 4, "Expected 4 lore terminals")
    try expect(map.lootContainers.count == 10, "Expected 10 world loot containers")
    try expect(map.enemySpawns.count == 17, "Expected 17 enemy spawns")

    try expect(map.floorHeight(x: 0, z: 30) < 0.05, "Asphalt floor height wrong")
    try expect(map.floorHeight(x: 16, z: 30) > 0.15, "Sidewalk floor height wrong")
    try expect(map.floorHeight(x: 32, z: -2) > 0.18, "Interior floor height wrong")
    try expect(map.isIndoors(x: 32, z: -2), "Expected inside Kurogane Club")
    try expect(!map.isIndoors(x: 0, z: 50), "Expected outdoors on boulevard")

    let clamped = map.resolveCircleCollisions(x: 200, z: -200, radius: 0.5)
    try expect(clamped.x <= map.bounds && clamped.z >= -map.bounds, "Perimeter clamp failed")

    let hit = map.raycastWalls(x1: 10, z1: -12, x2: 28, z2: -12)
    try expect(hit != nil, "Expected raycast hit against Kurogane west wall")
    try expect(abs((hit?.x ?? 0) - 18.0) < 1.0, "Raycast hit X inaccurate: \(hit?.x ?? -999)")

    try expect(map.buildings.first { $0.id == "kurogane" }!.roofOpacity > 0.8, "Roof should start opaque")
    for _ in 0..<40 { map.updateRoofs(dt: 0.05, playerX: 32, playerZ: -2) }
    try expect(map.buildings.first { $0.id == "kurogane" }!.roofOpacity < 0.08, "Roof did not fade on entry")
}

runTest("3. Gunplay ballistics, Crazy 88 gore decals, Katana cleave & corpse looting") {
    let store = makeTempStore("combat")
    let audio = SpatialAudioEngine()
    let sim = CombatSimulation(store: store, audio: audio)
    sim.startRaid(emitTransition: false)

    // Test weapon firing & mag decrement
    let magBefore = sim.magAmmo[sim.activeWeaponId]!
    try expect(sim.tryFirePlayerWeapon(), "Player weapon failed to fire")
    try expect(sim.magAmmo[sim.activeWeaponId]! == magBefore - 1, "Mag ammo did not decrement")
    try expect(!sim.bullets.isEmpty, "No bullet spawned")

    // Test lethal Katana cleave & Crazy 88 gore burst + corpse rig spawn
    sim.enemies[0].x = 0
    sim.enemies[0].z = 51.8
    sim.enemies[0].hp = 70
    sim.enemies[0].armor = 0
    sim.playerX = 0
    sim.playerZ = 54.0
    sim.playerYaw = .pi

    let containersBefore = sim.map.lootContainers.count
    let chargeBefore = sim.overdriveCharge
    sim.performKatanaSlash()

    try expect(sim.enemies[0].state == .dead, "Enemy should be killed by Katana cleave")
    try expect(sim.raidKills == 1 && sim.katanaKills == 1, "Kill counters wrong")
    try expect(sim.overdriveCharge > chargeBefore, "Overdrive charge did not increase")
    try expect(sim.decals.count >= 2, "Expected blood splatter + expanding pool decals")
    try expect(!sim.pendingParticles.isEmpty, "Expected Crazy 88 GPU droplets queued")
    try expect(sim.map.lootContainers.count == containersBefore + 1, "Lootable corpse not created")

    let corpse = sim.map.lootContainers.last!
    try expect(corpse.kind == .corpse, "Expected corpse container")
    let taken = sim.lootAll(containerId: corpse.id)
    try expect(taken > 0 && sim.map.lootContainers.last!.items.isEmpty, "Corpse lootAll failed")
    sim.stopRaid()
}

runTest("4. Katana slash deflects incoming enemy bullets cleanly") {
    let store = makeTempStore("deflect")
    let audio = SpatialAudioEngine()
    let sim = CombatSimulation(store: store, audio: audio)
    sim.startRaid(emitTransition: false)
    sim.hp = 100
    sim.armor = 0
    sim.performKatanaSlash()
    try expect(sim.katanaDeflectWindow > 0.1, "Deflect window not open")

    sim.bullets.append(BulletProjectile(
        x: sim.playerX, y: 1.15, z: sim.playerZ - 0.7,
        vx: 0, vz: 60, damage: 45, armorPen: 0.5,
        fromPlayer: false, heavy: false, color: SIMD3(1, 0, 0),
        life: 0, maxLife: 1.0
    ))
    sim.step(rawDt: 0.02, input: InputState())
    try expect(sim.hp == 100, "Player took damage despite katana deflect window")
    try expect(sim.bullets.isEmpty, "Deflected bullet was not consumed")
    sim.stopRaid()
}

runTest("5. Bleed/bandage healing, grenades, Nano Banana 3 transitions & extraction flow") {
    let store = makeTempStore("extract")
    let audio = SpatialAudioEngine()
    let sim = CombatSimulation(store: store, audio: audio)

    final class Collector: @unchecked Sendable {
        var plates: [TransitionPlateKind] = []
        var completed: RaidSummary? = nil
    }
    let collector = Collector()
    sim.events.onTransitionPlate = { k, _ in collector.plates.append(k) }
    sim.events.onRaidComplete = { s, _ in collector.completed = s }

    sim.startRaid(emitTransition: true)
    try expect(collector.plates.contains(.insertion), "Insertion transition did not fire")

    // Heavy bleed drains HP -> Bandage stops bleed & restores HP
    sim.hp = 60
    sim.bleeding = .heavy
    sim.step(rawDt: 0.05, input: InputState())
    try expect(sim.hp < 60, "Bleed did not drain HP")

    sim.startHealing(type: "bandage")
    for _ in 0..<40 { sim.step(rawDt: 0.05, input: InputState()) }
    try expect(sim.bleeding == .none && sim.hp > 60, "Bandage did not seal bleed & heal")

    // Grenade detonation kills nearby enemy
    sim.enemies[1].x = 4; sim.enemies[1].z = 40; sim.enemies[1].hp = 90
    sim.detonateGrenade(gx: 4, gz: 41)
    try expect(sim.enemies[1].state == .dead, "Grenade blast failed to kill hostile")

    // Enter Kurogane Club -> Crazy 88 Breach plate & Noir Overdrive engage!
    sim.playerX = 30; sim.playerZ = 0
    for _ in 0..<4 { sim.step(rawDt: 0.03, input: InputState()) }
    try expect(collector.plates.contains(.crazy88Breach), "Crazy 88 breach transition did not fire")
    try expect(sim.overdriveActive, "Overdrive did not activate on Kurogane breach")

    // Hold inside North Tunnel Extraction zone for 6+ seconds
    let ext = sim.map.extracts[0]
    sim.playerX = ext.x; sim.playerZ = ext.z
    for _ in 0..<140 {
        if !sim.active { break }
        sim.step(rawDt: 0.05, input: InputState())
    }
    try expect(collector.completed?.extracted == true, "Extraction did not complete")
    try expect(collector.plates.contains(.extractionSuccess), "Extraction victory plate did not fire")
    try expect(store.profile.extractions == 1, "Extraction count not persisted")
}

runTest("6. Native macOS ProfileStore JSON persistence, trader economy & hideout upgrades") {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("deadline_persist_\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: url) }

    let s1 = ProfileStore(storageURL: url)
    let startCash = s1.profile.cash
    try expect(s1.buyItem(defId: "med_ifak"), "Trader buy failed")
    try expect(s1.profile.cash == startCash - GameCatalog.items["med_ifak"]!.value, "Cash deduction mismatch")
    try expect(s1.upgradeHideout(id: "medStation"), "Hideout upgrade failed")
    try expect(s1.profile.hideout.medStation == 1, "Hideout level not incremented")

    let s2 = ProfileStore(storageURL: url)
    try expect(s2.profile.cash == s1.profile.cash, "Persisted cash mismatch")
    try expect(s2.profile.hideout.medStation == 1, "Persisted hideout level mismatch")
}

runTest("7. Live Apple M4 Metal 3 shaders, GPU compute rain/gore & Photoreal + Noir-Crimson renders") {
    let store = makeTempStore("metal")
    let audio = SpatialAudioEngine()
    let input = NativeInputManager()
    let sim = CombatSimulation(store: store, audio: audio)
    let renderer = try MetalRenderer(simulation: sim, input: input)

    sim.startRaid(emitTransition: false)
    // Stage dramatic action frame on Deadlock Avenue facing the flashing SWAT convoy & Kurogane neon!
    sim.playerX = 1.5
    sim.playerZ = 10.5
    sim.playerYaw = .pi - 0.16
    sim.cameraTarget = SIMD3(1.5, 0.5, 5.5)
    sim.cameraPos = SIMD3(1.5, 19.2, 5.5 + 19.2 * 0.58)
    sim.flashlightOn = true

    sim.enemies[0].x = 0.7
    sim.enemies[0].z = 7.9
    sim.enemies[0].hp = 60
    sim.enemies[0].armor = 0
    sim.performKatanaSlash()
    sim.tryFirePlayerWeapon()
    for _ in 0..<6 { sim.step(rawDt: 0.016, input: InputState()) }

    guard let imgPhoto = renderer.renderOffscreenSnapshot(width: 1280, height: 720, overdriveOverride: 0.0) else {
        throw TestFailure(message: "Photoreal Metal render returned nil")
    }
    let stPhoto = computeImageStats(imgPhoto)
    print(String(format: "         Photoreal stats: lum=%.3f nonBlack=%.1f%% RGB=(%.3f, %.3f, %.3f)",
                 stPhoto.avgLum, stPhoto.nonBlack * 100, stPhoto.avgR, stPhoto.avgG, stPhoto.avgB))
    try expect(stPhoto.avgLum > 0.05 && stPhoto.nonBlack > 0.65, "Photoreal frame unexpectedly dark/blank")

    guard let imgNoir = renderer.renderOffscreenSnapshot(width: 1280, height: 720, overdriveOverride: 1.0) else {
        throw TestFailure(message: "Noir-Crimson Metal render returned nil")
    }
    let stNoir = computeImageStats(imgNoir)
    print(String(format: "         Noir-Overdrive : lum=%.3f nonBlack=%.1f%% RGB=(%.3f, %.3f, %.3f)",
                 stNoir.avgLum, stNoir.nonBlack * 100, stNoir.avgR, stNoir.avgG, stNoir.avgB))
    try expect(stNoir.avgLum > 0.04 && stNoir.nonBlack > 0.45, "Noir frame unexpectedly dark/blank")

    try savePNG(imgPhoto, to: URL(fileURLWithPath: "/tmp/deadline_metal_photoreal.png"))
    try savePNG(imgNoir, to: URL(fileURLWithPath: "/tmp/deadline_metal_noir_overdrive.png"))
    sim.stopRaid()
}

print("=== RESULT: \(passed) PASSED, \(failed) FAILED ===")
if failed > 0 { exit(1) }
