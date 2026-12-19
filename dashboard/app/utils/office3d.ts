// Office 3D: the office drawn as a small 3D floor where every agent is a
// character at a desk. Each project is a room; an agent walks to its desk and
// types while it has a running job, raises a "!" when a job waits for a person,
// and drifts to the lounge when idle. Plain three.js, no assets: everything is
// built from boxes, cylinders and spheres so it loads offline.
import * as THREE from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js'
import { CSS2DObject, CSS2DRenderer } from 'three/examples/jsm/renderers/CSS2DRenderer.js'

export type AgentState = 'idle' | 'working' | 'waiting' | 'paused'

export interface OfficeAgent {
  id: string
  name: string
  role: string
  color: string // avatar colour ('' = picked from the id)
  state: AgentState
  task: string // the running or waiting job's title
}

export interface OfficeRoom {
  id: string
  name: string
  agents: OfficeAgent[]
}

const PALETTE = ['#60a5fa', '#f472b6', '#34d399', '#fbbf24', '#a78bfa', '#f87171', '#22d3ee', '#fb923c', '#a3e635', '#e879f9']
const STATE_COLOR: Record<AgentState, number> = { idle: 0x64748b, working: 0x22c55e, waiting: 0xf59e0b, paused: 0x334155 }
const ROOM_W = 14
const ROOM_D = 10
const GAP = 3
const DESKS_PER_ROW = 4

function hashColor(id: string): string {
  let h = 0
  for (const c of id) h = (h * 31 + c.charCodeAt(0)) | 0
  return PALETTE[Math.abs(h) % PALETTE.length]!
}

function mat(color: THREE.ColorRepresentation, extra: THREE.MeshStandardMaterialParameters = {}) {
  return new THREE.MeshStandardMaterial({ color, roughness: 0.75, metalness: 0.05, ...extra })
}

function box(w: number, h: number, d: number, m: THREE.Material) {
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m)
  mesh.castShadow = true
  mesh.receiveShadow = true
  return mesh
}

function label(text: string, cls: string) {
  const el = document.createElement('div')
  el.className = cls
  el.textContent = text
  return new CSS2DObject(el)
}

interface Character {
  agent: OfficeAgent
  root: THREE.Group
  body: THREE.Mesh
  armL: THREE.Mesh
  armR: THREE.Mesh
  legL: THREE.Mesh
  legR: THREE.Mesh
  ring: THREE.Mesh
  monitor: THREE.MeshStandardMaterial
  name: CSS2DObject
  bubble: CSS2DObject
  desk: THREE.Vector3 // where it sits to work
  lounge: THREE.Vector3 // where it idles
  target: THREE.Vector3
  phase: number
}

export class Office3D {
  private renderer: THREE.WebGLRenderer
  private labels: CSS2DRenderer
  private scene = new THREE.Scene()
  private camera: THREE.PerspectiveCamera
  private controls: OrbitControls
  private clock = new THREE.Clock()
  private rooms = new THREE.Group()
  private chars = new Map<string, Character>()
  private ray = new THREE.Raycaster()
  private frame = 0
  private resize: ResizeObserver
  private layoutKey = ''

