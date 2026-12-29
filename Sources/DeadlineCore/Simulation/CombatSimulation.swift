import Foundation
import simd

public enum EnemyAIState: String, Sendable {
    case patrol
    case alert
    case combat
    case dead
}

public struct EnemyActor: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let archetype: EnemyArchetype
    public var x: Float
    public var z: Float
    public var yaw: Float
    public let radius: Float
    public var hp: Float
    public let maxHp: Float
    public var armor: Float
    public let weaponId: WeaponId
    public let moveSpeed: Float
    public let aggroRange: Float
    public var state: EnemyAIState
    public let homeX: Float
    public let homeZ: Float
    public let patrolRadius: Float
    public var patrolTargetX: Float
    public var patrolTargetZ: Float
    public var lastKnownPlayerX: Float
    public var lastKnownPlayerZ: Float
    public var alertTimer: Float
    public var fireCooldown: Float
    public var strafeDir: Float
    public var strafeTimer: Float
    public var walkPhase: Float
    public var hitFlashTimer: Float
    public let hasFlashlight: Bool
    public let scale: Float
}

public struct BulletProjectile: Sendable {
    public var x: Float
    public var y: Float
    public var z: Float
    public let vx: Float
    public let vz: Float
    public let damage: Float
    public let armorPen: Float
    public let fromPlayer: Bool
    public let heavy: Bool
    public let color: SIMD3<Float>
    public var life: Float
    public let maxLife: Float

    public init(
        x: Float, y: Float, z: Float, vx: Float, vz: Float,
        damage: Float, armorPen: Float, fromPlayer: Bool, heavy: Bool,
        color: SIMD3<Float>, life: Float, maxLife: Float
    ) {
        self.x = x; self.y = y; self.z = z; self.vx = vx; self.vz = vz
        self.damage = damage; self.armorPen = armorPen; self.fromPlayer = fromPlayer
        self.heavy = heavy; self.color = color; self.life = life; self.maxLife = maxLife
    }
}

public struct GrenadeProjectile: Sendable {
    public var x: Float
    public var y: Float
    public var z: Float
    public var vx: Float
    public var vy: Float
    public var vz: Float
    public var fuse: Float
}

public struct GunfireBlip: Sendable {
    public let x: Float
    public let z: Float
    public var age: Float
}

public struct SimulationEvents: Sendable {
    public var onKillFeed: @Sendable (String, UInt32) -> Void = { _, _ in }
    public var onTransitionPlate: @Sendable (TransitionPlateKind, Double) -> Void = { _, _ in }
    public var onOpenLoot: @Sendable (LootContainerData) -> Void = { _ in }
    public var onOpenLore: @Sendable (String) -> Void = { _ in }
    public var onRaidComplete: @Sendable (RaidSummary, [InventoryItem]) -> Void = { _, _ in }

    public init() {}
}

public final class CombatSimulation: @unchecked Sendable {
    public let store: ProfileStore
    public let audio: SpatialAudioEngine
    public var events = SimulationEvents()

    public private(set) var map = Sector09Map()
    public private(set) var active = false
    public var paused = false

    // Player state
    public var playerX: Float = 0
    public var playerZ: Float = 54
    public var playerYaw: Float = .pi
    public let playerRadius: Float = 0.52
    public var hp: Float = 100
    public var maxHp: Float = 100
    public var armor: Float = 60
    public var maxArmor: Float = 60
    public var armorReduction: Float = 0.42
    public var stamina: Float = 100
    public var bleeding: BleedSeverity = .none
    public var bleedTickAccum: Float = 0
    public var stimTimer: Float = 0
    public var walkPhase: Float = 0
    public var footstepAccum: Float = 0

    // Innovative Stylistic "Noir-Crimson Overdrive" (Kill Bill mode!)
    public var overdriveCharge: Float = 0.25 // 0..1
    public var overdriveActive = false
    public var overdriveBlend: Float = 0.0   // Smoothly animated 0..1 for Metal post-process shader!
    public var katanaDeflectWindow: Float = 0.0
    public var triggeredKuroganePlate = false
    public var triggeredWardenPlate = false

    // Weapons & inventory
    public var activePrimary = true
    public var primaryWeaponId: WeaponId = .m4a1
    public var secondaryWeaponId: WeaponId = .deagle
    public var magAmmo: [WeaponId: Int] = [:]
    public var reserveAmmo: Int = 150
    public var fireCooldown: Float = 0
    public var reloading = false
    public var reloadElapsed: Float = 0
    public var reloadTotal: Float = 1.7
    public var flashlightOn = true
    public var meleeCooldown: Float = 0
    public var laserEndDist: Float = 24.0
    public var raidBackpack: [InventoryItem] = []
    public let maxBackpackSlots = 16

    // Healing channel
    public var healingType: String? = nil
    public var healingLabel: String? = nil
    public var healingElapsed: Float = 0
    public var healingDuration: Float = 1.5

    // Dynamic FX & Gore
    public var enemies: [EnemyActor] = []
    public var bullets: [BulletProjectile] = []
    public var grenades: [GrenadeProjectile] = []
    public var decals: [WorldDecal] = []
    public var slashArcs: [SlashArcEffect] = []
    public var fountains: [ArterialFountain] = []
    public var pendingParticles: [ParticleSpawnRequest] = []
    public var gunfireBlips: [GunfireBlip] = []

    public var muzzleLightPos = SIMD3<Float>(0, 1.3, 54)
    public var muzzleLightIntensity: Float = 0
    public var muzzleFlashTimer: Float = 0

    // Camera state
    public var cameraPos = SIMD3<Float>(0, 20.5, 66)
    public var cameraTarget = SIMD3<Float>(0, 0.5, 54)
    public var camHeight: Float = 20.5
    public var camShake: Float = 0
    public var recoilOffset = SIMD2<Float>(0, 0)
    public var damageFlash: Float = 0
    public var hitstopTimer: Float = 0
    public var lastInvViewProj = matrix_identity_float4x4

    // Raid progression stats
    public var raidElapsedSec: Float = 0
    public let raidLimitSec: Float = 600
    public var extractTimer: Float = 0
    public let extractDuration: Float = 6.0
    public var extractPingAccum: Float = 0
    public var raidKills = 0
    public var raidHeadshots = 0
    public var katanaKills = 0
    public var bossKilled = false
    public var currentFps = 60

    private let maxDecals = 280
    private var smokeEmitAccum: Float = 0

    public init(store: ProfileStore, audio: SpatialAudioEngine) {
        self.store = store
        self.audio = audio
    }

    public var activeWeaponId: WeaponId {
        activePrimary ? primaryWeaponId : secondaryWeaponId
    }

    public var activeWeaponStats: WeaponStats {
        GameCatalog.weapons[activeWeaponId]!
    }

    public func startRaid(emitTransition: Bool = true) {
        let p = store.profile
        map = Sector09Map()
        enemies.removeAll()
        bullets.removeAll()
        grenades.removeAll()
        decals.removeAll()
        slashArcs.removeAll()
        fountains.removeAll()
        pendingParticles.removeAll()
        gunfireBlips.removeAll()

        maxHp = Float(100 + p.hideout.medStation * 15)
        hp = maxHp
        stamina = 100
        bleeding = .none
        bleedTickAccum = 0
        stimTimer = 0
        healingType = nil
        healingLabel = nil

        if let aId = p.equippedArmorId, let aDef = GameCatalog.items[aId] {
            maxArmor = aDef.armorMax ?? 0
            armor = maxArmor
            armorReduction = aDef.armorReduction ?? 0.4
        } else {
            maxArmor = 0; armor = 0; armorReduction = 0
        }

        primaryWeaponId = p.equippedWeaponId
        secondaryWeaponId = p.secondaryWeaponId
        activePrimary = true

        raidBackpack = p.backpack
        reserveAmmo = 120
        raidBackpack.removeAll { item in
            if item.defId == "ammo_pack" {
                reserveAmmo += item.qty * 60
                return true
            }
            return false
        }

        for w in WeaponId.allCases {
            magAmmo[w] = GameCatalog.weapons[w]!.magSize
        }

        reloading = false
        flashlightOn = true
        meleeCooldown = 0
        overdriveCharge = 0.35
        overdriveActive = (p.settings.visualStyle == .noirCrimson)
        overdriveBlend = overdriveActive ? 1.0 : 0.0
        triggeredKuroganePlate = false
        triggeredWardenPlate = false

        playerX = 0
        playerZ = 54
        playerYaw = .pi
        cameraTarget = SIMD3(0, 0.5, 51)
        cameraPos = SIMD3(0, camHeight, 51 + camHeight * 0.58)
        camShake = 0
        recoilOffset = .zero
        damageFlash = 0
        hitstopTimer = 0

        raidElapsedSec = 0
        extractTimer = 0
        extractPingAccum = 0
        raidKills = 0
        raidHeadshots = 0
        katanaKills = 0
        bossKilled = false

        spawnEnemies()
        audio.setVolume(p.settings.masterVolume, muted: p.settings.muted)
        audio.startAmbience()

        active = true
        paused = false

        events.onKillFeed("INSERTED INTO SECTOR 09 — DEADLOCK AVENUE", 0xF59E0B)
        events.onKillFeed("PRESS [V]/RMB FOR KATANA · [B] NOIR OVERDRIVE · EXTRACT AT EMERALD FLARES", 0x38BDF8)
        if emitTransition {
            events.onTransitionPlate(.insertion, 1.85)
        }
    }

