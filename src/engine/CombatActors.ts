import * as THREE from 'three';
import { createUid } from '../data/items';
import type { InventoryItem, WeaponId } from '../types/game';

export type EnemyArchetype = 'scav' | 'syndicate' | 'blackops' | 'boss';

export interface CharacterVisuals {
  root: THREE.Group;
  bodyGroup: THREE.Group;
  leftLeg: THREE.Mesh;
  rightLeg: THREE.Mesh;
  weaponMount: THREE.Group;
  muzzlePoint: THREE.Object3D;
  flashlight?: THREE.SpotLight;
  flashlightTarget?: THREE.Object3D;
  flashlightCone?: THREE.Mesh;
  laserLine?: THREE.Line;
  hpBarBg?: THREE.Mesh;
  hpBarFill?: THREE.Mesh;
}

export interface EnemyActor {
  id: string;
  name: string;
  archetype: EnemyArchetype;
  x: number;
  z: number;
  yaw: number;
  radius: number;
  hp: number;
  maxHp: number;
  armor: number;
  weaponId: WeaponId;
  moveSpeed: number;
  aggroRange: number;
  state: 'patrol' | 'alert' | 'combat' | 'dead';
  homeX: number;
  homeZ: number;
  patrolRadius: number;
  patrolTargetX: number;
  patrolTargetZ: number;
  lastKnownPlayerX: number;
  lastKnownPlayerZ: number;
  alertTimer: number;
  fireCooldown: number;
  strafeDir: number;
  strafeTimer: number;
  hitFlashTimer: number;
  walkPhase: number;
  visuals: CharacterVisuals;
}

export function buildWeaponMesh(weaponId: WeaponId): THREE.Group {
  const g = new THREE.Group();
  const gunMetal = new THREE.MeshStandardMaterial({ color: 0x1e232a, roughness: 0.35, metalness: 0.85 });
  const polymer = new THREE.MeshStandardMaterial({ color: 0x14171c, roughness: 0.65, metalness: 0.25 });

  if (weaponId === 'deagle') {
    const slide = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.12, 0.42), gunMetal);
    slide.position.set(0, 0.04, 0.2);
    g.add(slide);
  } else if (weaponId === 'spas12') {
    const body = new THREE.Mesh(new THREE.BoxGeometry(0.13, 0.16, 0.88), gunMetal);
    body.position.set(0, 0.03, 0.38);
    g.add(body);
    const tube = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.82, 8), polymer);
    tube.rotation.x = Math.PI / 2;
    tube.position.set(0, -0.02, 0.44);
    g.add(tube);
  } else if (weaponId === 'mk18') {
    const body = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.15, 1.05), gunMetal);
    body.position.set(0, 0.03, 0.48);
    g.add(body);
    const suppressor = new THREE.Mesh(new THREE.CylinderGeometry(0.038, 0.038, 0.34, 8), polymer);
    suppressor.rotation.x = Math.PI / 2;
    suppressor.position.set(0, 0.04, 1.12);
    g.add(suppressor);
    const scope = new THREE.Mesh(new THREE.CylinderGeometry(0.038, 0.042, 0.3, 8), polymer);
    scope.rotation.x = Math.PI / 2;
    scope.position.set(0, 0.14, 0.38);
    g.add(scope);
  } else if (weaponId === 'mp7') {
    const body = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.16, 0.58), polymer);
    body.position.set(0, 0.02, 0.26);
    g.add(body);
    const mag = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.24, 0.08), gunMetal);
    mag.position.set(0, -0.12, 0.24);
    g.add(mag);
  } else {
    // M4A1-S Tactical Carbine
    const body = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.15, 0.82), gunMetal);
    body.position.set(0, 0.03, 0.38);
    g.add(body);
    const suppressor = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.28, 8), polymer);
    suppressor.rotation.x = Math.PI / 2;
    suppressor.position.set(0, 0.04, 0.9);
    g.add(suppressor);
    const optic = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.07, 0.16), polymer);
    optic.position.set(0, 0.12, 0.32);
    g.add(optic);
  }

  return g;
}

