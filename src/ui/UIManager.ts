import {
  CONTRACTS,
  HIDEOUT_UPGRADES,
  ITEMS,
  LORE_ENTRIES,
  RARITY_COLORS,
  TRADER_CATALOG,
  WEAPONS,
} from '../data/items';
import type { SoundEngine } from '../audio/SoundEngine';
import type { GameEngine } from '../engine/GameEngine';
import type { ProfileStore } from '../state/ProfileStore';
import type {
  GoreLevel,
  InventoryItem,
  LootContainerData,
  RaidHudState,
  RaidSummary,
} from '../types/game';

type HubTab = 'loadout' | 'trader' | 'hideout' | 'contracts';

export class UIManager {
  private store: ProfileStore;
  private sound: SoundEngine;
  private engine: GameEngine;

  private activeTab: HubTab = 'loadout';
  private inRaid = false;
  private activeLootContainer: LootContainerData | null = null;
  private damageFlashAlpha = 0;

  // Shell DOM refs
  private hubShell = document.getElementById('hub-shell')!;
  private hubContent = document.getElementById('hub-content')!;
  private raidHud = document.getElementById('raid-hud')!;
  private damageVignette = document.getElementById('damage-vignette')!;
  private crosshair = document.getElementById('tactical-crosshair')!;

  // Dialog refs
  private dialogLoot = document.getElementById('dialog-loot') as HTMLDialogElement;
  private dialogLore = document.getElementById('dialog-lore') as HTMLDialogElement;
  private dialogSettings = document.getElementById('dialog-settings') as HTMLDialogElement;
  private dialogDebrief = document.getElementById('dialog-debrief') as HTMLDialogElement;

  constructor(store: ProfileStore, sound: SoundEngine, engine: GameEngine) {
    this.store = store;
    this.sound = sound;
    this.engine = engine;

    this.setupClosedByFallback();
    this.bindGlobalUi();
    this.store.subscribe(() => {
      this.engine.applySettings();
      if (!this.inRaid) this.renderHub();
    });
    this.renderHub();
  }

  /**
   * Modern Web Guidance fallback for <dialog closedby="any"> on browsers without native closedBy support.
   */
  private setupClosedByFallback(): void {
    if ('closedBy' in HTMLDialogElement.prototype) return;
    const isOutside = (e: PointerEvent, dialog: HTMLDialogElement) => {
      const r = dialog.getBoundingClientRect();
      return e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom;
    };
    for (const dialog of document.querySelectorAll<HTMLDialogElement>('dialog[closedby="any"]')) {
      let pressedOutside = false;
      dialog.addEventListener('pointerdown', (e) => {
        pressedOutside = isOutside(e, dialog);
      });
      dialog.addEventListener('pointerup', (e) => {
        if (pressedOutside && isOutside(e, dialog)) dialog.close();
      });
    }
  }

  private bindGlobalUi(): void {
    // Hub tabs
    for (const btn of document.querySelectorAll<HTMLButtonElement>('.tab-btn')) {
      btn.addEventListener('click', () => {
        this.sound.unlock();
        this.sound.playUiClick(740);
        this.activeTab = btn.dataset.tab as HubTab;
        for (const b of document.querySelectorAll('.tab-btn')) {
          b.classList.toggle('is-active', b === btn);
        }
        this.renderHub();
      });
    }

    document.getElementById('btn-hub-mute')!.addEventListener('click', () => {
      this.sound.unlock();
      const s = this.store.profile.settings;
      this.store.updateSettings({ muted: !s.muted });
      this.sound.playUiClick(600);
    });

    document.getElementById('btn-hub-settings')!.addEventListener('click', () => {
      this.sound.unlock();
      this.openSettingsModal();
    });

    document.getElementById('btn-raid-bag')!.addEventListener('click', () => {
      this.openBackpackOnlyModal();
    });

    document.getElementById('btn-raid-pause')!.addEventListener('click', () => {
      this.openSettingsModal();
    });

    document.getElementById('btn-loot-all')!.addEventListener('click', () => {
      if (!this.activeLootContainer) return;
      this.engine.lootAllFromContainer(this.activeLootContainer.id);
      this.renderLootDialogBody();
    });

    // Resume simulation when in-raid modals close
    const onModalClose = (dlg: HTMLDialogElement) => {
      dlg.returnValue = '';
      if (this.inRaid && !this.anyModalOpen()) {
        this.activeLootContainer = null;
        this.engine.setPaused(false);
        document.body.classList.add('is-in-raid');
      }
    };
    this.dialogLoot.addEventListener('close', () => onModalClose(this.dialogLoot));
    this.dialogLore.addEventListener('close', () => onModalClose(this.dialogLore));
    this.dialogSettings.addEventListener('close', () => onModalClose(this.dialogSettings));

    // Spacebar quick "Loot All" inside loot dialog
    window.addEventListener('keydown', (e) => {
      if (this.dialogLoot.open && e.code === 'Space' && this.activeLootContainer) {
        e.preventDefault();
        this.engine.lootAllFromContainer(this.activeLootContainer.id);
        this.renderLootDialogBody();
      }
    });

    // Custom tactical crosshair tracks pointer during raid
    window.addEventListener('mousemove', (e) => {
      if (!this.inRaid) return;
      this.crosshair.style.left = `${e.clientX}px`;
      this.crosshair.style.top = `${e.clientY}px`;
    });
  }