    public func stopRaid() {
        active = false
        paused = false
        audio.stopAmbience()
    }

    private func spawnEnemies() {
        for sp in map.enemySpawns {
            let isBoss = sp.archetype == .boss
            let isBlackOps = sp.archetype == .blackops
            let isSyndicate = sp.archetype == .syndicate

            let wId: WeaponId = isBoss ? .mk18 : (isBlackOps ? .m4a1 : (isSyndicate ? (Bool.random() ? .spas12 : .mp7) : (Bool.random() ? .mp7 : .deagle)))
            let maxHp: Float = isBoss ? 360 : (isBlackOps ? 135 : (isSyndicate ? 105 : 75))
            let arm: Float = isBoss ? 120 : (isBlackOps ? 55 : (isSyndicate ? 25 : 0))
            let spd: Float = isBoss ? 3.9 : (isSyndicate ? 5.6 : (isBlackOps ? 4.8 : 4.4))
            let label = isBoss ? "THE WARDEN [BOSS]" : (isBlackOps ? "BLACK-OPS CONTRACTOR" : (isSyndicate ? "SYNDICATE ENFORCER" : "STREET SCAV"))

            enemies.append(EnemyActor(
                id: UUID().uuidString,
                name: label,
                archetype: sp.archetype,
                x: sp.x,
                z: sp.z,
                yaw: Float.random(in: 0..<(Float.pi * 2)),
                radius: isBoss ? 0.68 : 0.50,
                hp: maxHp,
                maxHp: maxHp,
                armor: arm,
                weaponId: wId,
                moveSpeed: spd,
                aggroRange: isBoss ? 29 : (isBlackOps ? 26 : 22),
                state: .patrol,
                homeX: sp.x,
                homeZ: sp.z,
                patrolRadius: sp.patrolRadius,
                patrolTargetX: sp.x,
                patrolTargetZ: sp.z,
                lastKnownPlayerX: sp.x,
                lastKnownPlayerZ: sp.z,
                alertTimer: 0,
                fireCooldown: Float.random(in: 0.4...1.0),
                strafeDir: Bool.random() ? 1 : -1,
                strafeTimer: 1.5,
                walkPhase: Float.random(in: 0...6),
                hitFlashTimer: 0,
                hasFlashlight: isBlackOps || isBoss,
                scale: isBoss ? 1.28 : 1.0
            ))
        }
    }

    public func step(rawDt: Float, input: InputState) {
        guard active, !paused else { return }
        let clampedDt = min(0.05, max(0.0001, rawDt))

        if hitstopTimer > 0 {
            hitstopTimer = max(0, hitstopTimer - clampedDt)
            return
        }

        // Stylistic Noir-Crimson Overdrive smooth time dilation (0.76x tactical focus!)
        let timeScale: Float = (overdriveActive && store.profile.settings.visualStyle != .photorealNight) ? 0.78 : 1.0
        let dt = clampedDt * timeScale

        raidElapsedSec += clampedDt
        if raidElapsedSec >= raidLimitSec {
            finishRaid(extracted: false, cause: "MIA — SECTOR FIREBOMBING TIMER EXPIRED")
            return
        }

        // Update Noir-Crimson Overdrive state & shader crossfade
        updateOverdrive(clampedDt: clampedDt, togglePressed: input.overdriveJustPressed)

        // Player aim & movement
        updatePlayer(dt: dt, clampedDt: clampedDt, input: input)
        updateBullets(dt: dt)
        updateGrenades(dt: dt)
        updateEnemies(dt: dt)
        updateGoreAndEffects(dt: dt)
        map.updateRoofs(dt: clampedDt, playerX: playerX, playerZ: playerZ)
        updateCamera(dt: clampedDt, input: input)

        // Extraction emerald smoke emission
        smokeEmitAccum += clampedDt
        if smokeEmitAccum > 0.08 {
            smokeEmitAccum = 0
            for ext in map.extracts {
                pendingParticles.append(ParticleSpawnRequest(
                    position: SIMD3(ext.x + Float.random(in: -0.5...0.5), 0.35, ext.z + Float.random(in: -0.5...0.5)),
                    size: 0.35,
                    velocity: SIMD3(Float.random(in: -0.3...0.3), Float.random(in: 1.6...2.6), Float.random(in: -0.3...0.3)),
                    color: SIMD3(0.08, 1.0, 0.56),
                    maxLife: 2.2,
                    type: 3.0,
                    floorY: 0.1,
                    bounce: 0
                ))
            }
        }

        // Decay gunfire radar blips
        for i in stride(from: gunfireBlips.count - 1, through: 0, by: -1) {
            gunfireBlips[i].age += clampedDt
            if gunfireBlips[i].age > 3.2 { gunfireBlips.remove(at: i) }
        }

        if muzzleFlashTimer > 0 {
            muzzleFlashTimer -= clampedDt
            if muzzleFlashTimer <= 0 { muzzleLightIntensity = 0 }
        }

        if damageFlash > 0.001 {
            damageFlash = max(0, damageFlash - clampedDt * 2.1)
        }
    }

    private func updateOverdrive(clampedDt: Float, togglePressed: Bool) {
        let style = store.profile.settings.visualStyle
        if togglePressed {
            if overdriveActive {
                overdriveActive = false
                audio.playUiClick()
            } else if overdriveCharge >= 0.30 || style == .noirCrimson {
                overdriveActive = true
                audio.playOverdriveTrigger()
                events.onKillFeed("NOIR-CRIMSON OVERDRIVE ENGAGED!", 0xFF1E38)
            } else {
                events.onKillFeed("OVERDRIVE REQUIRES 30% CHARGE (KILL OR KATANA)", 0x94A3B8)
            }
        }

        if style == .noirCrimson {
            overdriveActive = true
        } else if style == .photorealNight {
            overdriveActive = false
        } else if overdriveActive {
            overdriveCharge = max(0, overdriveCharge - clampedDt * 0.11)
            if overdriveCharge <= 0.001 {
                overdriveActive = false
                events.onKillFeed("OVERDRIVE DEPLETED", 0x94A3B8)
            }
        }

        let targetBlend: Float = (style == .noirCrimson || (style == .dynamicAuto && overdriveActive)) ? 1.0 : 0.0
        overdriveBlend += (targetBlend - overdriveBlend) * min(1.0, clampedDt * 4.5)
    }

