// 쇼츠 샘플 "이 옷장, 절대 열지 마세요" — window.renderAt(초) 를 부르면 그 순간의 화면을 그린다.
import * as THREE from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";

const W = 1080, H = 1920;
window.DURATION = 8.2;
const CUT2 = 2.5, CUT3 = 3.6, THUD = 7.05;

// ---------- 도우미 ----------
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const ease = (t, a, b) => { const x = clamp((t - a) / (b - a)); return x * x * (3 - 2 * x); };
const lerp = (a, b, k) => a + (b - a) * k;
const pop = (t, a, d = 0.22) => { const x = clamp((t - a) / d); return x <= 0 ? 0 : 1 + 2.7 * (x - 1) ** 3 + 1.7 * (x - 1) ** 2; };
let seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;

function tex(w, h, draw, rx = 1, ry = 1) {
  const c = document.createElement("canvas"); c.width = w; c.height = h;
  draw(c.getContext("2d"), w, h);
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rx, ry);
  t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8;
  return t;
}
const woodTex = (base, rx, ry, planks = 1) => tex(512, 512, (g, w, h) => {
  const c = new THREE.Color(base);
  for (let p = 0; p < planks; p++) {
    const k = 0.86 + rnd() * 0.28, pw = w / planks;
    g.fillStyle = `#${c.clone().multiplyScalar(k).getHexString()}`; g.fillRect(p * pw, 0, pw, h);
    for (let i = 0; i < 70 / planks; i++) {
      g.strokeStyle = `rgba(${rnd() > .5 ? "20,8,0" : "255,210,160"},${0.04 + rnd() * .09})`;
      g.lineWidth = 1 + rnd() * 3; const x = p * pw + rnd() * pw, d = rnd() * 14 - 7;
      g.beginPath(); g.moveTo(x, 0); g.bezierCurveTo(x + d, h / 3, x - d, h * 2 / 3, x, h); g.stroke();
    }
    if (planks > 1) { g.fillStyle = "rgba(0,0,0,.55)"; g.fillRect(p * pw, 0, 3, h); g.fillRect(p * pw, rnd() * h, pw, 3); }
  }
}, rx, ry);

const mat = (color, o = {}) => new THREE.MeshStandardMaterial({ color, roughness: 0.6, ...o });
function box(w, h, d, m, r = 0.03, parent, x = 0, y = 0, z = 0) {
  const b = new THREE.Mesh(new RoundedBoxGeometry(w, h, d, 5, Math.min(r, w / 2.01, h / 2.01, d / 2.01)), m);
  b.position.set(x, y, z); b.castShadow = b.receiveShadow = true; parent?.add(b); return b;
}
function add(geo, m, parent, x = 0, y = 0, z = 0, shadow = true) {
  const b = new THREE.Mesh(geo, m); b.position.set(x, y, z); b.castShadow = b.receiveShadow = shadow; parent?.add(b); return b;
}

// ---------- 렌더러 ----------
const gl = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
gl.setSize(W, H, false); gl.shadowMap.enabled = true; gl.shadowMap.type = THREE.PCFShadowMap;
gl.toneMapping = THREE.ACESFilmicToneMapping; gl.toneMappingExposure = .95;
const out = document.createElement("canvas"); out.width = W; out.height = H; document.body.append(out);
const g2 = out.getContext("2d");
const small = document.createElement("canvas"); small.width = W / 4; small.height = H / 4;
const gs = small.getContext("2d");

const scene = new THREE.Scene(); scene.background = new THREE.Color(0x05060d);
scene.fog = new THREE.Fog(0x070a18, 6, 15);
const cam = new THREE.PerspectiveCamera(40, W / H, 0.05, 60);

