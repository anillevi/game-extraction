import Foundation
import simd

public enum Rarity: String, Codable, Sendable, CaseIterable {
    case common
    case uncommon
    case rare
    case epic
    case contraband

    public var hexColor: UInt32 {
        switch self {
        case .common: return 0x9AA4B2
        case .uncommon: return 0x34D399
        case .rare: return 0x38BDF8
        case .epic: return 0xC084FC
        case .contraband: return 0xF59E0B
        }
    }
}

public enum ItemCategory: String, Codable, Sendable {
    case weapon
    case armor
    case med
    case grenade
    case ammo
    case valuable
    case intel
}

public enum GoreLevel: String, Codable, Sendable, CaseIterable {
    case standard
    case brutal
    case crazy88

    public var displayName: String {
        switch self {
        case .standard: return "STANDARD"
        case .brutal: return "BRUTAL"
        case .crazy88: return "CRAZY 88"
        }
    }

    public var multiplier: Float {
        switch self {
        case .standard: return 0.75
        case .brutal: return 1.6
        case .crazy88: return 2.8
        }
    }
}

public enum VisualStyleMode: String, Codable, Sendable, CaseIterable {
    case dynamicAuto
    case photorealNight
    case noirCrimson

    public var displayName: String {
        switch self {
        case .dynamicAuto: return "DYNAMIC OVERDRIVE"
        case .photorealNight: return "PHOTOREAL RAIN"
        case .noirCrimson: return "NOIR-CRIMSON"
        }
    }
}

public enum WeaponId: String, Codable, Sendable, CaseIterable {
    case m4a1
    case mp7
    case spas12
    case mk18
    case deagle
}

public struct WeaponStats: Sendable {
    public let id: WeaponId
    public let name: String
    public let shortName: String
    public let caliber: String
    public let damage: Float
    public let armorPen: Float
    public let fireRateSec: Float
    public let magSize: Int
    public let reloadSec: Float
    public let pellets: Int
    public let spreadRad: Float
    public let range: Float
    public let bulletSpeed: Float
    public let recoilKick: Float
    public let automatic: Bool
    public let suppressed: Bool
    public let tracerColor: SIMD3<Float>
    public let price: Int
    public let tier: Rarity
    public let description: String
}

public struct ItemDef: Sendable {
    public let id: String
    public let name: String
    public let shortName: String
    public let category: ItemCategory
    public let rarity: Rarity
    public let value: Int
    public let weight: Float
    public let stackable: Bool
    public let maxStack: Int
    public let description: String
    public let weaponId: WeaponId?
    public let armorMax: Float?
    public let armorReduction: Float?
    public let healAmount: Float?
    public let stopsBleed: Bool
    public let stimDurationSec: Float?
}

public struct InventoryItem: Codable, Sendable, Identifiable, Equatable {
    public let uid: String
    public let defId: String
    public var qty: Int
    public var durability: Float?

    public var id: String { uid }

    public init(uid: String = UUID().uuidString, defId: String, qty: Int = 1, durability: Float? = nil) {
        self.uid = uid
        self.defId = defId
        self.qty = qty
        self.durability = durability
    }
}

public struct HideoutLevels: Codable, Sendable, Equatable {
    public var medStation: Int
    public var armory: Int
    public var intelCenter: Int
    public var blackMarket: Int

    public init(medStation: Int = 0, armory: Int = 0, intelCenter: Int = 0, blackMarket: Int = 0) {
        self.medStation = medStation
        self.armory = armory
        self.intelCenter = intelCenter
        self.blackMarket = blackMarket
    }
}

public enum ContractObjectiveType: String, Codable, Sendable {
    case kills
    case extractValue
    case intel
    case boss
    case extracts
}

public struct ContractDef: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let giver: String
    public let description: String
    public let objectiveType: ContractObjectiveType
    public let target: Int
    public let rewardCash: Int
    public let rewardXp: Int
}

public struct ContractProgress: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public var progress: Int
    public var completed: Bool
    public var claimed: Bool
}

public struct LoreEntry: Sendable, Identifiable {
    public let id: String
    public let code: String
    public let title: String
    public let location: String
    public let timestamp: String
    public let author: String
    public let body: String
}

public struct GameSettings: Codable, Sendable, Equatable {
    public var masterVolume: Float
    public var muted: Bool
    public var goreLevel: GoreLevel
    public var visualStyle: VisualStyleMode
    public var bloomEnabled: Bool
    public var rainEnabled: Bool
    public var screenShake: Bool

    public init(
        masterVolume: Float = 0.78,
        muted: Bool = false,
        goreLevel: GoreLevel = .crazy88,
        visualStyle: VisualStyleMode = .dynamicAuto,
        bloomEnabled: Bool = true,
        rainEnabled: Bool = true,
        screenShake: Bool = true
    ) {
        self.masterVolume = masterVolume
        self.muted = muted
        self.goreLevel = goreLevel
        self.visualStyle = visualStyle
        self.bloomEnabled = bloomEnabled
        self.rainEnabled = rainEnabled
        self.screenShake = screenShake
    }
}