    private func updatePlayer(dt: Float, clampedDt: Float, input: InputState) {
        // Aiming (Mouse unproject OR Native GameController right stick!)
        if input.usingGamepadAim {
            playerYaw = atan2f(input.gamepadAimDir.x, input.gamepadAimDir.y)
        } else {
            let worldAim = SimdMath.unprojectToGroundPlane(
                ndcX: input.mouseNDC.x, ndcY: input.mouseNDC.y, invViewProj: lastInvViewProj, planeY: 0.8
            )
            let dx = worldAim.x - playerX
            let dz = worldAim.z - playerZ
            if hypotf(dx, dz) > 0.05 {
                playerYaw = atan2f(dx, dz)
            }
        }

        // Actions
        if input.flashlightJustPressed {
            flashlightOn.toggle()
            audio.playUiClick()
        }
        if input.swapJustPressed {
            activePrimary.toggle()
            reloading = false
            audio.playReload(done: true)
        }
        if input.reloadJustPressed { startReload() }
        if input.bandageJustPressed { startHealing(type: "bandage") }
        if input.ifakJustPressed { startHealing(type: "ifak") }
        if input.stimJustPressed { startHealing(type: "stim") }
        if input.grenadeJustPressed { throwGrenade(input: input) }
        if input.katanaJustPressed { performKatanaSlash() }
        if input.interactJustPressed { tryInteract() }

        // Movement
        let moveLen = hypotf(input.moveX, input.moveZ)
        let moving = moveLen > 0.05
        let sprinting = input.sprint && moving && healingType == nil && stamina > 5

        if sprinting {
            stamina = max(0, stamina - (stimTimer > 0 ? 11 : 22) * dt)
        } else {
            stamina = min(100, stamina + (stimTimer > 0 ? 34 : 16) * dt)
        }

        var speed: Float = sprinting ? 9.8 : 6.2
        if stimTimer > 0 {
            speed *= 1.28
            stimTimer = max(0, stimTimer - dt)
        }
        if overdriveActive { speed *= 1.15 }
        if healingType != nil { speed *= 0.48 }

        if moving {
            let nx = playerX + (input.moveX / max(1.0, moveLen)) * speed * dt
            let nz = playerZ + (input.moveZ / max(1.0, moveLen)) * speed * dt
            let res = map.resolveCircleCollisions(x: nx, z: nz, radius: playerRadius)
            playerX = res.x
            playerZ = res.z
            walkPhase += dt * (sprinting ? 14 : 9.5)
            footstepAccum += dt * (sprinting ? 3.2 : 2.1)
            if footstepAccum >= 1.0 {
                footstepAccum = 0
                audio.playFootstep(indoors: map.isIndoors(x: playerX, z: playerZ), sprinting: sprinting)
            }
        }

        // Check Kurogane Club first-time Crazy 88 Breach Transitional Splash!
        if !triggeredKuroganePlate, let b = map.buildingAt(x: playerX, z: playerZ), b.id == "kurogane" {
            triggeredKuroganePlate = true
            overdriveCharge = max(overdriveCharge, 0.85)
            if store.profile.settings.visualStyle == .dynamicAuto {
                overdriveActive = true
            }
            audio.playOverdriveTrigger()
            events.onKillFeed("BREACHED KUROGANE CLUB // CRAZY 88 PROTOCOL!", 0xFF1E38)
            events.onTransitionPlate(.crazy88Breach, 1.45)
        }

        // Red laser sight wall raycast
        let fwdX = sinf(playerYaw)
        let fwdZ = cosf(playerYaw)
        if let hit = map.raycastWalls(x1: playerX, z1: playerZ, x2: playerX + fwdX * 28, z2: playerZ + fwdZ * 28) {
            laserEndDist = max(0.8, hit.dist - 0.5)
        } else {
            laserEndDist = 26.0
        }

        // Firing
        if fireCooldown > 0 { fireCooldown = max(0, fireCooldown - dt) }
        if katanaDeflectWindow > 0 { katanaDeflectWindow = max(0, katanaDeflectWindow - dt) }
        if meleeCooldown > 0 { meleeCooldown = max(0, meleeCooldown - dt) }

        if input.fireJustPressed || (input.fireHeld && activeWeaponStats.automatic) {
            tryFirePlayerWeapon()
        }

        // Reload timer
        if reloading {
            reloadElapsed += dt
            if reloadElapsed >= reloadTotal {
                reloading = false
                let wId = activeWeaponId
                let need = activeWeaponStats.magSize - (magAmmo[wId] ?? 0)
                let take = min(need, reserveAmmo)
                magAmmo[wId] = (magAmmo[wId] ?? 0) + take
                reserveAmmo -= take
                audio.playReload(done: true)
            }
        }

        // Healing channel
        if let hType = healingType {
            healingElapsed += dt
            if healingElapsed >= healingDuration {
                healingType = nil
                healingLabel = nil
                let defId = hType == "bandage" ? "med_bandage" : (hType == "ifak" ? "med_ifak" : "med_stim")
                if consumeItem(defId), let def = GameCatalog.items[defId] {
                    if let heal = def.healAmount { hp = min(maxHp, hp + heal) }
                    if def.stopsBleed { bleeding = .none }
                    if let stim = def.stimDurationSec { stimTimer = stim; stamina = 100 }
                    audio.playHealComplete()
                    events.onKillFeed("\(def.shortName) APPLIED", 0x10B981)
                }
            }
        }

        // Bleeding trauma
        if bleeding != .none {
            let dps: Float = bleeding == .heavy ? 4.4 : 1.9
            hp = max(0, hp - dps * dt)
            bleedTickAccum += dt
            if bleedTickAccum > 0.72 {
                bleedTickAccum = 0
                addFloorDecal(kind: .bloodPool, x: playerX, z: playerZ, yaw: Float.random(in: 0...6), scale: 0.4, grow: false)
            }
            if hp <= 0 {
                finishRaid(extracted: false, cause: "EXSANGUINATION (UNTREATED BLEED)")
                return
            }
        }

        // Extraction zone check
        var inExtract: ExtractZone? = nil
        for ext in map.extracts where hypotf(playerX - ext.x, playerZ - ext.z) <= ext.radius {
            inExtract = ext
            break
        }
        if let ext = inExtract {
            if extractTimer == 0 {
                events.onKillFeed("EXTRACTING AT \(ext.name) — HOLD POSITION!", 0x10B981)
                alertEnemiesNear(x: playerX, z: playerZ, radius: 30)
            }
            extractTimer += clampedDt
            extractPingAccum += clampedDt
            if extractPingAccum >= 1.0 {
                extractPingAccum = 0
                audio.playExtractPing()
            }
            if extractTimer >= extractDuration {
                finishRaid(extracted: true, cause: nil)
            }
        } else {
            extractTimer = max(0, extractTimer - clampedDt * 2.5)
            extractPingAccum = 0
        }
    }

    public func startReload() {
        guard !reloading else { return }
        let wId = activeWeaponId
        let stats = activeWeaponStats
        guard (magAmmo[wId] ?? 0) < stats.magSize, reserveAmmo > 0 else { return }
        let bonus = max(0.65, 1.0 - Float(store.profile.hideout.armory) * 0.1)
        reloading = true
        reloadElapsed = 0
        reloadTotal = stats.reloadSec * bonus
        audio.playReload(done: false)
    }

    @discardableResult
    public func tryFirePlayerWeapon() -> Bool {
        guard !reloading, healingType == nil, fireCooldown <= 0 else { return false }
        let wId = activeWeaponId
        let stats = activeWeaponStats
        let curMag = magAmmo[wId] ?? 0
        if curMag <= 0 {
            startReload()
            return false
        }

        fireCooldown = stats.fireRateSec
        magAmmo[wId] = curMag - 1

        let armoryMult = 1.0 + Float(store.profile.hideout.armory) * 0.10
        let fwdX = sinf(playerYaw)
        let fwdZ = cosf(playerYaw)
        let rightX = cosf(playerYaw)
        let rightZ = -sinf(playerYaw)

        let mx = playerX + fwdX * 0.95 + rightX * 0.25
        let mz = playerZ + fwdZ * 0.95 + rightZ * 0.25

        for _ in 0..<stats.pellets {
            let spread = Float.random(in: -0.5...0.5) * stats.spreadRad
            let ang = playerYaw + spread
            bullets.append(BulletProjectile(
                x: mx, y: 1.18, z: mz,
                vx: sinf(ang) * stats.bulletSpeed,
                vz: cosf(ang) * stats.bulletSpeed,
                damage: stats.damage * armoryMult,
                armorPen: stats.armorPen,
                fromPlayer: true,
                heavy: wId == .spas12 || wId == .mk18 || wId == .deagle,
                color: stats.tracerColor,
                life: 0,
                maxLife: stats.range / stats.bulletSpeed
            ))
        }

        muzzleLightPos = SIMD3(mx, 1.35, mz)
        muzzleLightIntensity = stats.suppressed ? 18 : 42
        muzzleFlashTimer = 0.055

        // GPU Brass shell casing ejection
        pendingParticles.append(ParticleSpawnRequest(
            position: SIMD3(mx - fwdX * 0.4, 1.22, mz - fwdZ * 0.4),
            size: 0.055,
            velocity: SIMD3(rightX * Float.random(in: 2.0...3.6), Float.random(in: 2.0...3.2), rightZ * Float.random(in: 2.0...3.6)),
            color: SIMD3(0.95, 0.78, 0.30),
            maxLife: 0.95,
            type: 2.0,
            floorY: map.floorHeight(x: mx, z: mz) + 0.03,
            bounce: 0.38
        ))

        audio.playGunshot(wId, attenuation: 1.0)
        recoilOffset.x -= fwdX * stats.recoilKick * 0.65
        recoilOffset.y -= fwdZ * stats.recoilKick * 0.65
        if store.profile.settings.screenShake {
            camShake = max(camShake, stats.recoilKick * 0.48)
        }

        alertEnemiesNear(x: playerX, z: playerZ, radius: stats.suppressed ? 18 : 35)

        if (magAmmo[wId] ?? 0) == 0 {
            startReload()
        }
        return true
    }