// ---------- 방 ----------
const floor = add(new THREE.PlaneGeometry(14, 14), mat(0xffffff, { map: woodTex(0x7a4a2b, 3, 3, 6), roughness: .45 }), scene, 0, 0, 3);
floor.rotation.x = -Math.PI / 2;
const wallMat = mat(0xffffff, { roughness: .95, map: tex(256, 256, (g, w, h) => {
  g.fillStyle = "#4d5f86"; g.fillRect(0, 0, w, h); g.fillStyle = "#566a94"; g.fillRect(0, 0, w / 2, h);
  g.fillStyle = "#8494b8"; for (const [x, y] of [[64, 64], [192, 192]]) { g.beginPath(); g.arc(x, y, 9, 0, 7); g.fill(); }
}, 9, 6) });
add(new THREE.PlaneGeometry(14, 7), wallMat, scene, 0, 3.5, -1.1);
box(14, .28, .08, mat(0xb9bfd0), .02, scene, 0, .14, -1.05);
const rug = add(new THREE.CylinderGeometry(1.7, 1.7, .04, 48), mat(0xa33b4a, { roughness: 1 }), scene, -.1, .02, 2.1);
add(new THREE.CylinderGeometry(1.35, 1.35, .05, 48), mat(0xe2c08a, { roughness: 1 }), scene, -.1, .021, 2.1);
add(new THREE.CylinderGeometry(1.2, 1.2, .055, 48), mat(0xa33b4a, { roughness: 1 }), scene, -.1, .022, 2.1);
// 액자
for (const [x, y, w, h, c] of [[-1.95, 2.75, .62, .8, 0x7fb2d6], [-1.85, 1.85, .5, .5, 0xe6b35a]]) {
  box(w, h, .06, mat(0x3a2415), .02, scene, x, y, -1.05); box(w - .13, h - .13, .03, mat(c), .01, scene, x, y, -1.01);
}
// 협탁과 곰인형
const night = mat(0xffffff, { map: woodTex(0x8a5a36, 1, 1) });
box(.95, .85, .7, night, .04, scene, 2.05, .43, -.6);
box(.75, .3, .05, mat(0x9d6a42), .02, scene, 2.05, .55, -.23); add(new THREE.SphereGeometry(.04, 16, 16), mat(0xd9a531, { metalness: .8, roughness: .3 }), scene, 2.05, .55, -.18);
const bear = new THREE.Group(); bear.position.set(2.0, .86, -.5); bear.rotation.y = -.35; scene.add(bear);
const fur = mat(0xb07a4a, { roughness: 1 });
add(new THREE.SphereGeometry(.2, 24, 24), fur, bear, 0, .18, 0); add(new THREE.SphereGeometry(.17, 24, 24), fur, bear, 0, .47, 0);
for (const s of [-1, 1]) {
  add(new THREE.SphereGeometry(.065, 16, 16), fur, bear, s * .13, .61, 0); add(new THREE.SphereGeometry(.08, 16, 16), fur, bear, s * .13, .06, .15);
  add(new THREE.SphereGeometry(.07, 16, 16), fur, bear, s * .2, .24, .07); add(new THREE.SphereGeometry(.02, 12, 12), mat(0x111111, { roughness: .2 }), bear, s * .06, .5, .155);
}
add(new THREE.SphereGeometry(.06, 16, 16), mat(0xe0b98a), bear, 0, .43, .14);

