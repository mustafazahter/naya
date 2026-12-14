import CameraControls from "camera-controls";
import * as THREE from "three";
import { DRACOLoader } from "three/examples/jsm/loaders/DRACOLoader.js";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/examples/jsm/libs/meshopt_decoder.module.js";
import { RoomEnvironment } from "three/examples/jsm/environments/RoomEnvironment.js";

import { makeGrid, offsetAt, planExplode, shapeOf, triangles, type Plan, type Stage } from "./explode";
import type { PlanReply, PlanRequest } from "./explodeWorker";
import type { CheckedPart } from "./explodeCheck";
import { Glow, scanBand, setBandOpacity } from "./glow";
import { splitPieces } from "./pieces";

CameraControls.install({ THREE });

/**
 * Parçalara ayırmada birlikte hareket eden kısım. Çoğu parça tek kısımdır;
 * sağ ve sol amortisör gibi aralarında boşluk olan kısımları ayrı açılır.
 */
interface Piece {
  /** Hareket eden düğüm: bölünmemiş parçada parçanın kendisi. */
  node: THREE.Object3D;
  home: THREE.Vector3;
  /**
   * Modelin yerel eksenlerindeki kaymayı düğümün kendi eksenlerine çevirir;
   * bölünmemiş parçada null (düğüm zaten o eksenlerde duruyor).
   */
  basis: THREE.Matrix3 | null;
  /**
   * Ayırma ilerlemesine (0-1) göre yolu. Dıştaki parçalar önce kalkar,
   * içtekiler onların açtığı yoldan sonra çıkar.
   */
  stage: Stage;
}

/** Modeldeki tek bir parça: seçilebilen, parçalara ayırmada hareket eden düğüm. */
interface Part {
  id: string;
  node: THREE.Object3D;
  pieces: Piece[];
  glow: Glow;
  /** `normal`: kendi malzemesinin parlayabilen kopyası. */
  meshes: { mesh: THREE.Mesh; normal: THREE.Material | THREE.Material[] }[];
}

/** Olasılık ağırlığı: düğüm adı → 0-1. */
export type Weights = Map<string, number>;

interface Scan {
  start: number;
  weights: Weights;
  axis: "x" | "z";
  from: number;
  to: number;
  centers: Map<Part, number>;
  band: THREE.Group;
  /** Cevap beklenirken (ağırlık yok): bant gidip gelir, kamera döner. */
  searching: boolean;
  /** Bandın parçaya son değdiği an; iz bu andan sonra söner. */
  hits: Map<Part, number>;
  seconds: number;
  done: () => void;
}

/** İlk boydaki dikey görüş açısı (derece). */
const BASE_FOV = 35;

/** Başlangıç açısı: önden üç çeyrek, hafif yukarıdan. */
const HOME_AZIMUTH = -Math.PI / 5;
const HOME_POLAR = Math.PI / 2.6;

/** Görünen alan bu kadar ms değişmeden durunca kadraj yeniden kurulur. */
const SETTLE_MS = 220;

/** Model, serbest alanın en fazla bu oranını kaplar; kenarlarda pay kalır. */
const FILL = 0.86;
/** Bu kadar pikselden az kayan basış dokunuştur, sürükleme değil. */
const TAP_SLOP = 6;

/** Cevap beklenirken bir geçişin süresi. */
const SEARCH_SECONDS = 2.4;

/** Bandın değdiği parçanın parlaması bu sürede söner (sn). */
const SCAN_AFTERGLOW = 0.8;

/** Tarama süresi; uygulamadaki tarama animasyonuyla aynı (NayaMotion.scan). */
const SCAN_SECONDS = 3.4;

/**
 * Açılış: parçalar merkezden dışa sırayla uçarak yerine gelir. Kalkana
 * kadar görünmez (hayalet ya da X-ışını görünümü yok); yolda enerjiyle
 * parlar, oturunca söner. Kamera uzaktan ve yandan süzülerek son kadraja
 * iner.
 */
const INTRO_FLIGHT = 1.15; // bir parçanın uçuşu (sn)
const INTRO_STAGGER = 1.1; // ilk ve son parçanın kalkışı arası (sn)
const INTRO_SPREAD = 1.9; // başlangıçta tam ayırmanın kaç katı uzakta

interface Intro {
  start: number;
  /** Parçanın kalkış anı (sn). */
  delays: Map<Part, number>;
  /** Kısmın uçuşa başladığı yer (yerinden kayma, modelin eksenlerinde). */
  from: Map<Piece, THREE.Vector3>;
  done: () => void;
}

const shift = new THREE.Vector3();

/** Kısmı yerinden [offset] kadar (modelin yerel eksenlerinde) kaydırır. */
function place(piece: Piece, offset: THREE.Vector3): void {
  shift.copy(offset);
  if (piece.basis) shift.applyMatrix3(piece.basis);
  piece.node.position.copy(piece.home).add(shift);
}

const offset = new THREE.Vector3();

/** [value] ilerlemesinde parçanın yeri. */
function pose(part: Part, value: number): void {
  for (const piece of part.pieces) place(piece, offsetAt(piece.stage, value, offset));
}

const easeOutExpo = (t: number) => (t >= 1 ? 1 : 1 - Math.pow(2, -10 * t));
const easeInOutCubic = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);


let worker: Worker | null = null;
let requests = 0;
const waiting = new Map<
  number,
  { request: PlanRequest; done: (plan: Plan) => void; fail: (error: unknown) => void }
>();

/**
 * Parçalara ayırma planı. Ayrı iş parçacığında kurulur; iş parçacığı
 * açılamazsa (eski WebView) burada.
 */
function planOf(request: PlanRequest): Promise<Plan> {
  const local = (request: PlanRequest) => {
    const [x0, y0, z0, x1, y1, z1] = request.box;
    const grid = makeGrid(new THREE.Box3(new THREE.Vector3(x0, y0, z0), new THREE.Vector3(x1, y1, z1)));
    const shapes = request.pieces.map((p) => shapeOf(p.id, p.tris, grid));
    return planExplode(grid, shapes);
  };
  try {
    worker ??= new Worker(new URL("./explodeWorker.ts", import.meta.url), { type: "module" });
  } catch {
    return Promise.resolve(local(request));
  }
  const id = ++requests;
  const w = worker;
  w.onmessage = (e: MessageEvent<PlanReply & { id: number }>) => {
    const done = waiting.get(e.data.id)?.done;
    waiting.delete(e.data.id);
    done?.({
      layers: e.data.layers,
      factor: e.data.factor,
      spacing: e.data.spacing,
      stages: new Map(
        e.data.stages.map(([key, stage]) => [
          key,
          {
            offset: new THREE.Vector3().fromArray(stage.offset),
            moves: stage.moves.map((m) => ({
              start: m.start,
              end: m.end,
              points: m.points.map((p) => new THREE.Vector3().fromArray(p)),
            })),
          },
        ]),
      ),
    });
  };
  return new Promise((resolve, reject) => {
    waiting.set(id, { request, done: resolve, fail: reject });
    w.onerror = () => {
      // İş parçacığı çalışmadı: bekleyenler burada kurulur. Burada da
      // hata çıkarsa bekleyen yükleme askıda kalmasın, hata olarak dönsün.
      w.terminate();
      if (worker === w) worker = null;
      const pending = [...waiting.values()];
      waiting.clear();
      for (const { request, done, fail } of pending) {
        try {
          done(local(request));
        } catch (e) {
          fail(e);
        }
      }
    };
    w.postMessage({ ...request, id });
  });
}

/**
 * Seçili parça dışındakiler bu "CAD" görünümüne geçer: açık gri, yarı saydam.
 * Böylece seçili parça yerini kaybetmeden öne çıkar.
 */
function ghostMaterial(): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({
    color: 0xc4ccd6,
    metalness: 0,
    roughness: 0.9,
    transparent: true,
    opacity: 0.07,
    depthWrite: false,
  });
}

export interface ViewerOptions {
  canvas: HTMLCanvasElement;
  onPartTap?: (id: string | null) => void;
  /** Görünüm değişince (X-ışını, ayırma, izole, seçim); düğmeler bunu gösterir. */
  onStateChange?: (state: ViewerState) => void;
}

/**
 * Viewer'ın gerçek durumu. Uygulamanın düğmeleri kendi tahminini değil
 * bunu gösterir; yoksa sıfırlama ya da teşhis vurgusundan sonra düğme
 * "kapalı" görünürken model saydam kalıyordu.
 */
export interface ViewerState {
  /** Diğer parçalar saydam mı (X-ışını ya da teşhis vurgusu). */
  xray: boolean;
  exploded: boolean;
  isolated: string | null;
  selected: string | null;
}

/**
 * NAYA 3D görüntüleyicisi. Modeli yükler, elle döndürme ve yakınlaşmayı
 * camera-controls'a bırakır; parça seçme, parçalara ayırma ve X-ışını kendi.
 */