    public func performKatanaSlash() {
        guard meleeCooldown <= 0 else { return }
        meleeCooldown = overdriveActive ? 0.44 : 0.60
        katanaDeflectWindow = 0.28 // Innovative mechanic: slash deflects incoming bullets!
        healingType = nil
        healingLabel = nil

        audio.playKatanaSlash()
        slashArcs.append(SlashArcEffect(
            x: playerX, z: playerZ, yaw: playerYaw, age: 0, maxLife: 0.24,
            isExplosion: false, color: SIMD3(1.0, 0.09, 0.20)
        ))

        let fwdX = sinf(playerYaw)
        let fwdZ = cosf(playerYaw)
        let reach: Float = overdriveActive ? 4.2 : 3.6
        let dmg: Float = overdriveActive ? 135 : 98
        var hitAny = false

        for idx in enemies.indices {
            if enemies[idx].state == .dead { continue }
            let dx = enemies[idx].x - playerX
            let dz = enemies[idx].z - playerZ
            let dist = hypotf(dx, dz)
            if dist > reach + enemies[idx].radius { continue }
            let dot = (dx * fwdX + dz * fwdZ) / max(0.001, dist)
            if dot > 0.22 {
                hitAny = true
                damageEnemy(index: idx, rawDamage: dmg, armorPen: 0.90, dirX: dx / max(0.01, dist), dirZ: dz / max(0.01, dist), heavy: true, fromKatana: true)
            }
        }

        if hitAny && store.profile.settings.screenShake {
            camShake = max(camShake, 0.45)
        }
    }

    private func throwGrenade(input: InputState) {
        guard consumeItem("ord_frag") else {
            events.onKillFeed("NO FRAG GRENADES LEFT", 0xEF4444)
            return
        }
        let worldAim = SimdMath.unprojectToGroundPlane(
            ndcX: input.mouseNDC.x, ndcY: input.mouseNDC.y, invViewProj: lastInvViewProj, planeY: 0.5
        )
        let dx = worldAim.x - playerX
        let dz = worldAim.z - playerZ
        let len = max(0.01, hypotf(dx, dz))
        let dist = min(22.0, max(4.0, len))
        grenades.append(GrenadeProjectile(
            x: playerX, y: 1.35, z: playerZ,
            vx: (dx / len) * dist * 1.12,
            vy: 6.4,
            vz: (dz / len) * dist * 1.12,
            fuse: 1.35
        ))
        audio.playUiClick()
        events.onKillFeed("FRAG OUT!", 0xF59E0B)
    }

    public func startHealing(type: String) {
        guard healingType == nil else { return }
        let defId = type == "bandage" ? "med_bandage" : (type == "ifak" ? "med_ifak" : "med_stim")
        guard countItem(defId) > 0 else {
            events.onKillFeed("NO \(GameCatalog.items[defId]?.shortName ?? "MED") IN BACKPACK", 0xEF4444)
            return
        }
        let bonus = max(0.5, 1.0 - Float(store.profile.hideout.medStation) * 0.15)
        let baseDur: Float = type == "bandage" ? 1.35 : (type == "ifak" ? 2.15 : 0.70)
        healingType = type
        healingLabel = type == "bandage" ? "APPLYING HEMOSTATIC BANDAGE..." : (type == "ifak" ? "ADMINISTERING IFAK TRAUMA KIT..." : "INJECTING V-88 ADRENALINE...")
        healingElapsed = 0
        healingDuration = max(0.45, baseDur * bonus)
        audio.playUiClick()
    }

    public func nearestInteractable() -> (prompt: String, lootIndex: Int?, lore: LoreTerminal?)? {
        var bestDist: Float = 2.9
        var result: (String, Int?, LoreTerminal?)? = nil

        for idx in map.lootContainers.indices {
            let c = map.lootContainers[idx]
            if c.items.isEmpty { continue }
            let d = hypotf(c.x - playerX, c.z - playerZ)
            if d < bestDist {
                bestDist = d
                result = ("[E] SEARCH \(c.name)", idx, nil)
            }
        }
        for term in map.loreTerminals {
            let d = hypotf(term.x - playerX, term.z - playerZ)
            if d < bestDist {
                bestDist = d
                result = ("[E] DECRYPT \(term.label)", nil, term)
            }
        }
        return result
    }

    public func tryInteract() {
        guard let target = nearestInteractable() else { return }
        if let idx = target.lootIndex {
            map.lootContainers[idx].searched = true
            audio.playUiClick()
            events.onOpenLoot(map.lootContainers[idx])
        } else if let term = target.lore {
            if store.unlockLore(term.loreId) {
                events.onKillFeed("DECRYPTED INTEL: \(term.label)", 0x38BDF8)
            }
            audio.playLootPickup()
            events.onOpenLore(term.loreId)
        }
    }

    private func updateBullets(dt: Float) {
        for i in stride(from: bullets.count - 1, through: 0, by: -1) {
            bullets[i].life += dt
            let b = bullets[i]
            let nextX = b.x + b.vx * dt
            let nextZ = b.z + b.vz * dt

            let wallHit = map.raycastWalls(x1: b.x, z1: b.z, x2: nextX, z2: nextZ)
            var hitSomething = false

            if b.fromPlayer {
                var hitIdx: Int? = nil
                var bestD = wallHit?.dist ?? Float.greatestFiniteMagnitude
                for eIdx in enemies.indices where enemies[eIdx].state != .dead {
                    let e = enemies[eIdx]
                    let dSeg = pointToSegmentDist(px: e.x, pz: e.z, ax: b.x, az: b.z, bx: nextX, bz: nextZ)
                    if dSeg <= e.radius + 0.16 {
                        let d = hypotf(e.x - b.x, e.z - b.z)
                        if d < bestD {
                            bestD = d
                            hitIdx = eIdx
                        }
                    }
                }
                if let eIdx = hitIdx {
                    let spd = max(0.01, hypotf(b.vx, b.vz))
                    damageEnemy(index: eIdx, rawDamage: b.damage, armorPen: b.armorPen, dirX: b.vx / spd, dirZ: b.vz / spd, heavy: b.heavy, fromKatana: false)
                    hitSomething = true
                }
            } else {
                let dSeg = pointToSegmentDist(px: playerX, pz: playerZ, ax: b.x, az: b.z, bx: nextX, bz: nextZ)
                if dSeg <= playerRadius + 0.16 {
                    let d = hypotf(playerX - b.x, playerZ - b.z)
                    if wallHit == nil || d < wallHit!.dist {
                        if katanaDeflectWindow > 0 {
                            // STYLISTIC KATANA BULLET DEFLECT!!
                            audio.playKatanaSlash()
                            spawnSparks(x: playerX, y: 1.2, z: playerZ, nx: -b.vx, nz: -b.vz, count: 14)
                            events.onKillFeed("KATANA DEFLECT!", 0x38BDF8)
                            overdriveCharge = min(1.0, overdriveCharge + 0.15)
                            hitSomething = true
                        } else {
                            let spd = max(0.01, hypotf(b.vx, b.vz))
                            damagePlayer(rawDamage: b.damage, armorPen: b.armorPen, cause: "KILLED IN ACTION (HOSTILE GUNFIRE)", dirX: b.vx / spd, dirZ: b.vz / spd)
                            hitSomething = true
                        }
                    }
                }
            }

            if !hitSomething, let wh = wallHit {
                spawnSparks(x: wh.x, y: b.y, z: wh.z, nx: wh.nx, nz: wh.nz, count: b.heavy ? 12 : 7)
                hitSomething = true
            }

            if hitSomething || b.life >= b.maxLife {
                bullets.remove(at: i)
            } else {
                bullets[i].x = nextX
                bullets[i].z = nextZ
            }
        }
    }