// ---------- 옷장 (앞면이 z=0) ----------
const ward = new THREE.Group(); scene.add(ward);
const wood = mat(0xffffff, { map: woodTex(0x7d4524, 1, 1), roughness: .5 });
const inner = mat(0xffffff, { map: woodTex(0x5a3420, 1, 1, 4), roughness: .8 });
const trim = mat(0x9c5d33, { roughness: .45 });
const brass = mat(0xe0ac3c, { metalness: .85, roughness: .28 });
const WW = 2.3, WH = 3.1, WD = 1.0, Y0 = .22;
box(WW, WH, .06, inner, .01, ward, 0, Y0 + WH / 2, -WD);
for (const s of [-1, 1]) box(.08, WH, WD, wood, .02, ward, s * WW / 2, Y0 + WH / 2, -WD / 2);
box(WW, .1, WD, inner, .02, ward, 0, Y0, -WD / 2); box(WW, .1, WD, wood, .02, ward, 0, Y0 + WH, -WD / 2);
box(WW + .28, .18, WD + .2, trim, .05, ward, 0, Y0 + WH + .1, -WD / 2 + .03);
box(WW + .16, .22, WD + .1, trim, .04, ward, 0, .13, -WD / 2 + .02);
const doors = [];
for (const s of [-1, 1]) {
  const piv = new THREE.Group(); piv.position.set(s * WW / 2, Y0 + .06, 0); ward.add(piv);
  const dw = WW / 2 - .01, cx = -s * dw / 2, dh = WH - .1;
  box(dw, dh, .07, wood, .02, piv, cx, dh / 2, 0);
  for (const [y, h] of [[dh * .29, dh * .46], [dh * .76, dh * .38]]) {
    box(dw - .22, h, .05, trim, .03, piv, cx, y, .025); box(dw - .34, h - .12, .05, wood, .03, piv, cx, y, .04);
  }
  add(new THREE.SphereGeometry(.055, 24, 24), brass, piv, -s * (dw - .08), dh * .5, .09);
  doors.push(piv);
}
const setDoors = (l, r) => { doors[0].rotation.y = -l; doors[1].rotation.y = r; };
// 걸린 옷
const rod = add(new THREE.CylinderGeometry(.025, .025, WW, 12), brass, ward, 0, 2.95, -.62); rod.rotation.z = Math.PI / 2;
const clothes = [];
[[-.98, 0xc94f5d], [-.8, 0x3f7fb5], [-.62, 0xe3b04b], [.66, 0x6fa86a], [.83, 0x8b62b0], [1.0, 0xd97b45]].forEach(([x, c], i) => {
  const p = new THREE.Group(); p.position.set(x, 2.95, -.6); ward.add(p);
  const m = mat(c, { roughness: 1 });
  box(.13, 1.35 + (i % 3) * .15, .62, m, .06, p, 0, -.85, 0); box(.11, .5, .2, m, .05, p, 0, -.5, .36).rotation.x = -.18;
  clothes.push(p);
});