export function createCharacterVisuals(opts: {
  isPlayer: boolean;
  archetype?: EnemyArchetype;
  weaponId: WeaponId;
  hasFlashlight: boolean;
  scale?: number;
}): CharacterVisuals {
  const root = new THREE.Group();
  const bodyGroup = new THREE.Group();
  root.add(bodyGroup);

  const scale = opts.scale ?? 1.0;
  bodyGroup.scale.setScalar(scale);

  // Palette per faction
  const palette = opts.isPlayer
    ? { vest: 0x26313d, limbs: 0x1b222a, helmet: 0x1f2833, visor: 0x38bdf8, accent: 0xf59e0b }
    : opts.archetype === 'boss'
      ? { vest: 0x1d191e, limbs: 0x141217, helmet: 0x24151a, visor: 0xff1e38, accent: 0xf59e0b }
      : opts.archetype === 'syndicate'
        ? { vest: 0x15161c, limbs: 0x111216, helmet: 0x1c1c24, visor: 0xf43f5e, accent: 0xe11d48 }
        : opts.archetype === 'blackops'
          ? { vest: 0x20272e, limbs: 0x161b21, helmet: 0x1b2128, visor: 0xef4444, accent: 0xf97316 }
          : { vest: 0x3d352e, limbs: 0x2b2621, helmet: 0x45392c, visor: 0xfbbf24, accent: 0x9ca3af };

  const vestMat = new THREE.MeshStandardMaterial({ color: palette.vest, roughness: 0.65, metalness: 0.25 });
  const limbMat = new THREE.MeshStandardMaterial({ color: palette.limbs, roughness: 0.78, metalness: 0.1 });
  const helmMat = new THREE.MeshStandardMaterial({ color: palette.helmet, roughness: 0.45, metalness: 0.55 });
  const visorMat = new THREE.MeshBasicMaterial({ color: palette.visor });

  // Articulated legs
  const legGeo = new THREE.BoxGeometry(0.22, 0.72, 0.24);
  const leftLeg = new THREE.Mesh(legGeo, limbMat);
  leftLeg.position.set(-0.18, 0.36, 0);
  leftLeg.castShadow = true;
  bodyGroup.add(leftLeg);

  const rightLeg = new THREE.Mesh(legGeo, limbMat);
  rightLeg.position.set(0.18, 0.36, 0);
  rightLeg.castShadow = true;
  bodyGroup.add(rightLeg);

  // Armored Torso / Plate Carrier
  const torso = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.72, 0.36), vestMat);
  torso.position.set(0, 1.06, 0);
  torso.castShadow = true;
  torso.receiveShadow = true;
  bodyGroup.add(torso);

  // Syndicate crimson tie / player shoulder patch accent
  const accent = new THREE.Mesh(
    new THREE.BoxGeometry(opts.archetype === 'syndicate' ? 0.12 : 0.66, 0.28, 0.39),
    new THREE.MeshStandardMaterial({ color: palette.accent, roughness: 0.5 })
  );
  accent.position.set(0, 1.15, 0.01);
  bodyGroup.add(accent);

  // Tactical Backpack
  if (opts.isPlayer || opts.archetype === 'blackops' || opts.archetype === 'boss') {
    const pack = new THREE.Mesh(
      new THREE.BoxGeometry(0.44, 0.54, 0.24),
      new THREE.MeshStandardMaterial({ color: 0x1a2026, roughness: 0.8 })
    );
    pack.position.set(0, 1.1, -0.28);
    pack.castShadow = true;
    bodyGroup.add(pack);
  }

  // Head + Tactical Helmet + Glowing NVG / Visor
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.23, 12, 10), helmMat);
  head.position.set(0, 1.62, 0);
  head.castShadow = true;
  bodyGroup.add(head);

  const visor = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.09, 0.16), visorMat);
  visor.position.set(0, 1.64, 0.17);
  bodyGroup.add(visor);

  // Shoulders & Weapon Arm Mount
  const leftArm = new THREE.Mesh(new THREE.BoxGeometry(0.18, 0.5, 0.2), limbMat);
  leftArm.position.set(-0.38, 1.12, 0.18);
  leftArm.rotation.x = -Math.PI / 3;
  bodyGroup.add(leftArm);

  const rightArm = new THREE.Mesh(new THREE.BoxGeometry(0.18, 0.5, 0.2), limbMat);
  rightArm.position.set(0.36, 1.12, 0.18);
  rightArm.rotation.x = -Math.PI / 2.6;
  bodyGroup.add(rightArm);

  const weaponMount = new THREE.Group();
  weaponMount.position.set(0.26, 1.14, 0.22);
  weaponMount.add(buildWeaponMesh(opts.weaponId));
  bodyGroup.add(weaponMount);

  const muzzlePoint = new THREE.Object3D();
  muzzlePoint.position.set(0, 0.04, 1.05);
  weaponMount.add(muzzlePoint);

  let flashlight: THREE.SpotLight | undefined;
  let flashlightTarget: THREE.Object3D | undefined;
  let flashlightCone: THREE.Mesh | undefined;
  let laserLine: THREE.Line | undefined;

  if (opts.hasFlashlight) {
    // Real shadow-casting tactical weapon flashlight (like Alex Finn highlighted!)
    flashlight = new THREE.SpotLight(
      opts.isPlayer ? 0xf6f9ff : 0xffdfc2,
      opts.isPlayer ? 95 : 42,
      opts.isPlayer ? 36 : 22,
      opts.isPlayer ? Math.PI / 5.4 : Math.PI / 6.5,
      0.52,
      1.35
    );
    flashlight.position.set(0.26, 1.25, 0.65);
    if (opts.isPlayer) {
      flashlight.castShadow = true;
      flashlight.shadow.mapSize.width = 1024;
      flashlight.shadow.mapSize.height = 1024;
      flashlight.shadow.camera.near = 0.8;
      flashlight.shadow.camera.far = 36;
      flashlight.shadow.bias = -0.0005;
    }

    flashlightTarget = new THREE.Object3D();
    flashlightTarget.position.set(0.26, 0.2, 16);
    root.add(flashlight);
    root.add(flashlightTarget);
    flashlight.target = flashlightTarget;

    // Volumetric mist cone projecting from weapon flashlight
    const coneLen = opts.isPlayer ? 15 : 10;
    const coneRad = opts.isPlayer ? 3.5 : 2.3;
    const coneGeo = new THREE.ConeGeometry(coneRad, coneLen, 20, 1, true);
    coneGeo.translate(0, -coneLen / 2, 0);
    coneGeo.rotateX(-Math.PI / 2);
    const coneMat = new THREE.MeshBasicMaterial({
      color: opts.isPlayer ? 0xe0f2fe : 0xfed7aa,
      transparent: true,
      opacity: opts.isPlayer ? 0.085 : 0.055,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    });
    flashlightCone = new THREE.Mesh(coneGeo, coneMat);
    flashlightCone.position.set(0.26, 1.18, 0.85);
    root.add(flashlightCone);
  }

  // Player red tactical laser sight
  if (opts.isPlayer) {
    const laserGeo = new THREE.BufferGeometry().setFromPoints([
      new THREE.Vector3(0, 0, 0),
      new THREE.Vector3(0, 0, 18),
    ]);
    const laserMat = new THREE.LineBasicMaterial({
      color: 0xff2244,
      transparent: true,
      opacity: 0.72,
    });
    laserLine = new THREE.Line(laserGeo, laserMat);
    laserLine.position.set(0.26, 1.18, 0.9);
    root.add(laserLine);
  }

  // World-space floating micro health bar for enemies (hidden until damaged or boss)
  let hpBarBg: THREE.Mesh | undefined;
  let hpBarFill: THREE.Mesh | undefined;
  if (!opts.isPlayer) {
    const barW = opts.archetype === 'boss' ? 1.5 : 0.95;
    hpBarBg = new THREE.Mesh(
      new THREE.PlaneGeometry(barW, 0.13),
      new THREE.MeshBasicMaterial({ color: 0x0b0e14, transparent: true, opacity: 0.75, depthTest: false })
    );
    hpBarBg.position.set(0, 2.35 * scale, 0);
    hpBarBg.rotation.x = -Math.PI / 2.6;
    hpBarBg.visible = opts.archetype === 'boss';
    root.add(hpBarBg);

    hpBarFill = new THREE.Mesh(
      new THREE.PlaneGeometry(barW - 0.06, 0.08),
      new THREE.MeshBasicMaterial({
        color: opts.archetype === 'boss' ? 0xf59e0b : 0xef4444,
        depthTest: false,
      })
    );
    hpBarFill.position.set(0, 2.36 * scale, 0.01);
    hpBarFill.rotation.x = -Math.PI / 2.6;
    hpBarFill.visible = opts.archetype === 'boss';
    root.add(hpBarFill);
  }

  return {
    root,
    bodyGroup,
    leftLeg,
    rightLeg,
    weaponMount,
    muzzlePoint,
    flashlight,
    flashlightTarget,
    flashlightCone,
    laserLine,
    hpBarBg,
    hpBarFill,
  };
}