    private func updateGrenades(dt: Float) {
        for i in stride(from: grenades.count - 1, through: 0, by: -1) {
            grenades[i].fuse -= dt
            grenades[i].vy -= 18 * dt
            let g = grenades[i]
            let nx = g.x + g.vx * dt
            let nz = g.z + g.vz * dt
            if let hit = map.raycastWalls(x1: g.x, z1: g.z, x2: nx, z2: nz) {
                if abs(hit.nx) > 0.5 { grenades[i].vx = -g.vx * 0.5 }
                if abs(hit.nz) > 0.5 { grenades[i].vz = -g.vz * 0.5 }
            } else {
                grenades[i].x = nx
                grenades[i].z = nz
            }
            grenades[i].y += grenades[i].vy * dt
            let fy = map.floorHeight(x: grenades[i].x, z: grenades[i].z) + 0.18
            if grenades[i].y < fy {
                grenades[i].y = fy
                grenades[i].vy = abs(grenades[i].vy) * 0.35
                grenades[i].vx *= 0.65
                grenades[i].vz *= 0.65
            }

            if grenades[i].fuse <= 0 {
                let gx = grenades[i].x
                let gz = grenades[i].z
                grenades.remove(at: i)
                detonateGrenade(gx: gx, gz: gz)
            }
        }
    }

    public func detonateGrenade(gx: Float, gz: Float) {
        audio.playExplosion()
        addFloorDecal(kind: .scorch, x: gx, z: gz, yaw: 0, scale: 3.2, grow: false)
        slashArcs.append(SlashArcEffect(x: gx, z: gz, yaw: 0, age: 0, maxLife: 0.42, isExplosion: true, color: SIMD3(1.0, 0.52, 0.12)))
        spawnSparks(x: gx, y: 0.8, z: gz, nx: 0, nz: 1, count: 44, omni: true)
        alertEnemiesNear(x: gx, z: gz, radius: 48)
        if store.profile.settings.screenShake { camShake = max(camShake, 1.4) }

        let blastR: Float = 8.4
        for idx in enemies.indices where enemies[idx].state != .dead {
            let dx = enemies[idx].x - gx
            let dz = enemies[idx].z - gz
            let d = hypotf(dx, dz)
            if d < blastR {
                let falloff = 1.0 - d / blastR
                damageEnemy(index: idx, rawDamage: 180 * (0.35 + falloff * 0.85), armorPen: 0.78, dirX: dx / max(0.1, d), dirZ: dz / max(0.1, d), heavy: true, fromKatana: false)
            }
        }

        let pdx = playerX - gx
        let pdz = playerZ - gz
        let pd = hypotf(pdx, pdz)
        if pd < blastR * 0.72 {
            let falloff = 1.0 - pd / (blastR * 0.72)
            damagePlayer(rawDamage: 72 * falloff, armorPen: 0.6, cause: "KILLED BY FRAG SHRAPNEL", dirX: pdx / max(0.1, pd), dirZ: pdz / max(0.1, pd))
        }
    }

    private func updateEnemies(dt: Float) {
        for idx in enemies.indices {
            if enemies[idx].state == .dead { continue }
            if enemies[idx].hitFlashTimer > 0 { enemies[idx].hitFlashTimer = max(0, enemies[idx].hitFlashTimer - dt) }

            let e = enemies[idx]
            let dx = playerX - e.x
            let dz = playerZ - e.z
            let dist = hypotf(dx, dz)
            let hasLOS = dist < e.aggroRange && map.raycastWalls(x1: e.x, z1: e.z, x2: playerX, z2: playerZ) == nil
            let detectR = flashlightOn ? e.aggroRange : e.aggroRange * 0.82

            if hasLOS && dist < detectR {
                enemies[idx].state = .combat
                enemies[idx].lastKnownPlayerX = playerX
                enemies[idx].lastKnownPlayerZ = playerZ
                enemies[idx].alertTimer = 11

                // Trigger THE WARDEN Boss Nano Banana 3 Encounter Plate on first visual contact!
                if e.archetype == .boss && !triggeredWardenPlate {
                    triggeredWardenPlate = true
                    audio.playOverdriveTrigger()
                    events.onKillFeed("BOSS CONTACT: THE WARDEN LOCKED ON!", 0xF97316)
                    events.onTransitionPlate(.wardenBoss, 1.55)
                }
            } else if enemies[idx].state == .combat || enemies[idx].state == .alert {
                enemies[idx].alertTimer -= dt
                if enemies[idx].alertTimer <= 0 { enemies[idx].state = .patrol }
            }

            var moveX: Float = 0
            var moveZ: Float = 0

            switch enemies[idx].state {
            case .combat:
                let targetYaw = atan2f(dx, dz)
                enemies[idx].yaw = SimdMath.lerpAngle(e.yaw, targetYaw, dt * 8.5)
                enemies[idx].strafeTimer -= dt
                if enemies[idx].strafeTimer <= 0 {
                    enemies[idx].strafeDir = -e.strafeDir
                    enemies[idx].strafeTimer = Float.random(in: 1.2...2.8)
                }
                let prefDist: Float = e.archetype == .syndicate ? 5.2 : (e.archetype == .boss ? 10.5 : 12.5)
                let dirX = dx / max(0.01, dist)
                let dirZ = dz / max(0.01, dist)
                let perpX = -dirZ * enemies[idx].strafeDir
                let perpZ = dirX * enemies[idx].strafeDir

                if !hasLOS {
                    let lx = enemies[idx].lastKnownPlayerX - e.x
                    let lz = enemies[idx].lastKnownPlayerZ - e.z
                    let ld = hypotf(lx, lz)
                    if ld > 1.5 { moveX = (lx / ld) * e.moveSpeed; moveZ = (lz / ld) * e.moveSpeed }
                } else {
                    if dist > prefDist + 2 {
                        moveX = (dirX * 0.72 + perpX * 0.45) * e.moveSpeed
                        moveZ = (dirZ * 0.72 + perpZ * 0.45) * e.moveSpeed
                    } else if dist < prefDist - 2.5 && e.archetype != .syndicate {
                        moveX = (-dirX * 0.65 + perpX * 0.55) * e.moveSpeed
                        moveZ = (-dirZ * 0.65 + perpZ * 0.55) * e.moveSpeed
                    } else {
                        moveX = perpX * e.moveSpeed * 0.68
                        moveZ = perpZ * e.moveSpeed * 0.68
                    }

                    enemies[idx].fireCooldown -= dt
                    if enemies[idx].fireCooldown <= 0 {
                        fireEnemyWeapon(index: idx, dist: dist)
                    }
                }
            case .alert:
                let lx = e.lastKnownPlayerX - e.x
                let lz = e.lastKnownPlayerZ - e.z
                let ld = hypotf(lx, lz)
                if ld > 2.2 {
                    enemies[idx].yaw = SimdMath.lerpAngle(e.yaw, atan2f(lx, lz), dt * 5)
                    moveX = (lx / ld) * e.moveSpeed * 0.78
                    moveZ = (lz / ld) * e.moveSpeed * 0.78
                }
            case .patrol:
                let px = e.patrolTargetX - e.x
                let pz = e.patrolTargetZ - e.z
                let pd = hypotf(px, pz)
                if pd < 1.4 {
                    let ang = Float.random(in: 0..<(Float.pi * 2))
                    let r = Float.random(in: 0...e.patrolRadius)
                    enemies[idx].patrolTargetX = e.homeX + cosf(ang) * r
                    enemies[idx].patrolTargetZ = e.homeZ + sinf(ang) * r
                } else {
                    enemies[idx].yaw = SimdMath.lerpAngle(e.yaw, atan2f(px, pz), dt * 4)
                    moveX = (px / pd) * e.moveSpeed * 0.45
                    moveZ = (pz / pd) * e.moveSpeed * 0.45
                }
            case .dead:
                break
            }

            if abs(moveX) > 0.04 || abs(moveZ) > 0.04 {
                let res = map.resolveCircleCollisions(x: e.x + moveX * dt, z: e.z + moveZ * dt, radius: e.radius)
                enemies[idx].x = res.x
                enemies[idx].z = res.z
                enemies[idx].walkPhase += dt * 9.0
            }
        }
    }