export class NayaViewer {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.PerspectiveCamera(BASE_FOV, 1, 0.01, 200);
  /** Görüş açısının BASE_FOV olduğu tuval boyu. */
  private baseHeight = 0;
  private baseWidth = 0;
  /** resize() bu karede çizdiyse döngü bir daha çizmez. */
  private renderedThisFrame = false;
  /** Açılış sürerken genişlik değişti; açılış bitince kadraj yeniden kurulur. */
  private refitPending = false;
  /** Kamera hâlâ başlangıç kadrajında: kullanıcı döndürmedi, yakınlaşmadı,
   * bir parçaya gidilmedi. Görünen alan değişince kadraj yalnız bu
   * durumda kendiliğinden yeniden kurulur; kullanıcının açısı bozulmaz. */
  private atHome = false;
  /** Kullanıcının hareketi başladığında kamera; titremeyi ayırmak için. */
  private grab: CameraPose | null = null;
  /** [grab] tekerlekten alındı; tekerlek durunca bırakılır. */
  private wheelGrab = false;
  private wheelTimer = 0;
  /** Süren dokunuşta (bir ya da birkaç parmak) herhangi bir parmağın
   * bastığı yerden en çok uzaklaştığı (px). */
  private pointerTravel = 0;
  /** Görünen alan değişip durunca kadrajı yeniden kuran zamanlayıcı. */
  private settleTimer = 0;
  /** Görünen alan açılış sürerken değişti; açılış bitince kadraj kurulur. */
  private settlePending = false;
  private readonly controls: CameraControls;
  private readonly clock = new THREE.Clock();
  private readonly raycaster = new THREE.Raycaster();
  /** Parlama rengi: uygulamanın vurgu renginin (#8db8f2) daha doygun hâli;
   * açık mavi sarı yüzeyde beyaza dönüyordu. */
  private readonly glowColor = new THREE.Color("#3f86ff");
  /** Fareyle üstüne gelinen parçanın rengi: soluk, grimsi bir ışık. */
  private readonly hoverColor = new THREE.Color("#aeb6c2");
  private readonly ghost = ghostMaterial();
  /** Ayrılmış hâl dahil sahnenin en büyük boyu; derinlik aralığı için. */
  private sceneSpan = 10;
  /** Açılıştaki kamera süzülmesinin numarası; bayat bitişi ayırt eder. */
  private settleToken = 0;
  /** Gidip gelen taramada bandın yönü. */
  private sweepForward = true;

  private model: THREE.Object3D | null = null;
  /** Toplu modelin yüzeyinden seçilmiş noktalar; başlangıç kadrajı bunların
   * izdüşümüyle kurulur (kutunun köşeleri uçağı gereğinden küçük gösteriyordu). */
  private outline: THREE.Vector3[] = [];
  private parts: Part[] = [];
  private selected: Part | null = null;
  /** Farenin üstünde durduğu parça (yalnız fareli cihazlarda). */
  private hovered: Part | null = null;
  private isolated: Part | null = null;
  private weights: Weights = new Map();
  private scanning: Scan | null = null;
  private intro: Intro | null = null;
  /** Tarama bandı. Model yüklenirken kurulur ve sahnede saydam bekler; böylece
   * shader'ı taramanın ilk karesinde derlenip takılma yapmaz. */
  private band: THREE.Group | null = null;
  private ground: THREE.Mesh | null = null;
  private explodeTarget = 0;
  private explodeValue = 0;
  private explodeLayers = 0;
  /** Geliştirirken: planın k ve s değerleri. */
  private explodeScale = { factor: 0, spacing: 0 };
  private pendingScale = { layers: 0, factor: 0, spacing: 0 };
  private loads = 0;
  private xray = false;
  /** Teşhis vurgusunda diğer parçalar saydamlaşsın mı? X-ışını düğmesiyle
   * kapatılabilir; yeni vurgu gelince yeniden açılır. */
  private ghostHighlights = true;
  private lastState = "";

  constructor(private readonly options: ViewerOptions) {
    const { canvas } = options;
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.05;
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;

    const pmrem = new THREE.PMREMGenerator(this.renderer);
    this.scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;

    const sun = new THREE.DirectionalLight(0xffffff, 1.6);
    sun.position.set(2, 4, 3);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.radius = 6;
    this.scene.add(sun, new THREE.HemisphereLight(0xdfe8f5, 0x0a0c0f, 0.35));
    this.sun = sun;

    this.controls = new CameraControls(this.camera, canvas);
    this.controls.smoothTime = 0.35;
    this.controls.draggingSmoothTime = 0.12;
    this.controls.minPolarAngle = 0.15;
    this.controls.maxPolarAngle = Math.PI / 2 - 0.04;
    // Kullanıcı kamerayı gerçekten oynatınca kadraj artık onun: boşluklar
    // değişince açısına ve yakınlığına dokunulmaz. Olaylar yalnız
    // kullanıcının hareketinde gelir, kodun kamera hareketlerinde değil.
    // Boş yere dokunmak da controlstart gönderiyor; parmağın titremesi
    // kadraj sayılmasın diye parmak dokunma eşiğinden (TAP_SLOP) fazla
    // yol alınca ya da yakınlık/konum gerçekten değişince bitiyor. Açıyla
    // ölçülmüyor: sürüklemenin açısı tuvalin boyuna bağlı, küçük tuvalde
    // birkaç piksel bile büyük açı ediyor.
    this.controls.addEventListener("controlstart", () => {
      // Sürükleme tekerleğin bıraktığı konumu devralır; tekerleğin
      // zamanlayıcısı sürüklemenin ortasında onu silmesin.
      window.clearTimeout(this.wheelTimer);
      this.wheelGrab = false;
      this.grab = this.cameraPose();
    });
    this.controls.addEventListener("control", () => {
      if (!this.atHome) return;
      if (this.pointerTravel > TAP_SLOP || (this.grab && movedFrom(this.grab, this.cameraPose()))) {
        this.atHome = false;
      }
    });
    this.controls.addEventListener("controlend", () => {
      if (!this.wheelGrab) this.grab = null;
    });
    this.trackPointers(canvas);
    // Tekerlek controlstart göndermeden control gönderir, yakınlaşma
    // sınırındayken kamera kıpırdamasa da. Başlangıç konumu camera-controls'un
    // tuvaldeki dinleyicisinden önce alınır: pencerenin yakalama evresi
    // tuvalin bütün dinleyicilerinden önce çalışır. Tekerlek bir süre durunca
    // bırakılır.
    window.addEventListener(
      "wheel",
      (e) => {
        if (e.target !== canvas) return;
        if (!this.grab) {
          this.grab = this.cameraPose();
          this.wheelGrab = true;
        }
        if (!this.wheelGrab) return;
        window.clearTimeout(this.wheelTimer);
        this.wheelTimer = window.setTimeout(() => {
          if (this.wheelGrab) this.grab = null;
          this.wheelGrab = false;
        }, 400);
      },
      { capture: true, passive: true },
    );

    this.listenForTaps(canvas);
    this.listenForHover(canvas);
    new ResizeObserver(() => this.resize()).observe(canvas);
    this.resize();
    this.renderer.setAnimationLoop(() => this.frame());
  }

  private readonly sun: THREE.DirectionalLight;

  /** Modeli yükler; parçalara ayırma planı da burada kurulur. */
  async load(url: string, onProgress?: (fraction: number) => void): Promise<string[] | null> {
    // Sıra numarası indirmeden önce alınır: en son istenen model kazanır.
    const token = ++this.loads;
    const draco = new DRACOLoader().setDecoderPath(new URL("./draco/", document.baseURI).href);
    const loader = new GLTFLoader().setDRACOLoader(draco).setMeshoptDecoder(MeshoptDecoder);
    const gltf = await loader.loadAsync(url, (e) => {
      // Sunucu boyut vermezse ilerleme bilinmez; çağıran tahmin eder.
      if (e.lengthComputable && e.total > 0) onProgress?.(e.loaded / e.total);
    });
    // Plan kurulurken eski model ekranda kalır. Bu sırada başka bir model
    // istendiyse bu yükleme bırakılır (sonuç null).
    if (token !== this.loads) return null;
    const model = gltf.scene;
    // İçe aktarılan S1000D verisinin şematik modeli: bloklar koli gibi.
    if (gltf.parser.json?.asset?.generator === "naya_import") applyCartonLook(model);
    this.placeOnGround(model);
    const parts = await this.collectParts(model);
    const scale = this.pendingScale;
    if (token !== this.loads) {
      disposeModel(model, [this.ghost]);
      return null;
    }

    this.finishIntro();
    // Tarama eski modelin malzemelerini kullanıyor; atılmadan önce bitsin.
    this.finishScan();
    if (this.model) {
      this.scene.remove(this.model);
      disposeModel(this.model, [this.ghost]);
    }
    this.selected = null;
    this.setHovered(null);
    this.isolated = null;
    this.weights = new Map();
    this.explodeTarget = 0;
    this.explodeValue = 0;
    this.model = model;
    this.scene.add(model);
    this.parts = parts;
    // Plan kurulurken başka yükleme başlamış olabilir; ölçü burada geçerli olur.
    this.explodeLayers = scale.layers;
    this.explodeScale = { factor: scale.factor, spacing: scale.spacing };
    this.outline = sampleOutline(this.model);
    this.addShadowCatcher(this.model);
    this.prepareBand(this.model);
    await this.frameModel(false);
    // Yeni modelde her şey sıfır: uygulamanın düğmeleri de bilsin.
    this.emitState(true);
    return this.parts.map((p) => p.id);
  }

