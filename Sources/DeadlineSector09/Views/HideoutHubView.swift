import DeadlineCore
import SwiftUI

struct HideoutHubView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        let _ = controller.revision
        let p = controller.profile

        ZStack {
            // Bespoke Nano Banana Key Art Backdrop
            if let keyArt = AppController.loadArtNSImage(named: "key_art.jpg") {
                Image(nsImage: keyArt)
                    .resizable()
                    .scaledToFill()
                    .brightness(-0.24)
                    .contrast(1.12)
                    .ignoresSafeArea()
            } else {
                Color(hex: 0x070A10).ignoresSafeArea()
            }

            LinearGradient(
                colors: [
                    Color(hex: 0x070A10, alpha: 0.92),
                    Color(hex: 0x070A10, alpha: 0.62),
                    Color(hex: 0x070A10, alpha: 0.95),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar(profile: p)

                ScrollView {
                    Group {
                        switch controller.activeTab {
                        case .loadout: loadoutTab(profile: p)
                        case .trader: traderTab(profile: p)
                        case .hideout: hideoutTab(profile: p)
                        case .contracts: contractsLoreTab(profile: p)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private func headerBar(profile p: PlayerProfile) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SECTOR 09 // APPLE SILICON METAL 3 NATIVE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(2.2)
                    .foregroundStyle(Color(hex: 0xF59E0B))
                Text("DEADLINE: DEADLOCK AVENUE")
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(.white)
            }

            Spacer()

            HStack(spacing: 4) {
                ForEach(HubTab.allCases, id: \.self) { tab in
                    Button {
                        controller.audio.playUiClick()
                        controller.activeTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(controller.activeTab == tab ? Color(hex: 0xF59E0B) : Color.clear)
                            .foregroundStyle(controller.activeTab == tab ? Color.black : Color.white.opacity(0.75))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Color.black.opacity(0.55))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.14), lineWidth: 1))

            Spacer()

            HStack(spacing: 8) {
                statPill(label: "LVL", value: "\(p.level)", accent: .white)
                statPill(label: "CREDITS", value: "₡\(p.cash.formatted())", accent: Color(hex: 0xF59E0B))
                statPill(label: "EXTRACTS", value: "\(p.extractions)/\(p.raidsPlayed)", accent: Color(hex: 0x10B981))

                Button {
                    controller.store.updateSettings { $0.muted.toggle() }
                    controller.audio.playUiClick()
                } label: {
                    Text(p.settings.muted ? "SFX OFF" : "SFX ON")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)

                Button {
                    controller.togglePauseModal()
                } label: {
                    Text("SETTINGS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(hex: 0x090D16, alpha: 0.88))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
        }
    }

    private func statPill(label: String, value: String, accent: Color) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.45))
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.5))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func loadoutTab(profile p: PlayerProfile) -> some View {
        let weapon = GameCatalog.weapons[p.equippedWeaponId]!
        let armorDef = p.equippedArmorId.flatMap { GameCatalog.items[$0] }
        let maxHp = 100 + p.hideout.medStation * 15
        let packVal = p.backpack.reduce(0) { $0 + (GameCatalog.items[$1.defId]?.value ?? 0) * $1.qty }

        return HStack(alignment: .top, spacing: 16) {
            // Left: Operator Loadout & Deploy CTA
            VStack(alignment: .leading, spacing: 12) {
                panelHeader("OPERATOR RIG", meta: "HP \(maxHp) · ARMORY +\(p.hideout.armory * 10)%")

                equipCard(
                    slot: "PRIMARY WEAPON [1]",
                    title: weapon.name,
                    accent: Color(hex: 0xF59E0B),
                    stats: ["CAL \(weapon.caliber)", "DMG \(Int(weapon.damage))\(weapon.pellets > 1 ? "x\(weapon.pellets)" : "")", "MAG \(weapon.magSize)", weapon.suppressed ? "SUPPRESSED" : "LOUD"]
                )

                equipCard(
                    slot: "BALLISTIC ARMOR",
                    title: armorDef?.name ?? "NO ARMOR EQUIPPED",
                    accent: Color(hex: 0x38BDF8),
                    stats: ["AP \(Int(armorDef?.armorMax ?? 0))", "MITIGATION \(Int((armorDef?.armorReduction ?? 0) * 100))%"]
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text("COMBAT GORE INTENSITY")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.5))
                    HStack(spacing: 6) {
                        ForEach(GoreLevel.allCases, id: \.self) { lvl in
                            Button {
                                controller.store.updateSettings { $0.goreLevel = lvl }
                                controller.audio.playUiClick()
                            } label: {
                                Text(lvl.displayName)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(p.settings.goreLevel == lvl ? Color(hex: 0xEF4444, alpha: 0.28) : Color.black.opacity(0.45))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(p.settings.goreLevel == lvl ? Color(hex: 0xEF4444) : Color.white.opacity(0.14), lineWidth: 1))
                                    .foregroundStyle(p.settings.goreLevel == lvl ? Color(hex: 0xFCA5A5) : Color.white.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("METAL 3 STYLISTIC RENDER MODE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.5))
                    HStack(spacing: 6) {
                        ForEach(VisualStyleMode.allCases, id: \.self) { mode in
                            Button {
                                controller.store.updateSettings { $0.visualStyle = mode }
                                controller.audio.playUiClick()
                            } label: {
                                Text(mode.displayName)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(p.settings.visualStyle == mode ? Color(hex: 0x38BDF8, alpha: 0.24) : Color.black.opacity(0.45))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(p.settings.visualStyle == mode ? Color(hex: 0x38BDF8) : Color.white.opacity(0.14), lineWidth: 1))
                                    .foregroundStyle(p.settings.visualStyle == mode ? Color(hex: 0xBAE6FD) : Color.white.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    controller.deployToRaid()
                } label: {
                    Text("DEPLOY TO SECTOR 09")
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .tracking(2.2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0xF59E0B), Color(hex: 0xEA580C)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(color: Color(hex: 0xF59E0B, alpha: 0.45), radius: 16)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    Text("CONTROLS (KEYBOARD + MOUSE + GAMECONTROLLER)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0xF59E0B))
                    Text("WASD Move · SHIFT Sprint · LMB Fire · V / RMB Katana Deflect")
                    Text("R Reload · Q Swap · F Flashlight · G Frag · B Noir Overdrive")
                    Text("4 Bandage · 5 IFAK · 6 Adrenaline · E Loot/Lore · TAB Pack")
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.62))
                .padding(.top, 4)
            }
            .padding(16)
            .frame(width: 345)
            .background(Color(hex: 0x0D121B, alpha: 0.90))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Middle: Raid Backpack
            VStack(alignment: .leading, spacing: 12) {
                panelHeader("RAID BACKPACK (CARRIED)", meta: "\(p.backpack.count)/14 · ₡\(packVal.formatted())")
                if p.backpack.isEmpty {
                    Text("Backpack empty. Transfer meds, frags & ammo from Hideout Stash.")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.5))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 8)], spacing: 8) {
                        ForEach(p.backpack) { item in
                            inventoryCard(item: item, inStash: false)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color(hex: 0x0D121B, alpha: 0.88))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Right: Hideout Stash
            VStack(alignment: .leading, spacing: 12) {
                panelHeader("HIDEOUT STASH (SAFE)", meta: "\(p.stash.count)/36 SLOTS")
                if p.stash.isEmpty {
                    Text("Stash empty. Extract contraband from Sector 09.")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.5))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 8)], spacing: 8) {
                        ForEach(p.stash) { item in
                            inventoryCard(item: item, inStash: true)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color(hex: 0x0D121B, alpha: 0.88))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func inventoryCard(item: InventoryItem, inStash: Bool) -> some View {
        let def = GameCatalog.items[item.defId]
        let rarityColor = Color(hex: def?.rarity.hexColor ?? 0x94A3B8)
        let sellPrice = controller.store.sellValue(defId: item.defId, qty: item.qty)
        let canEquip = def?.category == .weapon || def?.category == .armor

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(def?.shortName ?? item.defId)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                Text(item.qty > 1 ? "x\(item.qty)" : (def?.rarity.rawValue.uppercased() ?? ""))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF59E0B))
            }
            HStack {
                Text(def?.category.rawValue.uppercased() ?? "")
                Spacer()
                Text("₡\(sellPrice.formatted())")
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.6))

            HStack(spacing: 4) {
                if canEquip {
                    tinyActionBtn("EQUIP") {
                        controller.store.equipItem(fromStash: inStash, uid: item.uid)
                        controller.audio.playReload(done: true)
                    }
                }
                tinyActionBtn(inStash ? "TO PACK" : "TO STASH") {
                    controller.store.moveItem(fromStash: inStash, uid: item.uid)
                    controller.audio.playUiClick()
                }
                tinyActionBtn("SELL") {
                    controller.store.sellItem(fromStash: inStash, uid: item.uid)
                    controller.audio.playLootPickup()
                }
            }
        }
        .padding(9)
        .background(Color(hex: 0x141B27, alpha: 0.9))
        .overlay(alignment: .leading) {
            Rectangle().fill(rarityColor).frame(width: 3)
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func traderTab(profile p: PlayerProfile) -> some View {
        let sellable = (p.stash + p.backpack).reduce(0) { acc, it in
            guard let d = GameCatalog.items[it.defId], d.category == .valuable || d.category == .intel else { return acc }
            return acc + controller.store.sellValue(defId: it.defId, qty: it.qty)
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                panelHeader("BLACK MARKET ARMS & TRAUMA BROKER", meta: "PAYOUT MULTIPLIER \(Int(controller.store.sellMultiplier() * 100))%")
                Spacer()
                Button {
                    if controller.store.sellAllValuables() > 0 { controller.audio.playLootPickup() }
                } label: {
                    Text("SELL ALL CONTRABAND (+₡\(sellable.formatted()))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(sellable > 0 ? Color(hex: 0x10B981) : Color.white.opacity(0.1))
                        .foregroundStyle(sellable > 0 ? .black : .white.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(sellable <= 0)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                ForEach(GameCatalog.traderCatalog, id: \.self) { id in
                    if let def = GameCatalog.items[id] {
                        let afford = p.cash >= def.value
                        VStack(alignment: .leading, spacing: 8) {
                            Text(def.name)
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                            Text(def.description)
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.65))
                                .lineLimit(3)
                            Spacer(minLength: 2)
                            HStack {
                                Text(def.category.rawValue.uppercased())
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.5))
                                Spacer()
                                Text("₡\(def.value.formatted())")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: 0xF59E0B))
                            }
                            Button {
                                if controller.store.buyItem(defId: id) { controller.audio.playLootPickup() }
                            } label: {
                                Text("BUY TO STASH")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(afford ? Color(hex: 0xF59E0B) : Color.white.opacity(0.08))
                                    .foregroundStyle(afford ? .black : .white.opacity(0.35))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                            .disabled(!afford)
                        }
                        .padding(12)
                        .background(Color(hex: 0x141B27, alpha: 0.92))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Color(hex: def.rarity.hexColor)).frame(width: 3)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
        .padding(16)
        .background(Color(hex: 0x0D121B, alpha: 0.90))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func hideoutTab(profile p: PlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            panelHeader("SAFEHOUSE UPGRADES", meta: "PERMANENT OPERATOR BONUSES")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12)], spacing: 12) {
                ForEach(GameCatalog.hideoutUpgrades) { u in
                    let lvl = controller.store.hideoutLevel(for: u.id)
                    let maxed = lvl >= u.maxLevel
                    let cost = maxed ? 0 : u.costs[lvl]
                    let afford = !maxed && p.cash >= cost

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(u.name)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("LVL \(lvl)/\(u.maxLevel)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0xF59E0B))
                        }
                        Text("CURRENT: \(lvl == 0 ? "Unbuilt (Base stats)" : u.summaryForLevel(lvl))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.65))
                        if !maxed {
                            Text("NEXT: \(u.summaryForLevel(lvl + 1))")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Color(hex: 0x10B981))
                            Button {
                                if controller.store.upgradeHideout(id: u.id) { controller.audio.playHealComplete() }
                            } label: {
                                Text("UPGRADE — ₡\(cost.formatted())")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(afford ? Color(hex: 0xF59E0B) : Color.white.opacity(0.08))
                                    .foregroundStyle(afford ? .black : .white.opacity(0.35))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                            .disabled(!afford)
                        } else {
                            Text("MAX LEVEL REACHED ✓")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0x10B981))
                        }
                    }
                    .padding(14)
                    .background(Color(hex: 0x141B27, alpha: 0.92))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
        .padding(16)
        .background(Color(hex: 0x0D121B, alpha: 0.90))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func contractsLoreTab(profile p: PlayerProfile) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                panelHeader("EXTRACTION CONTRACTS", meta: "BOUNTY PAYOUTS")
                ForEach(GameCatalog.contracts) { c in
                    let prog = p.contracts.first { $0.id == c.id }
                    let pct = min(1.0, Double(prog?.progress ?? 0) / Double(max(1, c.target)))
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(c.title).font(.system(size: 12, weight: .bold, design: .monospaced))
                            Spacer()
                            Text(c.giver).font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.white.opacity(0.55))
                        }
                        Text(c.description).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.68))
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.1))
                                Capsule().fill(Color(hex: 0x10B981)).frame(width: geo.size.width * pct)
                            }
                        }
                        .frame(height: 6)
                        HStack {
                            Text("\(prog?.progress ?? 0) / \(c.target)")
                            Spacer()
                            Text("₡\(c.rewardCash.formatted()) + \(c.rewardXp) XP").foregroundStyle(Color(hex: 0xF59E0B))
                        }
                        .font(.system(size: 10, design: .monospaced))
                        if prog?.claimed == true {
                            Text("CLAIMED ✓").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: 0x10B981))
                        } else if prog?.completed == true {
                            Button {
                                if controller.store.claimContract(id: c.id) { controller.audio.playHealComplete() }
                            } label: {
                                Text("CLAIM BOUNTY")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(Color(hex: 0x10B981))
                                    .foregroundStyle(.black)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(Color(hex: 0x141B27, alpha: 0.92))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(prog?.completed == true ? Color(hex: 0x10B981, alpha: 0.6) : Color.white.opacity(0.12), lineWidth: 1))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0x0D121B, alpha: 0.90))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 12) {
                panelHeader("SECTOR 09 ARCHIVE // WHAT HAPPENED HERE?", meta: "\(p.unlockedLoreIds.count)/\(GameCatalog.loreEntries.count)")
                ForEach(GameCatalog.loreEntries) { entry in
                    let unlocked = p.unlockedLoreIds.contains(entry.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(unlocked ? entry.title : "ENCRYPTED FIELD TERMINAL")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(unlocked ? Color(hex: 0x38BDF8) : Color.white.opacity(0.4))
                            Spacer()
                            Text(entry.code).font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.white.opacity(0.45))
                        }
                        Text(unlocked ? "\(entry.location) · \(entry.author)" : "Decrypt terminal at \(entry.location) during a raid.")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.62))
                        if unlocked {
                            Button {
                                controller.openLore(entry.id)
                            } label: {
                                Text("READ DOSSIER")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(Color(hex: 0x141B27, alpha: 0.92))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12), lineWidth: 1))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0x0D121B, alpha: 0.90))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func panelHeader(_ title: String, meta: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .tracking(1.6)
                .foregroundStyle(.white)
            Spacer()
            Text(meta)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.55))
        }
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
        }
    }

    private func equipCard(slot: String, title: String, accent: Color, stats: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(slot).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(Color.white.opacity(0.45))
            Text(title).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(.white)
            HStack(spacing: 10) {
                ForEach(stats, id: \.self) { s in
                    Text(s).font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.white.opacity(0.68))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(hex: 0x141B27, alpha: 0.92))
        .overlay(alignment: .leading) { Rectangle().fill(accent).frame(width: 3) }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func tinyActionBtn(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.16), lineWidth: 1))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}