  private anyModalOpen(): boolean {
    return (
      this.dialogLoot.open ||
      this.dialogLore.open ||
      this.dialogSettings.open ||
      this.dialogDebrief.open
    );
  }

  public async deployToRaid(): Promise<void> {
    this.sound.unlock();
    this.sound.playUiClick(920);
    this.inRaid = true;
    this.hubShell.hidden = true;
    this.hubShell.setAttribute('inert', '');
    this.raidHud.hidden = false;
    this.raidHud.removeAttribute('inert');
    document.body.classList.add('is-in-raid');
    document.getElementById('hud-killfeed')!.innerHTML = '';
    await this.engine.startRaid();
  }

  public returnToHub(): void {
    this.engine.stopRaid();
    this.inRaid = false;
    document.body.classList.remove('is-in-raid');
    this.raidHud.hidden = true;
    this.raidHud.setAttribute('inert', '');
    this.hubShell.hidden = false;
    this.hubShell.removeAttribute('inert');
    this.damageVignette.style.setProperty('--dmg-alpha', '0');
    this.renderHub();
  }

  public renderHub(): void {
    const p = this.store.profile;
    document.getElementById('hub-level')!.textContent = String(p.level);
    document.getElementById('hub-cash')!.textContent = `₡${p.cash.toLocaleString()}`;
    document.getElementById('hub-extracts')!.textContent = `${p.extractions}/${p.raidsPlayed}`;
    document.getElementById('btn-hub-mute')!.textContent = p.settings.muted ? 'SFX OFF' : 'SFX ON';

    if (this.activeTab === 'loadout') this.renderLoadoutTab();
    else if (this.activeTab === 'trader') this.renderTraderTab();
    else if (this.activeTab === 'hideout') this.renderHideoutTab();
    else this.renderContractsLoreTab();
  }

  private renderLoadoutTab(): void {
    const p = this.store.profile;
    const weapon = WEAPONS[p.equippedWeaponId];
    const armorDef = p.equippedArmorId ? ITEMS[p.equippedArmorId] : null;
    const armoryBonus = Math.round(p.hideout.armory * 10);
    const maxHp = 100 + p.hideout.medStation * 15;

    const backpackVal = p.backpack.reduce((s, it) => s + (ITEMS[it.defId]?.value ?? 0) * it.qty, 0);

    this.hubContent.innerHTML = `
      <div class="loadout-grid">
        <section class="tac-panel" aria-label="Active operator deployment rig">
          <div class="panel-title-row">
            <h2 class="panel-title">OPERATOR LOADOUT</h2>
            <span class="panel-meta">HP ${maxHp} // ARMORY +${armoryBonus}%</span>
          </div>

          <div class="equip-card">
            <span class="equip-slot-label">PRIMARY WEAPON [1]</span>
            <span class="equip-name">${weapon.name}</span>
            <div class="equip-stats">
              <span>CAL ${weapon.caliber}</span>
              <span>DMG ${weapon.damage}${weapon.pellets > 1 ? '×' + weapon.pellets : ''}</span>
              <span>MAG ${weapon.magSize}</span>
              <span>${weapon.suppressed ? 'SUPPRESSED' : 'LOUD'}</span>
            </div>
          </div>

          <div class="equip-card" style="border-inline-start-color: var(--accent-cyan)">
            <span class="equip-slot-label">BALLISTIC ARMOR RIG</span>
            <span class="equip-name">${armorDef ? armorDef.name : 'NO ARMOR EQUIPPED'}</span>
            <div class="equip-stats">
              <span>POINTS ${armorDef?.armorMax ?? 0}</span>
              <span>MITIGATION ${Math.round((armorDef?.armorReduction ?? 0) * 100)}%</span>
            </div>
          </div>

          <div>
            <div class="equip-slot-label" style="margin-block-end:0.35rem">COMBAT GORE INTENSITY</div>
            <div class="gore-selector" role="group" aria-label="Gore intensity">
              ${(['standard', 'brutal', 'crazy88'] as GoreLevel[])
                .map(
                  (lvl) => `
                <button type="button" class="gore-pill ${p.settings.goreLevel === lvl ? 'is-active' : ''}" data-gore="${lvl}">
                  ${lvl === 'crazy88' ? 'CRAZY 88' : lvl.toUpperCase()}
                </button>`
                )
                .join('')}
            </div>
          </div>

          <button type="button" id="btn-deploy-raid" class="btn btn--deploy">
            DEPLOY TO SECTOR 09
          </button>

          <div class="controls-cheat">
            <span><kbd>WASD</kbd> Move / <kbd>SHIFT</kbd> Sprint</span>
            <span><kbd>LMB</kbd> Fire / <kbd>V</kbd> Katana</span>
            <span><kbd>R</kbd> Reload / <kbd>Q</kbd> Swap</span>
            <span><kbd>F</kbd> Flashlight / <kbd>G</kbd> Frag</span>
            <span><kbd>4</kbd><kbd>5</kbd><kbd>6</kbd> Bandage / IFAK / Stim</span>
            <span><kbd>E</kbd> Loot &amp; Terminals</span>
          </div>
        </section>

        <section class="tac-panel" aria-label="Raid backpack">
          <div class="panel-title-row">
            <h2 class="panel-title">RAID BACKPACK</h2>
            <span class="panel-meta">${p.backpack.length}/14 SLOTS · ₡${backpackVal.toLocaleString()}</span>
          </div>
          <div class="item-grid" id="grid-backpack">
            ${p.backpack.length === 0 ? '<p class="panel-meta">Backpack empty. Pack meds, frags & ammo from Stash.</p>' : p.backpack.map((it) => this.renderItemCardHtml(it, 'backpack')).join('')}
          </div>
        </section>

        <section class="tac-panel" aria-label="Hideout vault stash">
          <div class="panel-title-row">
            <h2 class="panel-title">HIDEOUT STASH (SAFE)</h2>
            <span class="panel-meta">${p.stash.length}/36 SLOTS</span>
          </div>
          <div class="item-grid" id="grid-stash">
            ${p.stash.length === 0 ? '<p class="panel-meta">Stash empty. Extract valuables from Sector 09.</p>' : p.stash.map((it) => this.renderItemCardHtml(it, 'stash')).join('')}
          </div>
        </section>
      </div>
    `;

    document.getElementById('btn-deploy-raid')!.addEventListener('click', () => {
      this.deployToRaid();
    });

    for (const btn of this.hubContent.querySelectorAll<HTMLButtonElement>('[data-gore]')) {
      btn.addEventListener('click', () => {
        this.sound.playUiClick(680);
        this.store.updateSettings({ goreLevel: btn.dataset.gore as GoreLevel });
      });
    }

    this.bindInventoryGridActions(this.hubContent);
  }