  /**
   * Açılış animasyonu; bitince tamamlanır. Kullanıcı hareketi azaltmayı
   * seçtiyse hiç oynamaz.
   */
  introduce(): Promise<void> {
    this.finishIntro();
    this.setHovered(null);
    if (!this.model || this.parts.length === 0) return Promise.resolve();
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return Promise.resolve();

    const model = new THREE.Box3().setFromObject(this.model);
    const center = model.getCenter(new THREE.Vector3());
    const size = model.getSize(new THREE.Vector3());
    const span = Math.max(size.x, size.y, size.z);

    // Önce merkezdekiler (kadro), en son en dıştakiler (tekerlek parçaları).
    const centers = new Map<Part, THREE.Vector3>();
    for (const part of this.parts) {
      centers.set(part, new THREE.Box3().setFromObject(part.node).getCenter(new THREE.Vector3()));
    }
    const order = [...this.parts].sort(
      (a, b) => centers.get(a)!.distanceTo(center) - centers.get(b)!.distanceTo(center),
    );
    const delays = new Map<Part, number>();
    order.forEach((part, i) =>
      delays.set(part, order.length === 1 ? 0 : (i / (order.length - 1)) * INTRO_STAGGER),
    );
    // Ayırmada yerinden kıpırdamayan parça (kadro) yukarıdan iner.
    const from = new Map<Piece, THREE.Vector3>();
    for (const part of this.parts) {
      for (const piece of part.pieces) {
        const away = offsetAt(piece.stage, 1, new THREE.Vector3()).multiplyScalar(INTRO_SPREAD);
        if (away.length() < span * 0.02) away.set(0, span * 0.22, 0);
        from.set(piece, away);
      }
    }

    // Son kadraj: toplu model, üç çeyrek açı. Kamera oraya uzaktan ve
    // yandan süzülür.
    void this.frameHome(false);
    const distance = this.controls.distance;
    // Yan profilden başlar, üç çeyreğe döner (uçtan bakınca model ince
    // bir çubuk gibi görünüyordu).
    void this.controls.rotateTo(HOME_AZIMUTH + 0.95, HOME_POLAR - 0.12, false);
    void this.controls.dollyTo(distance * 1.6, false);
    const token = ++this.settleToken;
    this.controls.smoothTime = 0.95;
    void Promise.all([
      this.controls.rotateTo(HOME_AZIMUTH, HOME_POLAR, true),
      this.controls.dollyTo(distance, true),
    ]).then(() => {
      if (token === this.settleToken) this.controls.smoothTime = 0.35;
    });

    return new Promise((done) => {
      this.intro = {
        start: this.clock.elapsedTime,
        delays,
        from,
        done,
      };
      this.stepIntro();
    });
  }

  /**
   * 0 = toplu, 1 = tamamen ayrılmış. Kamera, parçaların varacağı yere göre
   * geri çekilir ya da yaklaşır; açılan parçalar kadrajdan taşmaz.
   */
  explode(amount: number): void {
    if (!Number.isFinite(amount)) return;
    const target = THREE.MathUtils.clamp(amount, 0, 1);
    if (Math.abs(target - this.explodeTarget) < 1e-3) return;
    this.finishIntro();
    this.explodeTarget = target;
    this.emitState();
    if (this.isolated || !this.model) return;
    // fitToBox açıyı en yakın eksene yuvarlıyordu; birleştirince model
    // önden kalıyordu. Açı korunur, parçaların varacağı kutu o açıdan
    // izdüşürülür.
    void this.fitCurrent(true);
  }

  /** Uygulamanın tuvalin üstüne çizdiği düğme ve yazıların kapladığı kenarlar (CSS px). */
  private insets = { top: 0, right: 0, bottom: 0, left: 0 };
  /** Tuvalin görünen alandan uzun olduğu pay (CSS px); Android'de tuval
   * ekran boyunda kurulup ortadan kırpılıyor. Web'de 0. */
  private overflow = 0;
  /** Genişlik değişince yapılan son kadrajın zamanı; hemen ardından gelen
   * yeni boşluklarla kadraj bir kez daha kurulur. */
  private refitAt = 0;

  /**
   * Zemine göre hayalet görünüm: koyu zeminde açık gri, açık zeminde koyu
   * arduvaz ve daha yoğun. Açık gri hayalet açık zeminde neredeyse hiç
   * görünmüyordu.
   */
  setTheme(dark: boolean): void {
    this.ghost.color.set(dark ? 0xc4ccd6 : 0x4b5768);
    this.ghost.opacity = dark ? 0.07 : 0.15;
  }

  setInsets(insets: { top: number; right: number; bottom: number; left: number; overflow?: number }): void {
    const px = (v: number | undefined) => (v !== undefined && Number.isFinite(v) ? Math.max(0, v) : 0);
    this.insets = {
      top: px(insets.top),
      right: px(insets.right),
      bottom: px(insets.bottom),
      left: px(insets.left),
    };
    this.overflow = px(insets.overflow);
    // Ekran döndüğünde kadraj eski boşluklarla kurulmuş olabilir; yenileri
    // hemen ardından geldiyse kadraj bir kez daha kurulur.
    if (performance.now() - this.refitAt < 1000) this.refit();
    // Android'de bölme sürüklenince tuval aynı kalır, değişen yalnız taşma
    // payı; uygulama onu hareket durunca gönderir.
    else this.scheduleSettle();
  }

  /** Parçalar [amount] kadar açıkken modelin kapladığı kutu. */
  private boxAt(amount: number): THREE.Box3 {
    const pieces = this.parts.flatMap((p) => p.pieces);
    const now = pieces.map((p) => p.node.position.clone());
    for (const part of this.parts) pose(part, amount);
    const box = new THREE.Box3().setFromObject(this.model!);
    pieces.forEach((piece, i) => piece.node.position.copy(now[i]));
    return box;
  }

  /**
   * Parçaların toplu yeri, açılmış yeri ve ayırmanın her anındaki kayması.
   * Geliştirirken `explodeReport()` denetimi kullanır.
   */
  explodeTrack(): {
    level: THREE.Object3D | null;
    parts: CheckedPart[];
    factor: number;
    spacing: number;
  } {
    const level = this.parts[0]?.node.parent ?? null;
    const parts = this.parts.flatMap((part) =>
      part.pieces.map((piece, k) => ({
        id: part.pieces.length > 1 ? `${part.id}#${k}` : part.id,
        node: piece.node,
        home: piece.home,
        offsetAt: (value: number) => offsetAt(piece.stage, value, new THREE.Vector3()),
      })),
    );
    return { level, parts, ...this.explodeScale };
  }

  setXray(enabled: boolean): void {
    this.finishIntro();
    this.xray = enabled;
    // Kapatınca teşhis vurgusunun saydamlığı da kalkar; parlama kalır.
    this.ghostHighlights = enabled;
    this.refreshMaterials();
  }

  select(id: string | null): void {
    this.finishIntro();
    this.selected = this.find(id);
    this.refreshMaterials();
  }

  /**
   * Parçaları olasılıklarına göre parlatır; ağırlığı olmayanlar CAD
   * görünümüne geçer. Boş harita vurguyu kaldırır.
   */
  highlight(weights: Weights): void {
    this.finishIntro();
    this.weights = new Map([...weights].filter(([id, w]) => w > 0 && this.find(id)));
    this.ghostHighlights = true;
    this.refreshMaterials();
  }

  /**
   * Yalnız [id] görünür, kamera ona uçar. null bütün modeli geri getirir.
   */
  async isolate(id: string | null): Promise<void> {
    this.finishIntro();
    this.isolated = this.find(id);
    // Üstünde durulan parça gizlenmiş olabilir.
    this.setHovered(null);
    this.refreshMaterials();
    if (this.isolated) await this.focus(this.isolated.id);
    else await this.frameModel(true);
  }

