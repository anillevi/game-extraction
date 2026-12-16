import * as THREE from 'three';
import { createUid } from '../data/items';
import type { PBRMaterialSet } from '../graphics/TextureManager';
import type { InventoryItem, LootContainerData } from '../types/game';

export interface BoxCollider {
  minX: number;
  maxX: number;
  minZ: number;
  maxZ: number;
  height: number;
  blocksBullets: boolean;
  material: 'concrete' | 'metal' | 'wood';
}

export interface BuildingZone {
  id: string;
  name: string;
  minX: number;
  maxX: number;
  minZ: number;
  maxZ: number;
  roofMesh: THREE.Mesh;
  currentOpacity: number;
}

export interface ExtractZone {
  id: string;
  name: string;
  x: number;
  z: number;
  radius: number;
  ringMesh: THREE.Mesh;
  beaconLight: THREE.PointLight;
  smokeParticles: THREE.Points;
}

export interface LoreTerminal {
  id: string;
  loreId: string;
  label: string;
  x: number;
  z: number;
  mesh: THREE.Group;
  light: THREE.PointLight;
}

export interface EnemySpawnPoint {
  x: number;
  z: number;
  archetype: 'scav' | 'syndicate' | 'blackops' | 'boss';
  patrolRadius: number;
  zoneName: string;
}

export interface RaycastHit {
  x: number;
  z: number;
  nx: number;
  nz: number;
  dist: number;
  material: 'concrete' | 'metal' | 'wood';
}

export class CityMap {
  public readonly bounds = 64;
  public readonly group = new THREE.Group();
  public colliders: BoxCollider[] = [];
  public buildings: BuildingZone[] = [];
  public extracts: ExtractZone[] = [];
  public lootContainers: LootContainerData[] = [];
  public lootMeshes = new Map<string, THREE.Group>();
  public loreTerminals: LoreTerminal[] = [];
  public enemySpawns: EnemySpawnPoint[] = [];
  public flashingLights: Array<{ light: THREE.PointLight; mesh: THREE.Mesh; phase: number; speed: number; baseIntensity: number }> = [];
  public puddleMeshes: THREE.Mesh[] = [];

  private materials: PBRMaterialSet;

  constructor(materials: PBRMaterialSet) {
    this.materials = materials;
    this.buildEnvironment();
  }

  private addBoxCollider(
    cx: number,
    cz: number,
    w: number,
    d: number,
    height: number,
    blocksBullets = true,
    material: 'concrete' | 'metal' | 'wood' = 'concrete'
  ): void {
    this.colliders.push({
      minX: cx - w / 2,
      maxX: cx + w / 2,
      minZ: cz - d / 2,
      maxZ: cz + d / 2,
      height,
      blocksBullets,
      material,
    });
  }