  private renderItemCardHtml(item: InventoryItem, loc: 'stash' | 'backpack'): string {
    const def = ITEMS[item.defId];
    if (!def) return '';
    const color = RARITY_COLORS[def.rarity] ?? '#94a3b8';
    const canEquip = def.category === 'weapon' || def.category === 'armor';
    const sellPrice = this.store.getSellValue(item.defId, item.qty);

    return `
      <article class="item-card" style="--rarity-color:${color}">
        <div class="item-card-top">
          <span class="item-name">${def.shortName}</span>
          <span class="item-qty">${item.qty > 1 ? `×${item.qty}` : def.rarity.toUpperCase()}</span>
        </div>
        <div class="item-sub">
          <span>${def.category.toUpperCase()}</span>
          <span>₡${sellPrice.toLocaleString()}</span>
        </div>
        <div class="item-actions">
          ${canEquip ? `<button type="button" class="tiny-btn" data-act="equip" data-loc="${loc}" data-uid="${item.uid}">EQUIP</button>` : ''}
          <button type="button" class="tiny-btn" data-act="move" data-loc="${loc}" data-uid="${item.uid}">
            ${loc === 'stash' ? 'TO PACK' : 'TO STASH'}
          </button>
          <button type="button" class="tiny-btn" data-act="sell" data-loc="${loc}" data-uid="${item.uid}">SELL</button>
        </div>
      </article>
    `;
  }

  private bindInventoryGridActions(root: HTMLElement): void {
    for (const btn of root.querySelectorAll<HTMLButtonElement>('[data-act]')) {
      btn.addEventListener('click', () => {
        this.sound.unlock();
        const act = btn.dataset.act!;
        const loc = btn.dataset.loc as 'stash' | 'backpack';
        const uid = btn.dataset.uid!;

        if (act === 'move') {
          this.store.moveItem(loc, uid);
          this.sound.playUiClick(620);
        } else if (act === 'equip') {
          this.store.equipFromList(loc, uid);
          this.sound.playReload('done');
        } else if (act === 'sell') {
          this.store.sellItem(loc, uid);
          this.sound.playLootPickup();
        }
      });
    }
  }

  private renderTraderTab(): void {
    const p = this.store.profile;
    const sellableVal = [...p.stash, ...p.backpack].reduce((acc, it) => {
      const d = ITEMS[it.defId];
      if (d && (d.category === 'valuable' || d.category === 'intel')) {
        return acc + this.store.getSellValue(it.defId, it.qty);
      }
      return acc;
    }, 0);

    this.hubContent.innerHTML = `
      <section class="tac-panel">
        <div class="panel-title-row">
          <h2 class="panel-title">BLACK MARKET ARMS &amp; TRAUMA BROKER</h2>
          <div style="display:flex;gap:0.6rem;align-items:center">
            <span class="panel-meta">PAYOUT BONUS: ${Math.round(this.store.getSellMultiplier() * 100)}%</span>
            <button type="button" id="btn-sell-all-val" class="btn btn--emerald" ${sellableVal <= 0 ? 'disabled' : ''}>
              SELL ALL CONTRABAND (+₡${sellableVal.toLocaleString()})
            </button>
          </div>
        </div>
        <div class="item-grid" style="max-block-size:66vh">
          ${TRADER_CATALOG.map((id) => {
            const def = ITEMS[id];
            const color = RARITY_COLORS[def.rarity];
            const canAfford = p.cash >= def.value;
            return `
              <article class="item-card" style="--rarity-color:${color}">
                <div class="item-card-top">
                  <span class="item-name">${def.name}</span>
                </div>
                <p style="font-size:0.72rem;color:var(--text-secondary);line-height:1.35">${def.description}</p>
                <div class="item-sub">
                  <span>${def.category.toUpperCase()}</span>
                  <span style="color:var(--accent-amber);font-weight:700">₡${def.value.toLocaleString()}</span>
                </div>
                <button type="button" class="btn btn--primary" style="padding:0.4rem" data-buy="${id}" ${canAfford ? '' : 'disabled'}>
                  BUY TO STASH
                </button>
              </article>
            `;
          }).join('')}
        </div>
      </section>
    `;

    document.getElementById('btn-sell-all-val')?.addEventListener('click', () => {
      const gained = this.store.sellAllValuables();
      if (gained > 0) this.sound.playLootPickup();
    });

    for (const btn of this.hubContent.querySelectorAll<HTMLButtonElement>('[data-buy]')) {
      btn.addEventListener('click', () => {
        const res = this.store.buyItem(btn.dataset.buy!);
        if (res.ok) this.sound.playLootPickup();
      });
    }
  }

