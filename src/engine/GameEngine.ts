import * as THREE from 'three';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/examples/jsm/postprocessing/UnrealBloomPass.js';
import { ITEMS, WEAPONS, createUid } from '../data/items';
import { SoundEngine } from '../audio/SoundEngine';
import { loadPBRMaterials, type PBRMaterialSet } from '../graphics/TextureManager';
import type { ProfileStore } from '../state/ProfileStore';
import type {
  InventoryItem,
  LootContainerData,
  RaidHudState,
  RaidSummary,
  WeaponId,
} from '../types/game';
import { CityMap, type LoreTerminal } from '../world/CityMap';
import {
  buildWeaponMesh,
  createCharacterVisuals,
  generateEnemyLoot,
  type CharacterVisuals,
  type EnemyActor,
} from './CombatActors';
import { GoreSystem } from './GoreSystem';

interface Bullet {
  mesh: THREE.Mesh;
  x: number;
  y: number;
  z: number;
  vx: number;
  vz: number;
  damage: number;
  armorPen: number;
  fromPlayer: boolean;
  heavy: boolean;
  life: number;
  maxLife: number;
}

interface ThrownGrenade {
  mesh: THREE.Mesh;
  light: THREE.PointLight;
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  fuse: number;
}

interface GunfireBlip {
  x: number;
  z: number;
  age: number;
}

export interface EngineCallbacks {
  onHudUpdate: (hud: RaidHudState) => void;
  onKillFeed: (message: string, accent?: 'amber' | 'crimson' | 'emerald' | 'cyan') => void;
  onOpenLoot: (container: LootContainerData) => void;
  onOpenLore: (loreId: string) => void;
  onRaidComplete: (summary: RaidSummary, finalBackpack: InventoryItem[]) => void;
  onDamageFlash: (intensity: number) => void;
  onRequestPause: () => void;
  onToggleInventory: () => void;
}

export class GameEngine {
  private container: HTMLElement;
  private minimapCanvas: HTMLCanvasElement;
  private minimapCtx: CanvasRenderingContext2D;
  private store: ProfileStore;
  private sound: SoundEngine;
  private callbacks: EngineCallbacks;

  private renderer: THREE.WebGLRenderer;
  private scene: THREE.Scene;
  private camera: THREE.PerspectiveCamera;
  private composer: EffectComposer;
  private bloomPass: UnrealBloomPass;

  private materials: PBRMaterialSet | null = null;
  private map: CityMap | null = null;
  private gore: GoreSystem | null = null;

  // Player state
  private playerVisuals: CharacterVisuals | null = null;
  private playerX = 0;
  private playerZ = 54;
  private playerYaw = Math.PI; // facing north down Deadlock Ave
  private readonly playerRadius = 0.52;
  private hp = 100;
  private maxHp = 100;
  private armor = 60;
  private maxArmor = 60;
  private armorReduction = 0.4;
  private stamina = 100;
  private bleeding: 'none' | 'light' | 'heavy' = 'none';
  private bleedTickAccum = 0;
  private stimTimer = 0;

  // Weapons & inventory in raid
  private activeSlot: 'primary' | 'secondary' = 'primary';
  private primaryWeaponId: WeaponId = 'm4a1';
  private secondaryWeaponId: WeaponId = 'deagle';
  private magAmmo: Record<WeaponId, number> = { m4a1: 30, mp7: 40, spas12: 8, mk18: 15, deagle: 9 };
  private reserveAmmo = 150;
  private lastFireTime = 0;
  private reloading = false;
  private reloadElapsed = 0;
  private reloadTotal = 1.6;
  private flashlightOn = true;
  private meleeCooldown = 0;
  private raidBackpack: InventoryItem[] = [];
  private readonly maxBackpackSlots = 16;

  // Healing channel
  private healingAction: {
    type: 'bandage' | 'ifak' | 'stim';
    label: string;
    elapsed: number;
    duration: number;
  } | null = null;

  // Muzzle flash dynamic light
  private muzzleLight: THREE.PointLight;
  private muzzleFlashTimer = 0;

  // Entities
  private enemies: EnemyActor[] = [];
  private bullets: Bullet[] = [];
  private grenades: ThrownGrenade[] = [];
  private gunfireBlips: GunfireBlip[] = [];

  // Rain particle system
  private rainPoints: THREE.Points | null = null;

