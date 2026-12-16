import { CONTRACTS, ITEMS, WEAPONS, createUid } from '../data/items';
import type {
  HideoutLevels,
  InventoryItem,
  PlayerProfile,
  RaidSummary,
  WeaponId,
} from '../types/game';

const STORAGE_KEY = 'deadline_sector09_profile_v1';

export function createDefaultProfile(): PlayerProfile {
  return {
    callsign: 'GHOST-09',
    level: 1,
    xp: 0,
    cash: 2500,
    raidsPlayed: 0,
    extractions: 0,
    totalKills: 0,
    totalValueExtracted: 0,
    equippedWeaponId: 'm4a1',
    secondaryWeaponId: 'deagle',
    equippedArmorId: 'armor_kevlar',
    backpack: [
      { uid: createUid(), defId: 'med_bandage', qty: 3 },
      { uid: createUid(), defId: 'med_ifak', qty: 1 },
      { uid: createUid(), defId: 'med_stim', qty: 1 },
      { uid: createUid(), defId: 'ord_frag', qty: 2 },
      { uid: createUid(), defId: 'ammo_pack', qty: 2 },
    ],
    stash: [
      { uid: createUid(), defId: 'wpn_spas12', qty: 1 },
      { uid: createUid(), defId: 'wpn_mp7', qty: 1 },
      { uid: createUid(), defId: 'armor_kevlar', qty: 1 },
      { uid: createUid(), defId: 'med_bandage', qty: 4 },
      { uid: createUid(), defId: 'med_ifak', qty: 2 },
      { uid: createUid(), defId: 'ord_frag', qty: 2 },
      { uid: createUid(), defId: 'ammo_pack', qty: 2 },
    ],
    hideout: {
      medStation: 0,
      armory: 0,
      intelCenter: 0,
      blackMarket: 0,
    },
    contracts: CONTRACTS.map((c) => ({
      id: c.id,
      progress: 0,
      completed: false,
      claimed: false,
    })),
    unlockedLoreIds: ['lore_convoy'],
    settings: {
      masterVolume: 0.72,
      muted: false,
      goreLevel: 'crazy88',
      bloomEnabled: true,
      rainEnabled: true,
      screenShake: true,
    },
  };
}

export class ProfileStore {
  public profile: PlayerProfile;
  private listeners: Array<() => void> = [];

  constructor() {
    this.profile = this.load();
  }

  public subscribe(fn: () => void): () => void {
    this.listeners.push(fn);
    return () => {
      this.listeners = this.listeners.filter((l) => l !== fn);
    };
  }

  private notify(): void {
    this.save();
    for (const fn of this.listeners) fn();
  }