  private renderHideoutTab(): void {
    const p = this.store.profile;
    this.hubContent.innerHTML = `
      <section class="tac-panel">
        <div class="panel-title-row">
          <h2 class="panel-title">SAFEHOUSE UPGRADES</h2>
          <span class="panel-meta">PERMANENT OPERATOR BONUSES</span>
        </div>
        <div class="two-col-grid">
          ${HIDEOUT_UPGRADES.map((u) => {
            const lvl = p.hideout[u.key];
            const maxed = lvl >= u.maxLevel;
            const cost = maxed ? 0 : u.costs[lvl];
            const canAfford = !maxed && p.cash >= cost;
            return `
              <article class="upgrade-card">
                <div class="panel-title-row" style="padding-block-end:0.35rem">
                  <strong class="panel-title">${u.name}</strong>
                  <span class="panel-meta" style="color:var(--accent-amber)">LVL ${lvl}/${u.maxLevel}</span>
                </div>
                <p style="font-size:0.78rem;color:var(--text-secondary)">
                  CURRENT: ${lvl === 0 ? 'Unbuilt (Base stats)' : u.effect(lvl)}
                </p>
                ${
                  maxed
                    ? '<span class="btn btn--ghost" style="text-align:center;cursor:default">MAX LEVEL REACHED</span>'
                    : `<p style="font-size:0.76rem;color:var(--accent-emerald)">NEXT: ${u.nextEffect(lvl)}</p>
                       <button type="button" class="btn btn--primary" data-upg="${u.key}" data-cost="${cost}" data-max="${u.maxLevel}" ${canAfford ? '' : 'disabled'}>
                         UPGRADE — ₡${cost.toLocaleString()}
                       </button>`
                }
              </article>
            `;
          }).join('')}
        </div>
      </section>
    `;

    for (const btn of this.hubContent.querySelectorAll<HTMLButtonElement>('[data-upg]')) {
      btn.addEventListener('click', () => {
        const ok = this.store.upgradeHideout(
          btn.dataset.upg as keyof typeof p.hideout,
          Number(btn.dataset.cost),
          Number(btn.dataset.max)
        );
        if (ok) this.sound.playHealComplete();
      });
    }
  }

  private renderContractsLoreTab(): void {
    const p = this.store.profile;
    this.hubContent.innerHTML = `
      <div class="two-col-grid">
        <section class="tac-panel">
          <div class="panel-title-row">
            <h2 class="panel-title">EXTRACTION CONTRACTS</h2>
            <span class="panel-meta">CASH &amp; XP BOUNTIES</span>
          </div>
          ${CONTRACTS.map((c) => {
            const prog = p.contracts.find((x) => x.id === c.id)!;
            const pct = Math.min(100, Math.round((prog.progress / c.target) * 100));
            return `
              <article class="contract-card ${prog.completed ? 'is-complete' : ''}">
                <div class="item-card-top">
                  <strong class="item-name">${c.title}</strong>
                  <span class="panel-meta">${c.giver}</span>
                </div>
                <p style="font-size:0.76rem;color:var(--text-secondary)">${c.description}</p>
                <div class="progress-track">
                  <div class="progress-fill progress-fill--emerald" style="inline-size:${pct}%"></div>
                </div>
                <div class="item-sub">
                  <span>PROGRESS: ${prog.progress.toLocaleString()} / ${c.target.toLocaleString()}</span>
                  <span style="color:var(--accent-amber)">REWARD ₡${c.rewardCash.toLocaleString()} + ${c.rewardXp} XP</span>
                </div>
                ${
                  prog.claimed
                    ? '<span class="panel-meta" style="color:var(--accent-emerald)">CONTRACT CLAIMED ✓</span>'
                    : prog.completed
                      ? `<button type="button" class="btn btn--emerald" data-claim="${c.id}">CLAIM BOUNTY</button>`
                      : ''
                }
              </article>
            `;
          }).join('')}
        </section>

        <section class="tac-panel">
          <div class="panel-title-row">
            <h2 class="panel-title">SECTOR 09 ARCHIVE // WHAT HAPPENED TO THIS STREET?</h2>
            <span class="panel-meta">${p.unlockedLoreIds.length}/${LORE_ENTRIES.length} DECRYPTED</span>
          </div>
          ${LORE_ENTRIES.map((entry) => {
            const unlocked = p.unlockedLoreIds.includes(entry.id);
            return `
              <article class="lore-card">
                <div class="item-card-top">
                  <strong class="item-name" style="color:${unlocked ? 'var(--accent-cyan)' : 'var(--text-muted)'}">
                    ${unlocked ? entry.title : 'ENCRYPTED FIELD TERMINAL'}
                  </strong>
                  <span class="panel-meta">${entry.code}</span>
                </div>
                <p style="font-size:0.74rem;color:var(--text-secondary)">
                  ${unlocked ? `${entry.location} · ${entry.author}` : `Locate & decrypt terminal at ${entry.location} during a raid.`}
                </p>
                ${
                  unlocked
                    ? `<button type="button" class="btn btn--ghost" data-read-lore="${entry.id}">READ DOSSIER</button>`
                    : ''
                }
              </article>
            `;
          }).join('')}
        </section>
      </div>
    `;

    for (const btn of this.hubContent.querySelectorAll<HTMLButtonElement>('[data-claim]')) {
      btn.addEventListener('click', () => {
        if (this.store.claimContract(btn.dataset.claim!)) this.sound.playHealComplete();
      });
    }

    for (const btn of this.hubContent.querySelectorAll<HTMLButtonElement>('[data-read-lore]')) {
      btn.addEventListener('click', () => {
        this.openLoreModal(btn.dataset.readLore!);
      });
    }
  }

