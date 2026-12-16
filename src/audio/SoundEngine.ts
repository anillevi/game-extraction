import type { WeaponId } from '../types/game';

export class SoundEngine {
  private ctx: AudioContext | null = null;
  private masterGain: GainNode | null = null;
  private noiseBuffer: AudioBuffer | null = null;
  private ambienceGain: GainNode | null = null;
  private rainSource: AudioBufferSourceNode | null = null;
  private droneOsc: OscillatorNode | null = null;
  private volume = 0.72;
  private muted = false;

  public unlock(): void {
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      this.ctx = new AudioCtx();
      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.value = this.muted ? 0 : this.volume;
      this.masterGain.connect(this.ctx.destination);
      this.noiseBuffer = this.createNoiseBuffer(2.0);
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
  }

  public setVolume(vol: number, muted: boolean): void {
    this.volume = Math.max(0, Math.min(1, vol));
    this.muted = muted;
    if (this.masterGain && this.ctx) {
      this.masterGain.gain.setTargetAtTime(this.muted ? 0 : this.volume, this.ctx.currentTime, 0.04);
    }
  }

  private createNoiseBuffer(durationSec: number): AudioBuffer {
    const ctx = this.ctx!;
    const length = Math.floor(ctx.sampleRate * durationSec);
    const buffer = ctx.createBuffer(1, length, ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < length; i++) {
      data[i] = Math.random() * 2 - 1;
    }
    return buffer;
  }

  public startAmbience(): void {
    this.unlock();
    if (!this.ctx || !this.masterGain || !this.noiseBuffer || this.rainSource) return;

    this.ambienceGain = this.ctx.createGain();
    this.ambienceGain.gain.value = 0.14;
    this.ambienceGain.connect(this.masterGain);

    // Rain noise
    const rain = this.ctx.createBufferSource();
    rain.buffer = this.noiseBuffer;
    rain.loop = true;

    const bp = this.ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.value = 1850;
    bp.Q.value = 0.55;

    const lp = this.ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.value = 4200;

    rain.connect(bp);
    bp.connect(lp);
    lp.connect(this.ambienceGain);
    rain.start();
    this.rainSource = rain;

    // Deep brooding urban tension sub-drone
    const drone = this.ctx.createOscillator();
    drone.type = 'sawtooth';
    drone.frequency.value = 44;

    const droneFilter = this.ctx.createBiquadFilter();
    droneFilter.type = 'lowpass';
    droneFilter.frequency.value = 115;

    const droneGain = this.ctx.createGain();
    droneGain.gain.value = 0.18;

    drone.connect(droneFilter);
    droneFilter.connect(droneGain);
    droneGain.connect(this.ambienceGain);
    drone.start();
    this.droneOsc = drone;
  }

  public stopAmbience(): void {
    try {
      this.rainSource?.stop();
      this.droneOsc?.stop();
    } catch {
      // ignore
    }
    this.rainSource = null;
    this.droneOsc = null;
  }