  // Input & camera
  private keys = new Set<string>();
  private mouseNdc = new THREE.Vector2(0, 0);
  private mouseWorld = new THREE.Vector3(0, 0, 40);
  private mouseDown = false;
  private raycaster = new THREE.Raycaster();
  private groundPlane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);

  private camHeight = 20.5;
  private camShake = 0;
  private recoilOffsetX = 0;
  private recoilOffsetZ = 0;
  private walkPhase = 0;
  private footstepAccum = 0;
  private hitstopTimer = 0;

  // Raid tracking
  private active = false;
  private paused = false;
  private raidElapsedSec = 0;
  private readonly raidLimitSec = 600; // 10 minutes
  private extractTimer = 0;
  private readonly extractDuration = 6.0;
  private extractPingAccum = 0;
  private raidKills = 0;
  private raidHeadshots = 0;
  private bossKilled = false;
  private lastHudPush = 0;
  private rafId = 0;
  private lastFrameMs = 0;

  constructor(
    container: HTMLElement,
    minimapCanvas: HTMLCanvasElement,
    store: ProfileStore,
    sound: SoundEngine,
    callbacks: EngineCallbacks
  ) {
    this.container = container;
    this.minimapCanvas = minimapCanvas;
    this.minimapCtx = minimapCanvas.getContext('2d')!;
    this.store = store;
    this.sound = sound;
    this.callbacks = callbacks;

    // WebGL2 high-fidelity renderer with ACES filmic tone mapping
    this.renderer = new THREE.WebGLRenderer({
      antialias: true,
      powerPreference: 'high-performance',
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.18;
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.container.appendChild(this.renderer.domElement);

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x06090f);
    this.scene.fog = new THREE.FogExp2(0x070b12, 0.0135);

    this.camera = new THREE.PerspectiveCamera(44, window.innerWidth / window.innerHeight, 0.5, 160);
    this.camera.position.set(0, this.camHeight, 66);

    // Post-processing bloom pipeline (for neon, streetlamps, muzzle flashes, lasers & wet asphalt sheen!)
    this.composer = new EffectComposer(this.renderer);
    this.composer.addPass(new RenderPass(this.scene, this.camera));
    this.bloomPass = new UnrealBloomPass(
      new THREE.Vector2(window.innerWidth, window.innerHeight),
      0.58,
      0.42,
      0.72
    );
    this.composer.addPass(this.bloomPass);

    // Bake urban night sky + streetlamp reflection PMREM environment map for ultra-glossy wet street reflections!
    this.buildNightEnvironmentReflections();

    // Base ambient + cool moonlit directional light
    const hemi = new THREE.HemisphereLight(0x3a527a, 0x0b0d14, 0.68);
    this.scene.add(hemi);

    const moon = new THREE.DirectionalLight(0x7ca2d6, 0.72);
    moon.position.set(-28, 46, 22);
    moon.castShadow = true;
    moon.shadow.mapSize.width = 2048;
    moon.shadow.mapSize.height = 2048;
    moon.shadow.camera.left = -62;
    moon.shadow.camera.right = 62;
    moon.shadow.camera.top = 62;
    moon.shadow.camera.bottom = -62;
    moon.shadow.camera.near = 10;
    moon.shadow.camera.far = 120;
    moon.shadow.bias = -0.0005;
    this.scene.add(moon);

    this.muzzleLight = new THREE.PointLight(0xffb44c, 0, 14, 1.8);
    this.scene.add(this.muzzleLight);

    this.bindEvents();
  }

  private buildNightEnvironmentReflections(): void {
    const pmrem = new THREE.PMREMGenerator(this.renderer);
    const envScene = new THREE.Scene();
    envScene.background = new THREE.Color(0x090f1a);

    // Emissive urban light strips baked into env map so wet asphalt & puddles shimmer with warm amber + crimson + cyan!
    const panels: Array<[number, number, number, number, number, number, number]> = [
      [0, 14, -18, 22, 3, 1, 0xff9a38],
      [-18, 12, 0, 1, 3, 24, 0x22d3ee],
      [18, 12, 0, 1, 3, 24, 0xf43f5e],
      [0, 16, 18, 20, 3, 1, 0xffaa44],
      [0, 22, 0, 18, 1, 18, 0x263b5e],
    ];
    for (const [x, y, z, w, h, d, col] of panels) {
      const m = new THREE.Mesh(
        new THREE.BoxGeometry(w, h, d),
        new THREE.MeshBasicMaterial({ color: col })
      );
      m.position.set(x, y, z);
      envScene.add(m);
    }

    const rt = pmrem.fromScene(envScene, 0.04);
    this.scene.environment = rt.texture;
    pmrem.dispose();
  }

  public async initAssets(): Promise<void> {
    if (this.materials) return;
    this.materials = await loadPBRMaterials(this.renderer);
    this.buildRainSystem();
  }

  private buildRainSystem(): void {
    const count = 900;
    const positions = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      positions[i * 3] = (Math.random() - 0.5) * 46;
      positions[i * 3 + 1] = Math.random() * 24;
      positions[i * 3 + 2] = (Math.random() - 0.5) * 46;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    const mat = new THREE.PointsMaterial({
      color: 0xa5c4e8,
      size: 0.16,
      transparent: true,
      opacity: 0.42,
      depthWrite: false,
    });
    this.rainPoints = new THREE.Points(geo, mat);
    this.scene.add(this.rainPoints);
  }

  public async startRaid(): Promise<void> {
    await this.initAssets();
    this.clearRaidScene();

    const profile = this.store.profile;
    this.map = new CityMap(this.materials!);
    this.scene.add(this.map.group);

    this.gore = new GoreSystem(this.materials!, (x, z) => this.map?.getFloorHeight(x, z) ?? 0.01);
    this.gore.setGoreLevel(profile.settings.goreLevel);
    this.scene.add(this.gore.group);

    // Apply Hideout & Gear stats
    this.maxHp = 100 + profile.hideout.medStation * 15;
    this.hp = this.maxHp;
    this.stamina = 100;
    this.bleeding = 'none';
    this.stimTimer = 0;
    this.healingAction = null;

    const armorDef = profile.equippedArmorId ? ITEMS[profile.equippedArmorId] : null;
    this.maxArmor = armorDef?.armorMax ?? 0;
    this.armor = this.maxArmor;
    this.armorReduction = armorDef?.armorReduction ?? 0;

    this.primaryWeaponId = profile.equippedWeaponId;
    this.secondaryWeaponId = profile.secondaryWeaponId ?? 'deagle';
    this.activeSlot = 'primary';

    // Clone backpack for raid
    this.raidBackpack = profile.backpack.map((it) => ({ ...it }));
    // Convert ammo packs in backpack into reserve pool + base reserve
    this.reserveAmmo = 120;
    for (let i = this.raidBackpack.length - 1; i >= 0; i--) {
      if (this.raidBackpack[i].defId === 'ammo_pack') {
        this.reserveAmmo += this.raidBackpack[i].qty * 60;
        this.raidBackpack.splice(i, 1);
      }
    }

    for (const k of Object.keys(WEAPONS) as WeaponId[]) {
      this.magAmmo[k] = WEAPONS[k].magSize;
    }

    this.reloading = false;
    this.flashlightOn = true;
    this.meleeCooldown = 0;
    this.raidElapsedSec = 0;
    this.extractTimer = 0;
    this.raidKills = 0;
    this.raidHeadshots = 0;
    this.bossKilled = false;

    // Spawn player at South Insertion Alley looking North up Deadlock Avenue
    this.playerX = 0;
    this.playerZ = 54;
    this.playerYaw = Math.PI;
    this.playerVisuals = createCharacterVisuals({
      isPlayer: true,
      weaponId: this.getActiveWeaponId(),
      hasFlashlight: true,
    });
    this.playerVisuals.root.position.set(this.playerX, 0.12, this.playerZ);
    this.playerVisuals.root.rotation.y = this.playerYaw;
    this.scene.add(this.playerVisuals.root);

    // Spawn tactical enemies across Sector 09
    this.spawnEnemies();

    this.applySettings();
    this.sound.startAmbience();
    this.active = true;
    this.paused = false;
    this.lastFrameMs = performance.now();
    this.callbacks.onKillFeed('INSERTED INTO SECTOR 09 — DEADLOCK AVENUE', 'amber');
    this.callbacks.onKillFeed('LOOT CONVOY & BUILDINGS // EXTRACT AT EMERALD FLARES', 'cyan');

    cancelAnimationFrame(this.rafId);
    this.loop(this.lastFrameMs);
  }

  public stopRaid(): void {
    this.active = false;
    this.paused = false;
    cancelAnimationFrame(this.rafId);
    this.sound.stopAmbience();
    this.clearRaidScene();
  }

  public setPaused(p: boolean): void {
    this.paused = p;
    if (p) {
      this.mouseDown = false;
      this.keys.clear();
    } else {
      this.lastFrameMs = performance.now();
    }
  }

  public applySettings(): void {
    const s = this.store.profile.settings;
    this.sound.setVolume(s.masterVolume, s.muted);
    this.gore?.setGoreLevel(s.goreLevel);
    this.bloomPass.enabled = s.bloomEnabled;
    if (this.rainPoints) this.rainPoints.visible = s.rainEnabled;
  }

  public getRaidBackpack(): InventoryItem[] {
    return this.raidBackpack;
  }

  public getMaxBackpackSlots(): number {
    return this.maxBackpackSlots;
  }

  public takeItemFromContainer(containerId: string, itemUid: string): boolean {
    if (!this.map) return false;
    const container = this.map.lootContainers.find((c) => c.id === containerId);
    if (!container) return false;
    const idx = container.items.findIndex((i) => i.uid === itemUid);
    if (idx === -1) return false;
    const item = container.items[idx];
    const def = ITEMS[item.defId];
    if (!def) return false;

    // Ammo pack immediately refills reserve ammo!
    if (def.category === 'ammo') {
      this.reserveAmmo += item.qty * 60;
      container.items.splice(idx, 1);
      this.sound.playLootPickup();
      this.callbacks.onKillFeed(`+${item.qty * 60} RESERVE AMMO`, 'cyan');
      this.map.updateLootBeacon(container.id, container.items.length === 0);
      return true;
    }

    // Check stackable or free slot
    if (def.stackable) {
      const existing = this.raidBackpack.find((b) => b.defId === item.defId && b.qty < def.maxStack);
      if (existing) {
        const space = def.maxStack - existing.qty;
        const add = Math.min(space, item.qty);
        existing.qty += add;
        item.qty -= add;
        if (item.qty <= 0) container.items.splice(idx, 1);
        this.sound.playLootPickup();
        this.map.updateLootBeacon(container.id, container.items.length === 0);
        return true;
      }
    }

    if (this.raidBackpack.length >= this.maxBackpackSlots) {
      this.callbacks.onKillFeed('BACKPACK FULL — DROP AN ITEM FIRST', 'crimson');
      return false;
    }

    this.raidBackpack.push(item);
    container.items.splice(idx, 1);
    this.sound.playLootPickup();
    this.callbacks.onKillFeed(`LOOTED ${def.shortName} (₡${def.value})`, 'emerald');
    this.map.updateLootBeacon(container.id, container.items.length === 0);
    return true;
  }

  public lootAllFromContainer(containerId: string): number {
    if (!this.map) return 0;
    const container = this.map.lootContainers.find((c) => c.id === containerId);
    if (!container) return 0;
    let taken = 0;
    const copy = [...container.items];
    for (const it of copy) {
      if (this.takeItemFromContainer(containerId, it.uid)) taken++;
    }
    return taken;
  }

  public dropBackpackItem(uid: string): void {
    const idx = this.raidBackpack.findIndex((i) => i.uid === uid);
    if (idx !== -1) {
      this.raidBackpack.splice(idx, 1);
      this.sound.playUiClick(340);
    }
  }

  public equipRaidItem(uid: string): void {
    const idx = this.raidBackpack.findIndex((i) => i.uid === uid);
    if (idx === -1) return;
    const item = this.raidBackpack[idx];
    const def = ITEMS[item.defId];
    if (!def) return;

    if (def.category === 'weapon' && def.weaponId) {
      const prev = this.primaryWeaponId;
      this.primaryWeaponId = def.weaponId;
      this.activeSlot = 'primary';
      this.raidBackpack.splice(idx, 1);
      this.raidBackpack.push({ uid: createUid(), defId: `wpn_${prev}`, qty: 1 });
      this.swapPlayerWeaponMesh();
      this.sound.playReload('done');
      this.callbacks.onKillFeed(`EQUIPPED ${def.shortName}`, 'amber');
    } else if (def.category === 'armor' && def.armorMax) {
      this.maxArmor = def.armorMax;
      this.armor = def.armorMax;
      this.armorReduction = def.armorReduction ?? 0.5;
      this.raidBackpack.splice(idx, 1);
      this.sound.playReload('done');
      this.callbacks.onKillFeed(`EQUIPPED ${def.shortName} (${def.armorMax} AP)`, 'amber');
    } else if (def.category === 'med') {
      if (def.id === 'med_bandage') this.startHealing('bandage');
      else if (def.id === 'med_ifak') this.startHealing('ifak');
      else if (def.id === 'med_stim') this.startHealing('stim');
    }
  }

  private clearRaidScene(): void {
    if (this.map) {
      this.scene.remove(this.map.group);
      this.map = null;
    }
    if (this.gore) {
      this.scene.remove(this.gore.group);
      this.gore = null;
    }
    if (this.playerVisuals) {
      this.scene.remove(this.playerVisuals.root);
      this.playerVisuals = null;
    }
    for (const e of this.enemies) this.scene.remove(e.visuals.root);
    this.enemies = [];
    for (const b of this.bullets) this.scene.remove(b.mesh);
    this.bullets = [];
    for (const g of this.grenades) {
      this.scene.remove(g.mesh);
      this.scene.remove(g.light);
    }
    this.grenades = [];
    this.gunfireBlips = [];
  }

  private spawnEnemies(): void {
    if (!this.map) return;

    for (const sp of this.map.enemySpawns) {
      const isBoss = sp.archetype === 'boss';
      const isBlackOps = sp.archetype === 'blackops';
      const isSyndicate = sp.archetype === 'syndicate';

      const weaponId: WeaponId = isBoss
        ? 'mk18'
        : isBlackOps
          ? 'm4a1'
          : isSyndicate
            ? Math.random() < 0.5
              ? 'spas12'
              : 'mp7'
            : Math.random() < 0.5
              ? 'mp7'
              : 'deagle';

      const maxHp = isBoss ? 360 : isBlackOps ? 135 : isSyndicate ? 105 : 75;
      const armor = isBoss ? 120 : isBlackOps ? 55 : isSyndicate ? 25 : 0;
      const moveSpeed = isBoss ? 3.9 : isSyndicate ? 5.6 : isBlackOps ? 4.8 : 4.4;

      const visuals = createCharacterVisuals({
        isPlayer: false,
        archetype: sp.archetype,
        weaponId,
        hasFlashlight: isBlackOps || isBoss,
        scale: isBoss ? 1.28 : 1.0,
      });
      visuals.root.position.set(sp.x, 0.12, sp.z);
      this.scene.add(visuals.root);

      const label = isBoss
        ? 'THE WARDEN [BOSS]'
        : isBlackOps
          ? 'BLACK-OPS CONTRACTOR'
          : isSyndicate
            ? 'SYNDICATE ENFORCER'
            : 'STREET SCAV';

      this.enemies.push({
        id: createUid(),
        name: label,
        archetype: sp.archetype,
        x: sp.x,
        z: sp.z,
        yaw: Math.random() * Math.PI * 2,
        radius: isBoss ? 0.68 : 0.5,
        hp: maxHp,
        maxHp,
        armor,
        weaponId,
        moveSpeed,
        aggroRange: isBoss ? 28 : isBlackOps ? 26 : 22,
        state: 'patrol',
        homeX: sp.x,
        homeZ: sp.z,
        patrolRadius: sp.patrolRadius,
        patrolTargetX: sp.x,
        patrolTargetZ: sp.z,
        lastKnownPlayerX: sp.x,
        lastKnownPlayerZ: sp.z,
        alertTimer: 0,
        fireCooldown: 0.4 + Math.random() * 0.6,
        strafeDir: Math.random() < 0.5 ? -1 : 1,
        strafeTimer: 1.5,
        hitFlashTimer: 0,
        walkPhase: Math.random() * 6,
        visuals,
      });
    }
  }

  private getActiveWeaponId(): WeaponId {
    return this.activeSlot === 'primary' ? this.primaryWeaponId : this.secondaryWeaponId;
  }

  private swapPlayerWeaponMesh(): void {
    if (!this.playerVisuals) return;
    const mount = this.playerVisuals.weaponMount;
    for (let i = mount.children.length - 1; i >= 0; i--) {
      if (mount.children[i] !== this.playerVisuals.muzzlePoint) {
        mount.remove(mount.children[i]);
      }
    }
    mount.add(buildWeaponMesh(this.getActiveWeaponId()));
  }

  private bindEvents(): void {
    window.addEventListener('resize', () => {
      const w = window.innerWidth;
      const h = window.innerHeight;
      this.camera.aspect = w / h;
      this.camera.updateProjectionMatrix();
      this.renderer.setSize(w, h);
      this.composer.setSize(w, h);
    });

    window.addEventListener('keydown', (e) => {
      if (!this.active) return;
      const code = e.code;

      if (code === 'Escape') {
        this.callbacks.onRequestPause();
        return;
      }
      if (code === 'Tab' || code === 'KeyI') {
        e.preventDefault();
        this.callbacks.onToggleInventory();
        return;
      }
      if (this.paused) return;

      this.keys.add(code);

      if (code === 'KeyR') this.startReload();
      else if (code === 'KeyF') {
        this.flashlightOn = !this.flashlightOn;
        this.sound.playUiClick(this.flashlightOn ? 880 : 480);
      } else if (code === 'KeyQ') {
        this.activeSlot = this.activeSlot === 'primary' ? 'secondary' : 'primary';
        this.reloading = false;
        this.swapPlayerWeaponMesh();
        this.sound.playReload('done');
      } else if (code === 'Digit1') {
        this.activeSlot = 'primary';
        this.reloading = false;
        this.swapPlayerWeaponMesh();
      } else if (code === 'Digit2') {
        this.activeSlot = 'secondary';
        this.reloading = false;
        this.swapPlayerWeaponMesh();
      } else if (code === 'Digit4') {
        this.startHealing('bandage');
      } else if (code === 'Digit5') {
        this.startHealing('ifak');
      } else if (code === 'Digit6') {
        this.startHealing('stim');
      } else if (code === 'KeyG') {
        this.throwGrenade();
      } else if (code === 'KeyV') {
        this.performKatanaSlash();
      } else if (code === 'KeyE') {
        this.tryInteract();
      }
    });

    window.addEventListener('keyup', (e) => {
      this.keys.delete(e.code);
    });

    const dom = this.renderer.domElement;
    dom.addEventListener('mousemove', (e) => {
      const rect = dom.getBoundingClientRect();
      this.mouseNdc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      this.mouseNdc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
    });

    dom.addEventListener('mousedown', (e) => {
      if (!this.active || this.paused) return;
      this.sound.unlock();
      if (e.button === 0) {
        this.mouseDown = true;
        this.tryFirePlayerWeapon();
      } else if (e.button === 2) {
        this.performKatanaSlash();
      }
    });

    window.addEventListener('mouseup', (e) => {
      if (e.button === 0) this.mouseDown = false;
    });

    dom.addEventListener('contextmenu', (e) => e.preventDefault());

    dom.addEventListener(
      'wheel',
      (e) => {
        if (!this.active || this.paused) return;
        this.camHeight = Math.max(14.5, Math.min(28.5, this.camHeight + e.deltaY * 0.01));
      },
      { passive: true }
    );
  }

  private countItem(defId: string): number {
    return this.raidBackpack.reduce((acc, it) => acc + (it.defId === defId ? it.qty : 0), 0);
  }

  private consumeItem(defId: string): boolean {
    const idx = this.raidBackpack.findIndex((i) => i.defId === defId && i.qty > 0);
    if (idx === -1) return false;
    this.raidBackpack[idx].qty -= 1;
    if (this.raidBackpack[idx].qty <= 0) this.raidBackpack.splice(idx, 1);
    return true;
  }

  private startHealing(type: 'bandage' | 'ifak' | 'stim'): void {
    if (this.healingAction) return;
    const defId = type === 'bandage' ? 'med_bandage' : type === 'ifak' ? 'med_ifak' : 'med_stim';
    if (this.countItem(defId) <= 0) {
      this.callbacks.onKillFeed(`NO ${ITEMS[defId].shortName} IN BACKPACK`, 'crimson');
      return;
    }

    const medBonus = 1 - this.store.profile.hideout.medStation * 0.15;
    const baseDur = type === 'bandage' ? 1.35 : type === 'ifak' ? 2.15 : 0.7;
    const label =
      type === 'bandage'
        ? 'APPLYING HEMOSTATIC BANDAGE...'
        : type === 'ifak'
          ? 'ADMINISTERING IFAK TRAUMA KIT...'
          : 'INJECTING V-88 ADRENALINE...';

    this.healingAction = {
      type,
      label,
      elapsed: 0,
      duration: Math.max(0.45, baseDur * medBonus),
    };
    this.sound.playUiClick(520);
  }

  private startReload(): void {
    if (this.reloading) return;
    const wId = this.getActiveWeaponId();
    const stats = WEAPONS[wId];
    if (this.magAmmo[wId] >= stats.magSize || this.reserveAmmo <= 0) return;

    const armoryBonus = 1 - this.store.profile.hideout.armory * 0.1;
    this.reloading = true;
    this.reloadElapsed = 0;
    this.reloadTotal = (stats.reloadMs / 1000) * Math.max(0.65, armoryBonus);
    this.sound.playReload('start');
  }

  private tryFirePlayerWeapon(): void {
    if (this.reloading || this.healingAction) return;
    const wId = this.getActiveWeaponId();
    const stats = WEAPONS[wId];
    const now = performance.now();
    if (now - this.lastFireTime < stats.fireRateMs) return;

    if (this.magAmmo[wId] <= 0) {
      this.startReload();
      return;
    }

    this.lastFireTime = now;
    this.magAmmo[wId] -= 1;

    const armoryMult = 1 + this.store.profile.hideout.armory * 0.1;
    const fwdX = Math.sin(this.playerYaw);
    const fwdZ = Math.cos(this.playerYaw);
    const rightX = Math.cos(this.playerYaw);
    const rightZ = -Math.sin(this.playerYaw);

    const muzzleX = this.playerX + fwdX * 0.95 + rightX * 0.25;
    const muzzleZ = this.playerZ + fwdZ * 0.95 + rightZ * 0.25;

    for (let p = 0; p < stats.pellets; p++) {
      const spread = (Math.random() - 0.5) * stats.spreadRad;
      const ang = this.playerYaw + spread;
      this.spawnBullet({
        x: muzzleX,
        y: 1.18,
        z: muzzleZ,
        dirX: Math.sin(ang),
        dirZ: Math.cos(ang),
        speed: stats.bulletSpeed,
        damage: stats.damage * armoryMult,
        armorPen: stats.armorPen,
        fromPlayer: true,
        heavy: wId === 'spas12' || wId === 'mk18' || wId === 'deagle',
        color: stats.tracerColor,
        maxLife: stats.range / stats.bulletSpeed,
      });
    }

    // Muzzle flash light & brass shell casing ejection
    this.muzzleLight.position.set(muzzleX, 1.35, muzzleZ);
    this.muzzleLight.intensity = stats.suppressed ? 16 : 38;
    this.muzzleFlashTimer = 0.05;

    this.gore?.spawnShellCasing(muzzleX - fwdX * 0.4, 1.2, muzzleZ - fwdZ * 0.4, rightX, rightZ);
    this.sound.playGunshot(wId, 1.0);

    // Recoil kick & screen shake
    const kick = stats.recoilKick;
    this.recoilOffsetX -= fwdX * kick * 0.65;
    this.recoilOffsetZ -= fwdZ * kick * 0.65;
    if (this.store.profile.settings.screenShake) {
      this.camShake = Math.max(this.camShake, kick * 0.45);
    }

    // Alert nearby enemies to gunshot sound!
    const soundRadius = stats.suppressed ? 18 : 34;
    this.alertEnemiesNear(this.playerX, this.playerZ, soundRadius);

    if (this.magAmmo[wId] === 0) {
      this.startReload();
    }
  }

  private performKatanaSlash(): void {
    if (this.meleeCooldown > 0 || !this.gore) return;
    this.meleeCooldown = 0.62;
    this.healingAction = null;

    this.sound.playKatanaSlash();
    this.gore.spawnKatanaArc(this.playerX, this.playerZ, this.playerYaw);

    const fwdX = Math.sin(this.playerYaw);
    const fwdZ = Math.cos(this.playerYaw);
    const reach = 3.6;
    let hitAny = false;

    for (const e of this.enemies) {
      if (e.state === 'dead') continue;
      const dx = e.x - this.playerX;
      const dz = e.z - this.playerZ;
      const dist = Math.hypot(dx, dz);
      if (dist > reach + e.radius) continue;
      const dot = (dx * fwdX + dz * fwdZ) / Math.max(0.001, dist);
      if (dot > 0.25) {
        hitAny = true;
        this.damageEnemy(e, 95, 0.85, dx / Math.max(0.01, dist), dz / Math.max(0.01, dist), true);
      }
    }

    if (hitAny && this.store.profile.settings.screenShake) {
      this.camShake = Math.max(this.camShake, 0.42);
    }
  }

  private throwGrenade(): void {
    if (!this.consumeItem('ord_frag')) {
      this.callbacks.onKillFeed('NO FRAG GRENADES LEFT', 'crimson');
      return;
    }

    const dx = this.mouseWorld.x - this.playerX;
    const dz = this.mouseWorld.z - this.playerZ;
    const dist = Math.min(22, Math.max(4, Math.hypot(dx, dz)));
    const nx = dx / Math.max(0.01, Math.hypot(dx, dz));
    const nz = dz / Math.max(0.01, Math.hypot(dx, dz));

    const mesh = new THREE.Mesh(
      new THREE.SphereGeometry(0.16, 10, 10),
      new THREE.MeshStandardMaterial({ color: 0x2f3b28, roughness: 0.4, metalness: 0.6 })
    );
    mesh.position.set(this.playerX, 1.35, this.playerZ);
    this.scene.add(mesh);

    const light = new THREE.PointLight(0xff2233, 6, 5, 2);
    light.position.copy(mesh.position);
    this.scene.add(light);

    this.grenades.push({
      mesh,
      light,
      x: this.playerX,
      y: 1.35,
      z: this.playerZ,
      vx: nx * dist * 1.12,
      vy: 6.4,
      vz: nz * dist * 1.12,
      fuse: 1.35,
    });
    this.sound.playUiClick(420);
    this.callbacks.onKillFeed('FRAG OUT!', 'amber');
  }

  private spawnBullet(opts: {
    x: number;
    y: number;
    z: number;
    dirX: number;
    dirZ: number;
    speed: number;
    damage: number;
    armorPen: number;
    fromPlayer: boolean;
    heavy: boolean;
    color: number;
    maxLife: number;
  }): void {
    const geo = new THREE.BoxGeometry(0.055, 0.055, opts.heavy ? 1.15 : 0.78);
    const mat = new THREE.MeshBasicMaterial({ color: opts.color });
    const mesh = new THREE.Mesh(geo, mat);
    mesh.position.set(opts.x, opts.y, opts.z);
    mesh.rotation.y = Math.atan2(opts.dirX, opts.dirZ);
    this.scene.add(mesh);

    this.bullets.push({
      mesh,
      x: opts.x,
      y: opts.y,
      z: opts.z,
      vx: opts.dirX * opts.speed,
      vz: opts.dirZ * opts.speed,
      damage: opts.damage,
      armorPen: opts.armorPen,
      fromPlayer: opts.fromPlayer,
      heavy: opts.heavy,
      life: 0,
      maxLife: opts.maxLife,
    });
  }

  private alertEnemiesNear(x: number, z: number, radius: number): void {
    for (const e of this.enemies) {
      if (e.state === 'dead') continue;
      if (Math.hypot(e.x - x, e.z - z) <= radius) {
        if (e.state === 'patrol') e.state = 'alert';
        e.lastKnownPlayerX = x;
        e.lastKnownPlayerZ = z;
        e.alertTimer = 10;
      }
    }
  }

  private findNearestInteractable():
    | { type: 'loot'; container: LootContainerData; dist: number }
    | { type: 'lore'; terminal: LoreTerminal; dist: number }
    | null {
    if (!this.map) return null;
    let best:
      | { type: 'loot'; container: LootContainerData; dist: number }
      | { type: 'lore'; terminal: LoreTerminal; dist: number }
      | null = null;

    for (const c of this.map.lootContainers) {
      if (c.items.length === 0) continue;
      const d = Math.hypot(c.x - this.playerX, c.z - this.playerZ);
      if (d < 2.8 && (!best || d < best.dist)) {
        best = { type: 'loot', container: c, dist: d };
      }
    }

    for (const t of this.map.loreTerminals) {
      const d = Math.hypot(t.x - this.playerX, t.z - this.playerZ);
      if (d < 2.8 && (!best || d < best.dist)) {
        best = { type: 'lore', terminal: t, dist: d };
      }
    }

    return best;
  }

  private tryInteract(): void {
    const target = this.findNearestInteractable();
    if (!target) return;
    if (target.type === 'loot') {
      target.container.searched = true;
      this.sound.playUiClick(640);
      this.callbacks.onOpenLoot(target.container);
    } else {
      const unlocked = this.store.unlockLore(target.terminal.loreId);
      if (unlocked) {
        this.callbacks.onKillFeed(`DECRYPTED INTEL: ${target.terminal.label}`, 'cyan');
      }
      this.sound.playLootPickup();
      this.callbacks.onOpenLore(target.terminal.loreId);
    }
  }

  private damageEnemy(
    e: EnemyActor,
    rawDamage: number,
    armorPen: number,
    dirX: number,
    dirZ: number,
    heavy: boolean
  ): void {
    if (e.state === 'dead') return;

    let hpDamage = rawDamage;
    if (e.armor > 0) {
      const absorbed = rawDamage * (1 - armorPen) * 0.65;
      e.armor = Math.max(0, e.armor - absorbed);
      hpDamage = rawDamage * (0.35 + armorPen * 0.65);
    }

    const isCrit = Math.random() < 0.22;
    if (isCrit) hpDamage *= 1.35;

    e.hp -= hpDamage;
    e.hitFlashTimer = 0.1;
    e.state = 'combat';
    e.lastKnownPlayerX = this.playerX;
    e.lastKnownPlayerZ = this.playerZ;
    e.alertTimer = 14;

    const lethal = e.hp <= 0;
    this.gore?.spawnBloodImpact(e.x, 1.15, e.z, dirX, dirZ, lethal, heavy || isCrit);
    this.sound.playFleshImpact(lethal || heavy);

    // Check for nearby wall behind victim to paint directional crimson blood splatter!
    if (this.map) {
      const wallBehind = this.map.raycastWalls(e.x, e.z, e.x + dirX * 2.6, e.z + dirZ * 2.6);
      if (wallBehind) {
        this.gore?.spawnWallBloodSplatter(
          wallBehind.x,
          wallBehind.z,
          wallBehind.nx,
          wallBehind.nz,
          lethal ? 1.85 : 1.15
        );
      }
    }

    // Update world-space micro HP bar
    if (e.visuals.hpBarBg && e.visuals.hpBarFill) {
      e.visuals.hpBarBg.visible = !lethal;
      e.visuals.hpBarFill.visible = !lethal;
      const pct = Math.max(0.01, e.hp / e.maxHp);
      e.visuals.hpBarFill.scale.x = pct;
    }

    if (lethal) {
      e.state = 'dead';
      this.raidKills += 1;
      if (isCrit) this.raidHeadshots += 1;
      if (e.archetype === 'boss') this.bossKilled = true;

      // Subtle Crazy 88 impact hitstop on brutal lethal kills
      if (this.store.profile.settings.goreLevel === 'crazy88' && (heavy || isCrit)) {
        this.hitstopTimer = 0.032;
      }

      // Collapse body onto wet street and turn off enemy flashlight
      e.visuals.bodyGroup.rotation.x = Math.PI / 2;
      e.visuals.bodyGroup.position.y = 0.22;
      if (e.visuals.flashlight) e.visuals.flashlight.intensity = 0;
      if (e.visuals.flashlightCone) e.visuals.flashlightCone.visible = false;

      // Register lootable corpse container right where enemy fell!
      this.map?.addLootContainer({
        id: createUid(),
        name: `${e.name} RIG`,
        kind: 'corpse',
        x: e.x,
        z: e.z,
        searched: false,
        items: generateEnemyLoot(e.archetype),
      });

      this.callbacks.onKillFeed(
        `ELIMINATED ${e.name}${isCrit ? ' [CRIT]' : ''}`,
        e.archetype === 'boss' ? 'amber' : 'crimson'
      );
    }
  }

  private damagePlayer(rawDamage: number, armorPen: number, cause: string, dirX: number, dirZ: number): void {
    if (!this.active) return;

    let hpLoss = rawDamage;
    if (this.armor > 0) {
      const effectiveRed = Math.max(0.12, this.armorReduction * (1 - armorPen * 0.5));
      const absorbed = rawDamage * effectiveRed;
      this.armor = Math.max(0, this.armor - absorbed * 0.85);
      hpLoss = rawDamage - absorbed;
    }

    // Adrenaline stim suppresses 25% incoming trauma
    if (this.stimTimer > 0) hpLoss *= 0.75;

    this.hp = Math.max(0, this.hp - hpLoss);
    this.gore?.spawnBloodImpact(this.playerX, 1.1, this.playerZ, dirX, dirZ, this.hp <= 0, false);
    this.sound.playFleshImpact(this.hp <= 0);
    this.callbacks.onDamageFlash(Math.min(1, hpLoss / 26));

    if (this.store.profile.settings.screenShake) {
      this.camShake = Math.max(this.camShake, 0.36);
    }

    // Chance to inflict bleeding trauma
    if (this.hp > 0) {
      const bleedRoll = Math.random();
      if (bleedRoll < 0.28) {
        if (this.bleeding === 'none') {
          this.bleeding = 'light';
          this.callbacks.onKillFeed('BLEEDING — PRESS [4] BANDAGE', 'crimson');
        } else if (this.bleeding === 'light' && bleedRoll < 0.14) {
          this.bleeding = 'heavy';
          this.callbacks.onKillFeed('ARTERIAL BLEED! USE BANDAGE OR IFAK!', 'crimson');
        }
      }
    } else {
      this.finishRaid(false, cause);
    }
  }

  private finishRaid(extracted: boolean, causeOfDeath?: string): void {
    if (!this.active) return;
    this.active = false;
    cancelAnimationFrame(this.rafId);
    this.sound.stopAmbience();

    const lootValue = this.computeBackpackValue();
    const xpEarned =
      (extracted ? 320 : 80) +
      this.raidKills * 85 +
      this.raidHeadshots * 25 +
      (this.bossKilled ? 450 : 0) +
      Math.round(lootValue * 0.06);

    const summary: RaidSummary = {
      extracted,
      durationSec: Math.round(this.raidElapsedSec),
      kills: this.raidKills,
      headshots: this.raidHeadshots,
      bossKilled: this.bossKilled,
      lootValue: extracted ? lootValue : 0,
      xpEarned,
      itemsSecured: extracted ? [...this.raidBackpack] : [],
      itemsLostCount: extracted ? 0 : this.raidBackpack.length,
      causeOfDeath,
    };

    this.callbacks.onRaidComplete(summary, [...this.raidBackpack]);
  }

  private computeBackpackValue(): number {
    return this.raidBackpack.reduce((acc, it) => {
      const d = ITEMS[it.defId];
      return acc + (d ? d.value * it.qty : 0);
    }, 0);
  }

  private loop = (nowMs: number): void => {
    if (!this.active) return;
    this.rafId = requestAnimationFrame(this.loop);

    const rawDt = Math.min(0.05, (nowMs - this.lastFrameMs) / 1000);
    this.lastFrameMs = nowMs;

    if (this.paused) {
      this.composer.render();
      return;
    }

    if (this.hitstopTimer > 0) {
      this.hitstopTimer -= rawDt;
      this.composer.render();
      return;
    }

    const dt = rawDt;
    this.raidElapsedSec += dt;
    if (this.raidElapsedSec >= this.raidLimitSec) {
      this.finishRaid(false, 'MIA — SECTOR FIREBOMBING TIMER EXPIRED');
      return;
    }

    this.updatePlayer(dt);
    this.updateBullets(dt);
    this.updateGrenades(dt);
    this.updateEnemies(dt);
    this.updateRain(dt);
    this.map?.update(dt, this.raidElapsedSec, this.playerX, this.playerZ);
    this.gore?.update(dt);
    this.updateCamera(dt);

    // Decay gunfire radar blips
    for (let i = this.gunfireBlips.length - 1; i >= 0; i--) {
      this.gunfireBlips[i].age += dt;
      if (this.gunfireBlips[i].age > 3.2) this.gunfireBlips.splice(i, 1);
    }

    if (this.muzzleFlashTimer > 0) {
      this.muzzleFlashTimer -= dt;
      if (this.muzzleFlashTimer <= 0) this.muzzleLight.intensity = 0;
    }

    this.composer.render();
    this.renderMinimap();

    if (nowMs - this.lastHudPush > 65) {
      this.lastHudPush = nowMs;
      this.pushHudState();
    }
  };

  private updatePlayer(dt: number): void {
    if (!this.map || !this.playerVisuals) return;

    // Aim raycast onto ground plane
    this.raycaster.setFromCamera(this.mouseNdc, this.camera);
    this.raycaster.ray.intersectPlane(this.groundPlane, this.mouseWorld);
    this.playerYaw = Math.atan2(this.mouseWorld.x - this.playerX, this.mouseWorld.z - this.playerZ);

    // Movement input
    let mx = 0;
    let mz = 0;
    if (this.keys.has('KeyW') || this.keys.has('ArrowUp')) mz -= 1;
    if (this.keys.has('KeyS') || this.keys.has('ArrowDown')) mz += 1;
    if (this.keys.has('KeyA') || this.keys.has('ArrowLeft')) mx -= 1;
    if (this.keys.has('KeyD') || this.keys.has('ArrowRight')) mx += 1;

    const moving = mx !== 0 || mz !== 0;
    const wantsSprint = (this.keys.has('ShiftLeft') || this.keys.has('ShiftRight')) && moving && !this.healingAction;
    const sprinting = wantsSprint && this.stamina > 5;

    if (sprinting) {
      this.stamina = Math.max(0, this.stamina - (this.stimTimer > 0 ? 11 : 22) * dt);
    } else {
      this.stamina = Math.min(100, this.stamina + (this.stimTimer > 0 ? 34 : 16) * dt);
    }

    let speed = sprinting ? 9.6 : 6.1;
    if (this.stimTimer > 0) {
      speed *= 1.28;
      this.stimTimer = Math.max(0, this.stimTimer - dt);
    }
    if (this.healingAction) speed *= 0.48;

    if (moving) {
      const inv = 1 / Math.hypot(mx, mz);
      const nx = this.playerX + mx * inv * speed * dt;
      const nz = this.playerZ + mz * inv * speed * dt;
      const resolved = this.map.resolveCircleCollisions(nx, nz, this.playerRadius);
      this.playerX = resolved.x;
      this.playerZ = resolved.z;

      this.walkPhase += dt * (sprinting ? 14 : 9.5);
      this.playerVisuals.leftLeg.rotation.x = Math.sin(this.walkPhase) * 0.55;
      this.playerVisuals.rightLeg.rotation.x = -Math.sin(this.walkPhase) * 0.55;

      this.footstepAccum += dt * (sprinting ? 3.2 : 2.1);
      if (this.footstepAccum >= 1) {
        this.footstepAccum = 0;
        this.sound.playFootstep(this.map.isIndoors(this.playerX, this.playerZ), sprinting);
      }
    } else {
      this.playerVisuals.leftLeg.rotation.x *= 0.8;
      this.playerVisuals.rightLeg.rotation.x *= 0.8;
    }

    this.playerVisuals.root.position.set(this.playerX, 0.12, this.playerZ);
    this.playerVisuals.root.rotation.y = this.playerYaw;

    // Update weapon flashlight & laser sight occlusion against walls!
    if (this.playerVisuals.flashlight) {
      this.playerVisuals.flashlight.intensity = this.flashlightOn ? 95 : 0;
    }
    if (this.playerVisuals.flashlightCone) {
      this.playerVisuals.flashlightCone.visible = this.flashlightOn;
    }
    if (this.playerVisuals.laserLine) {
      const fwdX = Math.sin(this.playerYaw);
      const fwdZ = Math.cos(this.playerYaw);
      const hit = this.map.raycastWalls(this.playerX, this.playerZ, this.playerX + fwdX * 26, this.playerZ + fwdZ * 26);
      const laserDist = hit ? Math.max(0.8, hit.dist - 0.8) : 24;
      const posAttr = this.playerVisuals.laserLine.geometry.getAttribute('position') as THREE.BufferAttribute;
      posAttr.setZ(1, laserDist);
      posAttr.needsUpdate = true;
    }

    // Automatic firing when holding LMB
    if (this.mouseDown && WEAPONS[this.getActiveWeaponId()].automatic) {
      this.tryFirePlayerWeapon();
    }

    // Reload timer
    if (this.reloading) {
      this.reloadElapsed += dt;
      if (this.reloadElapsed >= this.reloadTotal) {
        this.reloading = false;
        const wId = this.getActiveWeaponId();
        const need = WEAPONS[wId].magSize - this.magAmmo[wId];
        const take = Math.min(need, this.reserveAmmo);
        this.magAmmo[wId] += take;
        this.reserveAmmo -= take;
        this.sound.playReload('done');
      }
    }

    // Healing channel timer
    if (this.healingAction) {
      this.healingAction.elapsed += dt;
      if (this.healingAction.elapsed >= this.healingAction.duration) {
        const type = this.healingAction.type;
        this.healingAction = null;
        const defId = type === 'bandage' ? 'med_bandage' : type === 'ifak' ? 'med_ifak' : 'med_stim';
        if (this.consumeItem(defId)) {
          const def = ITEMS[defId];
          if (def.healAmount) this.hp = Math.min(this.maxHp, this.hp + def.healAmount);
          if (def.stopsBleed) this.bleeding = 'none';
          if (def.stimDurationSec) {
            this.stimTimer = def.stimDurationSec;
            this.stamina = 100;
          }
          this.sound.playHealComplete();
          this.callbacks.onKillFeed(`${def.shortName} APPLIED`, 'emerald');
        }
      }
    }

    // Bleeding trauma drain + blood footprints on rain-slicked street
    if (this.bleeding !== 'none') {
      const dps = this.bleeding === 'heavy' ? 4.4 : 1.9;
      this.hp = Math.max(0, this.hp - dps * dt);
      this.bleedTickAccum += dt;
      if (this.bleedTickAccum > 0.75) {
        this.bleedTickAccum = 0;
        this.gore?.spawnBleedDrop(this.playerX, this.playerZ);
      }
      if (this.hp <= 0) {
        this.finishRaid(false, 'EXSANGUINATION (UNTREATED BLEED)');
        return;
      }
    }

    if (this.meleeCooldown > 0) this.meleeCooldown = Math.max(0, this.meleeCooldown - dt);

    // Check active extraction flare zones
    let insideExtract: string | null = null;
    for (const ext of this.map.extracts) {
      if (Math.hypot(this.playerX - ext.x, this.playerZ - ext.z) <= ext.radius) {
        insideExtract = ext.name;
        break;
      }
    }

    if (insideExtract) {
      if (this.extractTimer === 0) {
        this.callbacks.onKillFeed(`EXTRACTING AT ${insideExtract} — HOLD POSITION!`, 'emerald');
        this.alertEnemiesNear(this.playerX, this.playerZ, 28);
      }
      this.extractTimer += dt;
      this.extractPingAccum += dt;
      if (this.extractPingAccum >= 1.0) {
        this.extractPingAccum = 0;
        this.sound.playExtractPing();
      }
      if (this.extractTimer >= this.extractDuration) {
        this.finishRaid(true);
        return;
      }
    } else {
      this.extractTimer = Math.max(0, this.extractTimer - dt * 2.5);
      this.extractPingAccum = 0;
    }
  }

  private updateBullets(dt: number): void {
    if (!this.map) return;

    for (let i = this.bullets.length - 1; i >= 0; i--) {
      const b = this.bullets[i];
      b.life += dt;
      const nextX = b.x + b.vx * dt;
      const nextZ = b.z + b.vz * dt;

      // Wall hit test
      const wallHit = this.map.raycastWalls(b.x, b.z, nextX, nextZ);
      let hitSomething = false;

      // Actor hit test
      if (b.fromPlayer) {
        let hitEnemy: EnemyActor | null = null;
        let bestDist = wallHit ? wallHit.dist : Infinity;
        for (const e of this.enemies) {
          if (e.state === 'dead') continue;
          const distToSeg = this.pointToSegmentDist(e.x, e.z, b.x, b.z, nextX, nextZ);
          if (distToSeg <= e.radius + 0.16) {
            const d = Math.hypot(e.x - b.x, e.z - b.z);
            if (d < bestDist) {
              bestDist = d;
              hitEnemy = e;
            }
          }
        }
        if (hitEnemy) {
          const spd = Math.hypot(b.vx, b.vz);
          this.damageEnemy(hitEnemy, b.damage, b.armorPen, b.vx / spd, b.vz / spd, b.heavy);
          hitSomething = true;
        }
      } else {
        const distToPlayer = this.pointToSegmentDist(this.playerX, this.playerZ, b.x, b.z, nextX, nextZ);
        if (distToPlayer <= this.playerRadius + 0.14) {
          const d = Math.hypot(this.playerX - b.x, this.playerZ - b.z);
          if (!wallHit || d < wallHit.dist) {
            const spd = Math.hypot(b.vx, b.vz);
            this.damagePlayer(b.damage, b.armorPen, 'KILLED IN ACTION (HOSTILE GUNFIRE)', b.vx / spd, b.vz / spd);
            hitSomething = true;
          }
        }
      }

      if (!hitSomething && wallHit) {
        this.gore?.spawnWallSparks(wallHit.x, b.y, wallHit.z, wallHit.nx, wallHit.nz, b.heavy ? 10 : 6);
        hitSomething = true;
      }

      if (hitSomething || b.life >= b.maxLife) {
        this.scene.remove(b.mesh);
        b.mesh.geometry.dispose();
        (b.mesh.material as THREE.Material).dispose();
        this.bullets.splice(i, 1);
      } else {
        b.x = nextX;
        b.z = nextZ;
        b.mesh.position.set(b.x, b.y, b.z);
      }
    }
  }

  private updateGrenades(dt: number): void {
    if (!this.map) return;

    for (let i = this.grenades.length - 1; i >= 0; i--) {
      const g = this.grenades[i];
      g.fuse -= dt;
      g.vy -= 18 * dt;

      const nx = g.x + g.vx * dt;
      const nz = g.z + g.vz * dt;
      const hit = this.map.raycastWalls(g.x, g.z, nx, nz);
      if (hit) {
        if (Math.abs(hit.nx) > 0.5) g.vx = -g.vx * 0.5;
        if (Math.abs(hit.nz) > 0.5) g.vz = -g.vz * 0.5;
      } else {
        g.x = nx;
        g.z = nz;
      }

      g.y += g.vy * dt;
      if (g.y < 0.2) {
        g.y = 0.2;
        g.vy = Math.abs(g.vy) * 0.35;
        g.vx *= 0.65;
        g.vz *= 0.65;
      }

      g.mesh.position.set(g.x, g.y, g.z);
      g.light.position.set(g.x, g.y + 0.3, g.z);
      g.light.intensity = Math.sin(g.fuse * 26) > 0 ? 12 : 1;

      if (g.fuse <= 0) {
        this.detonateGrenade(g.x, g.z);
        this.scene.remove(g.mesh);
        this.scene.remove(g.light);
        g.mesh.geometry.dispose();
        this.grenades.splice(i, 1);
      }
    }
  }

  private detonateGrenade(gx: number, gz: number): void {
    this.sound.playExplosion();
    this.gore?.spawnExplosion(gx, gz);
    this.alertEnemiesNear(gx, gz, 46);
    if (this.store.profile.settings.screenShake) {
      this.camShake = Math.max(this.camShake, 1.35);
    }

    const blastRadius = 8.2;
    for (const e of this.enemies) {
      if (e.state === 'dead') continue;
      const dx = e.x - gx;
      const dz = e.z - gz;
      const d = Math.hypot(dx, dz);
      if (d < blastRadius) {
        const falloff = 1 - d / blastRadius;
        const dmg = 175 * (0.35 + falloff * 0.85);
        this.damageEnemy(e, dmg, 0.75, dx / Math.max(0.1, d), dz / Math.max(0.1, d), true);
      }
    }

    // Player self-damage if too close
    const pdx = this.playerX - gx;
    const pdz = this.playerZ - gz;
    const pd = Math.hypot(pdx, pdz);
    if (pd < blastRadius * 0.75) {
      const falloff = 1 - pd / (blastRadius * 0.75);
      this.damagePlayer(75 * falloff, 0.6, 'KILLED BY FRAG SHRAPNEL', pdx / Math.max(0.1, pd), pdz / Math.max(0.1, pd));
    }
  }

  private updateEnemies(dt: number): void {
    if (!this.map) return;

    for (const e of this.enemies) {
      if (e.state === 'dead') continue;

      const dx = this.playerX - e.x;
      const dz = this.playerZ - e.z;
      const dist = Math.hypot(dx, dz);
      const hasLOS =
        dist < e.aggroRange && !this.map.raycastWalls(e.x, e.z, this.playerX, this.playerZ);

      // Flashlight increases player visibility slightly in dark alleys
      const effectiveDetect = this.flashlightOn ? e.aggroRange : e.aggroRange * 0.82;

      if (hasLOS && dist < effectiveDetect) {
        e.state = 'combat';
        e.lastKnownPlayerX = this.playerX;
        e.lastKnownPlayerZ = this.playerZ;
        e.alertTimer = 11;
      } else if (e.state === 'combat') {
        e.alertTimer -= dt;
        if (e.alertTimer <= 0) e.state = 'patrol';
      } else if (e.state === 'alert') {
        e.alertTimer -= dt;
        if (e.alertTimer <= 0) e.state = 'patrol';
      }

      let moveX = 0;
      let moveZ = 0;

      if (e.state === 'combat') {
        const targetYaw = Math.atan2(dx, dz);
        e.yaw = this.lerpAngle(e.yaw, targetYaw, dt * 8.5);

        e.strafeTimer -= dt;
        if (e.strafeTimer <= 0) {
          e.strafeDir = -e.strafeDir;
          e.strafeTimer = 1.2 + Math.random() * 1.8;
        }

        const preferredDist = e.archetype === 'syndicate' ? 5.2 : e.archetype === 'boss' ? 10 : 12.5;
        const dirX = dx / Math.max(0.01, dist);
        const dirZ = dz / Math.max(0.01, dist);
        const perpX = -dirZ * e.strafeDir;
        const perpZ = dirX * e.strafeDir;

        if (!hasLOS) {
          // Move toward last known player coordinates
          const lx = e.lastKnownPlayerX - e.x;
          const lz = e.lastKnownPlayerZ - e.z;
          const ld = Math.hypot(lx, lz);
          if (ld > 1.5) {
            moveX = (lx / ld) * e.moveSpeed;
            moveZ = (lz / ld) * e.moveSpeed;
          }
        } else {
          if (dist > preferredDist + 2) {
            moveX = (dirX * 0.72 + perpX * 0.45) * e.moveSpeed;
            moveZ = (dirZ * 0.72 + perpZ * 0.45) * e.moveSpeed;
          } else if (dist < preferredDist - 2.5 && e.archetype !== 'syndicate') {
            moveX = (-dirX * 0.65 + perpX * 0.55) * e.moveSpeed;
            moveZ = (-dirZ * 0.65 + perpZ * 0.55) * e.moveSpeed;
          } else {
            moveX = perpX * e.moveSpeed * 0.68;
            moveZ = perpZ * e.moveSpeed * 0.68;
          }

          // Fire weapon bursts
          e.fireCooldown -= dt;
          if (e.fireCooldown <= 0) {
            this.fireEnemyWeapon(e, dist);
          }
        }
      } else if (e.state === 'alert') {
        const lx = e.lastKnownPlayerX - e.x;
        const lz = e.lastKnownPlayerZ - e.z;
        const ld = Math.hypot(lx, lz);
        if (ld > 2.2) {
          e.yaw = this.lerpAngle(e.yaw, Math.atan2(lx, lz), dt * 5);
          moveX = (lx / ld) * e.moveSpeed * 0.78;
          moveZ = (lz / ld) * e.moveSpeed * 0.78;
        }
      } else {
        // Patrol near home zone
        const px = e.patrolTargetX - e.x;
        const pz = e.patrolTargetZ - e.z;
        const pd = Math.hypot(px, pz);
        if (pd < 1.4) {
          const ang = Math.random() * Math.PI * 2;
          const r = Math.random() * e.patrolRadius;
          e.patrolTargetX = e.homeX + Math.cos(ang) * r;
          e.patrolTargetZ = e.homeZ + Math.sin(ang) * r;
        } else {
          e.yaw = this.lerpAngle(e.yaw, Math.atan2(px, pz), dt * 4);
          moveX = (px / pd) * e.moveSpeed * 0.45;
          moveZ = (pz / pd) * e.moveSpeed * 0.45;
        }
      }

      if (Math.abs(moveX) > 0.05 || Math.abs(moveZ) > 0.05) {
        const res = this.map.resolveCircleCollisions(e.x + moveX * dt, e.z + moveZ * dt, e.radius);
        e.x = res.x;
        e.z = res.z;
        e.walkPhase += dt * 9;
        e.visuals.leftLeg.rotation.x = Math.sin(e.walkPhase) * 0.48;
        e.visuals.rightLeg.rotation.x = -Math.sin(e.walkPhase) * 0.48;
      }

      e.visuals.root.position.set(e.x, 0.12, e.z);
      e.visuals.root.rotation.y = e.yaw;
    }
  }

  private fireEnemyWeapon(e: EnemyActor, distToPlayer: number): void {
    const stats = WEAPONS[e.weaponId];
    const baseCooldown =
      e.archetype === 'boss'
        ? 0.42
        : e.archetype === 'blackops'
          ? 0.62
          : e.archetype === 'syndicate'
            ? 0.75
            : 0.95;
    e.fireCooldown = baseCooldown + Math.random() * 0.45;

    const pellets = stats.pellets > 1 ? 4 : 1;
    const inaccuracy = e.archetype === 'boss' ? 0.08 : e.archetype === 'blackops' ? 0.11 : 0.17;
    const dmgScale = e.archetype === 'boss' ? 0.42 : e.archetype === 'blackops' ? 0.38 : 0.32;

    const fwdX = Math.sin(e.yaw);
    const fwdZ = Math.cos(e.yaw);

    for (let i = 0; i < pellets; i++) {
      const ang = e.yaw + (Math.random() - 0.5) * inaccuracy;
      this.spawnBullet({
        x: e.x + fwdX * 0.85,
        y: 1.15,
        z: e.z + fwdZ * 0.85,
        dirX: Math.sin(ang),
        dirZ: Math.cos(ang),
        speed: stats.bulletSpeed * 0.68,
        damage: stats.damage * dmgScale,
        armorPen: stats.armorPen * 0.7,
        fromPlayer: false,
        heavy: false,
        color: 0xff4d4d,
        maxLife: 1.0,
      });
    }

    const atten = Math.max(0.12, 1 - distToPlayer / 45);
    this.sound.playGunshot(e.weaponId, atten * 0.65);
    this.gunfireBlips.push({ x: e.x, z: e.z, age: 0 });
  }

  private updateRain(dt: number): void {
    if (!this.rainPoints || !this.rainPoints.visible) return;
    const pos = this.rainPoints.geometry.getAttribute('position') as THREE.BufferAttribute;
    this.rainPoints.position.set(this.playerX, 0, this.playerZ);
    for (let i = 0; i < pos.count; i++) {
      let py = pos.getY(i) - 34 * dt;
      let px = pos.getX(i) + 3.2 * dt;
      if (py < 0) {
        py = 22 + Math.random() * 4;
        px = (Math.random() - 0.5) * 46;
      }
      pos.setX(i, px);
      pos.setY(i, py);
    }
    pos.needsUpdate = true;
  }

  private updateCamera(dt: number): void {
    // Smooth cursor lookahead so you can scan down dark rain-slicked avenues
    const aimDx = Math.max(-4.2, Math.min(4.2, (this.mouseWorld.x - this.playerX) * 0.22));
    const aimDz = Math.max(-4.2, Math.min(4.2, (this.mouseWorld.z - this.playerZ) * 0.22));

    this.recoilOffsetX *= Math.pow(0.001, dt);
    this.recoilOffsetZ *= Math.pow(0.001, dt);

    let shakeX = 0;
    let shakeZ = 0;
    if (this.camShake > 0.005) {
      shakeX = (Math.random() - 0.5) * this.camShake;
      shakeZ = (Math.random() - 0.5) * this.camShake;
      this.camShake = Math.max(0, this.camShake - dt * 3.8);
    }

    const targetX = this.playerX + aimDx + this.recoilOffsetX + shakeX;
    const targetZ = this.playerZ + aimDz + this.recoilOffsetZ + shakeZ;

    const smooth = 1 - Math.pow(0.0006, dt);
    this.camera.position.x += (targetX - this.camera.position.x) * smooth;
    this.camera.position.y += (this.camHeight - this.camera.position.y) * smooth;
    this.camera.position.z += (targetZ + this.camHeight * 0.58 - this.camera.position.z) * smooth;
    this.camera.lookAt(
      this.camera.position.x - shakeX * 0.3,
      0.5,
      this.camera.position.z - this.camHeight * 0.58
    );
  }

  private renderMinimap(): void {
    if (!this.map) return;
    const ctx = this.minimapCtx;
    const w = this.minimapCanvas.width;
    const h = this.minimapCanvas.height;
    const cx = w / 2;
    const cy = h / 2;

    const intelBonus = this.store.profile.hideout.intelCenter * 14;
    const radarRange = 54 + intelBonus;
    const scale = (w * 0.46) / radarRange;

    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(7, 11, 18, 0.92)';
    ctx.fillRect(0, 0, w, h);

    // Subtle radar grid rings
    ctx.strokeStyle = 'rgba(56, 189, 248, 0.12)';
    ctx.lineWidth = 1;
    for (const r of [w * 0.16, w * 0.32, w * 0.46]) {
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.stroke();
    }

    const toMini = (wx: number, wz: number) => ({
      x: cx + (wx - this.playerX) * scale,
      y: cy + (wz - this.playerZ) * scale,
    });

    // Main boulevard strip
    const roadTop = toMini(-13, -65);
    ctx.fillStyle = 'rgba(255, 255, 255, 0.05)';
    ctx.fillRect(roadTop.x, roadTop.y, 26 * scale, 130 * scale);

    // Building footprints
    ctx.fillStyle = 'rgba(148, 163, 184, 0.18)';
    ctx.strokeStyle = 'rgba(148, 163, 184, 0.45)';
    for (const b of this.map.buildings) {
      const p = toMini(b.minX, b.minZ);
      ctx.fillRect(p.x, p.y, (b.maxX - b.minX) * scale, (b.maxZ - b.minZ) * scale);
      ctx.strokeRect(p.x, p.y, (b.maxX - b.minX) * scale, (b.maxZ - b.minZ) * scale);
    }

    // Loot containers (intel center highlights safes/cases farther away)
    for (const c of this.map.lootContainers) {
      if (c.items.length === 0) continue;
      const d = Math.hypot(c.x - this.playerX, c.z - this.playerZ);
      if (d > (c.kind === 'safe' ? radarRange : 28 + intelBonus)) continue;
      const p = toMini(c.x, c.z);
      ctx.fillStyle = c.kind === 'safe' ? '#f59e0b' : c.kind === 'corpse' ? '#f43f5e' : '#38bdf8';
      ctx.fillRect(p.x - 2, p.y - 2, 4, 4);
    }

    // Active Extraction zones (clamped to radar edge if far so you always know extraction direction!)
    for (const ext of this.map.extracts) {
      const dx = (ext.x - this.playerX) * scale;
      const dz = (ext.z - this.playerZ) * scale;
      const distPx = Math.hypot(dx, dz);
      const maxR = w * 0.44;
      const clampedX = distPx > maxR ? cx + (dx / distPx) * maxR : cx + dx;
      const clampedY = distPx > maxR ? cy + (dz / distPx) * maxR : cy + dz;

      ctx.fillStyle = '#10b981';
      ctx.beginPath();
      ctx.arc(clampedX, clampedY, 4.5, 0, Math.PI * 2);
      ctx.fill();
    }

    // Enemy gunfire radar blips
    for (const blip of this.gunfireBlips) {
      const p = toMini(blip.x, blip.z);
      const alpha = Math.max(0, 1 - blip.age / 3.2);
      ctx.fillStyle = `rgba(239, 68, 68, ${alpha})`;
      ctx.beginPath();
      ctx.arc(p.x, p.y, 3.5 + blip.age * 2, 0, Math.PI * 2);
      ctx.fill();
    }

    // Player flashlight cone & heading arrow
    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(-this.playerYaw + Math.PI / 2);
    if (this.flashlightOn) {
      ctx.fillStyle = 'rgba(224, 242, 254, 0.18)';
      ctx.beginPath();
      ctx.moveTo(0, 0);
      ctx.arc(0, 0, 26, -0.34, 0.34);
      ctx.closePath();
      ctx.fill();
    }
    ctx.fillStyle = '#f59e0b';
    ctx.beginPath();
    ctx.moveTo(6, 0);
    ctx.lineTo(-4, -4);
    ctx.lineTo(-4, 4);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }

  private pushHudState(): void {
    if (!this.map) return;
    const wId = this.getActiveWeaponId();
    const stats = WEAPONS[wId];

    let nearestDist = Infinity;
    let activeExtractName: string | null = null;
    for (const ext of this.map.extracts) {
      const d = Math.hypot(ext.x - this.playerX, ext.z - this.playerZ);
      if (d < nearestDist) nearestDist = d;
      if (d <= ext.radius) activeExtractName = ext.name;
    }

    const interactable = this.findNearestInteractable();
    const interactPrompt = interactable
      ? interactable.type === 'loot'
        ? `[E] SEARCH ${interactable.container.name}`
        : `[E] DECRYPT ${interactable.terminal.label}`
      : null;

    this.callbacks.onHudUpdate({
      hp: Math.ceil(this.hp),
      maxHp: this.maxHp,
      armor: Math.ceil(this.armor),
      maxArmor: this.maxArmor,
      stamina: Math.round(this.stamina),
      bleeding: this.bleeding,
      stimTimer: this.stimTimer,
      weaponName: stats.name,
      weaponCaliber: stats.caliber,
      magAmmo: this.magAmmo[wId],
      magSize: stats.magSize,
      reserveAmmo: this.reserveAmmo,
      reloading: this.reloading,
      reloadProgress: this.reloading ? Math.min(1, this.reloadElapsed / this.reloadTotal) : 0,
      flashlightOn: this.flashlightOn,
      raidTimeRemainingSec: Math.max(0, Math.ceil(this.raidLimitSec - this.raidElapsedSec)),
      zoneName: this.map.getZoneName(this.playerX, this.playerZ),
      kills: this.raidKills,
      lootValue: this.computeBackpackValue(),
      backpackUsed: this.raidBackpack.length,
      backpackMax: this.maxBackpackSlots,
      bandages: this.countItem('med_bandage'),
      medkits: this.countItem('med_ifak'),
      stims: this.countItem('med_stim'),
      grenades: this.countItem('ord_frag'),
      extractProgress: Math.min(1, this.extractTimer / this.extractDuration),
      extractName: activeExtractName,
      nearestExtractDist: Math.round(nearestDist),
      interactPrompt,
      healingAction: this.healingAction
        ? {
            label: this.healingAction.label,
            progress: Math.min(1, this.healingAction.elapsed / this.healingAction.duration),
          }
        : null,
      meleeCooldown: this.meleeCooldown,
    });
  }

  private pointToSegmentDist(px: number, pz: number, ax: number, az: number, bx: number, bz: number): number {
    const abx = bx - ax;
    const abz = bz - az;
    const lenSq = abx * abx + abz * abz;
    if (lenSq < 1e-6) return Math.hypot(px - ax, pz - az);
    const t = Math.max(0, Math.min(1, ((px - ax) * abx + (pz - az) * abz) / lenSq));
    return Math.hypot(px - (ax + abx * t), pz - (az + abz * t));
  }

  private lerpAngle(a: number, b: number, t: number): number {
    let diff = b - a;
    while (diff < -Math.PI) diff += Math.PI * 2;
    while (diff > Math.PI) diff -= Math.PI * 2;
    return a + diff * Math.min(1, t);
  }
}
