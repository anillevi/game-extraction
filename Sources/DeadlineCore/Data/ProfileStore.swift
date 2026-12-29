import Foundation

public final class ProfileStore: @unchecked Sendable {
    public private(set) var profile: PlayerProfile
    public let storageURL: URL
    private let lock = NSLock()
    private var listeners: [UUID: @Sendable () -> Void] = [:]

    public init(storageURL: URL? = nil) {
        if let custom = storageURL {
            self.storageURL = custom
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let dir = appSupport.appendingPathComponent("DeadlineSector09", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.storageURL = dir.appendingPathComponent("profile.json")
        }
        self.profile = Self.loadFromDisk(url: self.storageURL)
    }

    public static func makeDefaultProfile() -> PlayerProfile {
        PlayerProfile(
            callsign: "GHOST-09",
            level: 1,
            xp: 0,
            cash: 2500,
            raidsPlayed: 0,
            extractions: 0,
            totalKills: 0,
            totalValueExtracted: 0,
            equippedWeaponId: .m4a1,
            secondaryWeaponId: .deagle,
            equippedArmorId: "armor_kevlar",
            backpack: [
                InventoryItem(defId: "med_bandage", qty: 3),
                InventoryItem(defId: "med_ifak", qty: 1),
                InventoryItem(defId: "med_stim", qty: 1),
                InventoryItem(defId: "ord_frag", qty: 2),
                InventoryItem(defId: "ammo_pack", qty: 2),
            ],
            stash: [
                InventoryItem(defId: "wpn_spas12", qty: 1),
                InventoryItem(defId: "wpn_mp7", qty: 1),
                InventoryItem(defId: "armor_kevlar", qty: 1),
                InventoryItem(defId: "med_bandage", qty: 4),
                InventoryItem(defId: "med_ifak", qty: 2),
                InventoryItem(defId: "ord_frag", qty: 2),
                InventoryItem(defId: "ammo_pack", qty: 2),
            ],
            hideout: HideoutLevels(),
            contracts: GameCatalog.contracts.map {
                ContractProgress(id: $0.id, progress: 0, completed: false, claimed: false)
            },
            unlockedLoreIds: ["lore_convoy"],
            settings: GameSettings()
        )
    }

    private static func loadFromDisk(url: URL) -> PlayerProfile {
        guard let data = try? Data(contentsOf: url),
              var decoded = try? JSONDecoder().decode(PlayerProfile.self, from: data) else {
            return makeDefaultProfile()
        }
        // Ensure all contracts exist even across updates
        for c in GameCatalog.contracts {
            if !decoded.contracts.contains(where: { $0.id == c.id }) {
                decoded.contracts.append(ContractProgress(id: c.id, progress: 0, completed: false, claimed: false))
            }
        }
        return decoded
    }

    public func save() {
        let copy = profile
        let url = storageURL
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(copy) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    @discardableResult
    public func subscribe(_ fn: @escaping @Sendable () -> Void) -> UUID {
        let id = UUID()
        lock.lock()
        listeners[id] = fn
        lock.unlock()
        return id
    }

    public func unsubscribe(_ id: UUID) {
        lock.lock()
        listeners.removeValue(forKey: id)
        lock.unlock()
    }

    private func notify() {
        save()
        lock.lock()
        let copy = Array(listeners.values)
        lock.unlock()
        for fn in copy { fn() }
    }

    public func resetProfile() {
        profile = Self.makeDefaultProfile()
        notify()
    }

    public func updateSettings(_ mutate: (inout GameSettings) -> Void) {
        mutate(&profile.settings)
        notify()
    }

    public func sellMultiplier() -> Double {
        0.68 + Double(profile.hideout.blackMarket) * 0.12
    }

    public func sellValue(defId: String, qty: Int = 1) -> Int {
        guard let def = GameCatalog.items[defId] else { return 0 }
        return Int((Double(def.value) * sellMultiplier()).rounded()) * qty
    }

    public func xpForNextLevel() -> Int {
        500 + (profile.level - 1) * 350
    }

    @discardableResult
    public static func addItem(to list: inout [InventoryItem], defId: String, qty: Int = 1, maxSlots: Int = 36) -> Bool {
        guard let def = GameCatalog.items[defId] else { return false }
        var remaining = qty

        if def.stackable {
            for idx in list.indices {
                if list[idx].defId == defId && list[idx].qty < def.maxStack {
                    let add = min(def.maxStack - list[idx].qty, remaining)
                    list[idx].qty += add
                    remaining -= add
                    if remaining <= 0 { return true }
                }
            }
        }

        while remaining > 0 {
            if list.count >= maxSlots { return false }
            let take = def.stackable ? min(def.maxStack, remaining) : 1
            list.append(InventoryItem(defId: defId, qty: take, durability: def.armorMax))
            remaining -= take
        }
        return true
    }

    @discardableResult
    public func moveItem(fromStash: Bool, uid: String) -> Bool {
        if fromStash {
            guard let idx = profile.stash.firstIndex(where: { $0.uid == uid }) else { return false }
            let item = profile.stash[idx]
            if Self.addItem(to: &profile.backpack, defId: item.defId, qty: item.qty, maxSlots: 14) {
                profile.stash.remove(at: idx)
                notify()
                return true
            }
            return false
        } else {
            guard let idx = profile.backpack.firstIndex(where: { $0.uid == uid }) else { return false }
            let item = profile.backpack[idx]
            if Self.addItem(to: &profile.stash, defId: item.defId, qty: item.qty, maxSlots: 36) {
                profile.backpack.remove(at: idx)
                notify()
                return true
            }
            return false
        }
    }

    @discardableResult
    public func equipItem(fromStash: Bool, uid: String) -> Bool {
        let item: InventoryItem
        if fromStash {
            guard let idx = profile.stash.firstIndex(where: { $0.uid == uid }) else { return false }
            item = profile.stash[idx]
            guard let def = GameCatalog.items[item.defId] else { return false }
            if def.category == .weapon, let wId = def.weaponId {
                let prev = profile.equippedWeaponId
                profile.equippedWeaponId = wId
                profile.stash.remove(at: idx)
                Self.addItem(to: &profile.stash, defId: "wpn_\(prev.rawValue)", qty: 1, maxSlots: 36)
                notify()
                return true
            } else if def.category == .armor {
                let prev = profile.equippedArmorId
                profile.equippedArmorId = def.id
                profile.stash.remove(at: idx)
                if let prev {
                    Self.addItem(to: &profile.stash, defId: prev, qty: 1, maxSlots: 36)
                }
                notify()
                return true
            }
        } else {
            guard let idx = profile.backpack.firstIndex(where: { $0.uid == uid }) else { return false }
            item = profile.backpack[idx]
            guard let def = GameCatalog.items[item.defId] else { return false }
            if def.category == .weapon, let wId = def.weaponId {
                let prev = profile.equippedWeaponId
                profile.equippedWeaponId = wId
                profile.backpack.remove(at: idx)
                Self.addItem(to: &profile.stash, defId: "wpn_\(prev.rawValue)", qty: 1, maxSlots: 36)
                notify()
                return true
            } else if def.category == .armor {
                let prev = profile.equippedArmorId
                profile.equippedArmorId = def.id
                profile.backpack.remove(at: idx)
                if let prev {
                    Self.addItem(to: &profile.stash, defId: prev, qty: 1, maxSlots: 36)
                }
                notify()
                return true
            }
        }
        return false
    }

    @discardableResult
    public func buyItem(defId: String) -> Bool {
        guard let def = GameCatalog.items[defId], profile.cash >= def.value else { return false }
        guard Self.addItem(to: &profile.stash, defId: defId, qty: 1, maxSlots: 36) else { return false }
        profile.cash -= def.value
        notify()
        return true
    }

    @discardableResult
    public func sellItem(fromStash: Bool, uid: String) -> Int {
        if fromStash {
            guard let idx = profile.stash.firstIndex(where: { $0.uid == uid }) else { return 0 }
            let it = profile.stash.remove(at: idx)
            let payout = sellValue(defId: it.defId, qty: it.qty)
            profile.cash += payout
            notify()
            return payout
        } else {
            guard let idx = profile.backpack.firstIndex(where: { $0.uid == uid }) else { return 0 }
            let it = profile.backpack.remove(at: idx)
            let payout = sellValue(defId: it.defId, qty: it.qty)
            profile.cash += payout
            notify()
            return payout
        }
    }

    @discardableResult
    public func sellAllValuables() -> Int {
        var total = 0
        func strip(_ list: inout [InventoryItem]) {
            list.removeAll { it in
                guard let def = GameCatalog.items[it.defId],
                      def.category == .valuable || def.category == .intel else { return false }
                total += sellValue(defId: it.defId, qty: it.qty)
                return true
            }
        }
        strip(&profile.stash)
        strip(&profile.backpack)
        if total > 0 {
            profile.cash += total
            notify()
        }
        return total
    }

    public func hideoutLevel(for id: String) -> Int {
        switch id {
        case "medStation": return profile.hideout.medStation
        case "armory": return profile.hideout.armory
        case "intelCenter": return profile.hideout.intelCenter
        case "blackMarket": return profile.hideout.blackMarket
        default: return 0
        }
    }

    @discardableResult
    public func upgradeHideout(id: String) -> Bool {
        guard let def = GameCatalog.hideoutUpgrades.first(where: { $0.id == id }) else { return false }
        let lvl = hideoutLevel(for: id)
        guard lvl < def.maxLevel else { return false }
        let cost = def.costs[lvl]
        guard profile.cash >= cost else { return false }

        profile.cash -= cost
        switch id {
        case "medStation": profile.hideout.medStation += 1
        case "armory": profile.hideout.armory += 1
        case "intelCenter": profile.hideout.intelCenter += 1
        case "blackMarket": profile.hideout.blackMarket += 1
        default: return false
        }
        notify()
        return true
    }

    @discardableResult
    public func claimContract(id: String) -> Bool {
        guard let idx = profile.contracts.firstIndex(where: { $0.id == id }),
              let def = GameCatalog.contracts.first(where: { $0.id == id }),
              profile.contracts[idx].completed,
              !profile.contracts[idx].claimed else { return false }
        profile.contracts[idx].claimed = true
        profile.cash += def.rewardCash
        addXp(def.rewardXp)
        notify()
        return true
    }

    @discardableResult
    public func unlockLore(_ loreId: String) -> Bool {
        guard !profile.unlockedLoreIds.contains(loreId) else { return false }
        profile.unlockedLoreIds.append(loreId)
        notify()
        return true
    }

    public func addXp(_ amount: Int) {
        profile.xp += amount
        while profile.xp >= xpForNextLevel() {
            profile.xp -= xpForNextLevel()
            profile.level += 1
        }
    }

    public func applyRaidOutcome(_ summary: RaidSummary, finalBackpack: [InventoryItem]) {
        profile.raidsPlayed += 1
        profile.totalKills += summary.kills
        addXp(summary.xpEarned)

        for cDef in GameCatalog.contracts {
            guard let idx = profile.contracts.firstIndex(where: { $0.id == cDef.id }),
                  !profile.contracts[idx].completed else { continue }
            switch cDef.objectiveType {
            case .kills:
                profile.contracts[idx].progress += summary.kills
            case .extracts:
                if summary.extracted { profile.contracts[idx].progress += 1 }
            case .extractValue:
                if summary.extracted { profile.contracts[idx].progress += summary.lootValue }
            case .boss:
                if summary.bossKilled { profile.contracts[idx].progress += 1 }
            case .intel:
                if summary.extracted {
                    let count = finalBackpack.reduce(0) { acc, it in
                        acc + (GameCatalog.items[it.defId]?.category == .intel ? it.qty : 0)
                    }
                    profile.contracts[idx].progress += count
                }
            }
            if profile.contracts[idx].progress >= cDef.target {
                profile.contracts[idx].progress = cDef.target
                profile.contracts[idx].completed = true
            }
        }

        if summary.extracted {
            profile.extractions += 1
            profile.totalValueExtracted += summary.lootValue
            var keepInPack: [InventoryItem] = []
            for item in finalBackpack {
                guard let def = GameCatalog.items[item.defId] else { continue }
                if def.category == .valuable || def.category == .intel || def.category == .weapon || def.category == .armor {
                    if !Self.addItem(to: &profile.stash, defId: item.defId, qty: item.qty, maxSlots: 36) {
                        keepInPack.append(item)
                    }
                } else {
                    keepInPack.append(item)
                }
            }
            profile.backpack = keepInPack
        } else {
            profile.backpack = [
                InventoryItem(defId: "med_bandage", qty: 2),
                InventoryItem(defId: "ammo_pack", qty: 1),
            ]
            if profile.cash < 500 {
                profile.cash += 600
            }
        }
        notify()
    }
}