    private func fireEnemyWeapon(index idx: Int, dist: Float) {
        let e = enemies[idx]
        let stats = GameCatalog.weapons[e.weaponId]!
        let baseCD: Float = e.archetype == .boss ? 0.42 : (e.archetype == .blackops ? 0.62 : (e.archetype == .syndicate ? 0.74 : 0.94))
        enemies[idx].fireCooldown = baseCD + Float.random(in: 0...0.45)

        let pellets = stats.pellets > 1 ? 4 : 1
        let spread: Float = e.archetype == .boss ? 0.08 : (e.archetype == .blackops ? 0.11 : 0.17)
        let dmgScale: Float = e.archetype == .boss ? 0.42 : (e.archetype == .blackops ? 0.36 : 0.30)

        let fwdX = sinf(e.yaw)
        let fwdZ = cosf(e.yaw)
        for _ in 0..<pellets {
            let ang = e.yaw + Float.random(in: -0.5...0.5) * spread
            bullets.append(BulletProjectile(
                x: e.x + fwdX * 0.85, y: 1.15, z: e.z + fwdZ * 0.85,
                vx: sinf(ang) * stats.bulletSpeed * 0.68,
                vz: cosf(ang) * stats.bulletSpeed * 0.68,
                damage: stats.damage * dmgScale,
                armorPen: stats.armorPen * 0.7,
                fromPlayer: false,
                heavy: false,
                color: SIMD3(1.0, 0.25, 0.28),
                life: 0,
                maxLife: 1.0
            ))
        }

        audio.playGunshot(e.weaponId, attenuation: max(0.12, 1.0 - dist / 46.0) * 0.65)
        gunfireBlips.append(GunfireBlip(x: e.x, z: e.z, age: 0))
    }

    public func damageEnemy(
        index idx: Int,
        rawDamage: Float,
        armorPen: Float,
        dirX: Float,
        dirZ: Float,
        heavy: Bool,
        fromKatana: Bool
    ) {
        guard enemies.indices.contains(idx), enemies[idx].state != .dead else { return }
        var hpDmg = rawDamage
        if enemies[idx].armor > 0 {
            let absorbed = rawDamage * (1 - armorPen) * 0.65
            enemies[idx].armor = max(0, enemies[idx].armor - absorbed)
            hpDmg = rawDamage * (0.35 + armorPen * 0.65)
        }
        let isCrit = fromKatana || Float.random(in: 0...1) < 0.22
        if isCrit { hpDmg *= 1.35 }

        enemies[idx].hp -= hpDmg
        enemies[idx].hitFlashTimer = 0.12
        enemies[idx].state = .combat
        enemies[idx].lastKnownPlayerX = playerX
        enemies[idx].lastKnownPlayerZ = playerZ
        enemies[idx].alertTimer = 14

        let e = enemies[idx]
        let lethal = e.hp <= 0
        spawnBloodBurst(x: e.x, y: 1.15, z: e.z, dirX: dirX, dirZ: dirZ, lethal: lethal, heavy: heavy || isCrit)
        audio.playFleshImpact(brutal: lethal || heavy)

        // Directional crimson wall blood splatter behind victim!
        if let wh = map.raycastWalls(x1: e.x, z1: e.z, x2: e.x + dirX * 2.8, z2: e.z + dirZ * 2.8) {
            addWallBloodDecal(x: wh.x, z: wh.z, nx: wh.nx, nz: wh.nz, scale: lethal ? 1.9 : 1.15)
        }

        if lethal {
            enemies[idx].state = .dead
            raidKills += 1
            if isCrit { raidHeadshots += 1 }
            if fromKatana { katanaKills += 1 }
            if e.archetype == .boss { bossKilled = true }

            overdriveCharge = min(1.0, overdriveCharge + (fromKatana ? 0.38 : 0.20))

            if store.profile.settings.goreLevel == .crazy88 && (heavy || fromKatana || isCrit) {
                hitstopTimer = 0.032
            }

            // Spawn lootable corpse rig right where enemy fell!
            map.lootContainers.append(LootContainerData(
                id: UUID().uuidString,
                name: "\(e.name) RIG",
                kind: .corpse,
                x: e.x,
                z: e.z,
                items: Self.generateEnemyLoot(archetype: e.archetype),
                searched: false
            ))

            let tag = fromKatana ? " [KATANA]" : (isCrit ? " [CRIT]" : "")
            events.onKillFeed("ELIMINATED \(e.name)\(tag)", e.archetype == .boss ? 0xF59E0B : 0xEF4444)
        }
    }

    public func damagePlayer(rawDamage: Float, armorPen: Float, cause: String, dirX: Float, dirZ: Float) {
        guard active else { return }
        var hpLoss = rawDamage
        if armor > 0 {
            let effRed = max(0.12, armorReduction * (1 - armorPen * 0.5))
            let absorbed = rawDamage * effRed
            armor = max(0, armor - absorbed * 0.85)
            hpLoss = rawDamage - absorbed
        }
        if stimTimer > 0 { hpLoss *= 0.75 }
        hp = max(0, hp - hpLoss)

        spawnBloodBurst(x: playerX, y: 1.1, z: playerZ, dirX: dirX, dirZ: dirZ, lethal: hp <= 0, heavy: false)
        audio.playFleshImpact(brutal: hp <= 0)
        damageFlash = min(0.95, max(damageFlash, hpLoss / 22.0))
        if store.profile.settings.screenShake { camShake = max(camShake, 0.36) }

        if hp > 0 {
            let roll = Float.random(in: 0...1)
            if roll < 0.28 {
                if bleeding == .none {
                    bleeding = .light
                    events.onKillFeed("BLEEDING — PRESS [4] BANDAGE", 0xEF4444)
                } else if bleeding == .light && roll < 0.14 {
                    bleeding = .heavy
                    events.onKillFeed("ARTERIAL BLEED! APPLY BANDAGE OR IFAK!", 0xEF4444)
                }
            }
        } else {
            finishRaid(extracted: false, cause: cause)
        }
    }

    private func spawnBloodBurst(x: Float, y: Float, z: Float, dirX: Float, dirZ: Float, lethal: Bool, heavy: Bool) {
        let mult = store.profile.settings.goreLevel.multiplier
        let base = lethal ? (heavy ? 32 : 22) : (heavy ? 12 : 8)
        let count = min(72, Int((Float(base) * mult).rounded()))
        let baseAng = atan2f(dirZ, dirX)
        let fy = map.floorHeight(x: x, z: z) + 0.04

        for i in 0..<count {
            let isGib = lethal && store.profile.settings.goreLevel == .crazy88 && i < (heavy ? 7 : 3)
            let ang = baseAng + Float.random(in: -0.5...0.5) * (lethal ? 1.3 : 0.75)
            let spd = Float.random(in: (lethal ? 4.5 : 3.0)...(heavy ? 14.5 : 9.8))
            pendingParticles.append(ParticleSpawnRequest(
                position: SIMD3(x, y + Float.random(in: -0.25...0.25), z),
                size: isGib ? Float.random(in: 0.10...0.17) : Float.random(in: 0.05...0.11),
                velocity: SIMD3(cosf(ang) * spd, Float.random(in: 1.8...(lethal ? 6.8 : 3.6)), sinf(ang) * spd),
                color: isGib ? SIMD3(0.45, 0.01, 0.03) : SIMD3(0.85, 0.03, 0.07),
                maxLife: Float.random(in: 0.65...1.35),
                type: isGib ? 4.0 : 0.0,
                floorY: fy,
                bounce: 0.25
            ))
        }

        // Floor directional arterial splatter behind victim
        addFloorDecal(
            kind: .bloodSplatter,
            x: x + dirX * Float.random(in: 0.65...1.45),
            z: z + dirZ * Float.random(in: 0.65...1.45),
            yaw: baseAng,
            scale: (lethal ? 2.1 : 1.2) * min(1.85, mult * 0.76),
            grow: false
        )

        if lethal {
            addFloorDecal(
                kind: .bloodPool, x: x, z: z,
                yaw: Float.random(in: 0...6.28),
                scale: Float.random(in: 1.6...2.5) * min(1.75, mult * 0.74),
                grow: true
            )
            if store.profile.settings.goreLevel == .crazy88 || (store.profile.settings.goreLevel == .brutal && heavy) {
                fountains.append(ArterialFountain(
                    x: x, z: z, dirX: dirX, dirZ: dirZ,
                    remaining: store.profile.settings.goreLevel == .crazy88 ? (heavy ? 1.55 : 1.0) : 0.55,
                    emitAccum: 0
                ))
            }
        }
    }

