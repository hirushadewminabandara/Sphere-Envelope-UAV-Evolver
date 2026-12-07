// Three.js renderer for a decoded design. All geometry numbers (semi-axes,
// node coordinates, CG) come from MATLAB; this only draws them.
// MATLAB frame: x forward, y lateral, z up  ->  three.js: (x, z, -y).
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { STLLoader } from 'three/addons/loaders/STLLoader.js';

const toThree = (p) => new THREE.Vector3(p[0], p[2], -p[1]);
const arr = (v) => [].concat(v ?? []); // jsonencode collapses 1-element arrays to scalars
const RING_SEG = 24;
const SURF_COLOR = { aileron: 0xd95926, flap: 0x199e70, elevator: 0x3987e5, rudder: 0xd55181 };
const SURF_PARENT = { aileron: 'wing', flap: 'wing', elevator: 'htail', rudder: 'vtail' };

// Elliptic-section body: rings at each station x_i with half-axes ry_i (lateral), rz_i (vertical).
function bodyGeometry(b) {
  const x = arr(b.x), ry = arr(b.ry), rz = arr(b.rz), y0 = b.y0 || 0, z0 = b.z0 || 0;
  const pos = [], idx = [];
  for (let i = 0; i < x.length; i++) {
    for (let k = 0; k < RING_SEG; k++) {
      const t = (2 * Math.PI * k) / RING_SEG;
      pos.push(x[i], z0 + rz[i] * Math.sin(t), -(y0 + ry[i] * Math.cos(t)));
      if (i > 0) { const a = (i - 1) * RING_SEG + k, b2 = (i - 1) * RING_SEG + (k + 1) % RING_SEG; idx.push(a, b2, a + RING_SEG, b2, b2 + RING_SEG, a + RING_SEG); }
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setIndex(idx); geo.computeVertexNormals();
  return geo;
}

// Planform quad extruded +-thickness/2 along its normal; non-indexed so faces shade flat.
function panelGeometry(verts, thickness) {
  const q = verts.map(toThree);
  const n = new THREE.Vector3().subVectors(q[2], q[0]).cross(new THREE.Vector3().subVectors(q[3], q[1])).normalize().multiplyScalar(thickness / 2);
  const v = [...q.map((p) => p.clone().sub(n)), ...q.map((p) => p.clone().add(n))]; // 0-3 bottom, 4-7 top
  const faces = [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]];
  const pos = [];
  for (const [a, b, c, d] of faces) for (const i of [a, b, c, a, c, d]) pos.push(v[i].x, v[i].y, v[i].z);
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.computeVertexNormals();
  return geo;
}

export class Viewer3D {
  constructor(el) {
    this.el = el;
    this.renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
    this.renderer.setPixelRatio(window.devicePixelRatio || 1);
    el.appendChild(this.renderer.domElement);
    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x0d0d0c);
    this.camera = new THREE.PerspectiveCamera(45, 1, 0.01, 2000);
    this.camera.position.set(12, 8, 12);
    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.controls.enableDamping = true;
    this.scene.add(new THREE.HemisphereLight(0xdde8ff, 0x202020, 1.1));
    const sun = new THREE.DirectionalLight(0xffffff, 1.4); sun.position.set(5, 10, 7); this.scene.add(sun);

    this.grid = new THREE.GridHelper(40, 40, 0x444440, 0x2a2a28);
    this.scene.add(this.grid);
    this.axes = new THREE.AxesHelper(1); this.scene.add(this.axes);

    const sphere = new THREE.SphereGeometry(1, 64, 32);
    this.envelope = new THREE.Mesh(sphere, new THREE.MeshStandardMaterial({ color: 0x3987e5, transparent: true, opacity: 0.45, roughness: 0.4, metalness: 0.1, depthWrite: false }));
    this.wire = new THREE.Mesh(sphere, new THREE.MeshBasicMaterial({ color: 0x9cc4f5, wireframe: true, transparent: true, opacity: 0.12 }));
    // depthTest off + drawn last: the CG usually sits inside the fuselage/envelope and must stay visible.
    this.cg = new THREE.Mesh(new THREE.OctahedronGeometry(1), new THREE.MeshStandardMaterial({ color: 0xf2c94c, emissive: 0x6b5410, depthTest: false, transparent: true }));
    this.cg.renderOrder = 999;
    this.cb = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 8), new THREE.MeshBasicMaterial({ color: 0xf0efec }));
    this.nodes = new THREE.Group();
    // Unit box scaled per design, so update() never allocates wing geometry.
    this.wing = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial({ color: 0xcfcfcc, roughness: 0.6, metalness: 0.1 }));
    this.aircraft = new THREE.Group(); // fixed-wing layout, rebuilt per update()
    // Shared resources: created once, never disposed by update().
    const std = (color, extra = {}) => new THREE.MeshStandardMaterial({ color, roughness: 0.45, metalness: 0.25, side: THREE.DoubleSide, ...extra });
    this.mats = { structure: std(0xc9ccd3), disc: new THREE.MeshBasicMaterial({ color: 0xf0efec, transparent: true, opacity: 0.25, side: THREE.DoubleSide, depthWrite: false }),
      ring: new THREE.MeshBasicMaterial({ color: 0xf0efec, side: THREE.DoubleSide }) };
    this.meshMat = std(0xb9bdc6, { roughness: 0.6 }); // blueprint STL showcase
    for (const [k, c] of Object.entries(SURF_COLOR)) this.mats[k] = std(c, { metalness: 0.1 });
    this.discGeo = new THREE.CircleGeometry(1, 48); this.ringGeo = new THREE.RingGeometry(0.97, 1, 64);
    this.shared = new Set([...Object.values(this.mats), this.meshMat, this.discGeo, this.ringGeo]);
    this.scene.add(this.envelope, this.wire, this.cg, this.cb, this.nodes, this.wing, this.aircraft);
    this.envelope.visible = this.wire.visible = this.cg.visible = this.cb.visible = this.wing.visible = false;
    this.lastSize = 0;

    new ResizeObserver(() => this.resize()).observe(el);
    this.resize();
    const loop = () => { this.controls.update(); this.renderer.render(this.scene, this.camera); requestAnimationFrame(loop); };
    loop();
  }

  resize() {
    const w = this.el.clientWidth || 300; const h = this.el.clientHeight || 300;
    this.renderer.setSize(w, h, false);
    this.renderer.domElement.style.width = '100%'; this.renderer.domElement.style.height = '100%';
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix();
  }

  /** Fixed-wing designs carry g.layout (bodies/panels/props/cg, MATLAB frame); airships do not.
   * @param {{layout?:object,a:number,b:number,c:number,cg_m:number[],nodes_m:number[][]|number[],wing?:{span_m:number,chord_m:number,thickness_m:number}}} g */
  update(g) {
    if (!g) return;
    this.clearAircraft();
    this.hasLayout = !!g.layout;
    this.aircraft.visible = this.hasLayout;
    if (this.hasLayout) return this.updateLayout(g.layout, g.cg_m);
    const { a, b, c } = g;
    this.envelope.scale.set(a, c, b); this.wire.scale.set(a, c, b);
    const w = g.wing;
    // Wing centred at the origin: chord along MATLAB x, thickness along z, span along y.
    if (w) this.wing.scale.set(w.chord_m, w.thickness_m, w.span_m);
    this.wing.visible = !!w;
    const size = Math.max(a, b, c, w ? w.span_m / 2 : 0);
    this.size = size;
    const mk = size * 0.05;
    this.cg.position.copy(toThree(g.cg_m)); this.cg.scale.setScalar(mk * 1.2);
    this.cb.scale.setScalar(mk * 0.5);
    this.envelope.visible = this.wire.visible = this.cg.visible = this.cb.visible = this.nodes.visible = true;
    this.axes.scale.setScalar(size * 1.3);

    // jsonencode gives a flat array for a single node; normalise to n x 3.
    const raw = g.nodes_m || [];
    const nodes = Array.isArray(raw[0]) ? raw : raw.length === 3 ? [raw] : [];
    // Called every generation: free per-node GPU resources; the pod material is shared.
    this.podMat ??= new THREE.MeshStandardMaterial({ color: 0xd95926 });
    while (this.nodes.children.length) {
      this.nodes.children.pop().traverse((m) => { m.geometry?.dispose(); if (m.material && m.material !== this.podMat) m.material.dispose(); });
    }
    for (const p of nodes) {
      const v = toThree(p);
      const pod = new THREE.Mesh(new THREE.CylinderGeometry(mk * 0.7, mk * 0.7, mk * 1.6, 16), this.podMat);
      pod.position.copy(v); pod.rotation.z = Math.PI / 2; // axis along +x = thrust direction
      const arrow = new THREE.ArrowHelper(new THREE.Vector3(1, 0, 0), v, size * 0.25, 0xd95926, mk * 1.2, mk * 0.8);
      this.nodes.add(pod, arrow);
    }
    this.grid.position.y = -c * 1.15;
    if (Math.abs(size - this.lastSize) > 0.35 * Math.max(this.lastSize, 1e-6)) this.fit(size);
  }

  clearAircraft() {
    for (const o of this.aircraft.children.splice(0)) o.traverse((m) => {
      if (m.geometry && !this.shared.has(m.geometry)) m.geometry.dispose();
      if (m.material && !this.shared.has(m.material)) m.material.dispose();
    });
  }

  updateLayout(L, cgFallback) {
    this.envelope.visible = this.wire.visible = this.cb.visible = this.wing.visible = this.nodes.visible = false;
    for (const b of arr(L.bodies)) this.aircraft.add(new THREE.Mesh(bodyGeometry(b), this.mats.structure));
    const panels = arr(L.panels), parentT = {};
    for (const p of panels) parentT[p.kind] = Math.max(parentT[p.kind] || 0, p.thickness || 0);
    for (const p of panels) {
      const surf = SURF_COLOR[p.kind] !== undefined;
      // Control surfaces share the parent plane: make them poke out of it so they don't z-fight or hide inside.
      const t = surf ? 1.1 * Math.max(p.thickness || 0, parentT[SURF_PARENT[p.kind]] || 0) : p.thickness;
      this.aircraft.add(new THREE.Mesh(panelGeometry(p.verts, t || 0.01), surf ? this.mats[p.kind] : this.mats.structure));
    }
    const box = new THREE.Box3().setFromObject(this.aircraft);
    const dim = box.getSize(new THREE.Vector3());
    const size = Math.max(dim.x, dim.y, dim.z, 0.1) / 2;
    const zAxis = new THREE.Vector3(0, 0, 1);
    for (const pr of arr(L.props)) {
      const c = toThree(pr.center), q = new THREE.Quaternion().setFromUnitVectors(zAxis, toThree(pr.axis || [1, 0, 0]).normalize());
      for (const [geo, mat] of [[this.discGeo, this.mats.disc], [this.ringGeo, this.mats.ring]]) {
        const m = new THREE.Mesh(geo, mat); m.position.copy(c); m.quaternion.copy(q); m.scale.setScalar(pr.radius); this.aircraft.add(m);
      }
      this.aircraft.add(new THREE.ArrowHelper(new THREE.Vector3(1, 0, 0), c, size * 0.3, 0xd95926, size * 0.06, size * 0.035));
    }
    box.expandByObject(this.aircraft);
    this.box = box; this.size = size;
    this.cg.position.copy(toThree(L.cg || cgFallback)); this.cg.scale.setScalar(size * 0.04); this.cg.visible = true;
    this.axes.scale.setScalar(size * 0.4);
    this.grid.position.y = box.min.y - size * 0.15;
    if (Math.abs(size - this.lastSize) > 0.35 * Math.max(this.lastSize, 1e-6)) this.fit(size);
  }

  /** Load an arbitrary STL for the blueprint showcase; replaces the current design. */
  async loadMesh(url, { color = 0xb9bdc6 } = {}) {
    const token = (this.meshToken = (this.meshToken || 0) + 1);
    const geo = await new STLLoader().loadAsync(url);
    if (token !== this.meshToken) { geo.dispose(); return; } // a newer selection won
    geo.rotateX(-Math.PI / 2); // MATLAB (x fwd, y lateral, z up) -> three (x, z, -y)
    geo.computeVertexNormals();
    this.clearAircraft();
    this.envelope.visible = this.wire.visible = this.cb.visible = this.wing.visible = this.nodes.visible = false;
    this.meshMat.color.set(color);
    this.aircraft.add(new THREE.Mesh(geo, this.meshMat));
    this.aircraft.visible = true;
    const box = new THREE.Box3().setFromObject(this.aircraft);
    const dim = box.getSize(new THREE.Vector3());
    const size = Math.max(dim.x, dim.y, dim.z, 0.1) / 2;
    this.box = box; this.size = size; this.hasLayout = true;
    this.cg.visible = false;
    this.axes.scale.setScalar(size * 0.4);
    this.grid.position.y = box.min.y - size * 0.15;
    this.fit(size);
  }

  fit(size = this.size || this.lastSize || 5) {
    this.lastSize = size;
    const t = this.hasLayout && this.box ? this.box.getCenter(new THREE.Vector3()) : new THREE.Vector3();
    const d = size * (this.hasLayout ? 2.0 : 2.6);
    this.camera.position.set(t.x + d * 0.8, t.y + d * 0.55, t.z + d * 0.9);
    this.camera.near = size / 100; this.camera.far = size * 100; this.camera.updateProjectionMatrix();
    this.controls.target.copy(t); this.controls.update();
    this.grid.scale.setScalar(Math.max(size / 10, 0.1));
  }

  png() { return this.renderer.domElement.toDataURL('image/png'); }
}