  /* ==================== IN-RAID HUD UPDATES ==================== */
  public updateHud(h: RaidHudState): void {
    document.getElementById('hud-zone-name')!.textContent = h.zoneName;
    const mins = Math.floor(h.raidTimeRemainingSec / 60);
    const secs = h.raidTimeRemainingSec % 60;
    document.getElementById('hud-timer')!.textContent = `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
    document.getElementById('hud-kills')!.textContent = String(h.kills);
    document.getElementById('hud-loot-val')!.textContent = `₡${h.lootValue.toLocaleString()}`;
    document.getElementById('hud-extract-dist')!.textContent = `${h.nearestExtractDist}m`;
    document.getElementById('hud-pack-count')!.textContent = `${h.backpackUsed}/${h.backpackMax}`;

    // Vitals
    (document.getElementById('bar-hp') as HTMLElement).style.inlineSize = `${Math.max(0, (h.hp / h.maxHp) * 100)}%`;
    document.getElementById('val-hp')!.textContent = String(h.hp);
    (document.getElementById('bar-armor') as HTMLElement).style.inlineSize =
      h.maxArmor > 0 ? `${Math.max(0, (h.armor / h.maxArmor) * 100)}%` : '0%';
    document.getElementById('val-armor')!.textContent = String(h.armor);
    (document.getElementById('bar-stamina') as HTMLElement).style.inlineSize = `${h.stamina}%`;
    document.getElementById('val-stamina')!.textContent = String(h.stamina);

    const bleedBadge = document.getElementById('badge-bleed')!;
    bleedBadge.hidden = h.bleeding === 'none';
    bleedBadge.textContent = h.bleeding === 'heavy' ? 'ARTERIAL BLEED [4]' : 'BLEEDING [4]';

    const stimBadge = document.getElementById('badge-stim')!;
    stimBadge.hidden = h.stimTimer <= 0;
    stimBadge.textContent = `V-88 STIM ${Math.ceil(h.stimTimer)}s`;

    // Quick slots
    document.getElementById('q-bandages')!.textContent = String(h.bandages);
    document.getElementById('q-medkits')!.textContent = String(h.medkits);
    document.getElementById('q-stims')!.textContent = String(h.stims);
    document.getElementById('q-grenades')!.textContent = String(h.grenades);

    // Weapon
    document.getElementById('hud-weapon-name')!.textContent = h.weaponName;
    document.getElementById('hud-weapon-caliber')!.textContent = h.weaponCaliber;
    document.getElementById('hud-mag-ammo')!.textContent = String(h.magAmmo);
    document.getElementById('hud-reserve-ammo')!.textContent = String(h.reserveAmmo);

    const reloadWrap = document.getElementById('hud-reload-wrap')!;
    reloadWrap.hidden = !h.reloading;
    (document.getElementById('hud-reload-bar') as HTMLElement).style.inlineSize = `${h.reloadProgress * 100}%`;

    const lightPill = document.getElementById('hud-light-pill')!;
    lightPill.classList.toggle('is-on', h.flashlightOn);
    lightPill.innerHTML = `<kbd>F</kbd> LIGHT ${h.flashlightOn ? 'ON' : 'OFF'}`;

    // Extract banner
    const extBanner = document.getElementById('hud-extract-banner')!;
    extBanner.hidden = !h.extractName;
    if (h.extractName) {
      document.getElementById('hud-extract-name')!.textContent = h.extractName;
      (document.getElementById('hud-extract-bar') as HTMLElement).style.inlineSize = `${h.extractProgress * 100}%`;
    }

    // Heal channel banner
    const healBanner = document.getElementById('hud-heal-banner')!;
    healBanner.hidden = !h.healingAction;
    if (h.healingAction) {
      document.getElementById('hud-heal-label')!.textContent = h.healingAction.label;
      (document.getElementById('hud-heal-bar') as HTMLElement).style.inlineSize = `${h.healingAction.progress * 100}%`;
    }

    // Interact prompt
    const prompt = document.getElementById('hud-interact-prompt')!;
    prompt.hidden = !h.interactPrompt;
    if (h.interactPrompt) prompt.textContent = h.interactPrompt;

    // Gentle crimson pulse when bleeding
    if (this.damageFlashAlpha > 0.01) {
      this.damageFlashAlpha = Math.max(0, this.damageFlashAlpha - 0.07);
    }
    const bleedGlow = h.bleeding === 'heavy' ? 0.28 : h.bleeding === 'light' ? 0.14 : 0;
    this.damageVignette.style.setProperty('--dmg-alpha', String(Math.max(this.damageFlashAlpha, bleedGlow)));
  }

  public pushKillFeed(msg: string, accent: 'amber' | 'crimson' | 'emerald' | 'cyan' = 'amber'): void {
    const list = document.getElementById('hud-killfeed')!;
    const colors = {
      amber: '#f59e0b',
      crimson: '#ef4444',
      emerald: '#10b981',
      cyan: '#38bdf8',
    };
    const li = document.createElement('li');
    li.className = 'killfeed-item';
    li.style.setProperty('--kf-color', colors[accent]);
    li.textContent = msg;
    list.prepend(li);
    while (list.children.length > 5) list.lastElementChild?.remove();
    window.setTimeout(() => li.remove(), 6000);
  }

  public triggerDamageFlash(intensity: number): void {
    this.damageFlashAlpha = Math.min(0.85, Math.max(this.damageFlashAlpha, intensity * 0.72));
    this.damageVignette.style.setProperty('--dmg-alpha', String(this.damageFlashAlpha));
  }

  /* ==================== NATIVE MODAL DIALOGS ==================== */
  public openLootModal(container: LootContainerData): void {
    this.activeLootContainer = container;
    this.engine.setPaused(true);
    document.body.classList.remove('is-in-raid');
    document.getElementById('loot-dialog-title')!.textContent = `SEARCHING // ${container.name}`;
    (document.getElementById('btn-loot-all') as HTMLButtonElement).hidden = false;
    this.renderLootDialogBody();
    if (!this.dialogLoot.open) this.dialogLoot.showModal();
  }