    private func spawnSparks(x: Float, y: Float, z: Float, nx: Float, nz: Float, count: Int, omni: Bool = false) {
        let baseAng = atan2f(nz, nx)
        let fy = map.floorHeight(x: x, z: z) + 0.04
        for _ in 0..<count {
            let ang = omni ? Float.random(in: 0..<(Float.pi * 2)) : baseAng + Float.random(in: -0.9...0.9)
            let spd = Float.random(in: 4.5...(omni ? 16.0 : 10.5))
            pendingParticles.append(ParticleSpawnRequest(
                position: SIMD3(x, y, z),
                size: omni ? Float.random(in: 0.08...0.16) : 0.055,
                velocity: SIMD3(cosf(ang) * spd, Float.random(in: 2.0...(omni ? 9.5 : 4.8)), sinf(ang) * spd),
                color: SIMD3(1.8, 1.1, 0.35), // HDR emissive sparks!
                maxLife: Float.random(in: 0.20...0.45),
                type: 1.0,
                floorY: fy,
                bounce: 0.45
            ))
        }
    }

    private func addFloorDecal(kind: DecalKind, x: Float, z: Float, yaw: Float, scale: Float, grow: Bool) {
        let y = map.floorHeight(x: x, z: z) + 0.022 + Float.random(in: 0...0.008)
        decals.append(WorldDecal(
            kind: kind,
            position: SIMD3(x, y, z),
            normal: SIMD3(0, 1, 0),
            yaw: yaw,
            currentScale: grow ? 0.25 : scale,
            targetScale: scale,
            growthRate: 1.25
        ))
        while decals.count > maxDecals { decals.removeFirst() }
    }

    private func addWallBloodDecal(x: Float, z: Float, nx: Float, nz: Float, scale: Float) {
        decals.append(WorldDecal(
            kind: .wallSplatter,
            position: SIMD3(x + nx * 0.05, Float.random(in: 0.85...1.45), z + nz * 0.05),
            normal: SIMD3(nx, 0, nz),
            yaw: atan2f(nx, nz),
            currentScale: scale,
            targetScale: scale,
            growthRate: 0
        ))
        while decals.count > maxDecals { decals.removeFirst() }
    }

    private func updateGoreAndEffects(dt: Float) {
        // Crazy 88 Arterial Fountains
        for i in stride(from: fountains.count - 1, through: 0, by: -1) {
            fountains[i].remaining -= dt
            fountains[i].emitAccum += dt
            let f = fountains[i]
            while fountains[i].emitAccum > 0.032 {
                fountains[i].emitAccum -= 0.032
                let ang = atan2f(f.dirZ, f.dirX) + Float.random(in: -0.75...0.75)
                let spd = Float.random(in: 3.0...7.5)
                pendingParticles.append(ParticleSpawnRequest(
                    position: SIMD3(f.x, 0.42, f.z),
                    size: Float.random(in: 0.06...0.11),
                    velocity: SIMD3(cosf(ang) * spd, Float.random(in: 3.6...7.2), sinf(ang) * spd),
                    color: SIMD3(0.95, 0.03, 0.08),
                    maxLife: 0.85,
                    type: 0.0,
                    floorY: map.floorHeight(x: f.x, z: f.z) + 0.04,
                    bounce: 0.2
                ))
            }
            if fountains[i].remaining <= 0 { fountains.remove(at: i) }
        }

        // Expanding crimson pools
        for i in decals.indices where decals[i].currentScale < decals[i].targetScale {
            decals[i].currentScale += (decals[i].targetScale - decals[i].currentScale) * min(1.0, dt * decals[i].growthRate)
        }

        // Katana slash arcs & explosion rings
        for i in stride(from: slashArcs.count - 1, through: 0, by: -1) {
            slashArcs[i].age += dt
            if slashArcs[i].age >= slashArcs[i].maxLife { slashArcs.remove(at: i) }
        }
    }

    private func updateCamera(dt: Float, input: InputState) {
        if abs(input.zoomDelta) > 0.001 {
            camHeight = max(14.5, min(28.5, camHeight - input.zoomDelta * 0.45))
        }

        let fwdX = sinf(playerYaw)
        let fwdZ = cosf(playerYaw)
        let aimLookX = fwdX * 3.1
        let aimLookZ = fwdZ * 3.1

        recoilOffset *= powf(0.001, dt)

        var shakeX: Float = 0
        var shakeZ: Float = 0
        if camShake > 0.004 {
            shakeX = Float.random(in: -0.5...0.5) * camShake
            shakeZ = Float.random(in: -0.5...0.5) * camShake
            camShake = max(0, camShake - dt * 3.8)
        }

        let targetX = playerX + aimLookX + recoilOffset.x + shakeX
        let targetZ = playerZ + aimLookZ + recoilOffset.y + shakeZ
        let smooth = 1.0 - powf(0.0006, dt)

        cameraTarget.x += (targetX - cameraTarget.x) * smooth
        cameraTarget.z += (targetZ - cameraTarget.z) * smooth
        cameraTarget.y = 0.5

        cameraPos = SIMD3(cameraTarget.x, camHeight, cameraTarget.z + camHeight * 0.58)
    }

    public func alertEnemiesNear(x: Float, z: Float, radius: Float) {
        for idx in enemies.indices where enemies[idx].state != .dead {
            if hypotf(enemies[idx].x - x, enemies[idx].z - z) <= radius {
                if enemies[idx].state == .patrol { enemies[idx].state = .alert }
                enemies[idx].lastKnownPlayerX = x
                enemies[idx].lastKnownPlayerZ = z
                enemies[idx].alertTimer = 10
            }
        }
    }

    public func countItem(_ defId: String) -> Int {
        raidBackpack.reduce(0) { $0 + ($1.defId == defId ? $1.qty : 0) }
    }

    @discardableResult
    public func consumeItem(_ defId: String) -> Bool {
        guard let idx = raidBackpack.firstIndex(where: { $0.defId == defId && $0.qty > 0 }) else { return false }
        raidBackpack[idx].qty -= 1
        if raidBackpack[idx].qty <= 0 { raidBackpack.remove(at: idx) }
        return true
    }

    public func computeBackpackValue() -> Int {
        raidBackpack.reduce(0) { acc, it in acc + (GameCatalog.items[it.defId]?.value ?? 0) * it.qty }
    }

    @discardableResult
    public func takeItem(containerId: String, itemUid: String) -> Bool {
        guard let cIdx = map.lootContainers.firstIndex(where: { $0.id == containerId }),
              let iIdx = map.lootContainers[cIdx].items.firstIndex(where: { $0.uid == itemUid }) else { return false }
        let item = map.lootContainers[cIdx].items[iIdx]
        guard let def = GameCatalog.items[item.defId] else { return false }

        if def.category == .ammo {
            reserveAmmo += item.qty * 60
            map.lootContainers[cIdx].items.remove(at: iIdx)
            audio.playLootPickup()
            events.onKillFeed("+\(item.qty * 60) RESERVE AMMO", 0x38BDF8)
            return true
        }

        guard ProfileStore.addItem(to: &raidBackpack, defId: item.defId, qty: item.qty, maxSlots: maxBackpackSlots) else {
            events.onKillFeed("BACKPACK FULL — DROP AN ITEM FIRST", 0xEF4444)
            return false
        }
        map.lootContainers[cIdx].items.remove(at: iIdx)
        audio.playLootPickup()
        events.onKillFeed("LOOTED \(def.shortName) (₡\(def.value))", 0x10B981)
        return true
    }

