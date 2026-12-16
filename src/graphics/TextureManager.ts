import * as THREE from 'three';

export interface PBRMaterialSet {
  asphalt: THREE.MeshPhysicalMaterial;
  sidewalk: THREE.MeshStandardMaterial;
  concreteWall: THREE.MeshStandardMaterial;
  interiorFloor: THREE.MeshStandardMaterial;
  metalIndustrial: THREE.MeshStandardMaterial;
  bloodPoolTexture: THREE.CanvasTexture;
  bloodSplatterTexture: THREE.CanvasTexture;
  roadStripeTexture: THREE.CanvasTexture;
  hazardTexture: THREE.CanvasTexture;
}

function generateNormalAndRoughnessFromImage(
  img: HTMLImageElement,
  strength: number,
  wetPuddles: boolean
): { normalMap: THREE.CanvasTexture; roughnessMap: THREE.CanvasTexture } {
  const size = 512;
  const srcCanvas = document.createElement('canvas');
  srcCanvas.width = size;
  srcCanvas.height = size;
  const sctx = srcCanvas.getContext('2d')!;
  sctx.drawImage(img, 0, 0, size, size);
  const srcData = sctx.getImageData(0, 0, size, size).data;

  // Heightfield from luminance
  const height = new Float32Array(size * size);
  for (let i = 0; i < size * size; i++) {
    const r = srcData[i * 4];
    const g = srcData[i * 4 + 1];
    const b = srcData[i * 4 + 2];
    height[i] = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
  }

  // Sobel Normal Map
  const normCanvas = document.createElement('canvas');
  normCanvas.width = size;
  normCanvas.height = size;
  const nctx = normCanvas.getContext('2d')!;
  const nImg = nctx.createImageData(size, size);

  // Roughness Map (with wet specular puddles for asphalt)
  const roughCanvas = document.createElement('canvas');
  roughCanvas.width = size;
  roughCanvas.height = size;
  const rctx = roughCanvas.getContext('2d')!;
  const rImg = rctx.createImageData(size, size);

  const sampleH = (x: number, y: number) => {
    const wx = ((x % size) + size) % size;
    const wy = ((y % size) + size) % size;
    return height[wy * size + wx];
  };

  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const tl = sampleH(x - 1, y - 1);
      const t = sampleH(x, y - 1);
      const tr = sampleH(x + 1, y - 1);
      const l = sampleH(x - 1, y);
      const r = sampleH(x + 1, y);
      const bl = sampleH(x - 1, y + 1);
      const b = sampleH(x, y + 1);
      const br = sampleH(x + 1, y + 1);

      const dx = (tr + 2 * r + br - (tl + 2 * l + bl)) * strength;
      const dy = (bl + 2 * b + br - (tl + 2 * t + tr)) * strength;
      const dz = 1.0;
      const invLen = 1 / Math.sqrt(dx * dx + dy * dy + dz * dz);

      const idx = (y * size + x) * 4;
      nImg.data[idx] = Math.floor((-dx * invLen * 0.5 + 0.5) * 255);
      nImg.data[idx + 1] = Math.floor((-dy * invLen * 0.5 + 0.5) * 255);
      nImg.data[idx + 2] = Math.floor((dz * invLen * 0.5 + 0.5) * 255);
      nImg.data[idx + 3] = 255;

      const h = height[y * size + x];
      let roughVal: number;
      if (wetPuddles) {
        // Low-frequency organic puddle mask so wet asphalt gets mirror-like streetlamp reflections
        const u = (x / size) * Math.PI * 2;
        const v = (y / size) * Math.PI * 2;
        const puddleWave =
          Math.sin(u * 2 + Math.cos(v * 2)) * 0.35 +
          Math.cos(v * 3 - Math.sin(u * 2)) * 0.35 +
          Math.sin((u + v) * 2) * 0.3;
        const isPuddle = puddleWave + (0.45 - h) * 0.8 > 0.24;
        roughVal = isPuddle ? 0.06 : 0.26 + h * 0.34;
        if (isPuddle) {
          // Flatten normals inside standing puddles for crisp reflections
          nImg.data[idx] = 128;
          nImg.data[idx + 1] = 128;
          nImg.data[idx + 2] = 255;
        }
      } else {
        roughVal = 0.42 + h * 0.45;
      }

      const rv = Math.max(0, Math.min(255, Math.floor(roughVal * 255)));
      rImg.data[idx] = rv;
      rImg.data[idx + 1] = rv;
      rImg.data[idx + 2] = rv;
      rImg.data[idx + 3] = 255;
    }
  }

  nctx.putImageData(nImg, 0, 0);
  rctx.putImageData(rImg, 0, 0);

  const normalMap = new THREE.CanvasTexture(normCanvas);
  normalMap.wrapS = THREE.RepeatWrapping;
  normalMap.wrapT = THREE.RepeatWrapping;

  const roughnessMap = new THREE.CanvasTexture(roughCanvas);
  roughnessMap.wrapS = THREE.RepeatWrapping;
  roughnessMap.wrapT = THREE.RepeatWrapping;

  return { normalMap, roughnessMap };
}

