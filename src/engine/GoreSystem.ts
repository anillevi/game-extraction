import * as THREE from 'three';
import type { PBRMaterialSet } from '../graphics/TextureManager';
import type { GoreLevel } from '../types/game';

interface BloodParticle {
  mesh: THREE.Mesh;
  vx: number;
  vy: number;
  vz: number;
  life: number;
  maxLife: number;
  spawnDecalOnLand: boolean;
  isGib: boolean;
  spinX: number;
  spinZ: number;
}

interface ExpandingPool {
  mesh: THREE.Mesh;
  targetScale: number;
  currentScale: number;
  growthRate: number;
}

interface SparkParticle {
  mesh: THREE.Mesh;
  vx: number;
  vy: number;
  vz: number;
  life: number;
  maxLife: number;
}

interface SlashArc {
  mesh: THREE.Mesh;
  life: number;
  maxLife: number;
}

interface ArterialFountain {
  x: number;
  z: number;
  dirX: number;
  dirZ: number;
  remaining: number;
  emitAccum: number;
}

export class GoreSystem {
  public readonly group = new THREE.Group();
  private materials: PBRMaterialSet;
  private goreLevel: GoreLevel = 'crazy88';
  private floorHeightFn: (x: number, z: number) => number;

  private bloodParticles: BloodParticle[] = [];
  private sparks: SparkParticle[] = [];
  private decals: THREE.Mesh[] = [];
  private expandingPools: ExpandingPool[] = [];
  private slashArcs: SlashArc[] = [];
  private fountains: ArterialFountain[] = [];

  private readonly maxDecals = 260;
  private readonly maxBloodParticles = 420;

  private dropletGeo = new THREE.SphereGeometry(0.055, 5, 5);
  private gibGeo = new THREE.DodecahedronGeometry(0.11, 0);
  private casingGeo = new THREE.CylinderGeometry(0.018, 0.018, 0.075, 5);
  private sparkGeo = new THREE.BoxGeometry(0.04, 0.04, 0.24);

  private bloodMat: THREE.MeshPhysicalMaterial;
  private darkBloodMat: THREE.MeshPhysicalMaterial;
  private brassMat: THREE.MeshStandardMaterial;
  private sparkMat: THREE.MeshBasicMaterial;
  private poolMat: THREE.MeshPhysicalMaterial;
  private splatterMat: THREE.MeshPhysicalMaterial;

  constructor(materials: PBRMaterialSet, floorHeightFn: (x: number, z: number) => number = () => 0.01) {
    this.materials = materials;
    this.floorHeightFn = floorHeightFn;

    this.bloodMat = new THREE.MeshPhysicalMaterial({
      color: 0xa80512,
      roughness: 0.12,
      metalness: 0.05,
      clearcoat: 1.0,
      clearcoatRoughness: 0.05,
    });
    this.darkBloodMat = new THREE.MeshPhysicalMaterial({
      color: 0x620209,
      roughness: 0.18,
      metalness: 0.05,
      clearcoat: 0.9,
    });
    this.brassMat = new THREE.MeshStandardMaterial({
      color: 0xe6b94c,
      roughness: 0.28,
      metalness: 0.9,
    });
    this.sparkMat = new THREE.MeshBasicMaterial({
      color: 0xffd275,
    });

    this.poolMat = new THREE.MeshPhysicalMaterial({
      map: this.materials.bloodPoolTexture,
      transparent: true,
      opacity: 0.92,
      roughness: 0.08,
      metalness: 0.06,
      clearcoat: 1.0,
      clearcoatRoughness: 0.04,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
    });

    this.splatterMat = new THREE.MeshPhysicalMaterial({
      map: this.materials.bloodSplatterTexture,
      transparent: true,
      opacity: 0.9,
      roughness: 0.12,
      metalness: 0.05,
      clearcoat: 0.9,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
    });
  }

  public setGoreLevel(level: GoreLevel): void {
    this.goreLevel = level;
  }

  private getMultiplier(): number {
    if (this.goreLevel === 'crazy88') return 2.6;
    if (this.goreLevel === 'brutal') return 1.5;
    return 0.7;
  }

  private pushDecal(mesh: THREE.Mesh): void {
    this.group.add(mesh);
    this.decals.push(mesh);
    while (this.decals.length > this.maxDecals) {
      const oldest = this.decals.shift()!;
      this.group.remove(oldest);
      oldest.geometry.dispose();
    }
  }

