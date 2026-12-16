export type Rarity = 'common' | 'uncommon' | 'rare' | 'epic' | 'contraband';

export type ItemCategory =
  | 'weapon'
  | 'armor'
  | 'med'
  | 'grenade'
  | 'ammo'
  | 'valuable'
  | 'intel';

export type GoreLevel = 'standard' | 'brutal' | 'crazy88';

export type WeaponId = 'm4a1' | 'mp7' | 'spas12' | 'mk18' | 'deagle';

export interface WeaponStats {
  id: WeaponId;
  name: string;
  shortName: string;
  caliber: string;
  damage: number;
  armorPen: number;
  fireRateMs: number;
  magSize: number;
  reloadMs: number;
  pellets: number;
  spreadRad: number;
  range: number;
  bulletSpeed: number;
  recoilKick: number;
  automatic: boolean;
  suppressed: boolean;
  tracerColor: number;
  price: number;
  tier: Rarity;
  description: string;
}

export interface ItemDef {
  id: string;
  name: string;
  shortName: string;
  category: ItemCategory;
  rarity: Rarity;
  value: number;
  weight: number;
  stackable: boolean;
  maxStack: number;
  description: string;
  weaponId?: WeaponId;
  armorMax?: number;
  armorReduction?: number;
  healAmount?: number;
  stopsBleed?: boolean;
  stimDurationSec?: number;
  loreId?: string;
}

export interface InventoryItem {
  uid: string;
  defId: string;
  qty: number;
  durability?: number;
}

export interface HideoutLevels {
  medStation: number;   // +15 max HP per level, faster heal
  armory: number;       // +10% damage, -10% reload per level
  intelCenter: number;  // reveals high-value loot & longer radar range
  blackMarket: number;  // +12% sell value per level
}

export interface ContractDef {
  id: string;
  title: string;
  giver: string;
  description: string;
  objectiveType: 'kills' | 'extract_value' | 'intel' | 'boss' | 'extracts';
  target: number;
  rewardCash: number;
  rewardXp: number;
}

export interface ContractProgress {
  id: string;
  progress: number;
  completed: boolean;
  claimed: boolean;
}

export interface LoreEntry {
  id: string;
  code: string;
  title: string;
  location: string;
  timestamp: string;
  author: string;
  body: string;
}

export interface GameSettings {
  masterVolume: number;
  muted: boolean;
  goreLevel: GoreLevel;
  bloomEnabled: boolean;
  rainEnabled: boolean;
  screenShake: boolean;
}

export interface PlayerProfile {
  callsign: string;
  level: number;
  xp: number;
  cash: number;
  raidsPlayed: number;
  extractions: number;
  totalKills: number;
  totalValueExtracted: number;
  equippedWeaponId: WeaponId;
  secondaryWeaponId: WeaponId | null;
  equippedArmorId: string | null;
  backpack: InventoryItem[];
  stash: InventoryItem[];
  hideout: HideoutLevels;
  contracts: ContractProgress[];
  unlockedLoreIds: string[];
  settings: GameSettings;
}

export interface LootContainerData {
  id: string;
  name: string;
  kind: 'crate' | 'medbag' | 'safe' | 'corpse' | 'weapons_case';
  x: number;
  z: number;
  items: InventoryItem[];
  searched: boolean;
}

export interface RaidSummary {
  extracted: boolean;
  durationSec: number;
  kills: number;
  headshots: number;
  bossKilled: boolean;
  lootValue: number;
  xpEarned: number;
  itemsSecured: InventoryItem[];
  itemsLostCount: number;
  causeOfDeath?: string;
}

export interface RaidHudState {
  hp: number;
  maxHp: number;
  armor: number;
  maxArmor: number;
  stamina: number;
  bleeding: 'none' | 'light' | 'heavy';
  stimTimer: number;
  weaponName: string;
  weaponCaliber: string;
  magAmmo: number;
  magSize: number;
  reserveAmmo: number;
  reloading: boolean;
  reloadProgress: number;
  flashlightOn: boolean;
  raidTimeRemainingSec: number;
  zoneName: string;
  kills: number;
  lootValue: number;
  backpackUsed: number;
  backpackMax: number;
  bandages: number;
  medkits: number;
  stims: number;
  grenades: number;
  extractProgress: number;
  extractName: string | null;
  nearestExtractDist: number;
  interactPrompt: string | null;
  healingAction: { label: string; progress: number } | null;
  meleeCooldown: number;
}