function createBloodTexture(mode: 'pool' | 'splatter'): THREE.CanvasTexture {
  const size = 256;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  ctx.clearRect(0, 0, size, size);

  const cx = size / 2;
  const cy = size / 2;

  if (mode === 'pool') {
    const grad = ctx.createRadialGradient(cx, cy, 8, cx, cy, 108);
    grad.addColorStop(0, 'rgba(95, 4, 9, 0.98)');
    grad.addColorStop(0.55, 'rgba(138, 8, 15, 0.94)');
    grad.addColorStop(0.84, 'rgba(110, 6, 12, 0.72)');
    grad.addColorStop(1, 'rgba(80, 0, 6, 0)');
    ctx.fillStyle = grad;
    ctx.beginPath();
    for (let a = 0; a <= Math.PI * 2; a += 0.16) {
      const wobble = 82 + Math.sin(a * 5) * 14 + Math.cos(a * 3) * 11 + (Math.random() - 0.5) * 8;
      const px = cx + Math.cos(a) * wobble;
      const py = cy + Math.sin(a) * wobble;
      if (a === 0) ctx.moveTo(px, py);
      else ctx.lineTo(px, py);
    }
    ctx.closePath();
    ctx.fill();

    // Wet droplets around edge
    for (let i = 0; i < 24; i++) {
      const ang = Math.random() * Math.PI * 2;
      const dist = 74 + Math.random() * 44;
      const rad = 2 + Math.random() * 6;
      ctx.fillStyle = 'rgba(128, 7, 13, 0.85)';
      ctx.beginPath();
      ctx.arc(cx + Math.cos(ang) * dist, cy + Math.sin(ang) * dist, rad, 0, Math.PI * 2);
      ctx.fill();
    }
  } else {
    // High-velocity directional arterial spray
    ctx.fillStyle = 'rgba(155, 8, 16, 0.92)';
    for (let i = 0; i < 36; i++) {
      const ang = (Math.random() - 0.5) * 1.1;
      const dist = Math.random() * 110;
      const rx = 3 + Math.random() * 14;
      const ry = 2 + Math.random() * 6;
      ctx.save();
      ctx.translate(cx + Math.cos(ang) * dist * 0.85 - 24, cy + Math.sin(ang) * dist * 0.75);
      ctx.rotate(ang);
      ctx.beginPath();
      ctx.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function createRoadStripeTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 512;
  const ctx = canvas.getContext('2d')!;
  ctx.clearRect(0, 0, 256, 512);

  // Double faded amber center line with grime wear
  ctx.fillStyle = 'rgba(218, 165, 58, 0.62)';
  ctx.fillRect(114, 0, 8, 512);
  ctx.fillRect(134, 0, 8, 512);

  // Weathering patches
  ctx.globalCompositeOperation = 'destination-out';
  for (let i = 0; i < 180; i++) {
    ctx.fillStyle = `rgba(0,0,0,${Math.random() * 0.5})`;
    ctx.beginPath();
    ctx.arc(105 + Math.random() * 48, Math.random() * 512, 2 + Math.random() * 7, 0, Math.PI * 2);
    ctx.fill();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function createHazardTexture(): THREE.CanvasTexture {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 256;
  const ctx = canvas.getContext('2d')!;
  ctx.fillStyle = '#1b1d21';
  ctx.fillRect(0, 0, 256, 256);
  ctx.fillStyle = '#d98a18';
  for (let i = -256; i < 512; i += 48) {
    ctx.beginPath();
    ctx.moveTo(i, 0);
    ctx.lineTo(i + 24, 0);
    ctx.lineTo(i + 24 - 256, 256);
    ctx.lineTo(i - 256, 256);
    ctx.closePath();
    ctx.fill();
  }
  const tex = new THREE.CanvasTexture(canvas);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export async function loadPBRMaterials(renderer: THREE.WebGLRenderer): Promise<PBRMaterialSet> {
  const maxAniso = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const loader = new THREE.TextureLoader();

  const loadTex = (url: string, repeatX: number, repeatY: number): Promise<THREE.Texture> =>
    new Promise((resolve) => {
      loader.load(
        url,
        (tex) => {
          tex.wrapS = THREE.RepeatWrapping;
          tex.wrapT = THREE.RepeatWrapping;
          tex.repeat.set(repeatX, repeatY);
          tex.anisotropy = maxAniso;
          tex.colorSpace = THREE.SRGBColorSpace;
          resolve(tex);
        },
        undefined,
        () => {
          const fallback = new THREE.CanvasTexture(document.createElement('canvas'));
          resolve(fallback);
        }
      );
    });

  const [asphaltMap, concreteMap, interiorMap, metalMap] = await Promise.all([
    loadTex('/textures/asphalt.jpg', 16, 16),
    loadTex('/textures/concrete_wall.jpg', 2, 1),
    loadTex('/textures/interior_floor.jpg', 4, 4),
    loadTex('/textures/metal_industrial.jpg', 2, 2),
  ]);

  const asphaltPbr = asphaltMap.image
    ? generateNormalAndRoughnessFromImage(asphaltMap.image, 2.2, true)
    : null;
  if (asphaltPbr) {
    asphaltPbr.normalMap.repeat.set(16, 16);
    asphaltPbr.roughnessMap.repeat.set(16, 16);
    asphaltPbr.normalMap.anisotropy = maxAniso;
  }

  const concretePbr = concreteMap.image
    ? generateNormalAndRoughnessFromImage(concreteMap.image, 2.5, false)
    : null;
  if (concretePbr) {
    concretePbr.normalMap.repeat.set(2, 1);
    concretePbr.roughnessMap.repeat.set(2, 1);
  }

  const interiorPbr = interiorMap.image
    ? generateNormalAndRoughnessFromImage(interiorMap.image, 1.8, false)
    : null;
  if (interiorPbr) {
    interiorPbr.normalMap.repeat.set(4, 4);
    interiorPbr.roughnessMap.repeat.set(4, 4);
  }

  const metalPbr = metalMap.image
    ? generateNormalAndRoughnessFromImage(metalMap.image, 2.6, false)
    : null;
  if (metalPbr) {
    metalPbr.normalMap.repeat.set(2, 2);
    metalPbr.roughnessMap.repeat.set(2, 2);
  }

  // Wet rain-slicked asphalt with mirror clearcoat puddles!
  const asphalt = new THREE.MeshPhysicalMaterial({
    map: asphaltMap,
    normalMap: asphaltPbr?.normalMap ?? null,
    normalScale: new THREE.Vector2(0.85, 0.85),
    roughnessMap: asphaltPbr?.roughnessMap ?? null,
    roughness: 0.65,
    metalness: 0.14,
    clearcoat: 0.92,
    clearcoatRoughness: 0.08,
    reflectivity: 0.95,
    color: new THREE.Color(0x8c96a4),
  });

  const sidewalk = new THREE.MeshStandardMaterial({
    map: concreteMap,
    normalMap: concretePbr?.normalMap ?? null,
    roughness: 0.52,
    metalness: 0.08,
    color: new THREE.Color(0x6b737e),
  });

  const concreteWall = new THREE.MeshStandardMaterial({
    map: concreteMap,
    normalMap: concretePbr?.normalMap ?? null,
    normalScale: new THREE.Vector2(1.1, 1.1),
    roughnessMap: concretePbr?.roughnessMap ?? null,
    roughness: 0.82,
    metalness: 0.08,
    color: new THREE.Color(0x9ca5b2),
  });

  const interiorFloor = new THREE.MeshStandardMaterial({
    map: interiorMap,
    normalMap: interiorPbr?.normalMap ?? null,
    roughness: 0.42,
    metalness: 0.12,
    color: new THREE.Color(0xa6afba),
  });

  const metalIndustrial = new THREE.MeshStandardMaterial({
    map: metalMap,
    normalMap: metalPbr?.normalMap ?? null,
    roughness: 0.44,
    metalness: 0.68,
    color: new THREE.Color(0xb8c0ca),
  });

  return {
    asphalt,
    sidewalk,
    concreteWall,
    interiorFloor,
    metalIndustrial,
    bloodPoolTexture: createBloodTexture('pool'),
    bloodSplatterTexture: createBloodTexture('splatter'),
    roadStripeTexture: createRoadStripeTexture(),
    hazardTexture: createHazardTexture(),
  };
}
