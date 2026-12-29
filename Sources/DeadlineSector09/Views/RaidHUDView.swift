import DeadlineCore
import SwiftUI

struct RaidHUDView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        let h = controller.hud

        VStack {
            // TOP ROW: Zone + Killfeed (Left) | Live Tactical Radar (Right)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: 0xEF4444))
                                .frame(width: 8, height: 8)
                                .shadow(color: Color(hex: 0xEF4444), radius: 6)
                            Text(h.zoneName)
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .tracking(1.4)
                                .foregroundStyle(.white)
                            Spacer(minLength: 10)
                            Text("METAL 3 · \(h.fps) FPS")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0x38BDF8))
                        }

                        HStack(spacing: 14) {
                            let mins = h.raidTimeRemainingSec / 60
                            let secs = h.raidTimeRemainingSec % 60
                            hudMeta("TIMER", String(format: "%02d:%02d", mins, secs), .white)
                            hudMeta("KILLS", "\(h.kills)", .white)
                            hudMeta("LOOT", "₡\(h.lootValue.formatted())", Color(hex: 0xF59E0B))
                            hudMeta("EXTRACT", "\(h.nearestExtractDist)m", Color(hex: 0x10B981))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0x090D16, alpha: 0.80))
                    .overlay(alignment: .leading) { Rectangle().fill(Color(hex: 0xF59E0B)).frame(width: 3) }
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(controller.killFeed) { kf in
                            Text(kf.text)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(hex: 0x090D16, alpha: 0.78))
                                .overlay(alignment: .leading) { Rectangle().fill(Color(hex: kf.accentHex)).frame(width: 2.5) }
                        }
                    }
                }
                .frame(maxWidth: 460, alignment: .leading)

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    TacticalRadarView(controller: controller, hud: h)
                        .frame(width: 184, height: 184)
                        .padding(6)
                        .background(Color(hex: 0x090D16, alpha: 0.86))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x38BDF8, alpha: 0.42), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    HStack(spacing: 6) {
                        Button {
                            controller.toggleBackpackModal()
                        } label: {
                            Text("[TAB] PACK (\(h.backpackUsed)/\(h.backpackMax))")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color(hex: 0x090D16, alpha: 0.85))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.18), lineWidth: 1))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            controller.togglePauseModal()
                        } label: {
                            Text("[ESC] MENU")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color(hex: 0x090D16, alpha: 0.85))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.18), lineWidth: 1))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer()

            // CENTER CONTEXTUAL PROMPTS
            VStack(spacing: 8) {
                if let extName = h.extractName {
                    VStack(spacing: 6) {
                        Text("EXTRACTING // \(extName)")
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .tracking(1.6)
                            .foregroundStyle(Color(hex: 0x10B981))
                        ProgressView(value: Double(h.extractProgress))
                            .tint(Color(hex: 0x10B981))
                            .frame(width: 280)
                        Text("HOLD POSITION — HOSTILES CONVERGING")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0x090D16, alpha: 0.90))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x10B981), lineWidth: 1.5))
                }

                if let healLabel = h.healingLabel {
                    VStack(spacing: 5) {
                        Text(healLabel)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x38BDF8))
                        ProgressView(value: Double(h.healingProgress))
                            .tint(Color(hex: 0x38BDF8))
                            .frame(width: 250)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0x090D16, alpha: 0.88))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x38BDF8), lineWidth: 1))
                }

                if let prompt = h.interactPrompt {
                    Text(prompt)
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Color(hex: 0xF59E0B))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(hex: 0x090D16, alpha: 0.92))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex: 0xF59E0B), lineWidth: 1.2))
                }
            }
            .padding(.bottom, 16)

            // BOTTOM ROW: Vitals + Quickbar (Left) | Weapon + Ammo + Overdrive (Right)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if h.bleeding != .none {
                                Text(h.bleeding == .heavy ? "ARTERIAL BLEED [4]" : "BLEEDING [4]")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: 0xEF4444, alpha: 0.28))
                                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: 0xEF4444), lineWidth: 1))
                                    .foregroundStyle(Color(hex: 0xFECACA))
                            }
                            if h.stimTimer > 0 {
                                Text("V-88 STIM \(Int(ceil(h.stimTimer)))s")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: 0x38BDF8, alpha: 0.24))
                                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: 0x38BDF8), lineWidth: 1))
                                    .foregroundStyle(Color(hex: 0xBAE6FD))
                            }
                        }

                        vitalBar("HP", value: Double(h.hp), maxVal: Double(max(1, h.maxHp)), color: Color(hex: 0xEF4444))
                        vitalBar("ARM", value: Double(h.armor), maxVal: Double(max(1, h.maxArmor)), color: Color(hex: 0x38BDF8))
                        vitalBar("STM", value: Double(h.stamina), maxVal: 100, color: Color(hex: 0xF59E0B))
                        vitalBar(
                            h.overdriveActive ? "NOIR" : "OVR",
                            value: Double(h.overdriveCharge * 100),
                            maxVal: 100,
                            color: Color(hex: 0xFF1E38)
                        )
                    }
                    .padding(10)
                    .frame(width: 295)
                    .background(Color(hex: 0x090D16, alpha: 0.84))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.14), lineWidth: 1))

                    HStack(spacing: 6) {
                        quickSlot("4", "BANDAGE", h.bandages)
                        quickSlot("5", "IFAK", h.medkits)
                        quickSlot("6", "STIM", h.stims)
                        quickSlot("G", "FRAG", h.grenades)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(h.weaponName)
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                        Text(h.weaponCaliber)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xF59E0B))
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(h.magAmmo)")
                            .font(.system(size: 32, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("/")
                            .font(.system(size: 18, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.4))
                        Text("\(h.reserveAmmo)")
                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.75))
                    }

                    if h.reloading {
                        ProgressView(value: Double(h.reloadProgress))
                            .tint(Color(hex: 0xF59E0B))
                            .frame(width: 240)
                    }

                    HStack(spacing: 6) {
                        keyPill("F", h.flashlightOn ? "LIGHT ON" : "LIGHT OFF", active: h.flashlightOn, accent: Color(hex: 0x38BDF8))
                        keyPill("V", "KATANA", active: true, accent: Color(hex: 0xEF4444))
                        keyPill("B", h.overdriveActive ? "NOIR ACTIVE" : "OVERDRIVE", active: h.overdriveActive || h.overdriveCharge >= 0.3, accent: Color(hex: 0xFF1E38))
                        keyPill("R", "RELOAD", active: false, accent: .white)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(hex: 0x090D16, alpha: 0.84))
                .overlay(alignment: .trailing) { Rectangle().fill(Color(hex: 0xF59E0B)).frame(width: 3) }
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
        }
        .padding(16)
    }

    private func hudMeta(_ label: String, _ val: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(Color.white.opacity(0.5))
            Text(val).foregroundStyle(color).bold()
        }
        .font(.system(size: 11, design: .monospaced))
    }

    private func vitalBar(_ label: String, value: Double, maxVal: Double, color: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(width: 30, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.1))
                    RoundedRectangle(cornerRadius: 2).fill(color)
                        .frame(width: geo.size.width * max(0, min(1, value / max(1, maxVal))))
                }
            }
            .frame(height: 8)
            Text("\(Int(value))")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(width: 32, alignment: .trailing)
        }
    }

    private func quickSlot(_ key: String, _ name: String, _ qty: Int) -> some View {
        VStack(spacing: 2) {
            Text("[\(key)]").foregroundStyle(Color(hex: 0xF59E0B)).bold()
            Text(name).foregroundStyle(Color.white.opacity(0.65))
            Text("\(qty)").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(.white)
        }
        .font(.system(size: 9, design: .monospaced))
        .frame(width: 69, height: 50)
        .background(Color(hex: 0x090D16, alpha: 0.84))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func keyPill(_ key: String, _ text: String, active: Bool, accent: Color) -> some View {
        Text("[\(key)] \(text)")
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(active ? accent.opacity(0.22) : Color.white.opacity(0.06))
            .foregroundStyle(active ? accent : Color.white.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

struct TacticalRadarView: View {
    let controller: AppController
    let hud: RaidHudSnapshot

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.5
            let intelBonus = Float(controller.profile.hideout.intelCenter * 14)
            let range: Float = 54 + intelBonus
            let scale = Float(size.width * 0.46) / range

            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0x070B12)))

            // Radar concentric rings
            for frac in [0.16, 0.32, 0.46] {
                let r = size.width * frac
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                    with: .color(Color(hex: 0x38BDF8, alpha: 0.14)),
                    lineWidth: 1
                )
            }

            func toPt(_ wx: Float, _ wz: Float) -> CGPoint {
                CGPoint(
                    x: cx + CGFloat((wx - hud.playerX) * scale),
                    y: cy + CGFloat((wz - hud.playerZ) * scale)
                )
            }

            // Main Boulevard
            let rd = toPt(-13, -65)
            ctx.fill(Path(CGRect(x: rd.x, y: rd.y, width: CGFloat(26 * scale), height: CGFloat(130 * scale))),
                     with: .color(.white.opacity(0.05)))

            // Building Footprints
            for b in controller.simulation.map.buildings {
                let tl = toPt(b.minX, b.minZ)
                let rect = CGRect(x: tl.x, y: tl.y, width: CGFloat((b.maxX - b.minX) * scale), height: CGFloat((b.maxZ - b.minZ) * scale))
                ctx.fill(Path(rect), with: .color(Color.white.opacity(0.14)))
                ctx.stroke(Path(rect), with: .color(Color.white.opacity(0.38)), lineWidth: 1)
            }

            // Loot containers & corpses
            for c in controller.simulation.map.lootContainers where !c.items.isEmpty {
                let d = hypotf(c.x - hud.playerX, c.z - hud.playerZ)
                if d > (c.kind == .safe ? range : 28 + intelBonus) { continue }
                let pt = toPt(c.x, c.z)
                let col: Color = c.kind == .safe ? Color(hex: 0xF59E0B) : (c.kind == .corpse ? Color(hex: 0xF43F5E) : Color(hex: 0x38BDF8))
                ctx.fill(Path(CGRect(x: pt.x - 2, y: pt.y - 2, width: 4, height: 4)), with: .color(col))
            }

            // Extraction flares (clamped to radar edge so direction is always visible)
            for ext in controller.simulation.map.extracts {
                let dx = CGFloat((ext.x - hud.playerX) * scale)
                let dz = CGFloat((ext.z - hud.playerZ) * scale)
                let dist = hypot(dx, dz)
                let maxR = size.width * 0.44
                let ex = dist > maxR ? cx + (dx / dist) * maxR : cx + dx
                let ey = dist > maxR ? cy + (dz / dist) * maxR : cy + dz
                ctx.fill(Path(ellipseIn: CGRect(x: ex - 4.5, y: ey - 4.5, width: 9, height: 9)), with: .color(Color(hex: 0x10B981)))
            }

            // Enemy gunfire radar pings
            for blip in controller.simulation.gunfireBlips {
                let pt = toPt(blip.x, blip.z)
                let alpha = max(0, 1.0 - Double(blip.age / 3.2))
                let r = CGFloat(3.5 + blip.age * 2.0)
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(hex: 0xEF4444, alpha: alpha)))
            }

            // Player heading & flashlight cone
            let fwdX = CGFloat(sinf(hud.playerYaw))
            let fwdY = CGFloat(cosf(hud.playerYaw))
            if hud.flashlightOn {
                let ang = atan2(fwdY, fwdX)
                var cone = Path()
                cone.move(to: CGPoint(x: cx, y: cy))
                cone.addArc(center: CGPoint(x: cx, y: cy), radius: 28, startAngle: .radians(ang - 0.36), endAngle: .radians(ang + 0.36), clockwise: false)
                cone.closeSubpath()
                ctx.fill(cone, with: .color(Color(hex: 0xE0F2FE, alpha: 0.20)))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 4, y: cy - 4, width: 8, height: 8)), with: .color(Color(hex: 0xF59E0B)))
        }
    }
}
