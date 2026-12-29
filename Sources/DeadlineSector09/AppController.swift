import AppKit
import Combine
import DeadlineCore
import Foundation
import SwiftUI

public enum HubTab: String, CaseIterable {
    case loadout = "LOADOUT & STASH"
    case trader = "BLACK MARKET"
    case hideout = "HIDEOUT"
    case contracts = "CONTRACTS & LORE"
}

public enum ActiveModal: Equatable {
    case none
    case loot(containerId: String)
    case backpack
    case lore(loreId: String)
    case settings
    case debrief
}

@MainActor
public final class AppController: ObservableObject {
    public let store: ProfileStore
    public let audio: SpatialAudioEngine
    public let input: NativeInputManager
    public let simulation: CombatSimulation
    public let renderer: MetalRenderer

    @Published public var profile: PlayerProfile
    @Published public var inRaid = false
    @Published public var activeTab: HubTab = .loadout
    @Published public var activeModal: ActiveModal = .none
    @Published public var hud: RaidHudSnapshot
    @Published public var killFeed: [KillFeedMessage] = []
    @Published public var activeTransition: TransitionPlateKind? = nil
    @Published public var transitionStartedAt: TimeInterval = 0
    @Published public var lastSummary: RaidSummary? = nil
    @Published public var revision = 0

    private var transitionDismissTask: Task<Void, Never>?

    public init() throws {
        self.store = ProfileStore()
        self.audio = SpatialAudioEngine()
        self.input = NativeInputManager()
        self.simulation = CombatSimulation(store: store, audio: audio)
        self.renderer = try MetalRenderer(simulation: simulation, input: input)
        self.profile = store.profile
        self.hud = simulation.makeHudSnapshot()

        audio.setVolume(profile.settings.masterVolume, muted: profile.settings.muted)

        store.subscribe { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.profile = self.store.profile
                self.audio.setVolume(self.profile.settings.masterVolume, muted: self.profile.settings.muted)
                self.revision += 1
            }
        }

        renderer.onFrameHudUpdate = { [weak self] snap in
            Task { @MainActor [weak self] in
                self?.hud = snap
            }
        }

        var ev = SimulationEvents()
        ev.onKillFeed = { [weak self] text, hex in
            Task { @MainActor [weak self] in
                self?.pushKillFeed(text, hex: hex)
            }
        }
        ev.onTransitionPlate = { [weak self] kind, duration in
            Task { @MainActor [weak self] in
                self?.showTransitionPlate(kind, duration: duration)
            }
        }
        ev.onOpenLoot = { [weak self] container in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.simulation.paused = true
                self.input.clearAll()
                self.activeModal = .loot(containerId: container.id)
                self.revision += 1
            }
        }
        ev.onOpenLore = { [weak self] loreId in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.simulation.paused = true
                self.input.clearAll()
                self.activeModal = .lore(loreId: loreId)
                self.revision += 1
            }
        }
        ev.onRaidComplete = { [weak self] summary, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.lastSummary = summary
                self.activeModal = .debrief
                self.revision += 1
            }
        }
        simulation.events = ev
    }

    public func deployToRaid() {
        audio.playUiClick()
        killFeed.removeAll()
        activeModal = .none
        inRaid = true
        simulation.startRaid(emitTransition: true)
        hud = simulation.makeHudSnapshot()
        revision += 1
    }

    public func returnToHub() {
        simulation.stopRaid()
        inRaid = false
        activeModal = .none
        activeTransition = nil
        profile = store.profile
        revision += 1
    }

    public func togglePauseModal() {
        if activeModal == .none {
            if inRaid { simulation.paused = true; input.clearAll() }
            activeModal = .settings
        } else if activeModal != .debrief {
            closeModal()
        }
    }

    public func toggleBackpackModal() {
        guard inRaid else { return }
        if activeModal == .backpack {
            closeModal()
        } else if activeModal == .none {
            simulation.paused = true
            input.clearAll()
            activeModal = .backpack
        }
    }

    public func closeModal() {
        activeModal = .none
        if inRaid {
            simulation.paused = false
        }
        revision += 1
    }

    public func openLore(_ loreId: String) {
        if inRaid { simulation.paused = true; input.clearAll() }
        activeModal = .lore(loreId: loreId)
    }

    public func showTransitionPlate(_ kind: TransitionPlateKind, duration: Double) {
        transitionDismissTask?.cancel()
        transitionStartedAt = Date().timeIntervalSinceReferenceDate
        withAnimation(.easeOut(duration: 0.22)) {
            activeTransition = kind
        }
        transitionDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.38)) {
                self?.activeTransition = nil
            }
        }
    }

    public func dismissTransitionNow() {
        transitionDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            activeTransition = nil
        }
    }

    public func pushKillFeed(_ text: String, hex: UInt32) {
        let msg = KillFeedMessage(text: text, accentHex: hex)
        killFeed.insert(msg, at: 0)
        if killFeed.count > 5 { killFeed.removeLast() }
        let id = msg.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5.5))
            self?.killFeed.removeAll { $0.id == id }
        }
    }

    public func currentLootContainer() -> LootContainerData? {
        guard case .loot(let id) = activeModal else { return nil }
        return simulation.map.lootContainers.first { $0.id == id }
    }

    public func lootItem(containerId: String, itemUid: String) {
        _ = simulation.takeItem(containerId: containerId, itemUid: itemUid)
        revision += 1
    }

    public func lootAll(containerId: String) {
        _ = simulation.lootAll(containerId: containerId)
        revision += 1
    }

    public func useRaidItem(uid: String) {
        simulation.equipRaidItem(uid: uid)
        revision += 1
    }

    public func dropRaidItem(uid: String) {
        simulation.dropBackpackItem(uid: uid)
        revision += 1
    }

    public static func loadArtNSImage(named filename: String) -> NSImage? {
        guard let url = ResourceLocator.artURL(named: filename) else { return nil }
        return NSImage(contentsOf: url)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