// ---------- 주인공: 줄무늬 옷에 초록 모자를 쓴 꼬마 도둑 ----------
const thief = new THREE.Group(); ward.add(thief);
const skin = mat(0xe39a62, { roughness: .7 });
const stripe = mat(0xffffff, { roughness: .9, map: tex(64, 256, (g, w, h) => { for (let i = 0; i < 6; i++) { g.fillStyle = i % 2 ? "#23242e" : "#f1efe8"; g.fillRect(0, i * h / 6, w, h / 6 + 1); } }) });
const knit = mat(0xffffff, { roughness: 1, map: tex(128, 128, (g, w, h) => { g.fillStyle = "#2f9e6a"; g.fillRect(0, 0, w, h); g.fillStyle = "#26875a"; for (let x = 0; x < w; x += 16) g.fillRect(x, 0, 6, h); }, 3, 1) });
const knitRoll = mat(0x43c088, { roughness: 1 });
box(.62, .72, .36, stripe, .1, thief, 0, 1.3, 0);
for (const s of [-1, 1]) box(.28, .8, .32, mat(0x35507e, { roughness: .9 }), .07, thief, s * .16, .55, 0);
const head = new THREE.Group(); head.position.set(0, 1.68, 0); thief.add(head);
box(.7, .64, .6, skin, .22, head, 0, .34, 0);
box(.72, .33, .62, mat(0x1b1c26, { roughness: .85 }), .13, head, 0, .365, 0);           // 도둑 눈가리개
box(.76, .3, .66, knit, .15, head, 0, .68, 0); box(.8, .14, .7, knitRoll, .07, head, 0, .56, 0);
add(new THREE.SphereGeometry(.11, 20, 20), mat(0xf4f1e6, { roughness: 1 }), head, 0, .88, 0);
for (const s of [-1, 1]) add(new THREE.SphereGeometry(.07, 16, 16), skin, head, s * .355, .28, 0);
const eyes = [];
for (const s of [-1, 1]) {
  const e = new THREE.Group(); e.position.set(s * .15, .37, .305); head.add(e);
  const white = add(new THREE.SphereGeometry(.115, 32, 32), new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: .25, emissive: 0xffffff, emissiveIntensity: .25 }), e, 0, 0, 0, false);
  white.scale.set(1, 1.12, .35);
  const pupil = new THREE.Group(); e.add(pupil);
  const iris = add(new THREE.SphereGeometry(.064, 24, 24), new THREE.MeshStandardMaterial({ color: 0x0b0b12, roughness: .15 }), pupil, 0, 0, 0, false); iris.scale.set(1, 1.1, .25);
  add(new THREE.SphereGeometry(.024, 12, 12), new THREE.MeshBasicMaterial({ color: 0xffffff }), pupil, .025, .034, .016, false);
  add(new THREE.SphereGeometry(.011, 12, 12), new THREE.MeshBasicMaterial({ color: 0xffffff }), pupil, -.026, -.03, .016, false);
  const brow = box(.17, .04, .05, mat(0x2a1a12), .018, head, s * .16, .53, .345);
  eyes.push({ s, e, white, pupil, brow });
}
// 입: 씩 웃는 입 / 놀란 입
const dark = new THREE.MeshStandardMaterial({ color: 0x5a1a1e, roughness: .6 });
const smile = add(new THREE.TorusGeometry(.085, .015, 12, 32, Math.PI * .8), dark, head, .02, .19, .3, false); smile.rotation.z = Math.PI * 1.13;
const gasp = add(new THREE.SphereGeometry(.05, 24, 24), dark, head, 0, .145, .298, false); gasp.scale.set(1, 1.3, .3);
for (const s of [-1, 1]) { const b = add(new THREE.SphereGeometry(.05, 16, 16), new THREE.MeshStandardMaterial({ color: 0xf08a7c, roughness: 1 }), head, s * .245, .2, .268, false); b.scale.set(1, .6, .3); }
const arms = [-1, 1].map(s => {
  const a = new THREE.Group(); a.position.set(s * .4, 1.56, .02); thief.add(a);
  box(.21, .5, .23, stripe, .08, a, 0, -.2, 0); box(.2, .2, .22, skin, .08, a, 0, -.5, 0); return a;
});
const FACE = 1.68 + .37;

// ---------- 코인 ----------
const gold = new THREE.MeshStandardMaterial({ color: 0xffc62e, metalness: .55, roughness: .25, emissive: 0xff9a00, emissiveIntensity: .45 });
const goldIn = new THREE.MeshStandardMaterial({ color: 0xffde6b, metalness: .5, roughness: .3, emissive: 0xffa200, emissiveIntensity: .5 });
const COINS = [5.0, 5.4, 5.8, 6.15, 6.5].map((t0, i) => {
  const c = new THREE.Group(); scene.add(c);
  add(new THREE.CylinderGeometry(.14, .14, .045, 40), gold, c).rotation.x = Math.PI / 2;
  add(new THREE.CylinderGeometry(.1, .1, .055, 40), goldIn, c).rotation.x = Math.PI / 2;
  return { c, t0, x: [-.42, .46, -.28, .4, -.45][i], label: [100, 200, 300, 400, 500][i] };
});