  public openBackpackOnlyModal(): void {
    if (!this.inRaid) return;
    if (this.dialogLoot.open) {
      this.dialogLoot.close();
      return;
    }
    this.activeLootContainer = null;
    this.engine.setPaused(true);
    document.body.classList.remove('is-in-raid');
    document.getElementById('loot-dialog-title')!.textContent = 'TACTICAL RAID BACKPACK';
    (document.getElementById('btn-loot-all') as HTMLButtonElement).hidden = true;
    this.renderLootDialogBody();
    this.dialogLoot.showModal();
  }

  private renderLootDialogBody(): void {
    const body = document.getElementById('loot-dialog-body')!;
    const pack = this.engine.getRaidBackpack();
    const maxSlots = this.engine.getMaxBackpackSlots();

    const containerHtml = this.activeLootContainer
      ? `
        <div>
          <div class="panel-title-row" style="margin-block-end:0.6rem">
            <h2 class="panel-title">${this.activeLootContainer.name}</h2>
            <span class="panel-meta">${this.activeLootContainer.items.length} ITEMS</span>
          </div>
          <div class="item-grid">
            ${
              this.activeLootContainer.items.length === 0
                ? '<p class="panel-meta">Container stripped clean.</p>'
                : this.activeLootContainer.items
                    .map((it) => {
                      const def = ITEMS[it.defId];
                      if (!def) return '';
                      return `
                        <article class="item-card" style="--rarity-color:${RARITY_COLORS[def.rarity]}">
                          <div class="item-card-top">
                            <span class="item-name">${def.shortName}</span>
                            <span class="item-qty">${it.qty > 1 ? `×${it.qty}` : ''}</span>
                          </div>
                          <div class="item-sub">
                            <span>${def.category.toUpperCase()}</span>
                            <span>₡${(def.value * it.qty).toLocaleString()}</span>
                          </div>
                          <button type="button" class="tiny-btn" data-take="${it.uid}">TAKE</button>
                        </article>
                      `;
                    })
                    .join('')
            }
          </div>
        </div>
      `
      : `
        <div>
          <h2 class="panel-title" style="margin-block-end:0.6rem">FIELD CONTROLS</h2>
          <p style="font-size:0.82rem;color:var(--text-secondary);line-height:1.55">
            Click <strong>USE / EQUIP</strong> on looted weapons, armor plates, or medical supplies inside your backpack to gear up mid-raid.
            Reach any glowing <strong>EMERALD FLARE</strong> zone to extract with everything you carry.
          </p>
        </div>
      `;

    const packHtml = `
      <div>
        <div class="panel-title-row" style="margin-block-end:0.6rem">
          <h2 class="panel-title">YOUR BACKPACK</h2>
          <span class="panel-meta">${pack.length}/${maxSlots} SLOTS</span>
        </div>
        <div class="item-grid">
          ${
            pack.length === 0
              ? '<p class="panel-meta">Backpack empty.</p>'
              : pack
                  .map((it) => {
                    const def = ITEMS[it.defId];
                    if (!def) return '';
                    const usable = def.category === 'weapon' || def.category === 'armor' || def.category === 'med';
                    return `
                      <article class="item-card" style="--rarity-color:${RARITY_COLORS[def.rarity]}">
                        <div class="item-card-top">
                          <span class="item-name">${def.shortName}</span>
                          <span class="item-qty">${it.qty > 1 ? `×${it.qty}` : ''}</span>
                        </div>
                        <div class="item-sub">
                          <span>${def.category.toUpperCase()}</span>
                          <span>₡${(def.value * it.qty).toLocaleString()}</span>
                        </div>
                        <div class="item-actions">
                          ${usable ? `<button type="button" class="tiny-btn" data-raid-use="${it.uid}">USE/EQUIP</button>` : ''}
                          <button type="button" class="tiny-btn" data-raid-drop="${it.uid}">DROP</button>
                        </div>
                      </article>
                    `;
                  })
                  .join('')
          }
        </div>
      </div>
    `;

    body.innerHTML = containerHtml + packHtml;

    for (const btn of body.querySelectorAll<HTMLButtonElement>('[data-take]')) {
      btn.addEventListener('click', () => {
        if (this.activeLootContainer) {
          this.engine.takeItemFromContainer(this.activeLootContainer.id, btn.dataset.take!);
          this.renderLootDialogBody();
        }
      });
    }
    for (const btn of body.querySelectorAll<HTMLButtonElement>('[data-raid-use]')) {
      btn.addEventListener('click', () => {
        this.engine.equipRaidItem(btn.dataset.raidUse!);
        this.renderLootDialogBody();
      });
    }
    for (const btn of body.querySelectorAll<HTMLButtonElement>('[data-raid-drop]')) {
      btn.addEventListener('click', () => {
        this.engine.dropBackpackItem(btn.dataset.raidDrop!);
        this.renderLootDialogBody();
      });
    }
  }