public struct PlayerProfile: Codable, Sendable, Equatable {
    public var callsign: String
    public var level: Int
    public var xp: Int
    public var cash: Int
    public var raidsPlayed: Int
    public var extractions: Int
    public var totalKills: Int
    public var totalValueExtracted: Int
    public var equippedWeaponId: WeaponId
    public var secondaryWeaponId: WeaponId
    public var equippedArmorId: String?
    public var backpack: [InventoryItem]
    public var stash: [InventoryItem]
    public var hideout: HideoutLevels
    public var contracts: [ContractProgress]
    public var unlockedLoreIds: [String]
    public var settings: GameSettings
}

public enum LootContainerKind: String, Sendable {
    case crate
    case medbag
    case safe
    case corpse
    case weaponsCase
}

public struct LootContainerData: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let kind: LootContainerKind
    public let x: Float
    public let z: Float
    public var items: [InventoryItem]
    public var searched: Bool
}

public enum TransitionPlateKind: String, Sendable, Equatable {
    case insertion
    case crazy88Breach
    case wardenBoss
    case extractionSuccess
    case kiaFlatline

    public var artFilename: String {
        switch self {
        case .insertion: return "plate_insertion.jpg"
        case .crazy88Breach: return "plate_crazy88.jpg"
        case .wardenBoss: return "plate_warden.jpg"
        case .extractionSuccess: return "plate_extract.jpg"
        case .kiaFlatline: return "plate_kia.jpg"
        }
    }

    public var headline: String {
        switch self {
        case .insertion: return "SECTOR 09 // DEADLOCK AVENUE"
        case .crazy88Breach: return "CRAZY 88 OVERDRIVE"
        case .wardenBoss: return "HVT DETECTED // THE WARDEN"
        case .extractionSuccess: return "EXTRACTION CONFIRMED"
        case .kiaFlatline: return "OPERATOR FLATLINED"
        }
    }

    public var subline: String {
        switch self {
        case .insertion: return "INSERTION VIA SOUTH STORM CORRIDOR — WATCH YOUR CORNERS"
        case .crazy88Breach: return "KUROGANE HOUSE PROTOCOL — ARTERIAL OVERDRIVE ENGAGED"
        case .wardenBoss: return "RIOT COMMAND EXOSHELL LOCKED ON YOUR POSITION"
        case .extractionSuccess: return "EMERALD FLARE LOCKED — CONTRABAND SECURED TO SAFEHOUSE"
        case .kiaFlatline: return "SIGNAL LOST IN DEADLOCK RAIN — CARRIED LOOT UNRECOVERED"
        }
    }

    public var accentHex: UInt32 {
        switch self {
        case .insertion: return 0xF59E0B
        case .crazy88Breach: return 0xFF1E38
        case .wardenBoss: return 0xF97316
        case .extractionSuccess: return 0x10B981
        case .kiaFlatline: return 0xEF4444
        }
    }
}

public struct RaidSummary: Sendable, Equatable {
    public let extracted: Bool
    public let durationSec: Int
    public let kills: Int
    public let headshots: Int
    public let katanaKills: Int
    public let bossKilled: Bool
    public let lootValue: Int
    public let xpEarned: Int
    public let itemsSecured: [InventoryItem]
    public let itemsLostCount: Int
    public let causeOfDeath: String?
}

public enum BleedSeverity: String, Sendable {
    case none
    case light
    case heavy
}

public struct KillFeedMessage: Sendable, Identifiable {
    public let id: String
    public let text: String
    public let accentHex: UInt32
    public let createdAt: TimeInterval

    public init(text: String, accentHex: UInt32, createdAt: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        self.id = UUID().uuidString
        self.text = text
        self.accentHex = accentHex
        self.createdAt = createdAt
    }
}

public struct RaidHudSnapshot: Sendable {
    public let hp: Int
    public let maxHp: Int
    public let armor: Int
    public let maxArmor: Int
    public let stamina: Int
    public let bleeding: BleedSeverity
    public let stimTimer: Float
    public let overdriveCharge: Float
    public let overdriveActive: Bool
    public let weaponName: String
    public let weaponCaliber: String
    public let magAmmo: Int
    public let magSize: Int
    public let reserveAmmo: Int
    public let reloading: Bool
    public let reloadProgress: Float
    public let flashlightOn: Bool
    public let raidTimeRemainingSec: Int
    public let zoneName: String
    public let kills: Int
    public let lootValue: Int
    public let backpackUsed: Int
    public let backpackMax: Int
    public let bandages: Int
    public let medkits: Int
    public let stims: Int
    public let grenades: Int
    public let extractProgress: Float
    public let extractName: String?
    public let nearestExtractDist: Int
    public let interactPrompt: String?
    public let healingLabel: String?
    public let healingProgress: Float
    public let damageFlash: Float
    public let playerX: Float
    public let playerZ: Float
    public let playerYaw: Float
    public let fps: Int
}