  /**
   * Teşhis taraması: bir ışık bandı modelin boyunca geçer, geçtiği parçalar
   * olasılıklarıyla orantılı parlar. Sonunda parlaklık [weights]'e oturur.
   * Süre [SCAN_SECONDS]; Promise tarama bitince tamamlanır.
   */
  scan(weights: Weights): Promise<void> {
    if (!this.model) return Promise.resolve();
    this.finishIntro();
    this.finishScan();
    this.selected = null;
    this.setHovered(null);
    this.weights = new Map();

    const box = new THREE.Box3().setFromObject(this.model);
    const size = box.getSize(new THREE.Vector3());
    const axis = size.x >= size.z ? "x" : "z";
    const margin = Math.max(size.x, size.z) * 0.08;
    const searching = weights.size === 0;
    // Beklerken bant gidip gelir; sonuç taraması hep aynı yönden başlar.
    this.sweepForward = searching ? !this.sweepForward : true;
    const band = this.band!;
    band.rotation.y = axis === "x" ? Math.PI / 2 : 0;
    // Yankılar bandın arkasında kalsın: yerel z gidiş yönü.
    band.scale.z = this.sweepForward ? 1 : -1;
    band.position.copy(box.getCenter(new THREE.Vector3()));

    const centers = new Map<Part, number>();
    for (const part of this.parts) {
      const c = new THREE.Box3().setFromObject(part.node).getCenter(new THREE.Vector3());
      centers.set(part, c[axis]);
    }
    const scanning = new Promise<void>((done) => {
      this.scanning = {
        start: this.clock.elapsedTime,
        weights,
        axis,
        from: this.sweepForward ? box.min[axis] - margin : box.max[axis] + margin,
        to: this.sweepForward ? box.max[axis] + margin : box.min[axis] - margin,
        centers,
        band,
        searching,
        hits: new Map(),
        seconds: searching ? SEARCH_SECONDS : SCAN_SECONDS,
        done,
      };
    });
    // Tarama sürerken X-ışını ve vurgu kapalı: model katı, bandın değdiği
    // parça parlar.
    this.refreshMaterials();
    this.stepScan(0);
    return scanning;
  }

  async focus(id: string): Promise<void> {
    const part = this.find(id);
    if (!part || !this.model) return;
    this.atHome = false;
    this.select(id);
    // Kamera uçuşu: önce parçanın bulunduğu tarafa döner, sonra parçaya
    // yaklaşır. Ortadaki parçalarda (kadro, sele) açı korunur.
    const box = new THREE.Box3().setFromObject(part.node);
    const modelBox = new THREE.Box3().setFromObject(this.model);
    const lateral = box.getCenter(new THREE.Vector3()).z - modelBox.getCenter(new THREE.Vector3()).z;
    const width = modelBox.getSize(new THREE.Vector3()).z;
    let azimuth = this.controls.azimuthAngle;
    if (lateral > width * 0.08) azimuth = -Math.PI / 6;
    else if (lateral < -width * 0.08) azimuth = Math.PI + Math.PI / 6;
    this.controls.smoothTime = 0.5;
    await this.controls.rotateTo(azimuth, Math.PI / 2.8, true);
    await this.controls.fitToBox(box, true, {
      paddingTop: 0.15,
      paddingBottom: 0.15,
      paddingLeft: 0.15,
      paddingRight: 0.15,
    });
    this.controls.smoothTime = 0.35;
  }

  /**
   * Seçilen parçaya hafifçe yaklaşır: hedefi parçanın merkezine kaydırır,
   * mesafeyi parçayı tam dolduracak mesafeye doğru yalnız bir miktar kısaltır.
   */
  async nudge(id: string): Promise<void> {
    const part = this.parts.find((p) => p.id === id);
    if (!part) return;
    this.atHome = false;
    const box = new THREE.Box3().setFromObject(part.node);
    const size = box.getSize(new THREE.Vector3());
    const center = box.getCenter(new THREE.Vector3());
    const fit = this.controls.getDistanceToFitBox(size.x, size.y, size.z);
    const distance = THREE.MathUtils.lerp(this.controls.distance, Math.max(fit * 1.6, 0.4), 0.35);
    await Promise.all([
      this.controls.moveTo(center.x, center.y, center.z, true),
      this.controls.dollyTo(Math.min(distance, this.controls.distance), true),
    ]);
  }

  async reset(): Promise<void> {
    this.finishIntro();
    this.finishScan();
    this.selected = null;
    this.isolated = null;
    this.weights = new Map();
    this.xray = false;
    this.ghostHighlights = true;
    this.refreshMaterials();
    this.explode(0);
    await this.frameModel(true);
  }

  private find(id: string | null): Part | null {
    return id === null ? null : (this.parts.find((p) => p.id === id) ?? null);
  }

  // ------------------------------------------------------------------ iç işler

  private frame(): void {
    const delta = this.clock.getDelta();
    this.controls.update(delta);
    this.fitDepthRange();

    // Parçalara ayırma yumuşakça hedefe yaklaşır; açılış sürerken parçaları
    // o yönetir.
    // Hareketler sırayla oynar; süre art arda gelen hareket sayısıyla uzar
    // ama 3 sn'yi geçmez.
    const seconds = THREE.MathUtils.clamp(0.5 + 0.28 * this.explodeLayers, 1, 3);
    const gap = this.explodeTarget - this.explodeValue;
    const next = this.explodeValue + Math.sign(gap) * Math.min(Math.abs(gap), delta / seconds);
    if (this.intro) {
      this.stepIntro();
    } else if (Math.abs(gap) > 1e-6) {
      this.explodeValue = next;
      for (const part of this.parts) pose(part, this.explodeValue);
    }
    if (this.scanning) this.stepScan(delta);
    if (this.renderedThisFrame) {
      this.renderedThisFrame = false;
      return;
    }
    this.renderer.render(this.scene, this.camera);
  }

  /**
   * Yakın ve uzak düzlemi kamera mesafesine göre ayarlar. Sabit 0,01-200
   * aralığında uzaktan bakınca derinlik hassasiyeti çöküyor, iç içe
   * yüzeyler (kapı sacı ile iç döşeme) titreşip siyah benekler
   * oluşturuyordu (z-fighting).
   */
  private fitDepthRange(): void {
    const distance = this.controls.distance;
    const near = Math.max(0.005, distance / 250);
    const far = distance + this.sceneSpan * 4;
    if (Math.abs(near - this.camera.near) / near < 0.02 && Math.abs(far - this.camera.far) / far < 0.02) return;
    this.camera.near = near;
    this.camera.far = far;
    this.camera.updateProjectionMatrix();
  }

  private stepIntro(): void {
    const intro = this.intro!;
    const elapsed = this.clock.elapsedTime - intro.start;
    const away = new THREE.Vector3();
    let landed = 0;

    for (const part of this.parts) {
      const t = (elapsed - intro.delays.get(part)!) / INTRO_FLIGHT;
      // Kalkmadan önce görünmez.
      part.node.visible = t > 0;
      const flight = THREE.MathUtils.clamp(t, 0, 1);
      if (flight >= 1) landed++;
      const left = 1 - easeOutExpo(flight);
      for (const piece of part.pieces) place(piece, away.copy(intro.from.get(piece)!).multiplyScalar(left));
      for (const { mesh, normal } of part.meshes) {
        mesh.material = normal;
        mesh.castShadow = flight > 0.5;
      }
      // Yolda parlar, oturunca söner.
      part.glow.strength.value = 0.7 * (1 - THREE.MathUtils.smoothstep(flight, 0.25, 0.95));
    }
    if (landed === this.parts.length) this.finishIntro(true);
  }

  /**
   * Süren açılışı hemen bitirir: parçalar yerinde, malzemeler normal.
   * Kullanıcı açılış sürerken bir şey yaparsa (dokunma, X-ışını, ayırma)
   * açılış onu ezmesin diye her komut önce bunu çağırır. Kamera son
   * kadraja yolda: açılış kendi bittiyse ([natural]) süzülmesine dokunulmaz;
   * bir komut kestiyse o komut kendi hareketini normal hızda yapsın.
   */
  private finishIntro(natural = false): void {
    const intro = this.intro;
    if (!intro) return;
    this.intro = null;
    if (!natural) {
      this.settleToken++;
      this.controls.smoothTime = 0.35;
    }
    for (const part of this.parts) pose(part, this.explodeValue);
    this.refreshMaterials();
    // Açılış sürerken tuvalin genişliği değiştiyse kadraj eski en-boy
    // oranına göre kalmasın.
    if (this.refitPending) {
      this.refitPending = false;
      this.settlePending = false;
      // Açılış kendi bittiyse kamera hâlâ son kadraja süzülüyor; yeni
      // kadraj sıçramadan, süzülerek kurulsun.
      this.refit(natural);
    } else if (this.settlePending) {
      this.settlePending = false;
      if (this.atHome && !this.scanning) void this.fitCurrent(true);
    }
    intro.done();
  }