  public playGunshot(weaponId: WeaponId, distanceAttenuation = 1.0): void {
    if (!this.ctx || !this.masterGain || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;
    const gainScale = Math.max(0.05, Math.min(1, distanceAttenuation));

    const profiles: Record<WeaponId, { freq: number; decay: number; pitch: number; punch: number; tail: number }> = {
      m4a1: { freq: 1450, decay: 0.085, pitch: 120, punch: 0.48, tail: 0.15 },
      mp7: { freq: 2100, decay: 0.065, pitch: 165, punch: 0.36, tail: 0.11 },
      spas12: { freq: 720, decay: 0.24, pitch: 68, punch: 0.85, tail: 0.36 },
      mk18: { freq: 1100, decay: 0.14, pitch: 88, punch: 0.68, tail: 0.26 },
      deagle: { freq: 1350, decay: 0.13, pitch: 108, punch: 0.62, tail: 0.22 },
    };
    const p = profiles[weaponId];

    // Crack noise burst
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;

    const filter = this.ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(p.freq * (0.94 + Math.random() * 0.12), now);
    filter.Q.value = weaponId === 'm4a1' ? 1.3 : 0.7;

    const env = this.ctx.createGain();
    env.gain.setValueAtTime(p.punch * gainScale, now);
    env.gain.exponentialRampToValueAtTime(0.001, now + p.decay + p.tail);

    src.connect(filter);
    filter.connect(env);
    env.connect(this.masterGain);
    src.start(now);
    src.stop(now + p.decay + p.tail + 0.02);

    // Low-end muzzle thump
    const osc = this.ctx.createOscillator();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(p.pitch, now);
    osc.frequency.exponentialRampToValueAtTime(28, now + p.decay);

    const oscGain = this.ctx.createGain();
    oscGain.gain.setValueAtTime(p.punch * 0.85 * gainScale, now);
    oscGain.gain.exponentialRampToValueAtTime(0.001, now + p.decay);

    osc.connect(oscGain);
    oscGain.connect(this.masterGain);
    osc.start(now);
    osc.stop(now + p.decay + 0.02);
  }

  public playFleshImpact(brutal = false): void {
    if (!this.ctx || !this.masterGain || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;

    // Wet splat transient
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;

    const filter = this.ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(brutal ? 920 : 680, now);
    filter.frequency.exponentialRampToValueAtTime(240, now + (brutal ? 0.2 : 0.11));
    filter.Q.value = 1.9;

    const env = this.ctx.createGain();
    env.gain.setValueAtTime(brutal ? 0.52 : 0.3, now);
    env.gain.exponentialRampToValueAtTime(0.001, now + (brutal ? 0.22 : 0.12));

    src.connect(filter);
    filter.connect(env);
    env.connect(this.masterGain);
    src.start(now);
    src.stop(now + 0.24);

    if (brutal) {
      // Visceral arterial burst hiss
      const spray = this.ctx.createBufferSource();
      spray.buffer = this.noiseBuffer;
      const hp = this.ctx.createBiquadFilter();
      hp.type = 'highpass';
      hp.frequency.value = 2400;
      const sg = this.ctx.createGain();
      sg.gain.setValueAtTime(0.24, now + 0.015);
      sg.gain.exponentialRampToValueAtTime(0.001, now + 0.28);
      spray.connect(hp);
      hp.connect(sg);
      sg.connect(this.masterGain);
      spray.start(now + 0.015);
      spray.stop(now + 0.3);
    }
  }

  public playKatanaSlash(): void {
    if (!this.ctx || !this.masterGain || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;

    // Blade air whoosh
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;
    const bp = this.ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.setValueAtTime(420, now);
    bp.frequency.exponentialRampToValueAtTime(2600, now + 0.09);
    bp.frequency.exponentialRampToValueAtTime(600, now + 0.2);
    bp.Q.value = 2.4;

    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.01, now);
    g.gain.linearRampToValueAtTime(0.45, now + 0.07);
    g.gain.exponentialRampToValueAtTime(0.001, now + 0.22);

    src.connect(bp);
    bp.connect(g);
    g.connect(this.masterGain);
    src.start(now);
    src.stop(now + 0.24);

    // Metallic ring
    const ring = this.ctx.createOscillator();
    ring.type = 'sine';
    ring.frequency.setValueAtTime(3100, now);
    ring.frequency.exponentialRampToValueAtTime(2150, now + 0.16);
    const rg = this.ctx.createGain();
    rg.gain.setValueAtTime(0.14, now);
    rg.gain.exponentialRampToValueAtTime(0.001, now + 0.18);
    ring.connect(rg);
    rg.connect(this.masterGain);
    ring.start(now);
    ring.stop(now + 0.2);
  }

  public playExplosion(): void {
    if (!this.ctx || !this.masterGain || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;

    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;
    const lp = this.ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(980, now);
    lp.frequency.exponentialRampToValueAtTime(95, now + 0.85);

    const env = this.ctx.createGain();
    env.gain.setValueAtTime(0.95, now);
    env.gain.exponentialRampToValueAtTime(0.001, now + 0.95);

    src.connect(lp);
    lp.connect(env);
    env.connect(this.masterGain);
    src.start(now);
    src.stop(now + 1.0);

    const sub = this.ctx.createOscillator();
    sub.type = 'sine';
    sub.frequency.setValueAtTime(84, now);
    sub.frequency.exponentialRampToValueAtTime(22, now + 0.65);
    const sg = this.ctx.createGain();
    sg.gain.setValueAtTime(0.9, now);
    sg.gain.exponentialRampToValueAtTime(0.001, now + 0.7);
    sub.connect(sg);
    sg.connect(this.masterGain);
    sub.start(now);
    sub.stop(now + 0.72);
  }

  public playFootstep(indoors: boolean, sprinting: boolean): void {
    if (!this.ctx || !this.masterGain || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;

    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;
    const bp = this.ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.value = indoors ? 520 : 1280;
    bp.Q.value = indoors ? 1.8 : 0.8;

    const g = this.ctx.createGain();
    const vol = sprinting ? 0.14 : 0.08;
    g.gain.setValueAtTime(vol, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + (indoors ? 0.055 : 0.095));

    src.connect(bp);
    bp.connect(g);
    g.connect(this.masterGain);
    src.start(now);
    src.stop(now + 0.11);
  }

  public playReload(stage: 'start' | 'done'): void {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    osc.type = 'square';
    osc.frequency.setValueAtTime(stage === 'start' ? 320 : 620, now);
    osc.frequency.exponentialRampToValueAtTime(stage === 'start' ? 180 : 940, now + 0.07);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.14, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + 0.08);
    osc.connect(g);
    g.connect(this.masterGain);
    osc.start(now);
    osc.stop(now + 0.09);
  }

  public playUiClick(pitch = 680): void {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(pitch, now);
    osc.frequency.exponentialRampToValueAtTime(pitch * 0.6, now + 0.045);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.12, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + 0.05);
    osc.connect(g);
    g.connect(this.masterGain);
    osc.start(now);
    osc.stop(now + 0.06);
  }

  public playLootPickup(): void {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    [520, 780].forEach((freq, i) => {
      const osc = this.ctx!.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, now + i * 0.055);
      const g = this.ctx!.createGain();
      g.gain.setValueAtTime(0.12, now + i * 0.055);
      g.gain.exponentialRampToValueAtTime(0.001, now + i * 0.055 + 0.09);
      osc.connect(g);
      g.connect(this.masterGain!);
      osc.start(now + i * 0.055);
      osc.stop(now + i * 0.055 + 0.1);
    });
  }

  public playHealComplete(): void {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    [440, 554, 659].forEach((freq, i) => {
      const osc = this.ctx!.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, now + i * 0.06);
      const g = this.ctx!.createGain();
      g.gain.setValueAtTime(0.11, now + i * 0.06);
      g.gain.exponentialRampToValueAtTime(0.001, now + i * 0.06 + 0.16);
      osc.connect(g);
      g.connect(this.masterGain!);
      osc.start(now + i * 0.06);
      osc.stop(now + i * 0.06 + 0.18);
    });
  }

  public playExtractPing(): void {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(880, now);
    osc.frequency.setValueAtTime(1174, now + 0.08);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.14, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
    osc.connect(g);
    g.connect(this.masterGain);
    osc.start(now);
    osc.stop(now + 0.24);
  }
}