  public spawnBloodImpact(
    x: number,
    y: number,
    z: number,
    dirX: number,
    dirZ: number,
    lethal: boolean,
    heavyWeapon = false
  ): void {
    const mult = this.getMultiplier();
    const baseCount = lethal ? (heavyWeapon ? 26 : 18) : heavyWeapon ? 11 : 7;
    const count = Math.min(48, Math.round(baseCount * mult));

    for (let i = 0; i < count; i++) {
      if (this.bloodParticles.length >= this.maxBloodParticles) break;
      const isGib = lethal && this.goreLevel === 'crazy88' && i < (heavyWeapon ? 6 : 3);
      const mesh = new THREE.Mesh(
        isGib ? this.gibGeo : this.dropletGeo,
        isGib ? this.darkBloodMat : this.bloodMat
      );
      const scale = isGib ? 0.8 + Math.random() * 1.1 : 0.75 + Math.random() * 1.55;
      mesh.scale.setScalar(scale);
      mesh.position.set(x, y + (Math.random() - 0.5) * 0.35, z);
      this.group.add(mesh);

      const spread = lethal ? 1.15 : 0.65;
      const baseAngle = Math.atan2(dirZ, dirX) + (Math.random() - 0.5) * spread;
      const speed = (lethal ? 5.2 : 3.4) + Math.random() * (heavyWeapon ? 9.5 : 6.2);
      this.bloodParticles.push({
        mesh,
        vx: Math.cos(baseAngle) * speed,
        vy: 1.8 + Math.random() * (lethal ? 5.2 : 2.8),
        vz: Math.sin(baseAngle) * speed,
        life: 0,
        maxLife: 0.7 + Math.random() * 0.65,
        spawnDecalOnLand: i % (lethal ? 2 : 3) === 0,
        isGib,
        spinX: (Math.random() - 0.5) * 14,
        spinZ: (Math.random() - 0.5) * 14,
      });
    }

    // Immediate directional arterial splatter behind victim on floor
    this.spawnFloorSplatter(
      x + dirX * (0.7 + Math.random() * 0.9),
      z + dirZ * (0.7 + Math.random() * 0.9),
      Math.atan2(dirZ, dirX),
      (lethal ? 1.9 : 1.15) * Math.min(1.8, mult * 0.78)
    );

    // Expanding wet crimson pool on lethal kill
    if (lethal) {
      this.spawnExpandingPool(x, z, (1.55 + Math.random() * 0.85) * Math.min(1.7, mult * 0.75));
      // CRAZY 88 Arterial Fountain!
      if (this.goreLevel === 'crazy88' || (this.goreLevel === 'brutal' && heavyWeapon)) {
        this.fountains.push({
          x,
          z,
          dirX,
          dirZ,
          remaining: this.goreLevel === 'crazy88' ? (heavyWeapon ? 1.45 : 0.95) : 0.5,
          emitAccum: 0,
        });
      }
    }
  }

  public spawnWallBloodSplatter(x: number, z: number, nx: number, nz: number, scale = 1.4): void {
    const plane = new THREE.Mesh(new THREE.PlaneGeometry(scale, scale), this.splatterMat);
    plane.position.set(x + nx * 0.04, 1.05 + (Math.random() - 0.5) * 0.45, z + nz * 0.04);
    plane.lookAt(x + nx * 2, plane.position.y, z + nz * 2);
    plane.rotation.z = Math.random() * Math.PI * 2;
    this.pushDecal(plane);
  }

  public spawnFloorSplatter(x: number, z: number, angle: number, size: number): void {
    const plane = new THREE.Mesh(new THREE.PlaneGeometry(size, size * 0.82), this.splatterMat);
    plane.rotation.x = -Math.PI / 2;
    plane.rotation.z = -angle + (Math.random() - 0.5) * 0.4;
    const baseY = this.floorHeightFn(x, z);
    plane.position.set(x, baseY + 0.024 + Math.random() * 0.008, z);
    this.pushDecal(plane);
  }

