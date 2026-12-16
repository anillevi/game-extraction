import { SoundEngine } from './audio/SoundEngine';
import { GameEngine } from './engine/GameEngine';
import { ProfileStore } from './state/ProfileStore';
import { UIManager } from './ui/UIManager';

const store = new ProfileStore();
const sound = new SoundEngine();

const viewport = document.getElementById('game-viewport')!;
const minimap = document.getElementById('minimap-canvas') as HTMLCanvasElement;

let ui: UIManager;

const engine = new GameEngine(viewport, minimap, store, sound, {
  onHudUpdate: (hud) => ui.updateHud(hud),
  onKillFeed: (msg, accent) => ui.pushKillFeed(msg, accent),
  onOpenLoot: (container) => ui.openLootModal(container),
  onOpenLore: (loreId) => ui.openLoreModal(loreId),
  onRaidComplete: (summary, finalBackpack) => {
    store.applyRaidOutcome(summary, finalBackpack);
    ui.openDebriefModal(summary);
  },
  onDamageFlash: (intensity) => ui.triggerDamageFlash(intensity),
  onRequestPause: () => ui.openSettingsModal(),
  onToggleInventory: () => ui.openBackpackOnlyModal(),
});

ui = new UIManager(store, sound, engine);
engine.applySettings();
// Preload PBR textures while player browses Hideout / Loadout hub
engine.initAssets().catch(() => {});
