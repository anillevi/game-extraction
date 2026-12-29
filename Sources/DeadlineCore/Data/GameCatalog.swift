import Foundation
import simd

public enum GameCatalog {
    public static let weapons: [WeaponId: WeaponStats] = [
        .m4a1: WeaponStats(
            id: .m4a1,
            name: "M4A1-S PHANTOM",
            shortName: "M4A1-S",
            caliber: "5.56x45mm",
            damage: 30,
            armorPen: 0.44,
            fireRateSec: 0.11,
            magSize: 30,
            reloadSec: 1.7,
            pellets: 1,
            spreadRad: 0.03,
            range: 48,
            bulletSpeed: 98,
            recoilKick: 0.24,
            automatic: true,
            suppressed: true,
            tracerColor: SIMD3<Float>(1.0, 0.84, 0.48),
            price: 2400,
            tier: .rare,
            description: "Suppressed tactical carbine with tight recoil control and rail-mounted weapon light."
        ),
        .mp7: WeaponStats(
            id: .mp7,
            name: "MP7A2 VECTOR CQB",
            shortName: "MP7A2",
            caliber: "4.6x30mm",
            damage: 21,
            armorPen: 0.52,
            fireRateSec: 0.072,
            magSize: 40,
            reloadSec: 1.4,
            pellets: 1,
            spreadRad: 0.05,
            range: 36,
            bulletSpeed: 88,
            recoilKick: 0.16,
            automatic: true,
            suppressed: false,
            tracerColor: SIMD3<Float>(1.0, 0.90, 0.62),
            price: 1650,
            tier: .uncommon,
            description: "High-RPM personal defense weapon engineered for room clearing and armor shredding."
        ),
        .spas12: WeaponStats(
            id: .spas12,
            name: "SPAS-12 BREACHER",
            shortName: "SPAS-12",
            caliber: "12 GA BUCK",
            damage: 20,
            armorPen: 0.24,
            fireRateSec: 0.52,
            magSize: 8,
            reloadSec: 2.05,
            pellets: 7,
            spreadRad: 0.15,
            range: 25,
            bulletSpeed: 76,
            recoilKick: 0.66,
            automatic: false,
            suppressed: false,
            tracerColor: SIMD3<Float>(1.0, 0.58, 0.26),
            price: 2100,
            tier: .rare,
            description: "Devastating combat shotgun. Turns tight corridors into Crazy 88 crime scenes."
        ),
        .mk18: WeaponStats(
            id: .mk18,
            name: "MK18 REAPER DMR",
            shortName: "MK18 DMR",
            caliber: "7.62x51mm",
            damage: 66,
            armorPen: 0.75,
            fireRateSec: 0.30,
            magSize: 15,
            reloadSec: 1.9,
            pellets: 1,
            spreadRad: 0.011,
            range: 64,
            bulletSpeed: 124,
            recoilKick: 0.48,
            automatic: false,
            suppressed: true,
            tracerColor: SIMD3<Float>(1.0, 0.72, 0.28),
            price: 4200,
            tier: .epic,
            description: "Designated marksman rifle punching armor-piercing 7.62 rounds down Deadlock Ave."
        ),
        .deagle: WeaponStats(
            id: .deagle,
            name: "KESTREL .50 AE",
            shortName: ".50 AE",
            caliber: ".50 AE",
            damage: 48,
            armorPen: 0.48,
            fireRateSec: 0.26,
            magSize: 9,
            reloadSec: 1.32,
            pellets: 1,
            spreadRad: 0.026,
            range: 38,
            bulletSpeed: 94,
            recoilKick: 0.42,
            automatic: false,
            suppressed: false,
            tracerColor: SIMD3<Float>(1.0, 0.74, 0.40),
            price: 950,
            tier: .common,
            description: "Heavy-caliber sidearm. Loud, brutal, and dependable when your rifle clicks dry."
        ),
    ]