  public openLoreModal(loreId: string): void {
    const entry = LORE_ENTRIES.find((l) => l.id === loreId);
    if (!entry) return;
    if (this.inRaid) {
      this.engine.setPaused(true);
      document.body.classList.remove('is-in-raid');
    }
    document.getElementById('lore-dialog-title')!.textContent = entry.title;
    document.getElementById('lore-dialog-body')!.innerHTML = `
      <div class="lore-meta">
        <span>${entry.code}</span>
        <span>${entry.location}</span>
        <span>${entry.timestamp}</span>
      </div>
      <div class="lore-text">${entry.body}</div>
      <p class="panel-meta">AUTHOR: ${entry.author}</p>
    `;
    if (!this.dialogLore.open) this.dialogLore.showModal();
  }

  public openSettingsModal(): void {
    if (this.inRaid) {
      this.engine.setPaused(true);
      document.body.classList.remove('is-in-raid');
    }
    const s = this.store.profile.settings;
    const body = document.getElementById('settings-dialog-body')!;
    body.innerHTML = `
      <label class="setting-row">
        <span id="set-vol-label">MASTER AUDIO VOLUME (${Math.round(s.masterVolume * 100)}%)</span>
        <input id="set-vol" type="range" min="0" max="1" step="0.05" value="${s.masterVolume}">
      </label>
      <label class="setting-row">
        <span>MUTE ALL AUDIO</span>
        <input id="set-mute" type="checkbox" ${s.muted ? 'checked' : ''}>
      </label>
      <label class="setting-row">
        <span>GORE INTENSITY</span>
        <select id="set-gore" style="background:#090c12;border:1px solid var(--border-subtle);padding:0.25rem 0.5rem">
          <option value="standard" ${s.goreLevel === 'standard' ? 'selected' : ''}>STANDARD</option>
          <option value="brutal" ${s.goreLevel === 'brutal' ? 'selected' : ''}>BRUTAL</option>
          <option value="crazy88" ${s.goreLevel === 'crazy88' ? 'selected' : ''}>CRAZY 88 (MAX GORE)</option>
        </select>
      </label>
      <label class="setting-row">
        <span>BLOOM &amp; NEON GLOW</span>
        <input id="set-bloom" type="checkbox" ${s.bloomEnabled ? 'checked' : ''}>
      </label>
      <label class="setting-row">
        <span>RAIN PARTICLES</span>
        <input id="set-rain" type="checkbox" ${s.rainEnabled ? 'checked' : ''}>
      </label>
      <label class="setting-row">
        <span>CAMERA SHAKE</span>
        <input id="set-shake" type="checkbox" ${s.screenShake ? 'checked' : ''}>
      </label>
      <div style="display:flex;gap:0.6rem;justify-content:space-between;margin-block-start:0.4rem">
        ${
          this.inRaid
            ? '<button type="button" id="btn-abort-raid" class="btn btn--danger">ABORT RAID (RETURN TO HIDEOUT)</button>'
            : '<button type="button" id="btn-reset-save" class="btn btn--danger">RESET SAVE DATA</button>'
        }
        <button type="button" id="btn-close-settings" class="btn btn--primary">APPLY &amp; CLOSE</button>
      </div>
    `;

    document.getElementById('set-vol')!.addEventListener('input', (e) => {
      const val = Number((e.target as HTMLInputElement).value);
      this.store.updateSettings({ masterVolume: val });
      const lbl = document.getElementById('set-vol-label');
      if (lbl) lbl.textContent = `MASTER AUDIO VOLUME (${Math.round(val * 100)}%)`;
    });
    document.getElementById('set-mute')!.addEventListener('change', (e) => {
      this.store.updateSettings({ muted: (e.target as HTMLInputElement).checked });
    });
    document.getElementById('set-gore')!.addEventListener('change', (e) => {
      this.store.updateSettings({ goreLevel: (e.target as HTMLSelectElement).value as GoreLevel });
    });
    document.getElementById('set-bloom')!.addEventListener('change', (e) => {
      this.store.updateSettings({ bloomEnabled: (e.target as HTMLInputElement).checked });
    });
    document.getElementById('set-rain')!.addEventListener('change', (e) => {
      this.store.updateSettings({ rainEnabled: (e.target as HTMLInputElement).checked });
    });
    document.getElementById('set-shake')!.addEventListener('change', (e) => {
      this.store.updateSettings({ screenShake: (e.target as HTMLInputElement).checked });
    });

    document.getElementById('btn-abort-raid')?.addEventListener('click', () => {
      this.dialogSettings.close();
      this.returnToHub();
    });
    document.getElementById('btn-reset-save')?.addEventListener('click', () => {
      this.store.resetProfile();
      this.dialogSettings.close();
    });
    document.getElementById('btn-close-settings')!.addEventListener('click', () => {
      this.dialogSettings.close();
    });

    if (!this.dialogSettings.open) this.dialogSettings.showModal();
  }