  private stepScan(delta: number): void {
    const scan = this.scanning!;
    const now = this.clock.elapsedTime;
    const t = Math.min((now - scan.start) / scan.seconds, 1);
    // Sonuç taraması hızlı başlar, sona doğru yavaşlar (NayaMotion.decelerate
    // gibi); bekleme taraması düzgün akar.
    const eased = scan.searching ? easeInOutCubic(t) : 1 - Math.pow(1 - t, 2.2);
    const at = THREE.MathUtils.lerp(scan.from, scan.to, eased);
    scan.band.position[scan.axis] = at;
    setBandOpacity(scan.band, Math.min(1, t * 6, (1 - t) * 6));
    // Beklerken kamera modelin çevresinde yavaşça döner.
    if (scan.searching && delta > 0) void this.controls.rotate(delta * 0.14, 0, false);

    const width = Math.abs(scan.to - scan.from) * 0.07;
    const settle = scan.searching ? 0 : THREE.MathUtils.smoothstep(t, 0.72, 1);
    for (const part of this.parts) {
      const weight = scan.weights.get(part.id) ?? 0;
      const d = (at - scan.centers.get(part)!) / width;
      if (Math.abs(d) < 1) scan.hits.set(part, now);
      const hit = scan.hits.get(part);
      const after = hit === undefined ? 0 : Math.exp(-(now - hit) / SCAN_AFTERGLOW);
      // Model katı kaldığı için parlama güçlü olmalı; yoksa sarı, gri
      // yüzeylerde fark edilmiyor.
      const pulse = Math.exp(-d * d) * (1.5 + 1.5 * weight);
      const sweep = Math.max(pulse, after * (0.7 + 1.0 * weight));
      part.glow.strength.value = sweep * (1 - settle) + settle * restingGlow(weight);
      // Model tarama boyunca katı kalır; bandın değdiği yer yalnız parlar.
      // (Holografik görünüm X-ışını gibi duruyordu.)
      for (const { mesh, normal } of part.meshes) {
        mesh.material = normal;
        mesh.castShadow = true;
      }
    }
    if (t >= 1) this.finishScan();
  }

  /** Taramayı bitirir: bandı kaldırır, son parlaklığı kalıcı yapar. */
  /** Süren taramayı hemen bitirir; parlama taramanın ağırlıklarına oturur. */
  finishScan(): void {
    const scan = this.scanning;
    if (!scan) return;
    this.scanning = null;
    setBandOpacity(scan.band, 0);
    this.highlight(scan.weights);
    scan.done();
  }

  private resize(): void {
    const canvas = this.renderer.domElement;
    const { clientWidth: w, clientHeight: h } = canvas;
    if (!w || !h) return;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    // Yükseklik değişince (telefonda viewer ile sohbet arasındaki bölme
    // sürüklenince) model büyüyüp küçülmesin, görüntü yalnız kırpılsın:
    // görüş açısı yükseklikle orantılı. Önceden her karede yakınlaşıp
    // uzaklaştığı için model gidip geliyordu.
    // Genişlik de değiştiyse (telefon döndü, pencere büyüdü) bu bir bölme
    // sürüklemesi değil: açı baştan, kadraj yeniden kurulur.
    if (!this.baseHeight || w !== this.baseWidth) {
      const changed = this.baseWidth !== 0;
      this.baseHeight = h;
      this.baseWidth = w;
      this.camera.fov = BASE_FOV;
      this.camera.updateProjectionMatrix();
      if (changed) {
        this.refitAt = performance.now();
        this.refit();
      }
    } else {
      const half = Math.atan(Math.tan(THREE.MathUtils.degToRad(BASE_FOV / 2)) * (h / this.baseHeight));
      this.camera.fov = THREE.MathUtils.clamp(THREE.MathUtils.radToDeg(half * 2), 12, 90);
      this.camera.updateProjectionMatrix();
      // Sürüklerken model kırpılır; durunca yeni boya sığdırılır.
      this.scheduleSettle();
    }
    // Yeni boyda hemen bir kare: tarayıcı gerilmiş eski kareyi göstermesin.
    // Döngü bu karede bir daha çizmesin.
    this.controls.update(0);
    this.fitDepthRange();
    this.renderer.render(this.scene, this.camera);
    this.renderedThisFrame = true;
  }

  /**
   * Kamerayı yönünü değiştirmeden modelin şimdiki hâline sığdırır
   * (tuvalin genişliği değişti). [smooth] açılış kendi bittiğinde: kamera
   * süzülmesinin ortasında sıçramasın.
   */
  private refit(smooth = false): void {
    if (!this.model) return;
    if (this.intro) {
      this.refitPending = true;
      return;
    }
    void this.fitCurrent(smooth);
  }

  /** Modeli zemine oturtur ve yatayda ortalar. */
  private placeOnGround(model: THREE.Object3D): void {
    const box = new THREE.Box3().setFromObject(model);
    const center = box.getCenter(new THREE.Vector3());
    model.position.x -= center.x;
    model.position.z -= center.z;
    model.position.y -= box.min.y;
  }

  /**
   * Parçaları bulur. Kökün altında tek bir sarmalayıcı düğüm varsa (çoğu
   * dışa aktarımda olur) onun içine iner; ilk dallanan seviyedeki her düğüm
   * bir parçadır.
   */
  private async collectParts(model: THREE.Object3D): Promise<Part[]> {
    let level: THREE.Object3D = model;
    while (level.children.length === 1 && !(level.children[0] instanceof THREE.Mesh)) {
      level = level.children[0];
    }

    const nodes = level.children.map((node, i) => ({ id: node.name || `part-${i}`, node }));
    level.updateWorldMatrix(true, false);
    const toLocal = level.matrixWorld.clone().invert();
    const box = new THREE.Box3();
    for (const { node } of nodes) {
      // Kutuyu modelin yerel koordinatlarına çevir. Üst düğüm döndürülmüş
      // olabilir; sekiz köşeyi ayrı ayrı çevirip yeniden kutu kur.
      const world = new THREE.Box3().setFromObject(node);
      for (let i = 0; i < 8; i++) {
        box.expandByPoint(
          new THREE.Vector3(
            i & 1 ? world.max.x : world.min.x,
            i & 2 ? world.max.y : world.min.y,
            i & 4 ? world.max.z : world.min.z,
          ).applyMatrix4(toLocal),
        );
      }
    }
    // Aralarında boşluk olan kısımlar (sağ ve sol amortisör) ayrı açılır. En
    // büyük parça (kasa, gövde) tek parça kalır.
    const longest = Math.max(...box.getSize(new THREE.Vector3()).toArray());
    const span = (node: THREE.Object3D) => new THREE.Box3().setFromObject(node).getSize(new THREE.Vector3()).length();
    if (nodes.length === 0) throw new Error("Modelde parça yok");
    const biggest = nodes.reduce((a, b) => (span(b.node) > span(a.node) ? b : a)).node;
    const split = nodes.map(({ node }) => (node === biggest ? null : splitPieces(node, longest * 0.08)));
    // Plan anahtarı sıra numarasıyla: aynı adlı iki düğüm tek plan paylaşmasın.
    const pieceIds = nodes.map((_, n) => split[n]?.map((_, k) => `${n}#${k}`) ?? [`${n}`]);

    const plan = await planOf({
      box: [...box.min.toArray(), ...box.max.toArray()] as PlanRequest["box"],
      pieces: nodes.flatMap(({ node }, n) =>
        (split[n] ?? [node]).map((target, k) => ({ id: pieceIds[n][k], tris: triangles(target, toLocal) })),
      ),
    });
    this.pendingScale = { layers: plan.layers, factor: plan.factor, spacing: plan.spacing };

    return nodes.map(({ id, node }, n) => {
      const glow = new Glow(this.glowColor);
      const meshes: Part["meshes"] = [];
      node.traverse((child) => {
        if (!(child instanceof THREE.Mesh)) return;
        child.castShadow = true;
        child.receiveShadow = true;
        const normal = Array.isArray(child.material)
          ? child.material.map((m) => glow.apply(m))
          : glow.apply(child.material);
        child.material = normal;
        meshes.push({ mesh: child, normal });
      });
      node.updateMatrix();
      const basis = new THREE.Matrix3().setFromMatrix4(node.matrix).invert();
      const pieces: Piece[] = (split[n] ?? [node]).map((target, k) => ({
        node: target,
        home: target.position.clone(),
        basis: split[n] ? basis : null,
        stage: plan.stages.get(pieceIds[n][k])!,
      }));
      return { id, node, pieces, glow, meshes };
    });
  }

  private prepareBand(model: THREE.Object3D): void {
    if (this.band) {
      this.scene.remove(this.band);
      for (const child of this.band.children) {
        const mesh = child as THREE.Mesh;
        mesh.geometry.dispose();
        (mesh.material as THREE.Material).dispose();
      }
    }
    const size = new THREE.Box3().setFromObject(model).getSize(new THREE.Vector3());
    this.band = scanBand(
      size.y * 1.15,
      Math.min(size.x, size.z) * 1.6,
      this.glowColor,
      Math.max(size.x, size.z) * 0.045,
    );
    this.scene.add(this.band);
  }