  public spawnExpandingPool(x: number, z: number, targetScale: number): void {
    const plane = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), this.poolMat);
    plane.rotation.x = -Math.PI / 2;
    plane.rotation.z = Math.random() * Math.PI * 2;
    plane.scale.setScalar(0.2);
    const baseY = this.floorHeightFn(x, z);
    plane.position.set(x, baseY + 0.02 + Math.random() * 0.006, z);
    this.pushDecal(plane);
    this.expandingPools.push({
      mesh: plane,
      targetScale,
      currentScale: 0.2,
      growthRate: 1.15,
    });
  }

  public spawnBleedDrop(x: number, z: number): void {
    const size = 0.28 + Math.random() * 0.25;
    const plane = new THREE.Mesh(new THREE.PlaneGeometry(size, size), this.poolMat);
    plane.rotation.x = -Math.PI / 2;
    plane.rotation.z = Math.random() * Math.PI * 2;
    const px = x + (Math.random() - 0.5) * 0.2;
    const pz = z + (Math.random() - 0.5) * 0.2;
    plane.position.set(px, this.floorHeightFn(px, pz) + 0.022, pz);
    this.pushDecal(plane);
  }

  public spawnKatanaArc(x: number, z: number, yaw: number): void {
    const geo = new THREE.RingGeometry(0.85, 2.55, 24, 1, -Math.PI * 0.42, Math.PI * 0.84);
    const mat = new THREE.MeshBasicMaterial({
      color: 0xff1e38,
      transparent: true,
      opacity: 0.9,
      side: THREE.DoubleSide,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    });
    const mesh = new THREE.Mesh(geo, mat);
    mesh.rotation.x = -Math.PI / 2;
    mesh.rotation.z = -yaw + Math.PI / 2;
    mesh.position.set(x, 1.18, z);
    this.group.add(mesh);
    this.slashArcs.push({ mesh, life: 0, maxLife: 0.22 });
  }

  public spawnShellCasing(x: number, y: number, z: number, rightX: number, rightZ: number): void {
    if (this.bloodParticles.length >= this.maxBloodParticles) return;
    const mesh = new THREE.Mesh(this.casingGeo, this.brassMat);
    mesh.position.set(x, y, z);
    this.group.add(mesh);
    const speed = 2.0 + Math.random() * 1.6;
    this.bloodParticles.push({
      mesh,
      vx: rightX * speed + (Math.random() - 0.5) * 0.8,
      vy: 2.1 + Math.random() * 1.2,
      vz: rightZ * speed + (Math.random() - 0.5) * 0.8,
      life: 0,
      maxLife: 0.85,
      spawnDecalOnLand: false,
      isGib: false,
      spinX: 16 + Math.random() * 12,
      spinZ: 12 + Math.random() * 10,
    });
  }

  public spawnWallSparks(x: number, y: number, z: number, nx: number, nz: number, count = 8): void {
    for (let i = 0; i < count; i++) {
      const mesh = new THREE.Mesh(this.sparkGeo, this.sparkMat);
      mesh.position.set(x, y, z);
      const ang = Math.atan2(nz, nx) + (Math.random() - 0.5) * 1.5;
      const spd = 4.0 + Math.random() * 7.5;
      const vx = Math.cos(ang) * spd;
      const vy = 1.5 + Math.random() * 3.8;
      const vz = Math.sin(ang) * spd;
      mesh.lookAt(x + vx, y + vy, z + vz);
      this.group.add(mesh);
      this.sparks.push({ mesh, vx, vy, vz, life: 0, maxLife: 0.16 + Math.random() * 0.14 });
    }
  }

  public spawnExplosion(x: number, z: number): void {
    // Scorch decal on wet asphalt
    const scorch = new THREE.Mesh(
      new THREE.CircleGeometry(2.8, 20),
      new THREE.MeshBasicMaterial({
        color: 0x09090b,
        transparent: true,
        opacity: 0.85,
        depthWrite: false,
      })
    );
    scorch.rotation.x = -Math.PI / 2;
    scorch.position.set(x, this.floorHeightFn(x, z) + 0.028, z);
    this.pushDecal(scorch);

    // Expanding shockwave ring
    const ring = new THREE.Mesh(
      new THREE.RingGeometry(0.4, 1.0, 32),
      new THREE.MeshBasicMaterial({
        color: 0xff8c24,
        transparent: true,
        opacity: 0.95,
        side: THREE.DoubleSide,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      })
    );
    ring.rotation.x = -Math.PI / 2;
    ring.position.set(x, 0.45, z);
    this.group.add(ring);
    this.slashArcs.push({ mesh: ring, life: 0, maxLife: 0.38 });

    // Fireball sparks
    for (let i = 0; i < 34; i++) {
      const mesh = new THREE.Mesh(this.sparkGeo, this.sparkMat);
      mesh.position.set(x, 0.7, z);
      mesh.scale.set(1.8, 1.8, 2.2);
      const ang = Math.random() * Math.PI * 2;
      const spd = 6 + Math.random() * 14;
      const vx = Math.cos(ang) * spd;
      const vy = 3.5 + Math.random() * 7.5;
      const vz = Math.sin(ang) * spd;
      mesh.lookAt(x + vx, 0.7 + vy, z + vz);
      this.group.add(mesh);
      this.sparks.push({ mesh, vx, vy, vz, life: 0, maxLife: 0.35 + Math.random() * 0.25 });
    }
  }

  public update(dt: number): void {
    // Active Crazy 88 arterial fountains
    for (let i = this.fountains.length - 1; i >= 0; i--) {
      const f = this.fountains[i];
      f.remaining -= dt;
      f.emitAccum += dt;
      while (f.emitAccum > 0.045) {
        f.emitAccum -= 0.045;
        if (this.bloodParticles.length < this.maxBloodParticles) {
          const mesh = new THREE.Mesh(this.dropletGeo, this.bloodMat);
          mesh.scale.setScalar(0.85 + Math.random() * 1.15);
          mesh.position.set(f.x, 0.42, f.z);
          this.group.add(mesh);
          const ang = Math.atan2(f.dirZ, f.dirX) + (Math.random() - 0.5) * 1.2;
          const spd = 2.8 + Math.random() * 5.6;
          this.bloodParticles.push({
            mesh,
            vx: Math.cos(ang) * spd,
            vy: 3.4 + Math.random() * 3.6,
            vz: Math.sin(ang) * spd,
            life: 0,
            maxLife: 0.75,
            spawnDecalOnLand: Math.random() < 0.45,
            isGib: false,
            spinX: 0,
            spinZ: 0,
          });
        }
      }
      if (f.remaining <= 0) {
        this.fountains.splice(i, 1);
      }
    }

    // Update blood droplets, gibs & brass casings
    for (let i = this.bloodParticles.length - 1; i >= 0; i--) {
      const p = this.bloodParticles[i];
      p.life += dt;
      p.vy -= 17.5 * dt;
      p.mesh.position.x += p.vx * dt;
      p.mesh.position.y += p.vy * dt;
      p.mesh.position.z += p.vz * dt;
      p.mesh.rotation.x += p.spinX * dt;
      p.mesh.rotation.z += p.spinZ * dt;

      const groundY = this.floorHeightFn(p.mesh.position.x, p.mesh.position.z) + 0.04;
      if (p.mesh.position.y <= groundY) {
        p.mesh.position.y = groundY;
        if (p.spawnDecalOnLand) {
          p.spawnDecalOnLand = false;
          this.spawnFloorSplatter(
            p.mesh.position.x,
            p.mesh.position.z,
            Math.atan2(p.vz, p.vx),
            p.isGib ? 0.95 : 0.45 + Math.random() * 0.45
          );
        }
        p.vx *= 0.42;
        p.vz *= 0.42;
        p.vy = -p.vy * 0.25;
        if (Math.abs(p.vy) < 0.35) p.vy = 0;
      }

      if (p.life >= p.maxLife) {
        this.group.remove(p.mesh);
        this.bloodParticles.splice(i, 1);
      }
    }

    // Update expanding blood pools
    for (let i = this.expandingPools.length - 1; i >= 0; i--) {
      const ep = this.expandingPools[i];
      ep.currentScale += (ep.targetScale - ep.currentScale) * Math.min(1, dt * ep.growthRate);
      ep.mesh.scale.setScalar(ep.currentScale);
      if (ep.targetScale - ep.currentScale < 0.02) {
        this.expandingPools.splice(i, 1);
      }
    }

    // Update sparks
    for (let i = this.sparks.length - 1; i >= 0; i--) {
      const s = this.sparks[i];
      s.life += dt;
      s.vy -= 14 * dt;
      s.mesh.position.x += s.vx * dt;
      s.mesh.position.y += s.vy * dt;
      s.mesh.position.z += s.vz * dt;
      if (s.life >= s.maxLife) {
        this.group.remove(s.mesh);
        this.sparks.splice(i, 1);
      }
    }

    // Update katana slash arcs & explosion shockwaves
    for (let i = this.slashArcs.length - 1; i >= 0; i--) {
      const a = this.slashArcs[i];
      a.life += dt;
      const t = a.life / a.maxLife;
      const mat = a.mesh.material as THREE.MeshBasicMaterial;
      mat.opacity = Math.max(0, 1 - t);
      a.mesh.scale.setScalar(1 + t * 2.4);
      if (a.life >= a.maxLife) {
        this.group.remove(a.mesh);
        a.mesh.geometry.dispose();
        mat.dispose();
        this.slashArcs.splice(i, 1);
      }
    }
  }
}