// ---------- 조명 ----------
const hemi = new THREE.HemisphereLight(0x5a78c8, 0x1a120c, .5); scene.add(hemi);
const spot = (c, i, a, p, target, pen = .5) => {
  const l = new THREE.SpotLight(c, i, 30, a, pen, 1.2); l.position.set(...p); l.target.position.set(...target);
  l.castShadow = true; l.shadow.mapSize.set(2048, 2048); l.shadow.bias = -.0006; l.shadow.normalBias = .02; l.shadow.radius = 4;
  scene.add(l, l.target); return l;
};
const moon = spot(0x8fb4ff, 60, .5, [4.4, 4.7, 5.2], [-.2, 1.5, 0], .35);
const slit = spot(0xa9c4ff, 22, .5, [-.6, 2.5, 4], [.2, 2, -.5], .6);
const eyeGlow = new THREE.PointLight(0xffe9c0, 0, 1.6, 1.6); scene.add(eyeGlow);
const warm = new THREE.PointLight(0xffb347, 0, 4, 1.4); scene.add(warm);
const fill = new THREE.PointLight(0x7fa0ff, 0, 5, 1.2); scene.add(fill);
const danger = spot(0xffc27a, 0, .6, [.8, 2.6, 5], [0, 1.9, -.5], .4);
// 창문 살 그림자
const bars = new THREE.Group(); bars.position.set(3.32, 3.95, 3.98); scene.add(bars); bars.lookAt(4.4, 4.7, 5.2);
box(.03, 1.6, .02, mat(0x111111), .005, bars); box(1.6, .03, .02, mat(0x111111), .005, bars);
bars.children.forEach(b => { b.material = b.material.clone(); b.material.colorWrite = false; b.material.depthWrite = false; });
// 달빛 줄기와 먼지
const beamMat = new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, fog: false,
  map: tex(256, 256, (g, w, h) => { const a = g.createLinearGradient(0, 0, w, 0); a.addColorStop(0, "#000"); a.addColorStop(.5, "#38508c"); a.addColorStop(1, "#000"); g.fillStyle = a; g.fillRect(0, 0, w, h); const b = g.createLinearGradient(0, 0, 0, h); b.addColorStop(0, "rgba(0,0,0,0)"); b.addColorStop(1, "#000"); g.fillStyle = b; g.fillRect(0, 0, w, h); }) });
const beams = [[1.7, .2], [1.15, .5]].map(([x, z]) => { const b = add(new THREE.PlaneGeometry(1, 5.6), beamMat, scene, x, 2.5, .6 + z, false); b.rotation.z = -.62; return b; });
const dustGeo = new THREE.BufferGeometry(); const D = 130, dp = Array.from({ length: D }, () => [rnd() * 4 - 2.4, rnd() * 3.6, rnd() * 3, rnd() * 6]);
dustGeo.setAttribute("position", new THREE.BufferAttribute(new Float32Array(D * 3), 3));
const dust = new THREE.Points(dustGeo, new THREE.PointsMaterial({ color: 0xbfd2ff, size: .022, transparent: true, opacity: .55, depthWrite: false, blending: THREE.AdditiveBlending,
  map: tex(32, 32, g => { const r = g.createRadialGradient(16, 16, 0, 16, 16, 16); r.addColorStop(0, "#fff"); r.addColorStop(1, "#000"); g.fillStyle = r; g.fillRect(0, 0, 32, 32); }) }));
scene.add(dust);

// ---------- 움직임 ----------
function face({ lookX = 0, lookY = 0, blink = 0, wide = 0, mouth = "smile", brow = 0, glow = .12 }) {
  for (const { s, e, white, pupil, brow: b } of eyes) {
    const k = 1 + wide * .2, open = Math.max(.06, 1 - blink);
    e.scale.set(k, k * open, 1); white.material.emissiveIntensity = glow;
    pupil.position.set(lookX * .042, lookY * .04, .037); pupil.scale.setScalar(1 - wide * .28);
    b.position.y = .545 + wide * .055 + brow * (s > 0 ? .035 : 0); b.rotation.z = s * (-.12 + wide * -.12);
  }
  smile.visible = mouth === "smile"; gasp.visible = mouth === "gasp";
}
const blinkAt = (t, ...ts) => Math.max(0, ...ts.map(b => 1 - Math.abs(t - b) / .08));
function shot(px, py, pz, tx, ty, tz, fov, roll = 0) { cam.position.set(px, py, pz); cam.fov = fov; cam.updateProjectionMatrix(); cam.lookAt(tx, ty, tz); cam.rotateZ(roll); }