  public openDebriefModal(summary: RaidSummary): void {
    document.body.classList.remove('is-in-raid');
    if (this.dialogLoot.open) this.dialogLoot.close();
    if (this.dialogLore.open) this.dialogLore.close();
    if (this.dialogSettings.open) this.dialogSettings.close();

    document.getElementById('debrief-dialog-title')!.textContent = summary.extracted
      ? 'EXTRACTION CONFIRMED // SECTOR 09'
      : 'OPERATOR KILLED IN ACTION';

    const body = document.getElementById('debrief-dialog-body')!;
    body.innerHTML = `
      <div class="debrief-hero ${summary.extracted ? 'debrief-hero--extracted' : 'debrief-hero--kia'}">
        <div>
          <strong style="font-size:1.15rem;letter-spacing:0.1em">
            ${summary.extracted ? 'SAFEHOUSE EXTRACTION SUCCESSFUL' : summary.causeOfDeath ?? 'KILLED IN ACTION'}
          </strong>
          <p class="panel-meta" style="margin-block-start:0.25rem">
            ${summary.extracted ? 'All contraband and valuables transferred to Hideout Stash.' : 'Carried backpack loot lost in Sector 09. Emergency kit issued.'}
          </p>
        </div>
        <strong style="font-family:var(--font-mono);font-size:1.25rem;color:var(--accent-amber)">
          +${summary.xpEarned} XP
        </strong>
      </div>

      <div class="debrief-stats">
        <div class="debrief-stat"><span>HOSTILES ELIMINATED</span><strong>${summary.kills}</strong></div>
        <div class="debrief-stat"><span>CRITICAL KILLS</span><strong>${summary.headshots}</strong></div>
        <div class="debrief-stat"><span>WARDEN BOSS</span><strong>${summary.bossKilled ? 'ELIMINATED' : 'ALIVE'}</strong></div>
        <div class="debrief-stat"><span>VALUE EXTRACTED</span><strong style="color:var(--accent-emerald)">₡${summary.lootValue.toLocaleString()}</strong></div>
        <div class="debrief-stat"><span>RAID TIME</span><strong>${Math.floor(summary.durationSec / 60)}m ${summary.durationSec % 60}s</strong></div>
      </div>

      ${
        summary.extracted && summary.itemsSecured.length > 0
          ? `
        <div>
          <h2 class="panel-title" style="margin-block-end:0.5rem">SECURED EXTRACTION HAUL (${summary.itemsSecured.length})</h2>
          <div class="item-grid" style="max-block-size:24vh">
            ${summary.itemsSecured
              .map((it) => {
                const d = ITEMS[it.defId];
                if (!d) return '';
                return `
                  <article class="item-card" style="--rarity-color:${RARITY_COLORS[d.rarity]}">
                    <div class="item-card-top">
                      <span class="item-name">${d.shortName}</span>
                      <span class="item-qty">×${it.qty}</span>
                    </div>
                    <div class="item-sub"><span>${d.rarity.toUpperCase()}</span><span>₡${(d.value * it.qty).toLocaleString()}</span></div>
                  </article>
                `;
              })
              .join('')}
          </div>
        </div>
      `
          : ''
      }

      <div style="display:flex;justify-content:flex-end;gap:0.6rem">
        <button type="button" id="btn-debrief-hub" class="btn btn--primary" autofocus>RETURN TO HIDEOUT</button>
        <button type="button" id="btn-debrief-redeploy" class="btn btn--deploy" style="padding:0.55rem 1rem;font-size:0.8rem">REDEPLOY IMMEDIATELY</button>
      </div>
    `;

    document.getElementById('btn-debrief-hub')!.addEventListener('click', () => {
      this.dialogDebrief.close();
      this.returnToHub();
    });
    document.getElementById('btn-debrief-redeploy')!.addEventListener('click', () => {
      this.dialogDebrief.close();
      this.deployToRaid();
    });

    this.dialogDebrief.showModal();
  }
}