export function generateEnemyLoot(archetype: EnemyArchetype): InventoryItem[] {
  const items: InventoryItem[] = [];
  const push = (defId: string, qty = 1) => items.push({ uid: createUid(), defId, qty });

  if (archetype === 'boss') {
    push('intel_keycard', 1);
    push('val_vial', 1);
    push('armor_juggernaut', 1);
    push('wpn_mk18', 1);
    push('med_ifak', 2);
    return items;
  }

  if (archetype === 'blackops') {
    push('ammo_pack', 1);
    push('med_ifak', 1);
    if (Math.random() < 0.55) push('val_gpu', 1);
    else push('intel_blackbox', 1);
    if (Math.random() < 0.45) push('ord_frag', 1);
    if (Math.random() < 0.3) push('armor_ceramic', 1);
    return items;
  }

  if (archetype === 'syndicate') {
    push('med_bandage', 2);
    if (Math.random() < 0.55) push('val_watch', 1);
    else push('val_crypto', 1);
    if (Math.random() < 0.4) push('med_stim', 1);
    if (Math.random() < 0.35) push('wpn_spas12', 1);
    return items;
  }

  // Scav
  push('med_bandage', 1);
  if (Math.random() < 0.6) push('ammo_pack', 1);
  if (Math.random() < 0.5) push('val_watch', 1);
  if (Math.random() < 0.25) push('ord_frag', 1);
  return items;
}