function pose(t) {
  COINS.forEach(o => o.c.visible = false); beams.forEach(b => b.visible = t < CUT3);
  warm.intensity = fill.intensity = danger.intensity = 0; slit.intensity = 0; moon.intensity = 75; hemi.intensity = t < CUT2 ? .16 : t < CUT3 ? .3 : .5; eyeGlow.intensity = 0;
  arms.forEach((a, i) => a.rotation.set(0, 0, (i ? 1 : -1) * .1)); thief.rotation.set(0, 0, 0); head.rotation.set(0, 0, 0);
  clothes.forEach((c, i) => c.rotation.x = Math.sin(t * 1.4 + i) * .02);
  dp.forEach(([x, y, z, p], i) => dustGeo.attributes.position.setXYZ(i, x + Math.sin(t * .5 + p) * .15, (y + t * .06) % 3.6, z + Math.cos(t * .4 + p) * .1));
  dustGeo.attributes.position.needsUpdate = true;

  if (t < CUT2) {                       // 1. 어두운 방, 문틈의 눈
    const k = ease(t, -.6, CUT2 + .3);
    thief.position.set(.3, .14, -.52); thief.rotation.y = -.22;
    setDoors(.05, .56 + ease(t, 1.3, 2.2) * .07);
    face({ lookX: lerp(-.9, .9, ease(t, .75, .95)) - ease(t, 1.6, 1.8) * 1.2, blink: blinkAt(t, .6, 1.95), glow: .75 });
    eyeGlow.position.set(.2, FACE + .1, .3); eyeGlow.intensity = .03;
    shot(lerp(-1.75, -1.05, k), lerp(1.75, 1.95, k), lerp(7.0, 4.1, k), lerp(.05, .2, k), lerp(1.72, 1.98, k), 0, 38, Math.sin(t) * .006);
  } else if (t < CUT3) {                // 2. 눈 클로즈업
    const u = t - CUT2;
    thief.position.set(.3, .14, -.52); thief.rotation.y = -.3; setDoors(.05, .66 + u * .12);
    face({ lookX: lerp(.9, -.75, ease(u, .3, .42)), blink: blinkAt(u, .3, .82), wide: .1, glow: .6 });
    eyeGlow.position.set(.1, FACE + .15, .25); eyeGlow.intensity = .22;
    shot(-.68 + u * .04, FACE + .1, 1.85 - u * .18, .24, FACE + .12, -.3, 34, -.05);
  } else {                              // 3. 옷장 안
    const u = t - CUT3, scare = ease(t, THUD, THUD + .1);
    thief.position.set(0, .14 - scare * .1, -.5); setDoors(1.9, 1.9);
    head.rotation.z = Math.sin(t * 2.2) * .035 * (1 - scare); head.rotation.y = lerp(-.12, .1, ease(t, 4.6, 5.0)) * (1 - scare);
    thief.position.y += Math.abs(Math.sin(t * 5)) * .015 * ease(t, 4.9, 5.1) * (1 - scare);
    // "쉿" 손짓 → 코인을 받는 손 → 깜짝
    const shh = ease(u, .12, .4) * (1 - ease(t, 4.65, 4.9)), hands = ease(t, 4.7, 5.0) * (1 - scare);
    arms[1].rotation.set(-2.2 * shh - 1.15 * hands - 2.3 * scare, 0, .1 - .72 * shh + .1 * hands - .28 * scare);
    arms[0].rotation.set(-1.15 * hands - 2.3 * scare, 0, -.1 - .1 * hands + .28 * scare);
    const follow = Math.sin((t - 5) * 5) * .7 * hands;
    face({ lookX: follow, lookY: hands * .25, blink: blinkAt(t, 4.5, 5.7), wide: scare, mouth: scare > .3 ? "gasp" : "smile", brow: 1 - scare });
    moon.intensity = 6; slit.intensity = 5;
    fill.position.set(-1.0, 2.6, 1.3); fill.intensity = 1.7;
    warm.position.set(.1, 1.5, .75); warm.intensity = .9 + hands * 1.1 - scare * 1.1;
    danger.intensity = scare * 34; danger.position.x = lerp(3.5, .5, ease(t, THUD, THUD + .5));
    const sh = scare * Math.exp(-(t - THUD) * 5) * .05, zoom = ease(t, CUT3 - .3, THUD) * .3 + ease(t, THUD, THUD + .18) * .55;
    shot(Math.sin(t * 90) * sh, 2.02 + Math.cos(t * 77) * sh, 3.35 - zoom, 0, 1.86 + scare * .08, -.5, 40, scare * .05);
    for (const o of COINS) {
      const a = t - o.t0; if (a < 0 || a > 1.25) continue;
      o.c.visible = true; o.c.position.set(o.x, 1.3 + 1.25 * (1 - (1 - clamp(a / 1.0)) ** 2.2), .12);
      o.c.rotation.y = a * 9; o.c.scale.setScalar(pop(a, 0, .2) * (1 - ease(a, 1.0, 1.25)) + .001);
    }
  }
}