  private addShadowCatcher(model: THREE.Object3D): void {
    // Yeni model yüklenince eski zemin kalmasın.
    if (this.ground) {
      this.scene.remove(this.ground);
      this.ground.geometry.dispose();
      (this.ground.material as THREE.Material).dispose();
    }
    const size = new THREE.Box3().setFromObject(model).getSize(new THREE.Vector3());
    const ground = new THREE.Mesh(
      new THREE.PlaneGeometry(1, 1),
      new THREE.ShadowMaterial({ opacity: 0.28 }),
    );
    ground.rotation.x = -Math.PI / 2;
    ground.scale.setScalar(Math.max(size.x, size.z) * 4);
    ground.receiveShadow = true;
    this.scene.add(ground);
    this.ground = ground;

    // Gölge alanı ayrılmış hâli de kapsasın; yoksa uzaktaki parçaların
    // gölgesi kesiliyor.
    const open = this.parts.length ? this.boxAt(1).getSize(new THREE.Vector3()) : size;
    const span = Math.max(size.x, size.y, size.z, open.x, open.z);
    this.sceneSpan = span;
    const cam = this.sun.shadow.camera;
    cam.left = cam.bottom = -span;
    cam.right = cam.top = span;
    cam.far = span * 10;
    this.sun.position.set(span, span * 2, span * 1.2);
    cam.updateProjectionMatrix();
    // Yüzeyin kendi üstüne gölge düşürmesi (kapılarda kayan siyah benekler):
    // gölge haritasının bir pikselinin dünyadaki boyuna göre kaydırılır.
    const texel = (2 * span) / this.sun.shadow.mapSize.x;
    this.sun.shadow.bias = -0.0004;
    this.sun.shadow.normalBias = texel * 1.5;
  }

  /** Kameranın gitmekte olduğu konum (kullanıcının hareketini ölçmek için). */
  private cameraPose(): CameraPose {
    return {
      distance: this.controls.getSpherical(new THREE.Spherical(), true).radius,
      target: this.controls.getTarget(new THREE.Vector3(), true),
    };
  }

  /**
   * Başlangıç kadrajı: bütün model, hafif yukarıdan, önden üç çeyrek açı.
   * Uygulamanın başlığı ve düğmeleri boşluk olarak hesaba katılır; model
   * görünen alanın serbest kısmına ortalanır (Android'de tuval görünen
   * alandan uzun, taşan pay da boşluklarda).
   */
  private async frameModel(animate: boolean): Promise<void> {
    if (!this.model) return;
    await this.frameHome(animate);
  }

  /**
   * Kamerayı başlangıç açısına koyar ve modelin şimdiki hâlini ([viewPoints])
   * serbest alana sığdırıp ortalar. fitToBox kamerayı en yakın eksene
   * çevirip ona göre sığdırdığı için kullanılmıyor: üç çeyrek açıda, hele
   * yukarıdan bakınca, uzun modellerin (uçak, tank) izdüşümü eksen
   * görünümündekinden yüksek oluyor ve kuyruk başlığın altına giriyordu.
   * Burada noktalar o açıdan gerçekten izdüşürülür.
   */
  private frameHome(animate: boolean): Promise<void> {
    this.atHome = true;
    return this.fitPoints(this.viewPoints(), HOME_AZIMUTH, HOME_POLAR, animate);
  }

  /**
   * Kameranın şimdiki (ya da gitmekte olduğu) açısını koruyarak modelin
   * şimdiki hâlini serbest alana sığdırır: ayrılmışsa parçaların varacağı
   * kutu, yalnız bir parça gösteriliyorsa o parça.
   */
  private fitCurrent(animate: boolean): Promise<void> {
    const angle = this.controls.getSpherical(new THREE.Spherical(), true);
    return this.fitPoints(this.viewPoints(), angle.theta, angle.phi, animate);
  }

  /** Sığdırılacak noktalar: modelin yüzeyinden seçilenler ya da kutu köşeleri. */
  private viewPoints(): THREE.Vector3[] {
    if (!this.model) return [];
    if (this.isolated) return boxCorners(new THREE.Box3().setFromObject(this.isolated.node));
    if (this.explodeTarget > 0) return boxCorners(this.boxAt(this.explodeTarget));
    return this.outline.length > 0 ? this.outline : boxCorners(new THREE.Box3().setFromObject(this.model));
  }

  /**
   * [points]'i (azimut [theta], kutup [phi]) açısından izdüşürüp serbest
   * alana sığdıracak uzaklığı ikiye bölmeyle bulur, izdüşümü serbest alanın
   * ortasına kaydırır.
   */
  private fitPoints(points: THREE.Vector3[], theta: number, phi: number, animate: boolean): Promise<void> {
    const { clientWidth: w, clientHeight: h } = this.renderer.domElement;
    const { top, right, bottom, left } = this.freeArea();
    const freeW = w - left - right;
    const freeH = h - top - bottom;
    if (!this.model || !w || !h || freeW <= 0 || freeH <= 0 || points.length === 0) return Promise.resolve();
    const box = new THREE.Box3().setFromPoints(points);
    if (box.isEmpty()) return Promise.resolve();
    const center = box.getCenter(new THREE.Vector3());
    const size = box.getSize(new THREE.Vector3());
    if (!Number.isFinite(size.lengthSq()) || size.lengthSq() === 0) return Promise.resolve();

    // Hedeften kameraya yön (camera-controls'un küresel açılarıyla).
    const dir = new THREE.Vector3().setFromSphericalCoords(1, phi, theta);
    const forward = dir.clone().negate();
    const rightAxis = new THREE.Vector3().crossVectors(forward, this.camera.up).normalize();
    const upAxis = new THREE.Vector3().crossVectors(rightAxis, forward);
    const corners = points.map((p) => p.clone().sub(center));

    const tanV = Math.tan(THREE.MathUtils.degToRad(this.camera.fov / 2));
    const tanH = tanV * (w / h);
    // [distance]'ta köşelerin piksel cinsinden kapladığı dikdörtgen.
    const extent = (distance: number) => {
      let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
      for (const c of corners) {
        const depth = distance - c.dot(dir);
        const x = (c.dot(rightAxis) / (depth * tanH)) * (w / 2);
        const y = (c.dot(upAxis) / (depth * tanV)) * (h / 2);
        minX = Math.min(minX, x);
        maxX = Math.max(maxX, x);
        minY = Math.min(minY, y);
        maxY = Math.max(maxY, y);
      }
      return { minX, maxX, minY, maxY };
    };
    const fits = (distance: number) => {
      const e = extent(distance);
      return e.maxX - e.minX <= freeW * FILL && e.maxY - e.minY <= freeH * FILL;
    };
    // Kutunun içinde kalmamak için en az bu kadar uzak; sığana dek ikiye böl.
    const radius = size.length() / 2;
    let near = radius * 1.05;
    let far = near;
    while (!fits(far) && far < radius * 1e4) far *= 2;
    for (let i = 0; i < 40; i++) {
      const mid = (near + far) / 2;
      if (fits(mid)) far = mid;
      else near = mid;
    }
    const distance = far;

    // Modelin izdüşümünün ortası serbest alanın ortasına gelsin: hedef,
    // kamera düzleminde aradaki fark kadar kaydırılır.
    const e = extent(distance);
    const shiftX = (e.maxX + e.minX) / 2 - (left - right) / 2;
    const shiftY = (e.maxY + e.minY) / 2 - (bottom - top) / 2;
    const unit = (2 * distance * tanV) / h;
    const target = center
      .clone()
      .addScaledVector(rightAxis, shiftX * unit)
      .addScaledVector(upAxis, shiftY * unit);
    const position = target.clone().addScaledVector(dir, distance);
    return this.controls.setLookAt(position.x, position.y, position.z, target.x, target.y, target.z, animate);
  }

  /**
   * Tuvalde uygulamanın başlığı ve düğmeleri dışında kalan alanın kenar
   * payları (CSS px). Android'de tuval görünen alandan uzun kurulur ve taşan
   * pay üst ve alt boşluklara eklenir. Serbest alan çok darsa düğmeler yok
   * sayılır, yalnız görünen alan kullanılır.
   */
  private freeArea() {
    const { clientWidth: w, clientHeight: h } = this.renderer.domElement;
    const { top, right, bottom, left } = this.insets;
    const visibleH = h - this.overflow;
    if (h - top - bottom < visibleH * 0.3 || w - left - right < w * 0.3) {
      return { top: this.overflow / 2, bottom: this.overflow / 2, left: 0, right: 0 };
    }
    return { top, right, bottom, left };
  }

  /**
   * Görünen alan değişti (bölme sürüklendi, boşluklar değişti). Hareket
   * durunca, kamera hâlâ başlangıç kadrajındaysa model yeni alana sığdırılır.
   */
  private scheduleSettle(): void {
    window.clearTimeout(this.settleTimer);
    this.settleTimer = window.setTimeout(() => {
      if (this.intro) {
        // Uygulama boşlukları çoğu zaman açılış sürerken gönderir.
        this.settlePending = true;
        return;
      }
      // Kadraj kodun kurduğu gibiyse (kullanıcı oynatmadı) model yeni alana
      // sığdırılır; açı aynı kalır (beklerken dönen kamera, ayrılmış hâl).
      if (!this.atHome || !this.model || this.scanning || this.isolated) return;
      void this.fitCurrent(true);
    }, SETTLE_MS);
  }