  private load(): PlayerProfile {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (!raw) return createDefaultProfile();
      const parsed = JSON.parse(raw) as Partial<PlayerProfile>;
      const def = createDefaultProfile();
      return {
        ...def,
        ...parsed,
        hideout: { ...def.hideout, ...(parsed.hideout ?? {}) },
        settings: { ...def.settings, ...(parsed.settings ?? {}) },
        contracts: CONTRACTS.map((c) => {
          const existing = parsed.contracts?.find((x) => x.id === c.id);
          return existing ?? { id: c.id, progress: 0, completed: false, claimed: false };
        }),
      };
    } catch {
      return createDefaultProfile();
    }
  }

  public save(): void {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(this.profile));
    } catch {
      // ignore storage quota issues
    }
  }

  public resetProfile(): void {
    this.profile = createDefaultProfile();
    this.notify();
  }

  public updateSettings(patch: Partial<PlayerProfile['settings']>): void {
    this.profile.settings = { ...this.profile.settings, ...patch };
    this.notify();
  }

  public getSellMultiplier(): number {
    return 0.68 + this.profile.hideout.blackMarket * 0.12;
  }

  public getSellValue(defId: string, qty = 1): number {
    const def = ITEMS[defId];
    if (!def) return 0;
    return Math.round(def.value * this.getSellMultiplier()) * qty;
  }

  public addItemToList(list: InventoryItem[], defId: string, qty = 1, maxSlots = 28): boolean {
    const def = ITEMS[defId];
    if (!def) return false;
    let remaining = qty;

    if (def.stackable) {
      for (const item of list) {
        if (item.defId === defId && item.qty < def.maxStack) {
          const space = def.maxStack - item.qty;
          const add = Math.min(space, remaining);
          item.qty += add;
          remaining -= add;
          if (remaining <= 0) return true;
        }
      }
    }

    while (remaining > 0) {
      if (list.length >= maxSlots) return false;
      const take = def.stackable ? Math.min(def.maxStack, remaining) : 1;
      list.push({
        uid: createUid(),
        defId,
        qty: take,
        durability: def.armorMax,
      });
      remaining -= take;
    }
    return true;
  }

  public moveItem(from: 'stash' | 'backpack', uid: string): boolean {
    const src = from === 'stash' ? this.profile.stash : this.profile.backpack;
    const dst = from === 'stash' ? this.profile.backpack : this.profile.stash;
    const maxSlots = from === 'stash' ? 14 : 32;
    const idx = src.findIndex((i) => i.uid === uid);
    if (idx === -1) return false;
    const item = src[idx];
    const ok = this.addItemToList(dst, item.defId, item.qty, maxSlots);
    if (ok) {
      src.splice(idx, 1);
      this.notify();
    }
    return ok;
  }

  public equipFromList(from: 'stash' | 'backpack', uid: string): boolean {
    const src = from === 'stash' ? this.profile.stash : this.profile.backpack;
    const idx = src.findIndex((i) => i.uid === uid);
    if (idx === -1) return false;
    const item = src[idx];
    const def = ITEMS[item.defId];
    if (!def) return false;

    if (def.category === 'weapon' && def.weaponId) {
      const prevWeaponId = this.profile.equippedWeaponId;
      this.profile.equippedWeaponId = def.weaponId;
      src.splice(idx, 1);
      this.addItemToList(this.profile.stash, `wpn_${prevWeaponId}`, 1, 36);
      this.notify();
      return true;
    }

    if (def.category === 'armor') {
      const prevArmor = this.profile.equippedArmorId;
      this.profile.equippedArmorId = def.id;
      src.splice(idx, 1);
      if (prevArmor) {
        this.addItemToList(this.profile.stash, prevArmor, 1, 36);
      }
      this.notify();
      return true;
    }

    return false;
  }

  public buyItem(defId: string): { ok: boolean; reason?: string } {
    const def = ITEMS[defId];
    if (!def) return { ok: false, reason: 'Unknown item' };
    if (this.profile.cash < def.value) {
      return { ok: false, reason: 'Insufficient credits' };
    }
    const ok = this.addItemToList(this.profile.stash, defId, 1, 36);
    if (!ok) return { ok: false, reason: 'Stash is full' };
    this.profile.cash -= def.value;
    this.notify();
    return { ok: true };
  }

  public sellItem(from: 'stash' | 'backpack', uid: string): number {
    const src = from === 'stash' ? this.profile.stash : this.profile.backpack;
    const idx = src.findIndex((i) => i.uid === uid);
    if (idx === -1) return 0;
    const item = src[idx];
    const payout = this.getSellValue(item.defId, item.qty);
    src.splice(idx, 1);
    this.profile.cash += payout;
    this.notify();
    return payout;
  }

  public sellAllValuables(): number {
    let total = 0;
    const sellFrom = (list: InventoryItem[]) => {
      for (let i = list.length - 1; i >= 0; i--) {
        const def = ITEMS[list[i].defId];
        if (def && (def.category === 'valuable' || def.category === 'intel')) {
          total += this.getSellValue(list[i].defId, list[i].qty);
          list.splice(i, 1);
        }
      }
    };
    sellFrom(this.profile.stash);
    sellFrom(this.profile.backpack);
    if (total > 0) {
      this.profile.cash += total;
      this.notify();
    }
    return total;
  }

  public upgradeHideout(key: keyof HideoutLevels, cost: number, maxLevel: number): boolean {
    if (this.profile.hideout[key] >= maxLevel) return false;
    if (this.profile.cash < cost) return false;
    this.profile.cash -= cost;
    this.profile.hideout[key] += 1;
    this.notify();
    return true;
  }

  public claimContract(contractId: string): boolean {
    const prog = this.profile.contracts.find((c) => c.id === contractId);
    const def = CONTRACTS.find((c) => c.id === contractId);
    if (!prog || !def || !prog.completed || prog.claimed) return false;
    prog.claimed = true;
    this.profile.cash += def.rewardCash;
    this.addXp(def.rewardXp);
    this.notify();
    return true;
  }

  public unlockLore(loreId: string): boolean {
    if (this.profile.unlockedLoreIds.includes(loreId)) return false;
    this.profile.unlockedLoreIds.push(loreId);
    this.notify();
    return true;
  }

  public addXp(amount: number): void {
    this.profile.xp += amount;
    while (this.profile.xp >= this.getXpForNextLevel()) {
      this.profile.xp -= this.getXpForNextLevel();
      this.profile.level += 1;
    }
  }

  public getXpForNextLevel(): number {
    return 500 + (this.profile.level - 1) * 350;
  }

  public applyRaidOutcome(summary: RaidSummary, finalBackpack: InventoryItem[]): void {
    this.profile.raidsPlayed += 1;
    this.profile.totalKills += summary.kills;
    this.addXp(summary.xpEarned);

    // Update contracts
    for (const cDef of CONTRACTS) {
      const cProg = this.profile.contracts.find((c) => c.id === cDef.id);
      if (!cProg || cProg.completed) continue;

      if (cDef.objectiveType === 'kills') {
        cProg.progress += summary.kills;
      } else if (cDef.objectiveType === 'extracts' && summary.extracted) {
        cProg.progress += 1;
      } else if (cDef.objectiveType === 'extract_value' && summary.extracted) {
        cProg.progress += summary.lootValue;
      } else if (cDef.objectiveType === 'boss' && summary.bossKilled) {
        cProg.progress += 1;
      } else if (cDef.objectiveType === 'intel' && summary.extracted) {
        const intelCount = finalBackpack.reduce((acc, it) => {
          const d = ITEMS[it.defId];
          return acc + (d?.category === 'intel' ? it.qty : 0);
        }, 0);
        cProg.progress += intelCount;
      }

      if (cProg.progress >= cDef.target) {
        cProg.progress = cDef.target;
        cProg.completed = true;
      }
    }

    if (summary.extracted) {
      this.profile.extractions += 1;
      this.profile.totalValueExtracted += summary.lootValue;
      // Move extracted valuables/weapons into stash if space, keep tactical consumables in backpack
      const keepInBackpack: InventoryItem[] = [];
      for (const item of finalBackpack) {
        const def = ITEMS[item.defId];
        if (!def) continue;
        if (def.category === 'valuable' || def.category === 'intel' || def.category === 'weapon' || def.category === 'armor') {
          const moved = this.addItemToList(this.profile.stash, item.defId, item.qty, 36);
          if (!moved) keepInBackpack.push(item);
        } else {
          keepInBackpack.push(item);
        }
      }
      this.profile.backpack = keepInBackpack;
    } else {
      // KIA: lose carried backpack items, provide emergency starter kit if broke
      this.profile.backpack = [
        { uid: createUid(), defId: 'med_bandage', qty: 2 },
        { uid: createUid(), defId: 'ammo_pack', qty: 1 },
      ];
      // Insurance fallback: keep a weapon if stash has none, otherwise revert to sidearm/M4
      if (!WEAPONS[this.profile.equippedWeaponId]) {
        this.profile.equippedWeaponId = 'deagle';
      }
      if (this.profile.cash < 500) {
        this.profile.cash += 600; // Scav emergency stipend
      }
    }

    this.notify();
  }

  public getWeaponEquipped(): WeaponId {
    return this.profile.equippedWeaponId;
  }
}