// ---------- 자막 ----------
const FONT = "'Black Han Sans','Malgun Gothic'";
function text(s, x, y, size, color, scale = 1, stroke = .2) {
  if (scale <= 0) return;
  g2.save(); g2.translate(x, y); g2.scale(scale, scale); g2.font = `${size}px ${FONT}`; g2.textAlign = "center"; g2.textBaseline = "middle"; g2.lineJoin = "round";
  g2.shadowColor = "rgba(0,0,0,.6)"; g2.shadowBlur = 24; g2.shadowOffsetY = 8;
  g2.strokeStyle = "#0a0a10"; g2.lineWidth = size * stroke; g2.strokeText(s, 0, 0); g2.shadowColor = "transparent"; g2.fillStyle = color; g2.fillText(s, 0, 0); g2.restore();
}
// [시작, 끝, 윗줄, 아랫줄, 아랫줄 시작]
const CAPS = [[-1, 2.5, "이 옷장,", "절대 열지 마세요", -1], [2.65, 3.6, "사실…", "", 0], [3.6, 4.85, "안에 제가", "있거든요", 3.95], [4.9, 7.0, "숨어만 있어도", "돈이 들어와요", 6.2]];

window.renderAt = t => {
  pose(t); gl.render(scene, cam);
  g2.globalCompositeOperation = "source-over"; g2.filter = "none"; g2.drawImage(gl.domElement, 0, 0);
  // 빛 번짐
  gs.filter = "brightness(.85) contrast(1.7) blur(7px)"; gs.drawImage(gl.domElement, 0, 0, W / 4, H / 4);
  g2.globalCompositeOperation = "lighter"; g2.globalAlpha = .26; g2.drawImage(small, 0, 0, W, H); g2.globalAlpha = 1; g2.globalCompositeOperation = "source-over";
  const v = g2.createRadialGradient(W / 2, H * .47, H * .22, W / 2, H * .47, H * .66); v.addColorStop(0, "rgba(0,0,6,0)"); v.addColorStop(1, "rgba(0,0,6,.8)"); g2.fillStyle = v; g2.fillRect(0, 0, W, H);
  // 코인 숫자
  for (const o of COINS) { const a = t - o.t0; if (a < 0 || a > 1.1 || t > THUD) continue; const p = o.c.position.clone().project(cam);
    g2.globalAlpha = 1 - ease(a, .8, 1.1); text(`+${o.label}`, (p.x * .5 + .5) * W, (-p.y * .5 + .5) * H - 105, 78, "#ffe14d", pop(a, .05, .2)); g2.globalAlpha = 1; }
  for (const [a, b, l1, l2, t2] of CAPS) if (t >= a && t < b) {
    text(l1, W / 2, l2 ? 1290 : 1425, 116, "#fff", pop(t, a, .18)); if (l2) text(l2, W / 2, 1425, 132, "#ffd92e", pop(t, t2, .18));
  }
  if (t >= THUD + .12) text("쿵!", 540, 235, 250, "#ff3b30", pop(t, THUD + .12, .15));
  if (t >= CUT2 && t < CUT2 + .07 || t >= CUT3 && t < CUT3 + .07) { g2.fillStyle = "rgba(255,255,255,.16)"; g2.fillRect(0, 0, W, H); }
};
await document.fonts.load(`100px ${FONT}`, "이 옷장,절대열지마세요사실…안에제가있거든숨어만있도돈들와쿵!+0123456789");
renderAt(+new URLSearchParams(location.search).get("t") || 0);
window.ready = true;