    public func lootAll(containerId: String) -> Int {
        guard let cIdx = map.lootContainers.firstIndex(where: { $0.id == containerId }) else { return 0 }
        let itemsCopy = map.lootContainers[cIdx].items
        var count = 0
        for it in itemsCopy where takeItem(containerId: containerId, itemUid: it.uid) {
            count += 1
        }
        return count
    }

    public func dropBackpackItem(uid: String) {
        if let idx = raidBackpack.firstIndex(where: { $0.uid == uid }) {
            raidBackpack.remove(at: idx)
            audio.playUiClick()
        }
    }

    public func equipRaidItem(uid: String) {
        guard let idx = raidBackpack.firstIndex(where: { $0.uid == uid }) else { return }
        let item = raidBackpack[idx]
        guard let def = GameCatalog.items[item.defId] else { return }

        if def.category == .weapon, let wId = def.weaponId {
            let prev = primaryWeaponId
            primaryWeaponId = wId
            activePrimary = true
            raidBackpack.remove(at: idx)
            raidBackpack.append(InventoryItem(defId: "wpn_\(prev.rawValue)", qty: 1))
            audio.playReload(done: true)
            events.onKillFeed("EQUIPPED \(def.shortName)", 0xF59E0B)
        } else if def.category == .armor, let aMax = def.armorMax {
            maxArmor = aMax
            armor = aMax
            armorReduction = def.armorReduction ?? 0.5
            raidBackpack.remove(at: idx)
            audio.playReload(done: true)
            events.onKillFeed("EQUIPPED \(def.shortName) (\(Int(aMax)) AP)", 0xF59E0B)
        } else if def.category == .med {
            if def.id == "med_bandage" { startHealing(type: "bandage") }
            else if def.id == "med_ifak" { startHealing(type: "ifak") }
            else if def.id == "med_stim" { startHealing(type: "stim") }
        }
    }

    public func finishRaid(extracted: Bool, cause: String?) {
        guard active else { return }
        active = false
        audio.stopAmbience()

        let lootVal = computeBackpackValue()
        let xp = (extracted ? 340 : 90)
            + raidKills * 85
            + raidHeadshots * 25
            + katanaKills * 45
            + (bossKilled ? 500 : 0)
            + Int(Double(lootVal) * 0.06)

        let summary = RaidSummary(
            extracted: extracted,
            durationSec: Int(raidElapsedSec.rounded()),
            kills: raidKills,
            headshots: raidHeadshots,
            katanaKills: katanaKills,
            bossKilled: bossKilled,
            lootValue: extracted ? lootVal : 0,
            xpEarned: xp,
            itemsSecured: extracted ? raidBackpack : [],
            itemsLostCount: extracted ? 0 : raidBackpack.count,
            causeOfDeath: cause
        )

        store.applyRaidOutcome(summary, finalBackpack: raidBackpack)
        events.onTransitionPlate(extracted ? .extractionSuccess : .kiaFlatline, 1.9)
        events.onRaidComplete(summary, raidBackpack)
    }

    public func makeHudSnapshot() -> RaidHudSnapshot {
        let stats = activeWeaponStats
        var nearestDist: Float = 999
        var activeExtName: String? = nil
        for ext in map.extracts {
            let d = hypotf(ext.x - playerX, ext.z - playerZ)
            if d < nearestDist { nearestDist = d }
            if d <= ext.radius { activeExtName = ext.name }
        }

        return RaidHudSnapshot(
            hp: Int(ceilf(hp)),
            maxHp: Int(maxHp),
            armor: Int(ceilf(armor)),
            maxArmor: Int(maxArmor),
            stamina: Int(stamina.rounded()),
            bleeding: bleeding,
            stimTimer: stimTimer,
            overdriveCharge: overdriveCharge,
            overdriveActive: overdriveActive,
            weaponName: stats.name,
            weaponCaliber: stats.caliber,
            magAmmo: magAmmo[activeWeaponId] ?? 0,
            magSize: stats.magSize,
            reserveAmmo: reserveAmmo,
            reloading: reloading,
            reloadProgress: reloading ? min(1, reloadElapsed / max(0.01, reloadTotal)) : 0,
            flashlightOn: flashlightOn,
            raidTimeRemainingSec: max(0, Int(ceilf(raidLimitSec - raidElapsedSec))),
            zoneName: map.zoneName(x: playerX, z: playerZ),
            kills: raidKills,
            lootValue: computeBackpackValue(),
            backpackUsed: raidBackpack.count,
            backpackMax: maxBackpackSlots,
            bandages: countItem("med_bandage"),
            medkits: countItem("med_ifak"),
            stims: countItem("med_stim"),
            grenades: countItem("ord_frag"),
            extractProgress: min(1, extractTimer / extractDuration),
            extractName: activeExtName,
            nearestExtractDist: Int(nearestDist.rounded()),
            interactPrompt: nearestInteractable()?.prompt,
            healingLabel: healingLabel,
            healingProgress: healingType != nil ? min(1, healingElapsed / max(0.01, healingDuration)) : 0,
            damageFlash: damageFlash,
            playerX: playerX,
            playerZ: playerZ,
            playerYaw: playerYaw,
            fps: currentFps
        )
    }

    public static func generateEnemyLoot(archetype: EnemyArchetype) -> [InventoryItem] {
        var list: [InventoryItem] = []
        switch archetype {
        case .boss:
            list.append(InventoryItem(defId: "intel_keycard", qty: 1))
            list.append(InventoryItem(defId: "val_vial", qty: 1))
            list.append(InventoryItem(defId: "armor_juggernaut", qty: 1))
            list.append(InventoryItem(defId: "wpn_mk18", qty: 1))
            list.append(InventoryItem(defId: "med_ifak", qty: 2))
        case .blackops:
            list.append(InventoryItem(defId: "ammo_pack", qty: 1))
            list.append(InventoryItem(defId: "med_ifak", qty: 1))
            list.append(InventoryItem(defId: Bool.random() ? "val_gpu" : "intel_blackbox", qty: 1))
            if Float.random(in: 0...1) < 0.45 { list.append(InventoryItem(defId: "ord_frag", qty: 1)) }
            if Float.random(in: 0...1) < 0.30 { list.append(InventoryItem(defId: "armor_ceramic", qty: 1)) }
        case .syndicate:
            list.append(InventoryItem(defId: "med_bandage", qty: 2))
            list.append(InventoryItem(defId: Bool.random() ? "val_watch" : "val_crypto", qty: 1))
            if Float.random(in: 0...1) < 0.40 { list.append(InventoryItem(defId: "med_stim", qty: 1)) }
            if Float.random(in: 0...1) < 0.35 { list.append(InventoryItem(defId: "wpn_spas12", qty: 1)) }
        case .scav:
            list.append(InventoryItem(defId: "med_bandage", qty: 1))
            if Float.random(in: 0...1) < 0.6 { list.append(InventoryItem(defId: "ammo_pack", qty: 1)) }
            if Float.random(in: 0...1) < 0.5 { list.append(InventoryItem(defId: "val_watch", qty: 1)) }
            if Float.random(in: 0...1) < 0.25 { list.append(InventoryItem(defId: "ord_frag", qty: 1)) }
        }
        return list
    }

    private func pointToSegmentDist(px: Float, pz: Float, ax: Float, az: Float, bx: Float, bz: Float) -> Float {
        let abx = bx - ax
        let abz = bz - az
        let lenSq = abx * abx + abz * abz
        if lenSq < 1e-6 { return hypotf(px - ax, pz - az) }
        let t = max(0, min(1, ((px - ax) * abx + (pz - az) * abz) / lenSq))
        return hypotf(px - (ax + abx * t), pz - (az + abz * t))
    }
}