  /**
   * Seçim, vurgu, izole ya da X-ışını değişince görünümü yeniler. Öne
   * çıkan parçalar kendi malzemesiyle parlar; X-ışınında ve teşhis
   * vurgusunda diğerleri CAD görünümüne geçer, izole edilmişse hiç
   * görünmez. Yalnız seçim modeli karartmaz: kamera parçaya yaklaşırken
   * çevresi de olduğu gibi görünür, seçilen parça parlar.
   */
  private refreshMaterials(): void {
    const ghostOthers = this.scanning === null && this.ghosting();
    for (const part of this.parts) {
      part.node.visible = this.isolated === null || part === this.isolated;
      const weight = this.weights.get(part.id) ?? 0;
      const isSelected = part === this.selected;
      // Tarama ve açılışta parlamanın rengi hep mavi kalsın.
      const isHovered =
        part === this.hovered && !isSelected && this.scanning === null && this.intro === null;
      const stands = isSelected || weight > 0;
      for (const { mesh, normal } of part.meshes) {
        const ghosted = ghostOthers && !stands;
        mesh.material = ghosted ? this.ghost : normal;
        mesh.castShadow = !ghosted;
      }
      const hoverOnly = isHovered && weight === 0;
      part.glow.color.value = hoverOnly ? this.hoverColor : this.glowColor;
      part.glow.strength.value = isSelected
        ? 0.28
        : Math.max(restingGlow(weight), isHovered ? HOVER_GLOW : 0);
    }
    this.emitState();
  }

  private ghosting(): boolean {
    return this.xray || (this.weights.size > 0 && this.ghostHighlights);
  }

  /**
   * Durum değiştiyse uygulamaya bildirir. [force] aynı olsa da gönderir:
   * uygulama iyimser bir değer yazmış olabilir, komut yerine gelmediyse
   * (bulunamayan parça) düğme düzelsin.
   */
  emitState(force = false): void {
    const state: ViewerState = {
      xray: this.ghosting(),
      exploded: this.explodeTarget > 0,
      isolated: this.isolated?.id ?? null,
      selected: this.selected?.id ?? null,
    };
    const key = JSON.stringify(state);
    if (key === this.lastState && !force) return;
    this.lastState = key;
    this.options.onStateChange?.(state);
  }

  /**
   * Tuvalde başlayan dokunuşun parmaklarını izler, [pointerTravel]'ı
   * günceller. Hareket ve bırakma camera-controls gibi belgede dinlenir:
   * parmak tuvalden çıksa da yol sayılır, bırakma kaçmaz. Yol yeni bir
   * dokunuşta sıfırlanır; ikinci parmak inince değil.
   */
  private trackPointers(canvas: HTMLCanvasElement): void {
    const pressed = new Map<number, { x: number; y: number }>();
    const doc = canvas.ownerDocument;
    canvas.addEventListener("pointerdown", (e) => {
      if (pressed.size === 0) this.pointerTravel = 0;
      pressed.set(e.pointerId, { x: e.clientX, y: e.clientY });
    });
    doc.addEventListener(
      "pointermove",
      (e) => {
        const from = pressed.get(e.pointerId);
        if (!from) return;
        this.pointerTravel = Math.max(this.pointerTravel, Math.hypot(e.clientX - from.x, e.clientY - from.y));
      },
      { capture: true },
    );
    // Son parmak kalkınca yol sıfırlanır: sonradan gelen tekerlek ya da
    // kodun kurduğu kadraj eski sürüklemenin yolunu görmesin.
    const release = (e: PointerEvent) => {
      if (pressed.delete(e.pointerId) && pressed.size === 0) this.pointerTravel = 0;
    };
    doc.addEventListener("pointerup", release, { capture: true });
    doc.addEventListener("pointercancel", release, { capture: true });
  }

  /** Sürükleme değil, kısa bir dokunuşsa parça seçilir. */
  private listenForTaps(canvas: HTMLCanvasElement): void {
    let down: { x: number; y: number } | null = null;
    canvas.addEventListener("pointerdown", (e) => (down = { x: e.clientX, y: e.clientY }));
    canvas.addEventListener("pointerup", (e) => {
      if (!down || Math.hypot(e.clientX - down.x, e.clientY - down.y) > TAP_SLOP) return;
      const rect = canvas.getBoundingClientRect();
      const pointer = new THREE.Vector2(
        ((e.clientX - rect.left) / rect.width) * 2 - 1,
        -((e.clientY - rect.top) / rect.height) * 2 + 1,
      );
      const part = this.pick(pointer);
      // Yalnız bir parça gösterilirken boşluğa dokunmak seçimi kaldırmasın.
      if (!part && this.isolated) return;
      this.select(part?.id ?? null);
      if (part) void this.nudge(part.id);
      this.options.onPartTap?.(part?.id ?? null);
    });
  }

  /** Ekrandaki noktanın (-1..1) altındaki görünür parça. */
  private pick(pointer: THREE.Vector2): Part | undefined {
    if (!this.model) return undefined;
    this.raycaster.setFromCamera(pointer, this.camera);
    // Raycaster gizli nesneleri de yakalar; izole görünümde gizli parçalar
    // seçilmesin.
    const hit = this.raycaster.intersectObject(this.model, true).find((h) => isShown(h.object));
    return hit ? this.parts.find((p) => isInside(hit.object, p.node)) : undefined;
  }

  /**
   * Web'de fare parçanın üstüne gelince parça belli belirsiz parlar ve imleç
   * el olur. Yalnız fare olaylarında; dokunmatik ekranda hover yok. Büyük
   * modellerde ışın izleme pahalı olduğu için en çok 20 kez/sn bakılır;
   * sürüklerken, tarama ve açılış sırasında bakılmaz. Kamera fare kıpırdamadan
   * hareket ederse (tekerlek, uçuş, parçalara ayırma) durunca yeniden bakılır.
   */
  private listenForHover(canvas: HTMLCanvasElement): void {
    if (!window.matchMedia("(any-hover: hover)").matches) return;
    let last = 0;
    let pending: number | null = null;
    let mouse: { x: number; y: number } | null = null;
    const cancel = () => {
      if (pending !== null) clearTimeout(pending);
      pending = null;
    };
    const run = () => {
      pending = null;
      last = performance.now();
      if (!mouse || this.scanning || this.intro) return this.setHovered(null);
      const rect = canvas.getBoundingClientRect();
      const pointer = new THREE.Vector2(
        ((mouse.x - rect.left) / rect.width) * 2 - 1,
        -((mouse.y - rect.top) / rect.height) * 2 + 1,
      );
      this.setHovered(this.pick(pointer) ?? null);
    };
    const schedule = () => {
      cancel();
      pending = window.setTimeout(run, Math.max(0, 50 - (performance.now() - last)));
    };
    canvas.addEventListener("pointermove", (e) => {
      if (e.pointerType !== "mouse") return;
      mouse = { x: e.clientX, y: e.clientY };
      if (e.buttons !== 0 || this.scanning || this.intro) {
        cancel();
        this.setHovered(null);
        return;
      }
      schedule();
    });
    canvas.addEventListener("pointerleave", () => {
      mouse = null;
      cancel();
      this.setHovered(null);
    });
    canvas.addEventListener("wheel", () => mouse && schedule(), { passive: true });
    this.controls.addEventListener("rest", () => mouse && schedule());
  }

  /** Üstünde durulan parçayı değiştirir; imleci ve parlamayı yeniler. */
  private setHovered(part: Part | null): void {
    this.renderer.domElement.style.cursor = part ? "pointer" : "";
    if (part === this.hovered) return;
    this.hovered = part;
    this.refreshMaterials();
  }
}

/** Fareyle üstüne gelinen parçanın belli belirsiz, grimsi parlaması. */
const HOVER_GLOW = 0.05;

/** Tarama bittikten sonra kalan parlaklık; olasılıkla orantılı. */
function restingGlow(weight: number): number {
  return weight > 0 ? 0.15 + 0.85 * weight : 0;
}

/** Montaj haritasını indirir; yoksa ya da bozuksa null. */
/** Nesne ve bütün üst düğümleri görünür mü? */
function isShown(object: THREE.Object3D): boolean {
  for (let o: THREE.Object3D | null = object; o; o = o.parent) {
    if (!o.visible) return false;
  }
  return true;
}

/**
 * Şematik modelin bloklarını koliye çevirir: renkleri aynı kalır, üstüne
 * açık gri bir doku biner (bant, kenar gölgesi, karton lifi, yan yüzde
 * "bu taraf yukarı" okları). Doku rengi çarptığı için sistem renkleri
 * korunur. Bloklar tek bir küp geometrisini paylaşır; UV bir kez eklenir.
 */
function applyCartonLook(model: THREE.Object3D): void {
  const texture = cartonTexture();
  const done = new Set<THREE.BufferGeometry>();
  model.traverse((o) => {
    if (!(o instanceof THREE.Mesh)) return;
    if (!done.has(o.geometry)) {
      done.add(o.geometry);
      addCartonUv(o.geometry);
    }
    for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
      // Kendi dokusu olan malzemeye dokunulmaz; şematik modelde yok.
      if (!(m instanceof THREE.MeshStandardMaterial) || m.map) continue;
      m.map = texture;
      m.roughness = 0.8;
      m.metalness = 0;
      m.needsUpdate = true;
    }
  });
}