  constructor(private host: HTMLElement, private onPick: (id: string | null) => void) {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true })
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2))
    this.renderer.shadowMap.enabled = true
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap
    host.appendChild(this.renderer.domElement)

    this.labels = new CSS2DRenderer()
    this.labels.domElement.style.cssText = 'position:absolute;inset:0;pointer-events:none'
    host.appendChild(this.labels.domElement)

    this.camera = new THREE.PerspectiveCamera(45, 1, 0.1, 500)
    this.camera.position.set(18, 22, 26)
    this.controls = new OrbitControls(this.camera, this.renderer.domElement)
    this.controls.enableDamping = true
    this.controls.maxPolarAngle = Math.PI / 2.15
    this.controls.minDistance = 6
    this.controls.maxDistance = 140

    this.scene.add(new THREE.HemisphereLight(0xffffff, 0x445566, 1.1))
    const sun = new THREE.DirectionalLight(0xffffff, 1.6)
    sun.position.set(30, 50, 20)
    sun.castShadow = true
    sun.shadow.mapSize.set(2048, 2048)
    Object.assign(sun.shadow.camera, { left: -80, right: 80, top: 80, bottom: -80, far: 200 })
    this.scene.add(sun)
    this.scene.add(this.rooms)

    this.renderer.domElement.addEventListener('pointerup', this.pick)
    this.resize = new ResizeObserver(() => this.fit())
    this.resize.observe(host)
    this.fit()
    this.loop()
  }

  // update builds the rooms again only when projects or agents changed;
  // a state change only moves and recolours the characters.
  update(rooms: OfficeRoom[]) {
    const key = rooms.map(r => r.id + ':' + r.agents.map(a => a.id + a.name + a.color).join(',')).join('|')
    if (key !== this.layoutKey) {
      this.layoutKey = key
      this.build(rooms)
    }
    for (const r of rooms) {
      for (const a of r.agents) {
        const c = this.chars.get(a.id)
        if (!c) continue
        c.agent = a
        const sitting = a.state === 'working' || a.state === 'waiting'
        c.target = (sitting ? c.desk : c.lounge).clone()
        ;(c.ring.material as THREE.MeshBasicMaterial).color.setHex(STATE_COLOR[a.state])
        c.monitor.emissive.setHex(a.state === 'working' ? 0x3b82f6 : a.state === 'waiting' ? 0xf59e0b : 0x000000)
        c.monitor.emissiveIntensity = a.state === 'idle' || a.state === 'paused' ? 0 : 0.9
        c.body.material = mat(a.state === 'paused' ? '#475569' : (a.color || hashColor(a.id)))
        const el = c.bubble.element
        el.textContent = a.state === 'waiting' ? '! ' + (a.task || '') : a.task
        el.dataset.state = a.state
        c.bubble.visible = a.state === 'working' || a.state === 'waiting'
      }
    }
  }

  focus(id: string | null) {
    for (const c of this.chars.values()) c.name.element.classList.toggle('is-picked', c.agent.id === id)
  }

  dispose() {
    cancelAnimationFrame(this.frame)
    this.resize.disconnect()
    this.renderer.domElement.removeEventListener('pointerup', this.pick)
    this.controls.dispose()
    this.clearRooms()
    this.renderer.dispose()
    this.renderer.domElement.remove()
    this.labels.domElement.remove()
  }

  private clearRooms() {
    this.rooms.traverse((o) => {
      if (o instanceof CSS2DObject) o.element.remove()
      if (o instanceof THREE.Mesh) {
        o.geometry.dispose()
        ;(Array.isArray(o.material) ? o.material : [o.material]).forEach(m => m.dispose())
      }
    })
    this.rooms.clear()
    this.chars.clear()
  }

  private build(rooms: OfficeRoom[]) {
    this.clearRooms()
    const cols = Math.max(1, Math.ceil(Math.sqrt(rooms.length)))
    const floorMat = mat('#e2e8f0')
    rooms.forEach((room, i) => {
      const rows = Math.max(1, Math.ceil(room.agents.length / DESKS_PER_ROW))
      const depth = Math.max(ROOM_D, 4 + rows * 3.4)
      const g = new THREE.Group()
      g.position.set((i % cols) * (ROOM_W + GAP), 0, Math.floor(i / cols) * (ROOM_D + 8 + GAP))
      this.rooms.add(g)

      const floor = box(ROOM_W, 0.2, depth, floorMat.clone())
      floor.position.set(ROOM_W / 2, -0.1, depth / 2)
      g.add(floor)
      const wallMat = mat('#cbd5e1')
      const back = box(ROOM_W, 2.4, 0.2, wallMat)
      back.position.set(ROOM_W / 2, 1.2, 0)
      const side = box(0.2, 2.4, depth, wallMat)
      side.position.set(0, 1.2, depth / 2)
      g.add(back, side)
      const sign = label(room.name, 'o3d-room')
      sign.position.set(ROOM_W / 2, 3, 0)
      g.add(sign)

      // lounge: a rug, a sofa and a plant along the front edge
      const rug = box(5, 0.05, 2.2, mat('#fde68a'))
      rug.position.set(ROOM_W - 3.2, 0.03, depth - 1.4)
      const sofa = box(4, 0.7, 0.9, mat('#94a3b8'))
      sofa.position.set(ROOM_W - 3.2, 0.35, depth - 0.4)
      g.add(rug, sofa, this.plant(0.8, depth - 0.8), this.plant(ROOM_W - 0.6, 0.8))

      room.agents.forEach((a, k) => {
        const x = 1.8 + (k % DESKS_PER_ROW) * 3.1
        const z = 1.6 + Math.floor(k / DESKS_PER_ROW) * 3.4
        const monitor = this.desk(g, x, z)
        const desk = new THREE.Vector3(x, 0, z + 1.05).add(g.position)
        const lounge = new THREE.Vector3(ROOM_W - 5 + (k % 5) * 0.9, 0, depth - 1.3 + ((k % 2) * 0.4)).add(g.position)
        this.character(a, desk, lounge, monitor)
      })
    })
    // frame the whole office the first time
    const bounds = new THREE.Box3().setFromObject(this.rooms)
    const center = bounds.getCenter(new THREE.Vector3())
    const size = bounds.getSize(new THREE.Vector3()).length()
    this.controls.target.copy(center)
    this.camera.position.copy(center).add(new THREE.Vector3(size * 0.45, size * 0.55, size * 0.6))
    this.controls.update()
  }

  private plant(x: number, z: number) {
    const g = new THREE.Group()
    const pot = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.22, 0.5, 12), mat('#b45309'))
    pot.position.y = 0.25
    const leaves = new THREE.Mesh(new THREE.SphereGeometry(0.5, 12, 10), mat('#16a34a'))
    leaves.position.y = 0.9
    leaves.castShadow = true
    g.add(pot, leaves)
    g.position.set(x, 0, z)
    return g
  }

  private desk(g: THREE.Group, x: number, z: number) {
    const top = box(2.4, 0.1, 1.1, mat('#a16207'))
    top.position.set(x, 0.85, z)
    g.add(top)
    for (const dx of [-1.1, 1.1]) {
      const leg = box(0.08, 0.85, 1, mat('#713f12'))
      leg.position.set(x + dx, 0.42, z)
      g.add(leg)
    }
    const screenMat = mat('#0f172a', { emissive: 0x000000 })
    const screen = box(1.1, 0.65, 0.06, screenMat)
    screen.position.set(x, 1.32, z - 0.3)
    const stand = box(0.1, 0.3, 0.1, mat('#1e293b'))
    stand.position.set(x, 1.0, z - 0.3)
    const kb = box(0.8, 0.03, 0.25, mat('#334155'))
    kb.position.set(x, 0.92, z + 0.1)
    const chair = box(0.7, 0.1, 0.7, mat('#1f2937'))
    chair.position.set(x, 0.5, z + 1.05)
    g.add(screen, stand, kb, chair)
    return screenMat
  }

  private character(a: OfficeAgent, desk: THREE.Vector3, lounge: THREE.Vector3, monitor: THREE.MeshStandardMaterial) {
    const root = new THREE.Group()
    root.userData.agentId = a.id
    const skin = mat('#fcd9b8')
    const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.32, 0.55, 4, 12), mat(a.color || hashColor(a.id)))
    body.position.y = 1.05
    body.castShadow = true
    const head = new THREE.Mesh(new THREE.SphereGeometry(0.28, 16, 12), skin)
    head.position.y = 1.72
    head.castShadow = true
    const eyeMat = mat('#0f172a')
    for (const dx of [-0.1, 0.1]) {
      const eye = new THREE.Mesh(new THREE.SphereGeometry(0.04, 8, 6), eyeMat)
      eye.position.set(dx, 1.76, -0.25)
      root.add(eye)
    }
    const limb = (w: number, h: number) => {
      const m = box(w, h, w, skin)
      m.geometry.translate(0, -h / 2, 0) // swing from the shoulder / hip
      return m
    }
    const armL = limb(0.14, 0.55)
    armL.position.set(-0.42, 1.3, 0)
    const armR = limb(0.14, 0.55)
    armR.position.set(0.42, 1.3, 0)
    const legL = limb(0.16, 0.6)
    legL.position.set(-0.15, 0.62, 0)
    const legR = limb(0.16, 0.6)
    legR.position.set(0.15, 0.62, 0)
    const ring = new THREE.Mesh(new THREE.RingGeometry(0.45, 0.6, 24), new THREE.MeshBasicMaterial({ color: STATE_COLOR[a.state], side: THREE.DoubleSide }))
    ring.rotation.x = -Math.PI / 2
    ring.position.y = 0.02
    const name = label(a.name, 'o3d-name')
    name.position.y = 2.25
    const bubble = label('', 'o3d-bubble')
    bubble.position.y = 2.75
    bubble.visible = false
    root.add(body, head, armL, armR, legL, legR, ring, name, bubble)
    root.position.copy(lounge)
    this.rooms.add(root)
    this.chars.set(a.id, { agent: a, root, body, armL, armR, legL, legR, ring, monitor, name, bubble, desk, lounge, target: lounge.clone(), phase: Math.random() * 6 })
  }

  private pick = (e: PointerEvent) => {
    const r = this.renderer.domElement.getBoundingClientRect()
    const p = new THREE.Vector2(((e.clientX - r.left) / r.width) * 2 - 1, -((e.clientY - r.top) / r.height) * 2 + 1)
    this.ray.setFromCamera(p, this.camera)
    const hit = this.ray.intersectObjects([...this.chars.values()].map(c => c.root), true)[0]
    let o: THREE.Object3D | null = hit?.object ?? null
    while (o && !o.userData.agentId) o = o.parent
    this.onPick((o?.userData.agentId as string) ?? null)
  }

  private fit() {
    const w = this.host.clientWidth || 1
    const h = this.host.clientHeight || 1
    this.renderer.setSize(w, h)
    this.labels.setSize(w, h)
    this.camera.aspect = w / h
    this.camera.updateProjectionMatrix()
  }

  private loop = () => {
    this.frame = requestAnimationFrame(this.loop)
    const dt = Math.min(this.clock.getDelta(), 0.1)
    const t = this.clock.elapsedTime
    for (const c of this.chars.values()) this.animate(c, dt, t)
    this.controls.update()
    this.renderer.render(this.scene, this.camera)
    this.labels.render(this.scene, this.camera)
  }

  private animate(c: Character, dt: number, t: number) {
    const to = c.target.clone().sub(c.root.position)
    to.y = 0
    const dist = to.length()
    const walking = dist > 0.05
    if (walking) {
      const step = Math.min(dist, dt * 2.2)
      c.root.position.addScaledVector(to.normalize(), step)
      c.root.rotation.y = Math.atan2(-to.x, -to.z)
      const s = Math.sin(t * 10 + c.phase) * 0.6
      c.legL.rotation.x = s
      c.legR.rotation.x = -s
      c.armL.rotation.x = -s
      c.armR.rotation.x = s
      c.root.position.y = Math.abs(Math.sin(t * 10 + c.phase)) * 0.05
      return
    }
    c.root.position.y = 0
    c.legL.rotation.x = c.legR.rotation.x = 0
    const atDesk = c.target.equals(c.desk)
    if (atDesk) {
      c.root.rotation.y = 0 // facing the screen (-z)
      if (c.agent.state === 'working') {
        c.armL.rotation.x = -1.2 + Math.sin(t * 18 + c.phase) * 0.15
        c.armR.rotation.x = -1.2 + Math.cos(t * 18 + c.phase) * 0.15
      } else {
        c.armL.rotation.x = 0
        c.armR.rotation.x = Math.PI * 0.9 + Math.sin(t * 3) * 0.2 // a raised hand: waiting for a person
      }
      c.body.scale.y = 1
    } else {
      c.root.rotation.y = Math.PI // face the room
      c.armL.rotation.x = c.armR.rotation.x = 0
      c.body.scale.y = 1 + Math.sin(t * 2 + c.phase) * 0.02 // breathing
      if (c.agent.state === 'idle' && Math.random() < dt * 0.04) {
        // now and then an idle agent strolls to another spot in the lounge
        c.target = c.lounge.clone().add(new THREE.Vector3((Math.random() - 0.5) * 2, 0, (Math.random() - 0.5) * 0.6))
      }
    }
  }
}
