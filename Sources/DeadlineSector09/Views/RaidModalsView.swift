import DeadlineCore
import SwiftUI

struct RaidModalsView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        let _ = controller.revision

        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture {
                    if controller.activeModal != .debrief { controller.closeModal() }
                }

            switch controller.activeModal {
            case .none:
                EmptyView()
            case .loot(let cid):
                lootModal(containerId: cid)
            case .backpack:
                lootModal(containerId: nil)
            case .lore(let loreId):
                loreModal(loreId: loreId)
            case .settings:
                settingsModal()
            case .debrief:
                debriefModal()
            }
        }
    }

    private func lootModal(containerId: String?) -> some View {
        let container = containerId.flatMap { id in
            controller.simulation.map.lootContainers.first { $0.id == id }
        }
        let pack = controller.simulation.raidBackpack

        return VStack(spacing: 0) {
            HStack {
                Text(container != nil ? "SEARCHING // \(container!.name)" : "TACTICAL RAID BACKPACK")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF59E0B))
                Spacer()
                if let c = container, !c.items.isEmpty {
                    Button("LOOT ALL [SPACE]") {
                        controller.lootAll(containerId: c.id)
                    }
                    .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xF59E0B), fg: .black))
                }
                Button("CLOSE [ESC]") { controller.closeModal() }
                    .buttonStyle(TacticalButtonStyle(bg: Color.white.opacity(0.1), fg: .white))
            }
            .padding(14)
            .background(Color(hex: 0x070A10))

            HStack(alignment: .top, spacing: 14) {
                if let c = container {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(c.name) (\(c.items.count) ITEMS)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.7))
                        ScrollView {
                            if c.items.isEmpty {
                                Text("Container stripped clean.").font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.white.opacity(0.45))
                            } else {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                                    ForEach(c.items) { it in
                                        raidItemTile(item: it, primaryTitle: "TAKE", secondaryTitle: nil) {
                                            controller.lootItem(containerId: c.id, itemUid: it.uid)
                                        } onSecondary: {}
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("YOUR BACKPACK (\(pack.count)/\(controller.simulation.maxBackpackSlots))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.7))
                    ScrollView {
                        if pack.isEmpty {
                            Text("Backpack empty.").font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.white.opacity(0.45))
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                                ForEach(pack) { it in
                                    let def = GameCatalog.items[it.defId]
                                    let usable = def?.category == .weapon || def?.category == .armor || def?.category == .med
                                    raidItemTile(item: it, primaryTitle: usable ? "USE/EQUIP" : nil, secondaryTitle: "DROP") {
                                        controller.useRaidItem(uid: it.uid)
                                    } onSecondary: {
                                        controller.dropRaidItem(uid: it.uid)
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .frame(width: 780, height: 480)
        .background(Color(hex: 0x101621))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xF59E0B, alpha: 0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func raidItemTile(
        item: InventoryItem,
        primaryTitle: String?,
        secondaryTitle: String?,
        onPrimary: @escaping () -> Void,
        onSecondary: @escaping () -> Void
    ) -> some View {
        let def = GameCatalog.items[item.defId]
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(def?.shortName ?? item.defId).font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                if item.qty > 1 { Text("x\(item.qty)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Color(hex: 0xF59E0B)) }
            }
            Text("₡\(((def?.value ?? 0) * item.qty).formatted())")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.6))
            HStack(spacing: 4) {
                if let pTitle = primaryTitle {
                    Button(pTitle, action: onPrimary)
                        .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xF59E0B, alpha: 0.25), fg: Color(hex: 0xF59E0B), small: true))
                }
                if let sTitle = secondaryTitle {
                    Button(sTitle, action: onSecondary)
                        .buttonStyle(TacticalButtonStyle(bg: Color.white.opacity(0.08), fg: .white, small: true))
                }
            }
        }
        .padding(8)
        .background(Color(hex: 0x141B27))
        .overlay(alignment: .leading) { Rectangle().fill(Color(hex: def?.rarity.hexColor ?? 0x94A3B8)).frame(width: 3) }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func loreModal(loreId: String) -> some View {
        let entry = GameCatalog.loreEntries.first { $0.id == loreId }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(entry?.title ?? "DECRYPTED INTEL")
                    .font(.system(size: 15, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: 0x38BDF8))
                Spacer()
                Button("CLOSE") { controller.closeModal() }
                    .buttonStyle(TacticalButtonStyle(bg: Color.white.opacity(0.1), fg: .white))
            }
            if let e = entry {
                Text("\(e.code) · \(e.location) · \(e.timestamp)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF59E0B))
                Text(e.body)
                    .font(.system(size: 14))
                    .lineSpacing(5)
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color.black.opacity(0.45))
                    .overlay(alignment: .leading) { Rectangle().fill(Color(hex: 0x38BDF8)).frame(width: 3) }
                Text("AUTHOR: \(e.author)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
        }
        .padding(20)
        .frame(width: 580)
        .background(Color(hex: 0x101621))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x38BDF8, alpha: 0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func settingsModal() -> some View {
        let s = controller.profile.settings
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("NATIVE METAL 3 SYSTEM SETTINGS")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF59E0B))
                Spacer()
                Button("RESUME / CLOSE") { controller.closeModal() }
                    .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xF59E0B), fg: .black))
            }

            HStack {
                Text("MASTER VOLUME (\(Int(s.masterVolume * 100))%)").font(.system(size: 12, design: .monospaced))
                Spacer()
                Slider(value: Binding(
                    get: { Double(controller.profile.settings.masterVolume) },
                    set: { val in controller.store.updateSettings { $0.masterVolume = Float(val) } }
                ), in: 0...1)
                .frame(width: 200)
            }

            Toggle("MUTE COREAUDIO ENGINE", isOn: Binding(
                get: { controller.profile.settings.muted },
                set: { v in controller.store.updateSettings { $0.muted = v } }
            ))
            Toggle("METAL HDR BLOOM & NEON GLOW", isOn: Binding(
                get: { controller.profile.settings.bloomEnabled },
                set: { v in controller.store.updateSettings { $0.bloomEnabled = v } }
            ))
            Toggle("GPU COMPUTE RAIN STREAKS (6,144)", isOn: Binding(
                get: { controller.profile.settings.rainEnabled },
                set: { v in controller.store.updateSettings { $0.rainEnabled = v } }
            ))
            Toggle("CAMERA RECOIL & BLAST SHAKE", isOn: Binding(
                get: { controller.profile.settings.screenShake },
                set: { v in controller.store.updateSettings { $0.screenShake = v } }
            ))

            HStack {
                Text("VISUAL STYLE").font(.system(size: 12, design: .monospaced))
                Spacer()
                Picker("", selection: Binding(
                    get: { controller.profile.settings.visualStyle },
                    set: { v in controller.store.updateSettings { $0.visualStyle = v } }
                )) {
                    ForEach(VisualStyleMode.allCases, id: \.self) { m in
                        Text(m.displayName).tag(m)
                    }
                }
                .frame(width: 200)
            }

            HStack {
                Text("GORE LEVEL").font(.system(size: 12, design: .monospaced))
                Spacer()
                Picker("", selection: Binding(
                    get: { controller.profile.settings.goreLevel },
                    set: { v in controller.store.updateSettings { $0.goreLevel = v } }
                )) {
                    ForEach(GoreLevel.allCases, id: \.self) { g in
                        Text(g.displayName).tag(g)
                    }
                }
                .frame(width: 200)
            }

            Divider()

            HStack {
                if controller.inRaid {
                    Button("ABORT RAID TO HIDEOUT") { controller.returnToHub() }
                        .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xEF4444, alpha: 0.25), fg: Color(hex: 0xFCA5A5)))
                } else {
                    Button("RESET SAVE PROFILE") {
                        controller.store.resetProfile()
                        controller.closeModal()
                    }
                    .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xEF4444, alpha: 0.25), fg: Color(hex: 0xFCA5A5)))
                }
                Spacer()
                Button("DONE") { controller.closeModal() }
                    .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xF59E0B), fg: .black))
            }
        }
        .font(.system(size: 12, design: .monospaced))
        .padding(20)
        .frame(width: 520)
        .background(Color(hex: 0x101621))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xF59E0B, alpha: 0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func debriefModal() -> some View {
        let sum = controller.lastSummary
        let extracted = sum?.extracted ?? false

        return VStack(alignment: .leading, spacing: 14) {
            Text(extracted ? "EXTRACTION CONFIRMED // SECTOR 09" : "OPERATOR KILLED IN ACTION")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundStyle(extracted ? Color(hex: 0x10B981) : Color(hex: 0xEF4444))

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(extracted ? "SAFEHOUSE EXTRACTION SUCCESSFUL" : (sum?.causeOfDeath ?? "KILLED IN ACTION"))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                    Text(extracted ? "All valuables transferred to Hideout Stash." : "Carried backpack loot lost in Sector 09.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                Spacer()
                Text("+\(sum?.xpEarned ?? 0) XP")
                    .font(.system(size: 20, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF59E0B))
            }
            .padding(12)
            .background(extracted ? Color(hex: 0x10B981, alpha: 0.16) : Color(hex: 0xEF4444, alpha: 0.16))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(extracted ? Color(hex: 0x10B981) : Color(hex: 0xEF4444), lineWidth: 1))

            HStack(spacing: 10) {
                debriefStat("KILLS", "\(sum?.kills ?? 0)")
                debriefStat("KATANA KILLS", "\(sum?.katanaKills ?? 0)")
                debriefStat("WARDEN BOSS", (sum?.bossKilled ?? false) ? "ELIMINATED" : "ALIVE")
                debriefStat("EXTRACTED", "₡\((sum?.lootValue ?? 0).formatted())")
                debriefStat("TIME", "\((sum?.durationSec ?? 0) / 60)m \((sum?.durationSec ?? 0) % 60)s")
            }

            HStack {
                Spacer()
                Button("RETURN TO HIDEOUT") { controller.returnToHub() }
                    .buttonStyle(TacticalButtonStyle(bg: Color.white.opacity(0.12), fg: .white))
                Button("REDEPLOY IMMEDIATELY") { controller.deployToRaid() }
                    .buttonStyle(TacticalButtonStyle(bg: Color(hex: 0xF59E0B), fg: .black))
            }
        }
        .padding(22)
        .frame(width: 720)
        .background(Color(hex: 0x101621))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xF59E0B, alpha: 0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func debriefStat(_ label: String, _ val: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 9, design: .monospaced)).foregroundStyle(Color.white.opacity(0.5))
            Text(val).font(.system(size: 15, weight: .black, design: .monospaced)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(hex: 0x141B27))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

struct TacticalButtonStyle: ButtonStyle {
    let bg: Color
    let fg: Color
    var small: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: small ? 9 : 11, weight: .bold, design: .monospaced))
            .padding(.horizontal, small ? 8 : 14)
            .padding(.vertical, small ? 4 : 8)
            .background(bg.opacity(configuration.isPressed ? 0.75 : 1.0))
            .foregroundStyle(fg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