  private buildEnvironment(): void {
    // 1. Main rain-slicked asphalt ground
    const groundGeo = new THREE.PlaneGeometry(148, 148);
    const ground = new THREE.Mesh(groundGeo, this.materials.asphalt);
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    this.group.add(ground);

    // Double yellow road stripes along Deadlock Avenue (x=0)
    const stripeMat = new THREE.MeshBasicMaterial({
      map: this.materials.roadStripeTexture,
      transparent: true,
      opacity: 0.72,
      depthWrite: false,
    });
    this.materials.roadStripeTexture.repeat.set(1, 16);
    const roadStripes = new THREE.Mesh(new THREE.PlaneGeometry(3.2, 132), stripeMat);
    roadStripes.rotation.x = -Math.PI / 2;
    roadStripes.position.set(0, 0.015, 0);
    this.group.add(roadStripes);

    // Crosswalk bars
    const cwMat = new THREE.MeshBasicMaterial({ color: 0xb8bec8, transparent: true, opacity: 0.36, depthWrite: false });
    for (const zPos of [-24, 24]) {
      for (let x = -10; x <= 10; x += 2.6) {
        const bar = new THREE.Mesh(new THREE.PlaneGeometry(1.4, 3.8), cwMat);
        bar.rotation.x = -Math.PI / 2;
        bar.position.set(x, 0.018, zPos);
        this.group.add(bar);
      }
    }

    // Raised wet concrete sidewalks flanking the main boulevard
    const addSidewalk = (cx: number, cz: number, w: number, d: number) => {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, 0.16, d), this.materials.sidewalk);
      mesh.position.set(cx, 0.08, cz);
      mesh.receiveShadow = true;
      this.group.add(mesh);
    };
    addSidewalk(-38, 0, 48, 128);
    addSidewalk(38, 0, 48, 128);

    // Mirror-like standing rain puddles on Deadlock Avenue for dramatic streetlamp & neon reflections
    const puddleMat = new THREE.MeshPhysicalMaterial({
      color: 0x0b1018,
      roughness: 0.03,
      metalness: 0.25,
      clearcoat: 1.0,
      clearcoatRoughness: 0.02,
      transparent: true,
      opacity: 0.72,
      depthWrite: false,
    });
    const puddleSpecs = [
      { x: -4.5, z: 36, rx: 3.4, rz: 5.2 },
      { x: 5.2, z: 16, rx: 3.8, rz: 4.5 },
      { x: -3.2, z: -8, rx: 4.2, rz: 6.0 },
      { x: 4.8, z: -32, rx: 3.6, rz: 5.4 },
      { x: -1.5, z: -48, rx: 4.6, rz: 3.8 },
      { x: 26, z: 26, rx: 3.5, rz: 4.0 },
      { x: -28, z: 30, rx: 3.2, rz: 3.6 },
    ];
    for (const p of puddleSpecs) {
      const geo = new THREE.CircleGeometry(1, 20);
      const mesh = new THREE.Mesh(geo, puddleMat);
      mesh.rotation.x = -Math.PI / 2;
      mesh.scale.set(p.rx, p.rz, 1);
      mesh.position.set(p.x, 0.022, p.z);
      mesh.receiveShadow = true;
      this.group.add(mesh);
      this.puddleMeshes.push(mesh);
    }

    // 2. Perimeter Quarantine Walls
    const pThick = 2.0;
    const pHeight = 5.4;
    this.buildWallSegment(0, -65, 132, pThick, pHeight, true);
    this.buildWallSegment(0, 65, 132, pThick, pHeight, true);
    this.buildWallSegment(-65, 0, pThick, 132, pHeight, true);
    this.buildWallSegment(65, 0, pThick, 132, pHeight, true);

    // 3. Four Enterable Landmark Buildings with Roof Cutaway
    // 3A. MERIDIAN BIOTECH CLINIC (West Mid)
    this.buildEnterableBuilding({
      id: 'clinic',
      name: 'MERIDIAN BIOTECH CLINIC',
      minX: -46,
      maxX: -18,
      minZ: -16,
      maxZ: 16,
      wallH: 4.4,
      accentColor: 0x22d3ee,
      doors: [
        { side: 'east', offset: 0, width: 4.6 },
        { side: 'south', offset: -6, width: 4.0 },
        { side: 'west', offset: -4, width: 4.0 },
      ],
      interiorLightColor: 0x67e8f9,
      signTextColor: 0x06b6d4,
    });
    // Clinic interior partitions & desks
    this.buildWallSegment(-32, 0, 0.6, 12, 2.4, true);
    this.buildCrateProp(-39, -9, 2.4, 1.4, 1.1, 'metal');
    this.buildCrateProp(-24, 9, 3.0, 1.2, 1.0, 'concrete');

    // 3B. KUROGANE NIGHTCLUB (East Mid — Crazy 88 CQB Bloodbath Arena)
    this.buildEnterableBuilding({
      id: 'kurogane',
      name: 'KUROGANE CLUB // CRAZY 88',
      minX: 18,
      maxX: 48,
      minZ: -18,
      maxZ: 14,
      wallH: 4.6,
      accentColor: 0xf43f5e,
      doors: [
        { side: 'west', offset: 2, width: 5.0 },
        { side: 'south', offset: 4, width: 4.4 },
        { side: 'north', offset: -4, width: 4.0 },
      ],
      interiorLightColor: 0xff3b5c,
      signTextColor: 0xf43f5e,
    });
    // Kurogane pillars & bar counter (classic Kill Bill floor layout!)
    for (const [px, pz] of [[27, -8], [39, -8], [27, 4], [39, 4]]) {
      this.buildWallSegment(px, pz, 1.5, 1.5, 4.4, true);
    }
    this.buildCrateProp(43, -2, 1.6, 10.0, 1.15, 'wood');

    // 3C. CHECKPOINT ARMORY (North-West)
    this.buildEnterableBuilding({
      id: 'armory',
      name: 'SECTOR 09 CHECKPOINT ARMORY',
      minX: -48,
      maxX: -18,
      minZ: -54,
      maxZ: -26,
      wallH: 4.6,
      accentColor: 0xf59e0b,
      doors: [
        { side: 'east', offset: 0, width: 4.8 },
        { side: 'south', offset: 2, width: 4.4 },
      ],
      interiorLightColor: 0xffa73b,
      signTextColor: 0xf59e0b,
    });
    this.buildCrateProp(-38, -42, 3.6, 1.6, 1.4, 'metal');
    this.buildCrateProp(-30, -34, 1.6, 4.5, 1.3, 'concrete');

    // 3D. DEADLOCK RESERVE BANK (North-East)
    this.buildEnterableBuilding({
      id: 'bank',
      name: 'DEADLOCK RESERVE VAULT',
      minX: 18,
      maxX: 48,
      minZ: -54,
      maxZ: -26,
      wallH: 4.8,
      accentColor: 0xeab308,
      doors: [
        { side: 'west', offset: 2, width: 4.8 },
        { side: 'south', offset: -4, width: 4.4 },
      ],
      interiorLightColor: 0xfde047,
      signTextColor: 0xfacc15,
    });
    // Vault partition wall inside bank
    this.buildWallSegment(36, -45, 0.8, 14, 4.2, true);
    this.buildCrateProp(26, -38, 1.4, 8.0, 1.1, 'concrete');

    // 4. Streetlamps casting warm sodium-vapor pools down Deadlock Avenue
    const lampPositions: Array<[number, number]> = [
      [-14.5, 44], [14.5, 44],
      [-14.5, 22], [14.5, 22],
      [-14.5, 0],  [14.5, 0],
      [-14.5, -22],[14.5, -22],
      [-14.5, -44],[14.5, -44],
    ];
    for (const [lx, lz] of lampPositions) {
      this.buildStreetLamp(lx, lz, lx < 0 ? 1 : -1);
    }

    // 5. Abandoned Vehicles, SWAT Convoy & Tactical Cover
    // Jackknifed SWAT Armored Van in middle of Deadlock Avenue
    this.buildVehicle(-2.2, 2.5, 0.34, 'swat');
    // Abandoned Police Cruiser near North intersection
    this.buildVehicle(5.6, -24.5, -0.45, 'police');
    // Burnt-out Sedans & Delivery Vans for street cover
    this.buildVehicle(5.2, 33.5, 0.12, 'van');
    this.buildVehicle(-6.4, 21.0, -0.18, 'sedan');
    this.buildVehicle(-5.4, -39.0, 0.25, 'van');
    this.buildVehicle(6.4, -10.5, -0.08, 'sedan');

    // Shipping containers in side alleys & loading bays
    this.buildShippingContainer(-34, 34, 0, 0x2f4858);
    this.buildShippingContainer(-24, 42, Math.PI / 2, 0x6b2d2d);
    this.buildShippingContainer(34, 32, 0.15, 0x3b4d3b);
    this.buildShippingContainer(48, 22, Math.PI / 2, 0x5c3a21);
    this.buildShippingContainer(-55, -28, Math.PI / 2, 0x374151);

    // Concrete Jersey Barriers & Quarantine Checkpoints
    const barriers: Array<[number, number, number]> = [
      [-6.5, 46, 0], [6.5, 46, 0],
      [-8.5, 10, 0.2], [7.8, 14, -0.25],
      [2.5, -14, 0.15], [-9.0, -18, -0.12],
      [-4.2, -31, 0], [6.0, -49, 0.18],
      [-12, -52, Math.PI / 2], [12, -52, Math.PI / 2],
      [28, 19, 0], [-28, 21, 0],
    ];
    for (const [bx, bz, rot] of barriers) {
      this.buildJerseyBarrier(bx, bz, rot);
    }

    // 6. Three Active Extraction Zones with Emerald Tactical Flares
    this.addExtractZone('ext_north', 'NORTH TUNNEL EXTRACT', 0, -58.5, 4.4);
    this.addExtractZone('ext_east', 'EAST ALLEY HELIPAD', 55.5, 36, 4.4);
    this.addExtractZone('ext_west', 'WEST SEWER GATE', -56, -4, 4.4);

    // 7. Environmental Storytelling Lore Terminals ("What happened to this street?")
    this.addLoreTerminal('term_convoy', 'lore_convoy', 'CONVOY BLACKBOX TERMINAL', -0.4, 7.2);
    this.addLoreTerminal('term_club', 'lore_club', 'KUROGANE SECURITY LOG', 41.2, 8.8);
    this.addLoreTerminal('term_clinic', 'lore_clinic', 'MERIDIAN LAB CONSOLE', -40.5, -11.5);
    this.addLoreTerminal('term_armory', 'lore_armory', 'WARDEN COMMAND DISPATCH', -42.5, -48.5);

    // 8. World Loot Containers (Crates, Med Bags, Weapons Cases, Bank Safe)
    this.spawnInitialLootContainers();

    // 9. Tactical Enemy Patrol & Guard Spawn Points
    this.enemySpawns = [
      // Boulevard Scavs
      { x: 4, z: 26, archetype: 'scav', patrolRadius: 9, zoneName: 'DEADLOCK AVE SOUTH' },
      { x: -7, z: 14, archetype: 'scav', patrolRadius: 8, zoneName: 'DEADLOCK AVE SOUTH' },
      { x: -28, z: 28, archetype: 'scav', patrolRadius: 9, zoneName: 'WEST LOADING BAY' },
      { x: 30, z: 24, archetype: 'scav', patrolRadius: 9, zoneName: 'EAST ALLEY' },

      // Kurogane Club — Syndicate Enforcers ("Crazy 88" close quarters squad!)
      { x: 25, z: -2, archetype: 'syndicate', patrolRadius: 7, zoneName: 'KUROGANE CLUB' },
      { x: 35, z: -11, archetype: 'syndicate', patrolRadius: 8, zoneName: 'KUROGANE CLUB' },
      { x: 36, z: 7, archetype: 'syndicate', patrolRadius: 7, zoneName: 'KUROGANE CLUB' },
      { x: 42, z: -6, archetype: 'syndicate', patrolRadius: 6, zoneName: 'KUROGANE CLUB' },

      // Meridian Clinic guards
      { x: -28, z: -6, archetype: 'syndicate', patrolRadius: 8, zoneName: 'MERIDIAN CLINIC' },
      { x: -39, z: 7, archetype: 'blackops', patrolRadius: 7, zoneName: 'MERIDIAN CLINIC' },

      // Central Convoy & North Boulevard Black-Ops
      { x: 3, z: -6, archetype: 'blackops', patrolRadius: 10, zoneName: 'CONVOY WRECKAGE' },
      { x: -6, z: -25, archetype: 'blackops', patrolRadius: 9, zoneName: 'NORTH INTERSECTION' },
      { x: 8, z: -42, archetype: 'blackops', patrolRadius: 10, zoneName: 'DEADLOCK AVE NORTH' },

      // Reserve Bank Vault Defenders
      { x: 28, z: -34, archetype: 'blackops', patrolRadius: 7, zoneName: 'RESERVE BANK' },
      { x: 42, z: -42, archetype: 'blackops', patrolRadius: 6, zoneName: 'RESERVE BANK' },

      // Checkpoint Armory & THE WARDEN (Sector Boss)
      { x: -26, z: -44, archetype: 'blackops', patrolRadius: 7, zoneName: 'CHECKPOINT ARMORY' },
      { x: -35, z: -36, archetype: 'boss', patrolRadius: 9, zoneName: 'CHECKPOINT ARMORY' },
    ];
  }

  private buildWallSegment(
    cx: number,
    cz: number,
    w: number,
    d: number,
    h: number,
    addCollider = true
  ): void {
    const geo = new THREE.BoxGeometry(w, h, d);
    const mesh = new THREE.Mesh(geo, this.materials.concreteWall);
    mesh.position.set(cx, h / 2, cz);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    this.group.add(mesh);

    // Subtle dark coping cap along top edge for sharp top-down silhouette readability
    const cap = new THREE.Mesh(
      new THREE.BoxGeometry(w + 0.14, 0.14, d + 0.14),
      new THREE.MeshStandardMaterial({ color: 0x1e242d, roughness: 0.7, metalness: 0.3 })
    );
    cap.position.set(cx, h + 0.06, cz);
    this.group.add(cap);

    if (addCollider) {
      this.addBoxCollider(cx, cz, w, d, h, true, 'concrete');
    }
  }

  private buildEnterableBuilding(opts: {
    id: string;
    name: string;
    minX: number;
    maxX: number;
    minZ: number;
    maxZ: number;
    wallH: number;
    accentColor: number;
    doors: Array<{ side: 'north' | 'south' | 'east' | 'west'; offset: number; width: number }>;
    interiorLightColor: number;
    signTextColor: number;
  }): void {
    const w = opts.maxX - opts.minX;
    const d = opts.maxZ - opts.minZ;
    const cx = (opts.minX + opts.maxX) / 2;
    const cz = (opts.minZ + opts.maxZ) / 2;
    const t = 0.75;

    // Interior tiled floor
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(w - t, d - t), this.materials.interiorFloor);
    floor.rotation.x = -Math.PI / 2;
    floor.position.set(cx, 0.175, cz);
    floor.receiveShadow = true;
    this.group.add(floor);

    // Build 4 walls with doorway cutouts
    const buildSide = (side: 'north' | 'south' | 'east' | 'west') => {
      const door = opts.doors.find((dr) => dr.side === side);
      const isHorizontal = side === 'north' || side === 'south';
      const totalLen = isHorizontal ? w : d;
      const fixedPos =
        side === 'north' ? opts.minZ : side === 'south' ? opts.maxZ : side === 'west' ? opts.minX : opts.maxX;
      const centerAxis = isHorizontal ? cx : cz;

      if (!door) {
        if (isHorizontal) this.buildWallSegment(cx, fixedPos, w + t, t, opts.wallH, true);
        else this.buildWallSegment(fixedPos, cz, t, d + t, opts.wallH, true);
        return;
      }

      const halfTotal = totalLen / 2;
      const doorStart = door.offset - door.width / 2;
      const doorEnd = door.offset + door.width / 2;
      const seg1Len = doorStart + halfTotal;
      const seg2Len = halfTotal - doorEnd;

      if (seg1Len > 0.4) {
        const seg1Center = centerAxis - halfTotal + seg1Len / 2;
        if (isHorizontal) this.buildWallSegment(seg1Center, fixedPos, seg1Len, t, opts.wallH, true);
        else this.buildWallSegment(fixedPos, seg1Center, t, seg1Len, opts.wallH, true);
      }
      if (seg2Len > 0.4) {
        const seg2Center = centerAxis + halfTotal - seg2Len / 2;
        if (isHorizontal) this.buildWallSegment(seg2Center, fixedPos, seg2Len, t, opts.wallH, true);
        else this.buildWallSegment(fixedPos, seg2Center, t, seg2Len, opts.wallH, true);
      }

      // Glowing doorway accent strip on floor so entrances read clearly in dark rain
      const stripMat = new THREE.MeshBasicMaterial({ color: opts.accentColor, transparent: true, opacity: 0.65 });
      const strip = new THREE.Mesh(
        new THREE.PlaneGeometry(isHorizontal ? door.width : 0.45, isHorizontal ? 0.45 : door.width),
        stripMat
      );
      strip.rotation.x = -Math.PI / 2;
      strip.position.set(
        isHorizontal ? centerAxis + door.offset : fixedPos,
        0.19,
        isHorizontal ? fixedPos : centerAxis + door.offset
      );
      this.group.add(strip);
    };

    buildSide('north');
    buildSide('south');
    buildSide('east');
    buildSide('west');

    // Glowing neon facade bar facing Deadlock Avenue
    const facingEast = cx < 0;
    const neonBar = new THREE.Mesh(
      new THREE.BoxGeometry(0.18, 0.42, Math.min(12, d * 0.42)),
      new THREE.MeshBasicMaterial({ color: opts.signTextColor })
    );
    neonBar.position.set(facingEast ? opts.maxX + 0.45 : opts.minX - 0.45, opts.wallH - 0.85, cz);
    this.group.add(neonBar);

    const neonGlow = new THREE.PointLight(opts.signTextColor, 12, 16, 1.7);
    neonGlow.position.set(facingEast ? opts.maxX + 1.8 : opts.minX - 1.8, opts.wallH - 0.7, cz);
    this.group.add(neonGlow);

    // Interior warm/colored tactical light
    const interiorLight = new THREE.PointLight(opts.interiorLightColor, 14, 24, 1.5);
    interiorLight.position.set(cx, opts.wallH - 0.4, cz);
    this.group.add(interiorLight);

    // Cutaway translucent roof mesh (fades to 0 when player enters building!)
    const roofMat = new THREE.MeshStandardMaterial({
      color: 0x161b24,
      roughness: 0.85,
      metalness: 0.25,
      transparent: true,
      opacity: 0.92,
      depthWrite: false,
    });
    const roof = new THREE.Mesh(new THREE.BoxGeometry(w + 0.6, 0.25, d + 0.6), roofMat);
    roof.position.set(cx, opts.wallH + 0.12, cz);
    this.group.add(roof);

    this.buildings.push({
      id: opts.id,
      name: opts.name,
      minX: opts.minX,
      maxX: opts.maxX,
      minZ: opts.minZ,
      maxZ: opts.maxZ,
      roofMesh: roof,
      currentOpacity: 0.92,
    });
  }

  private buildStreetLamp(x: number, z: number, armDir: number): void {
    const poleMat = new THREE.MeshStandardMaterial({ color: 0x262c36, roughness: 0.5, metalness: 0.75 });
    const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.16, 6.2, 8), poleMat);
    pole.position.set(x, 3.1, z);
    pole.castShadow = true;
    this.group.add(pole);

    const arm = new THREE.Mesh(new THREE.BoxGeometry(2.4, 0.12, 0.12), poleMat);
    arm.position.set(x + armDir * 1.1, 6.1, z);
    this.group.add(arm);

    const bulbX = x + armDir * 2.1;
    const housing = new THREE.Mesh(
      new THREE.BoxGeometry(0.65, 0.18, 0.36),
      new THREE.MeshBasicMaterial({ color: 0xffb85c })
    );
    housing.position.set(bulbX, 5.95, z);
    this.group.add(housing);

    // Warm sodium-vapor street light casting bright reflections across wet asphalt
    const light = new THREE.PointLight(0xff9b3d, 22, 24, 1.55);
    light.position.set(bulbX, 5.6, z);
    this.group.add(light);

    // Subtle volumetric fog cone
    const coneMat = new THREE.MeshBasicMaterial({
      color: 0xffa64d,
      transparent: true,
      opacity: 0.045,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    });
    const cone = new THREE.Mesh(new THREE.ConeGeometry(4.2, 5.6, 16, 1, true), coneMat);
    cone.position.set(bulbX, 2.9, z);
    this.group.add(cone);

    this.addBoxCollider(x, z, 0.4, 0.4, 6.0, true, 'metal');
  }

  private buildVehicle(x: number, z: number, rotY: number, type: 'swat' | 'police' | 'van' | 'sedan'): void {
    const g = new THREE.Group();
    g.position.set(x, 0, z);
    g.rotation.y = rotY;

    const specs = {
      swat: { w: 2.8, l: 6.4, h: 2.35, color: 0x1c222b },
      police: { w: 2.1, l: 4.9, h: 1.5, color: 0x1d2530 },
      van: { w: 2.3, l: 5.4, h: 2.1, color: 0x45494e },
      sedan: { w: 2.0, l: 4.5, h: 1.38, color: 0x3b2f2f },
    }[type];

    const bodyMat = new THREE.MeshPhysicalMaterial({
      color: specs.color,
      roughness: 0.32,
      metalness: 0.65,
      clearcoat: 0.7,
      clearcoatRoughness: 0.15,
    });

    const chassis = new THREE.Mesh(new THREE.BoxGeometry(specs.w, specs.h * 0.62, specs.l), bodyMat);
    chassis.position.y = specs.h * 0.38;
    chassis.castShadow = true;
    chassis.receiveShadow = true;
    g.add(chassis);

    const cabin = new THREE.Mesh(
      new THREE.BoxGeometry(specs.w * 0.88, specs.h * 0.46, specs.l * (type === 'sedan' || type === 'police' ? 0.52 : 0.78)),
      new THREE.MeshPhysicalMaterial({ color: 0x0f141c, roughness: 0.15, metalness: 0.8, clearcoat: 1.0 })
    );
    cabin.position.set(0, specs.h * 0.82, type === 'sedan' || type === 'police' ? -0.2 : -0.15);
    cabin.castShadow = true;
    g.add(cabin);

    // Wheels
    const wheelMat = new THREE.MeshStandardMaterial({ color: 0x111317, roughness: 0.9 });
    for (const wx of [-specs.w / 2 - 0.05, specs.w / 2 + 0.05]) {
      for (const wz of [-specs.l * 0.32, specs.l * 0.32]) {
        const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.42, 0.42, 0.28, 12), wheelMat);
        wheel.rotation.z = Math.PI / 2;
        wheel.position.set(wx, 0.42, wz);
        g.add(wheel);
      }
    }

    // Glowing headlights & crimson tail-lights reflecting in puddles
    const hlMat = new THREE.MeshBasicMaterial({ color: 0xfff0cc });
    const tlMat = new THREE.MeshBasicMaterial({ color: 0xff2233 });
    for (const lx of [-specs.w * 0.32, specs.w * 0.32]) {
      const hl = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.18, 0.12), hlMat);
      hl.position.set(lx, 0.68, specs.l / 2 + 0.02);
      g.add(hl);

      const tl = new THREE.Mesh(new THREE.BoxGeometry(0.42, 0.16, 0.12), tlMat);
      tl.position.set(lx, 0.72, -specs.l / 2 - 0.02);
      g.add(tl);
    }

    // Headlight beam spill for SWAT & Police
    if (type === 'swat' || type === 'police') {
      const redBar = new THREE.Mesh(
        new THREE.BoxGeometry(0.65, 0.18, 0.28),
        new THREE.MeshBasicMaterial({ color: 0xff2233 })
      );
      redBar.position.set(-0.36, specs.h + 0.14, 0.2);
      g.add(redBar);

      const redLight = new THREE.PointLight(0xff1e2d, 16, 15, 1.7);
      redLight.position.set(-0.36, specs.h + 0.45, 0.2);
      g.add(redLight);
      this.flashingLights.push({
        light: redLight,
        mesh: redBar,
        phase: type === 'swat' ? 0 : 1.7,
        speed: 6.5,
        baseIntensity: 18,
      });

      const blueBar = new THREE.Mesh(
        new THREE.BoxGeometry(0.65, 0.18, 0.28),
        new THREE.MeshBasicMaterial({ color: type === 'swat' ? 0xff9500 : 0x38bdf8 })
      );
      blueBar.position.set(0.36, specs.h + 0.14, 0.2);
      g.add(blueBar);

      const blueLight = new THREE.PointLight(type === 'swat' ? 0xff8c00 : 0x38bdf8, 16, 15, 1.7);
      blueLight.position.set(0.36, specs.h + 0.45, 0.2);
      g.add(blueLight);
      this.flashingLights.push({
        light: blueLight,
        mesh: blueBar,
        phase: (type === 'swat' ? 0 : 1.7) + Math.PI,
        speed: 6.5,
        baseIntensity: 18,
      });
    }

    this.group.add(g);

    // Axis-aligned bounding collider covering rotated vehicle footprint
    const cos = Math.abs(Math.cos(rotY));
    const sin = Math.abs(Math.sin(rotY));
    const bw = specs.w * cos + specs.l * sin;
    const bd = specs.w * sin + specs.l * cos;
    this.addBoxCollider(x, z, bw * 0.9, bd * 0.9, specs.h, true, 'metal');
  }

  private buildShippingContainer(x: number, z: number, rotY: number, tint: number): void {
    const mat = this.materials.metalIndustrial.clone();
    mat.color = new THREE.Color(tint);
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(2.8, 2.8, 6.8), mat);
    mesh.position.set(x, 1.4, z);
    mesh.rotation.y = rotY;
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    this.group.add(mesh);

    const cos = Math.abs(Math.cos(rotY));
    const sin = Math.abs(Math.sin(rotY));
    this.addBoxCollider(x, z, 2.8 * cos + 6.8 * sin, 2.8 * sin + 6.8 * cos, 2.8, true, 'metal');
  }

  private buildJerseyBarrier(x: number, z: number, rotY: number): void {
    const g = new THREE.Group();
    g.position.set(x, 0, z);
    g.rotation.y = rotY;

    const base = new THREE.Mesh(new THREE.BoxGeometry(3.4, 1.08, 0.72), this.materials.concreteWall);
    base.position.y = 0.54;
    base.castShadow = true;
    base.receiveShadow = true;
    g.add(base);

    const stripe = new THREE.Mesh(
      new THREE.BoxGeometry(3.42, 0.22, 0.74),
      new THREE.MeshStandardMaterial({ map: this.materials.hazardTexture, roughness: 0.6 })
    );
    stripe.position.y = 0.88;
    g.add(stripe);

    this.group.add(g);

    const cos = Math.abs(Math.cos(rotY));
    const sin = Math.abs(Math.sin(rotY));
    // Height 1.08 acts as tactical low cover (blocks movement & low shots)
    this.addBoxCollider(x, z, 3.4 * cos + 0.72 * sin, 3.4 * sin + 0.72 * cos, 1.1, true, 'concrete');
  }

  private buildCrateProp(
    x: number,
    z: number,
    w: number,
    d: number,
    h: number,
    matType: 'concrete' | 'metal' | 'wood'
  ): void {
    const mat =
      matType === 'metal'
        ? this.materials.metalIndustrial
        : matType === 'wood'
          ? new THREE.MeshStandardMaterial({ color: 0x4b3224, roughness: 0.78 })
          : this.materials.concreteWall;
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
    mesh.position.set(x, h / 2 + 0.16, z);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    this.group.add(mesh);
    this.addBoxCollider(x, z, w, d, h + 0.16, true, matType);
  }

  private addExtractZone(id: string, name: string, x: number, z: number, radius: number): void {
    const ringGeo = new THREE.RingGeometry(radius - 0.28, radius, 40);
    const ringMat = new THREE.MeshBasicMaterial({
      color: 0x10b981,
      transparent: true,
      opacity: 0.72,
      side: THREE.DoubleSide,
      depthWrite: false,
    });
    const ringMesh = new THREE.Mesh(ringGeo, ringMat);
    ringMesh.rotation.x = -Math.PI / 2;
    ringMesh.position.set(x, 0.06, z);
    this.group.add(ringMesh);

    // Flare canister
    const flare = new THREE.Mesh(
      new THREE.CylinderGeometry(0.12, 0.14, 0.45, 8),
      new THREE.MeshBasicMaterial({ color: 0x34d399 })
    );
    flare.position.set(x, 0.22, z);
    this.group.add(flare);

    const beaconLight = new THREE.PointLight(0x10b981, 20, 18, 1.6);
    beaconLight.position.set(x, 1.6, z);
    this.group.add(beaconLight);

    // Rising emerald smoke particles
    const count = 42;
    const positions = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      positions[i * 3] = x + (Math.random() - 0.5) * 1.4;
      positions[i * 3 + 1] = Math.random() * 6.5;
      positions[i * 3 + 2] = z + (Math.random() - 0.5) * 1.4;
    }
    const smokeGeo = new THREE.BufferGeometry();
    smokeGeo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    const smokeMat = new THREE.PointsMaterial({
      color: 0x34d399,
      size: 1.25,
      transparent: true,
      opacity: 0.42,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    });
    const smokeParticles = new THREE.Points(smokeGeo, smokeMat);
    this.group.add(smokeParticles);

    this.extracts.push({
      id,
      name,
      x,
      z,
      radius,
      ringMesh,
      beaconLight,
      smokeParticles,
    });
  }

  private addLoreTerminal(id: string, loreId: string, label: string, x: number, z: number): void {
    const g = new THREE.Group();
    g.position.set(x, 0, z);

    const stand = new THREE.Mesh(
      new THREE.BoxGeometry(0.8, 1.15, 0.6),
      new THREE.MeshStandardMaterial({ color: 0x1e2530, roughness: 0.5, metalness: 0.7 })
    );
    stand.position.y = 0.58;
    stand.castShadow = true;
    g.add(stand);

    const screen = new THREE.Mesh(
      new THREE.BoxGeometry(0.68, 0.44, 0.08),
      new THREE.MeshBasicMaterial({ color: 0x38bdf8 })
    );
    screen.position.set(0, 1.28, 0.05);
    screen.rotation.x = -0.35;
    g.add(screen);

    const light = new THREE.PointLight(0x38bdf8, 6, 7, 1.8);
    light.position.set(0, 1.7, 0);
    g.add(light);

    this.group.add(g);
    this.loreTerminals.push({ id, loreId, label, x, z, mesh: g, light });
  }

  private spawnInitialLootContainers(): void {
    const specs: Array<{
      name: string;
      kind: LootContainerData['kind'];
      x: number;
      z: number;
      items: Array<[string, number]>;
    }> = [
      {
        name: 'CONVOY TACTICAL CASE',
        kind: 'weapons_case',
        x: 1.8,
        z: 4.4,
        items: [
          ['intel_blackbox', 1],
          ['ammo_pack', 2],
          ['ord_frag', 2],
          ['med_ifak', 1],
        ],
      },
      {
        name: 'MERIDIAN TRAUMA BAG',
        kind: 'medbag',
        x: -35,
        z: -10,
        items: [
          ['med_ifak', 2],
          ['med_bandage', 3],
          ['med_stim', 2],
          ['val_vial', 1],
        ],
      },
      {
        name: 'MERIDIAN SERVER RACK',
        kind: 'crate',
        x: -24,
        z: -11,
        items: [
          ['val_gpu', 1],
          ['intel_blackbox', 1],
          ['med_bandage', 2],
        ],
      },
      {
        name: 'KUROGANE VIP SAFE',
        kind: 'safe',
        x: 44,
        z: -12,
        items: [
          ['val_crypto', 1],
          ['val_watch', 2],
          ['med_stim', 1],
        ],
      },
      {
        name: 'SYNDICATE STASH CRATE',
        kind: 'weapons_case',
        x: 24,
        z: 10,
        items: [
          ['wpn_spas12', 1],
          ['ammo_pack', 2],
          ['ord_frag', 2],
        ],
      },
      {
        name: 'ARMORY HEAVY LOCKER',
        kind: 'weapons_case',
        x: -43,
        z: -33,
        items: [
          ['wpn_mk18', 1],
          ['armor_ceramic', 1],
          ['ammo_pack', 2],
        ],
      },
      {
        name: 'ARMORY SUPPLY CRATE',
        kind: 'crate',
        x: -25,
        z: -48,
        items: [
          ['ord_frag', 3],
          ['med_ifak', 2],
          ['val_gpu', 1],
        ],
      },
      {
        name: 'RESERVE VAULT BULLION SAFE',
        kind: 'safe',
        x: 43,
        z: -47,
        items: [
          ['val_gold', 2],
          ['val_vial', 1],
          ['val_crypto', 1],
        ],
      },
      {
        name: 'ALLEY SUPPLY DROP',
        kind: 'crate',
        x: -28,
        z: 38,
        items: [
          ['med_bandage', 3],
          ['ammo_pack', 2],
          ['val_watch', 1],
        ],
      },
      {
        name: 'EAST LOADING CRATE',
        kind: 'crate',
        x: 38,
        z: 28,
        items: [
          ['wpn_mp7', 1],
          ['med_ifak', 1],
          ['val_watch', 1],
        ],
      },
    ];

    for (const s of specs) {
      this.addLootContainer({
        id: createUid(),
        name: s.name,
        kind: s.kind,
        x: s.x,
        z: s.z,
        searched: false,
        items: s.items.map(([defId, qty]) => ({ uid: createUid(), defId, qty })),
      });
    }
  }

  public addLootContainer(data: LootContainerData): void {
    this.lootContainers.push(data);
    const g = new THREE.Group();
    g.position.set(data.x, 0.16, data.z);

    if (data.kind !== 'corpse') {
      const color =
        data.kind === 'medbag'
          ? 0xef4444
          : data.kind === 'safe'
            ? 0xf59e0b
            : data.kind === 'weapons_case'
              ? 0x3b82f6
              : 0x4b5563;
      const box = new THREE.Mesh(
        new THREE.BoxGeometry(1.15, 0.62, 0.8),
        new THREE.MeshStandardMaterial({ color: 0x222831, roughness: 0.5, metalness: 0.65 })
      );
      box.position.y = 0.31;
      box.castShadow = true;
      g.add(box);

      const trim = new THREE.Mesh(
        new THREE.BoxGeometry(1.18, 0.1, 0.82),
        new THREE.MeshBasicMaterial({ color })
      );
      trim.position.y = 0.52;
      g.add(trim);
    }

    // Subtle pulsing loot beacon ring on ground
    const beacon = new THREE.Mesh(
      new THREE.RingGeometry(0.55, 0.68, 20),
      new THREE.MeshBasicMaterial({
        color: data.kind === 'safe' ? 0xf59e0b : data.kind === 'medbag' ? 0xef4444 : 0x38bdf8,
        transparent: true,
        opacity: 0.55,
        side: THREE.DoubleSide,
        depthWrite: false,
      })
    );
    beacon.rotation.x = -Math.PI / 2;
    beacon.position.y = 0.04;
    beacon.name = 'beacon';
    g.add(beacon);

    this.group.add(g);
    this.lootMeshes.set(data.id, g);
  }

  public updateLootBeacon(id: string, isEmpty: boolean): void {
    const g = this.lootMeshes.get(id);
    if (!g) return;
    const beacon = g.getObjectByName('beacon') as THREE.Mesh | undefined;
    if (beacon) {
      beacon.visible = !isEmpty;
    }
  }

  public update(dt: number, time: number, playerX: number, playerZ: number): void {
    // Animate emergency vehicle strobes
    for (const fl of this.flashingLights) {
      const pulse = Math.sin(time * fl.speed + fl.phase) > 0.25 ? 1 : 0.08;
      fl.light.intensity = fl.baseIntensity * pulse;
      const mat = fl.mesh.material as THREE.MeshBasicMaterial;
      mat.opacity = pulse;
    }

    // Smooth roof cutaway when player enters or nears building interiors
    for (const b of this.buildings) {
      const inside =
        playerX > b.minX - 2.2 &&
        playerX < b.maxX + 2.2 &&
        playerZ > b.minZ - 2.2 &&
        playerZ < b.maxZ + 2.2;
      const targetOpacity = inside ? 0.0 : 0.92;
      b.currentOpacity += (targetOpacity - b.currentOpacity) * Math.min(1, dt * 8);
      const mat = b.roofMesh.material as THREE.MeshStandardMaterial;
      mat.opacity = b.currentOpacity;
      b.roofMesh.visible = b.currentOpacity > 0.03;
    }

    // Animate extraction rings & rising emerald flare smoke
    for (const ext of this.extracts) {
      const pulse = 0.55 + Math.sin(time * 3.5) * 0.25;
      (ext.ringMesh.material as THREE.MeshBasicMaterial).opacity = pulse;
      ext.beaconLight.intensity = 16 + Math.sin(time * 7) * 5;

      const posAttr = ext.smokeParticles.geometry.getAttribute('position') as THREE.BufferAttribute;
      for (let i = 0; i < posAttr.count; i++) {
        let py = posAttr.getY(i) + dt * 2.1;
        if (py > 6.8) {
          py = 0.2;
          posAttr.setX(i, ext.x + (Math.random() - 0.5) * 1.1);
          posAttr.setZ(i, ext.z + (Math.random() - 0.5) * 1.1);
        }
        posAttr.setY(i, py);
      }
      posAttr.needsUpdate = true;
    }
  }

  public isIndoors(x: number, z: number): boolean {
    for (const b of this.buildings) {
      if (x >= b.minX && x <= b.maxX && z >= b.minZ && z <= b.maxZ) return true;
    }
    return false;
  }

  public getFloorHeight(x: number, z: number): number {
    if (this.isIndoors(x, z)) return 0.18;
    if (Math.abs(x) >= 14) return 0.165;
    return 0.01;
  }

  public getZoneName(x: number, z: number): string {
    for (const b of this.buildings) {
      if (x >= b.minX && x <= b.maxX && z >= b.minZ && z <= b.maxZ) return b.name;
    }
    if (Math.abs(x) < 15) {
      if (z > 24) return 'DEADLOCK AVE — SOUTH INSERTION';
      if (z > -16) return 'DEADLOCK AVE — CONVOY WRECKAGE';
      return 'DEADLOCK AVE — NORTH QUARANTINE';
    }
    if (x < -15) return 'WEST ALLEY — SERVICE CORRIDOR';
    return 'EAST ALLEY — BACKSTREETS';
  }

  public resolveCircleCollisions(x: number, z: number, radius: number): { x: number; z: number } {
    let rx = Math.max(-this.bounds + radius, Math.min(this.bounds - radius, x));
    let rz = Math.max(-this.bounds + radius, Math.min(this.bounds - radius, z));

    for (let pass = 0; pass < 2; pass++) {
      for (const c of this.colliders) {
        const closestX = Math.max(c.minX, Math.min(rx, c.maxX));
        const closestZ = Math.max(c.minZ, Math.min(rz, c.maxZ));
        const dx = rx - closestX;
        const dz = rz - closestZ;
        const distSq = dx * dx + dz * dz;
        if (distSq < radius * radius) {
          if (distSq > 0.00001) {
            const dist = Math.sqrt(distSq);
            const push = radius - dist;
            rx += (dx / dist) * push;
            rz += (dz / dist) * push;
          } else {
            // Inside box fallback: push out along smallest penetration axis
            const left = Math.abs(rx - c.minX);
            const right = Math.abs(c.maxX - rx);
            const top = Math.abs(rz - c.minZ);
            const bot = Math.abs(c.maxZ - rz);
            const min = Math.min(left, right, top, bot);
            if (min === left) rx = c.minX - radius;
            else if (min === right) rx = c.maxX + radius;
            else if (min === top) rz = c.minZ - radius;
            else rz = c.maxZ + radius;
          }
        }
      }
    }
    return { x: rx, z: rz };
  }

  public raycastWalls(x1: number, z1: number, x2: number, z2: number): RaycastHit | null {
    const dx = x2 - x1;
    const dz = z2 - z1;
    const totalDist = Math.hypot(dx, dz);
    if (totalDist < 0.0001) return null;

    let bestT = 1.01;
    let bestNx = 0;
    let bestNz = 0;
    let bestMat: 'concrete' | 'metal' | 'wood' = 'concrete';

    for (const c of this.colliders) {
      if (!c.blocksBullets) continue;

      let tMin = 0;
      let tMax = 1;
      let hitNx = 0;
      let hitNz = 0;

      // Slab X
      if (Math.abs(dx) < 1e-6) {
        if (x1 < c.minX || x1 > c.maxX) continue;
      } else {
        const inv = 1 / dx;
        let t1 = (c.minX - x1) * inv;
        let t2 = (c.maxX - x1) * inv;
        let nx = -1;
        if (t1 > t2) {
          const tmp = t1;
          t1 = t2;
          t2 = tmp;
          nx = 1;
        }
        if (t1 > tMin) {
          tMin = t1;
          hitNx = nx;
          hitNz = 0;
        }
        tMax = Math.min(tMax, t2);
        if (tMin > tMax) continue;
      }

      // Slab Z
      if (Math.abs(dz) < 1e-6) {
        if (z1 < c.minZ || z1 > c.maxZ) continue;
      } else {
        const inv = 1 / dz;
        let t1 = (c.minZ - z1) * inv;
        let t2 = (c.maxZ - z1) * inv;
        let nz = -1;
        if (t1 > t2) {
          const tmp = t1;
          t1 = t2;
          t2 = tmp;
          nz = 1;
        }
        if (t1 > tMin) {
          tMin = t1;
          hitNx = 0;
          hitNz = nz;
        }
        tMax = Math.min(tMax, t2);
        if (tMin > tMax) continue;
      }

      if (tMin >= 0 && tMin < bestT) {
        bestT = tMin;
        bestNx = hitNx;
        bestNz = hitNz;
        bestMat = c.material;
      }
    }

    if (bestT <= 1.0) {
      return {
        x: x1 + dx * bestT,
        z: z1 + dz * bestT,
        nx: bestNx,
        nz: bestNz,
        dist: totalDist * bestT,
        material: bestMat,
      };
    }
    return null;
  }
}