/**
 * Küpün yüzlerine UV: üst yüz ve iki uç dokunun bantlı sol yarısını,
 * diğer yüzler oklu sağ yarısını kullanır. Bant üstte ortadan geçip
 * uçlardan aşağı iner, gerçek bir koli gibi.
 */
function addCartonUv(geometry: THREE.BufferGeometry): void {
  const position = geometry.getAttribute("position");
  const normal = geometry.getAttribute("normal");
  if (!position || !normal) return;
  // Konum kutunun içinde 0..1'e çekilir; küp birim olmasa da doku taşmaz.
  geometry.computeBoundingBox();
  const { min, max } = geometry.boundingBox!;
  const size = new THREE.Vector3().subVectors(max, min);
  const unit = (v: number, lo: number, span: number) => (span > 0 ? (v - lo) / span : 0.5);
  const uv = new Float32Array(position.count * 2);
  for (let i = 0; i < position.count; i++) {
    const x = unit(position.getX(i), min.x, size.x);
    const y = unit(position.getY(i), min.y, size.y);
    const z = unit(position.getZ(i), min.z, size.z);
    const nx = normal.getX(i);
    const ny = normal.getY(i);
    const nz = normal.getZ(i);
    let u: number;
    let v: number;
    if (ny > 0.5) {
      u = z * 0.5;
      v = x;
    } else if (Math.abs(nx) > 0.5) {
      u = z * 0.5;
      v = y;
    } else if (Math.abs(nz) > 0.5) {
      u = 0.5 + (nz > 0 ? x : 1 - x) * 0.5;
      v = y;
    } else {
      u = 0.5 + x * 0.5;
      v = z;
    }
    uv[i * 2] = u;
    uv[i * 2 + 1] = v;
  }
  geometry.setAttribute("uv", new THREE.BufferAttribute(uv, 2));
}

let cartonCache: THREE.CanvasTexture | null = null;

/** Koli dokusu: sol yarı bantlı yüz, sağ yarı oklu yan yüz. Gri tonlu. */
function cartonTexture(): THREE.CanvasTexture {
  if (cartonCache) return cartonCache;
  const w = 512;
  const h = 256;
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const g = canvas.getContext("2d")!;
  const half = w / 2;
  // Karton zemini ve lifleri: rastgele ama her açılışta aynı.
  let seed = 7;
  const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  g.fillStyle = "#ffffff";
  g.fillRect(0, 0, w, h);
  for (let i = 0; i < 260; i++) {
    const shade = 225 + Math.floor(rand() * 25);
    g.strokeStyle = `rgba(${shade},${shade},${shade},0.4)`;
    g.lineWidth = 0.6 + rand() * 0.8;
    const x = rand() * w;
    const y = rand() * h;
    g.beginPath();
    g.moveTo(x, y);
    g.lineTo(x + (rand() - 0.5) * 10, y + 4 + rand() * 16);
    g.stroke();
  }
  // İki yüzün kenarları: katlanmış karton gibi hafif koyulaşır.
  for (const x0 of [0, half]) {
    const edge = 18;
    const shades: [number, number, number, number, number, number][] = [
      [x0, 0, x0 + edge, 0, 0, 0],
      [x0 + half, 0, x0 + half - edge, 0, 0, 0],
      [x0, 0, x0, edge, 0, 0],
      [x0, h, x0, h - edge, 0, 0],
    ];
    for (const [ax, ay, bx, by] of shades) {
      const grad = g.createLinearGradient(ax, ay, bx, by);
      grad.addColorStop(0, "rgba(120,120,120,0.28)");
      grad.addColorStop(1, "rgba(120,120,120,0)");
      g.fillStyle = grad;
      g.fillRect(x0, 0, half, h);
    }
  }
  // Bant: sol yarının ortasında boydan boya; kenarları ince çizgi, üstünde
  // hafif bir parlaklık.
  const tapeW = half * 0.24;
  const tapeX = half / 2 - tapeW / 2;
  g.fillStyle = "#f7f7f7";
  g.fillRect(tapeX, 0, tapeW, h);
  g.fillStyle = "rgba(255,255,255,0.9)";
  g.fillRect(tapeX + tapeW * 0.18, 0, tapeW * 0.12, h);
  g.strokeStyle = "rgba(150,150,150,0.8)";
  g.lineWidth = 1.5;
  for (const x of [tapeX, tapeX + tapeW]) {
    g.beginPath();
    g.moveTo(x, 0);
    g.lineTo(x, h);
    g.stroke();
  }
  // Yan yüz: "bu taraf yukarı" okları ve boş bir etiket çerçevesi.
  g.strokeStyle = "rgba(110,110,110,0.75)";
  g.fillStyle = "rgba(110,110,110,0.75)";
  g.lineWidth = 3;
  for (const cx of [half + 40, half + 66]) {
    g.beginPath();
    g.moveTo(cx, h * 0.42);
    g.lineTo(cx, h * 0.2);
    g.stroke();
    g.beginPath();
    g.moveTo(cx - 9, h * 0.25);
    g.lineTo(cx, h * 0.14);
    g.lineTo(cx + 9, h * 0.25);
    g.closePath();
    g.fill();
  }
  g.lineWidth = 2;
  g.strokeStyle = "rgba(120,120,120,0.55)";
  g.strokeRect(half + half * 0.5, h * 0.52, half * 0.36, h * 0.28);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  cartonCache = texture;
  return texture;
}

/** Kutunun sekiz köşesi. */
function boxCorners(box: THREE.Box3): THREE.Vector3[] {
  const corners: THREE.Vector3[] = [];
  if (box.isEmpty()) return corners;
  for (const x of [box.min.x, box.max.x])
    for (const y of [box.min.y, box.max.y])
      for (const z of [box.min.z, box.max.z]) corners.push(new THREE.Vector3(x, y, z));
  return corners;
}

type CameraPose = { distance: number; target: THREE.Vector3 };

/**
 * Kullanıcı kamerayı yakınlaştırdı ya da kaydırdı mı (tekerlek, iki parmak).
 * Döndürme parmağın yoluyla ölçülür; burada sayılmaz.
 */
function movedFrom(a: CameraPose, b: CameraPose): boolean {
  const zoom = Math.abs(a.distance - b.distance) / Math.max(a.distance, 1e-6);
  const pan = a.target.distanceTo(b.target) / Math.max(a.distance, 1e-6);
  return zoom > 0.01 || pan > 0.01;
}

/** Bir modelin geometri ve malzemelerini GPU'dan bırakır. */
function disposeModel(model: THREE.Object3D, keep: THREE.Material[]): void {
  model.traverse((o) => {
    if (!(o instanceof THREE.Mesh)) return;
    o.geometry.dispose();
    for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
      if (!keep.includes(m)) m.dispose();
    }
  });
}

function isInside(object: THREE.Object3D, ancestor: THREE.Object3D): boolean {
  for (let o: THREE.Object3D | null = object; o; o = o.parent) {
    if (o === ancestor) return true;
  }
  return false;
}

/**
 * Modelin yüzeyinden yaklaşık [limit] nokta (dünya koordinatında). Her ağdan
 * adımla seçilir; uç noktalar (kanat ucu, kuyruk, namlu) kaçmasın diye her
 * ağın altı eksendeki en uç köşesi de eklenir. Kutunun köşeleri eklenmez:
 * gövde gibi büyük bir ağın kutusu bütün uçağı kaplıyor.
 */
function sampleOutline(model: THREE.Object3D, limit = 6000): THREE.Vector3[] {
  model.updateWorldMatrix(true, true);
  const meshes: THREE.Mesh[] = [];
  let total = 0;
  model.traverse((o) => {
    const mesh = o as THREE.Mesh;
    const position = mesh.isMesh ? mesh.geometry?.getAttribute("position") : undefined;
    if (!position) return;
    meshes.push(mesh);
    total += position.count;
  });
  const step = Math.max(1, Math.ceil(total / limit));
  const points: THREE.Vector3[] = [];
  const v = new THREE.Vector3();
  for (const mesh of meshes) {
    const position = mesh.geometry.getAttribute("position");
    const lo = [Infinity, Infinity, Infinity];
    const hi = [-Infinity, -Infinity, -Infinity];
    const loAt: THREE.Vector3[] = [];
    const hiAt: THREE.Vector3[] = [];
    for (let i = 0; i < position.count; i++) {
      v.fromBufferAttribute(position, i).applyMatrix4(mesh.matrixWorld);
      if (i % step === 0) points.push(v.clone());
      for (let axis = 0; axis < 3; axis++) {
        const value = v.getComponent(axis);
        if (value < lo[axis]) {
          lo[axis] = value;
          loAt[axis] = v.clone();
        }
        if (value > hi[axis]) {
          hi[axis] = value;
          hiAt[axis] = v.clone();
        }
      }
    }
    points.push(...loAt.filter(Boolean), ...hiAt.filter(Boolean));
  }
  return points;
}