    public static let items: [String: ItemDef] = {
        var dict: [String: ItemDef] = [:]
        func add(_ item: ItemDef) { dict[item.id] = item }

        for w in weapons.values {
            add(ItemDef(
                id: "wpn_\(w.id.rawValue)",
                name: w.name,
                shortName: w.shortName,
                category: .weapon,
                rarity: w.tier,
                value: w.price,
                weight: 3.2,
                stackable: false,
                maxStack: 1,
                description: w.description,
                weaponId: w.id,
                armorMax: nil,
                armorReduction: nil,
                healAmount: nil,
                stopsBleed: false,
                stimDurationSec: nil
            ))
        }

        add(ItemDef(
            id: "armor_kevlar", name: "CLASS III KEVLAR RIG", shortName: "KEVLAR III",
            category: .armor, rarity: .common, value: 850, weight: 4.0, stackable: false, maxStack: 1,
            description: "Standard ballistic carrier. Absorbs pistol and buckshot trauma.",
            weaponId: nil, armorMax: 60, armorReduction: 0.42, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "armor_ceramic", name: "CLASS V CERAMIC CARRIER", shortName: "PLATE V",
            category: .armor, rarity: .rare, value: 2200, weight: 6.2, stackable: false, maxStack: 1,
            description: "Black-ops ceramic plate rig rated against rifle rounds.",
            weaponId: nil, armorMax: 100, armorReduction: 0.62, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "armor_juggernaut", name: "WARDEN TITANIUM EXOSHELL", shortName: "TITAN VI",
            category: .armor, rarity: .contraband, value: 4800, weight: 8.5, stackable: false, maxStack: 1,
            description: "Experimental riot command exoshell stripped from The Warden.",
            weaponId: nil, armorMax: 150, armorReduction: 0.76, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))

        add(ItemDef(
            id: "med_bandage", name: "HEMOSTATIC BANDAGE", shortName: "BANDAGE",
            category: .med, rarity: .common, value: 140, weight: 0.2, stackable: true, maxStack: 6,
            description: "Quick-clot tactical wrap. Immediately stops light and arterial bleeds.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: 14, stopsBleed: true, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "med_ifak", name: "IFAK TRAUMA MEDKIT", shortName: "IFAK KIT",
            category: .med, rarity: .uncommon, value: 420, weight: 0.7, stackable: true, maxStack: 4,
            description: "Field trauma pouch restoring 65 HP and sealing active bleeds.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: 65, stopsBleed: true, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "med_stim", name: "V-88 ADRENALINE STIM", shortName: "ADRENALINE",
            category: .med, rarity: .rare, value: 680, weight: 0.25, stackable: true, maxStack: 4,
            description: "Combat neuro-stim granting +30% sprint speed, stamina surge, and pain suppression.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: 25, stopsBleed: false, stimDurationSec: 16
        ))

        add(ItemDef(
            id: "ord_frag", name: "M67 FRAG GRENADE", shortName: "FRAG M67",
            category: .grenade, rarity: .uncommon, value: 340, weight: 0.45, stackable: true, maxStack: 5,
            description: "High-explosive shrapnel grenade built to clear fortified rooms.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "ammo_pack", name: "AP TACTICAL AMMO CASE", shortName: "AP AMMO",
            category: .ammo, rarity: .common, value: 260, weight: 0.8, stackable: true, maxStack: 6,
            description: "Universal boxed military ammunition (+60 reserve rounds).",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))

        add(ItemDef(
            id: "val_watch", name: "GOLD CHRONOGRAPH", shortName: "CHRONO",
            category: .valuable, rarity: .uncommon, value: 720, weight: 0.3, stackable: true, maxStack: 4,
            description: "Blood-stained luxury timepiece pulled from an evacuated penthouse.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "val_gpu", name: "NEURAL COMPUTE BLADE", shortName: "AI BLADE",
            category: .valuable, rarity: .rare, value: 1650, weight: 1.4, stackable: true, maxStack: 3,
            description: "High-density tensor module salvaged from Meridian Biotech racks.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "val_crypto", name: "ENCRYPTED COLD WALLET", shortName: "COLD LEDGER",
            category: .valuable, rarity: .epic, value: 2850, weight: 0.2, stackable: true, maxStack: 3,
            description: "Hardware bearer ledger holding untraceable Syndicate slush funds.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "val_gold", name: "RESERVE GOLD BULLION", shortName: "GOLD BAR",
            category: .valuable, rarity: .epic, value: 3400, weight: 2.8, stackable: true, maxStack: 2,
            description: "1kg stamped bullion bar lifted from the Deadlock Reserve Vault.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "val_vial", name: "PROJECT ASTRA CRYO VIAL", shortName: "ASTRA VIAL",
            category: .valuable, rarity: .contraband, value: 5600, weight: 0.5, stackable: true, maxStack: 2,
            description: "Bio-sealed cryo sample from the SWAT convoy. Worth a fortune to brokers.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "intel_blackbox", name: "CONVOY BLACKBOX DRIVE", shortName: "BLACKBOX",
            category: .intel, rarity: .rare, value: 1450, weight: 0.6, stackable: true, maxStack: 4,
            description: "Encrypted telemetry drive pulled from the jackknifed BearCat convoy.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))
        add(ItemDef(
            id: "intel_keycard", name: "SECTOR 09 RED KEYCARD", shortName: "RED KEYCARD",
            category: .intel, rarity: .contraband, value: 3900, weight: 0.1, stackable: true, maxStack: 2,
            description: "Crimson biometric pass carried by The Warden.",
            weaponId: nil, armorMax: nil, armorReduction: nil, healAmount: nil, stopsBleed: false, stimDurationSec: nil
        ))

        return dict
    }()

    public static let traderCatalog: [String] = [
        "wpn_deagle", "wpn_mp7", "wpn_spas12", "wpn_m4a1", "wpn_mk18",
        "armor_kevlar", "armor_ceramic",
        "med_bandage", "med_ifak", "med_stim", "ord_frag", "ammo_pack",
    ]

    public struct HideoutUpgradeDef: Sendable, Identifiable {
        public let id: String
        public let name: String
        public let maxLevel: Int
        public let costs: [Int]
        public let summaryForLevel: @Sendable (Int) -> String
    }

    public static let hideoutUpgrades: [HideoutUpgradeDef] = [
        HideoutUpgradeDef(
            id: "medStation", name: "FIELD MED STATION", maxLevel: 3, costs: [1800, 4200, 8500],
            summaryForLevel: { lvl in "+\(lvl * 15) Max HP & -\(lvl * 15)% heal channel time" }
        ),
        HideoutUpgradeDef(
            id: "armory", name: "ARMORY WORKBENCH", maxLevel: 3, costs: [2200, 5000, 9500],
            summaryForLevel: { lvl in "+\(lvl * 10)% weapon damage & -\(lvl * 10)% reload time" }
        ),
        HideoutUpgradeDef(
            id: "intelCenter", name: "SIGINT RADAR ARRAY", maxLevel: 3, costs: [1600, 3800, 7400],
            summaryForLevel: { lvl in "+\(lvl * 18)m radar range & vault loot telemetry" }
        ),
        HideoutUpgradeDef(
            id: "blackMarket", name: "BLACK MARKET BROKER", maxLevel: 3, costs: [2000, 4600, 8800],
            summaryForLevel: { lvl in "+\(lvl * 12)% contraband sell payout" }
        ),
    ]

    public static let contracts: [ContractDef] = [
        ContractDef(
            id: "c_first_extract", title: "DEADLINE PROTOCOL", giver: "HANDLER VEX",
            description: "Survive Sector 09 and extract safely through an emerald flare zone.",
            objectiveType: .extracts, target: 1, rewardCash: 1500, rewardXp: 350
        ),
        ContractDef(
            id: "c_crazy88", title: "CRAZY 88 CLEANUP", giver: "BROKER KURO",
            description: "Eliminate 8 hostile Syndicate Enforcers, Scavs, or Black-Ops across Sector 09.",
            objectiveType: .kills, target: 8, rewardCash: 2800, rewardXp: 600
        ),
        ContractDef(
            id: "c_convoy_intel", title: "STREET ZERO AUTOPSY", giver: "ARCHIVIST ZERO",
            description: "Recover and extract with 2 Convoy Blackbox Drives or Sector Red Keycards.",
            objectiveType: .intel, target: 2, rewardCash: 3600, rewardXp: 800
        ),
        ContractDef(
            id: "c_blood_money", title: "BLOOD MONEY", giver: "BROKER KURO",
            description: "Extract a cumulative ₡6,000 in contraband and valuables from Deadlock Avenue.",
            objectiveType: .extractValue, target: 6000, rewardCash: 4500, rewardXp: 1000
        ),
        ContractDef(
            id: "c_warden", title: "DECAPITATE THE WARDEN", giver: "HANDLER VEX",
            description: "Locate and eliminate THE WARDEN patrolling the Checkpoint Armory & Bank.",
            objectiveType: .boss, target: 1, rewardCash: 6500, rewardXp: 1500
        ),
    ]

    public static let loreEntries: [LoreEntry] = [
        LoreEntry(
            id: "lore_convoy",
            code: "LOG-09A // CONVOY WRECKAGE",
            title: "WHAT HAPPENED ON DEADLOCK AVENUE",
            location: "Central Boulevard — SWAT Convoy",
            timestamp: "02:14 LOCAL — BLACKOUT +00:18",
            author: "CAPT. R. VANCE (ESCORT LEAD)",
            body: "Grid power died at 01:56. Two blocks south of Meridian Biotech, someone blew the storm-drain charges right under our lead BearCat. Before the smoke cleared, forty masked Syndicate blades and contractors poured out of Kurogane Club. They tore straight into Bio-Unit 3 for the Astra cryo vials. We barricaded the avenue and popped red flares. Evacuation choppers aborted. Nobody is coming for this street."
        ),
        LoreEntry(
            id: "lore_club",
            code: "LOG-09B // KUROGANE HOUSE",
            title: "THE RAIN-SOAKED MASSACRE",
            location: "Kurogane Club — East Alley",
            timestamp: "02:47 LOCAL — BLACKOUT +00:51",
            author: "INTERCEPTED SYNDICATE COMMS",
            body: "Kurogane was supposed to be neutral ground. When the Black-Ops hit-team breached the front shutters to reclaim the stolen manifests, the house guard locked the steel doors from the inside and killed the main lights. Only muzzle flashes, katana steel, and weapon lights in the dark. Forty-two seconds later the floor was ankle-deep in crimson. Keep your safety off and watch the pillars."
        ),
        LoreEntry(
            id: "lore_clinic",
            code: "LOG-09C // MERIDIAN BIOTECH",
            title: "PROJECT ASTRA CONTAINMENT",
            location: "Meridian Clinic — West Wing",
            timestamp: "03:11 LOCAL — BLACKOUT +01:15",
            author: "DR. ELENA MARQUEZ",
            body: "The V-88 neural-stim compound works too well—zero pain response, hyper-reflexive motor fire, complete disregard for arterial trauma. Our backup generators only hold emergency amber lighting now. I hid the remaining cryo vials inside the bank vault across the boulevard before the Warden sealed the armory checkpoint."
        ),
        LoreEntry(
            id: "lore_armory",
            code: "LOG-09D // CHECKPOINT ARMORY",
            title: "STANDING ORDER: ZERO WITNESSES",
            location: "Sector 09 Checkpoint Armory",
            timestamp: "03:58 LOCAL — BLACKOUT +02:02",
            author: "UNIT COMMANDER 'THE WARDEN'",
            body: "District perimeter is permanently quarantined. Freelance extractors are entering through the south storm tunnels to strip the boulevard clean. Lethal force authorized across all corridors. Hold the Armory and Bank Vault until daylight firebombing clears Sector 09."
        ),
    ]
}
