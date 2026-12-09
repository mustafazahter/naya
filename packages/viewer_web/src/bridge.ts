// Flutter ile viewer arasındaki mesajlar. İki taraf da bu şekle uyar;
// biri değişirse diğeri de değişmeli (apps/naya/.../model_frame_controller.dart).

/** Parça (düğüm adı) ve 0-1 arası olasılık. */
export interface WeightedPart {
  id: string;
  weight: number;
}

export type ViewerCommand =
  // map: uygulamanın eski sürümleri gönderir; artık kullanılmıyor.
  | { type: "load"; url: string; map?: string }
  | { type: "scan"; id: number; parts: WeightedPart[] }
  | { type: "highlight"; parts: WeightedPart[] }
  | { type: "explode"; amount: number }
  | { type: "focus"; part: string }
  | { type: "isolate"; part: string | null }
  | { type: "xray"; enabled: boolean }
  /** Uygulamanın modelin üstüne çizdiği düğmelerin kapladığı kenarlar (CSS px). */
  | { type: "insets"; top: number; right: number; bottom: number; left: number; overflow?: number }
  /** Uygulamanın teması: X-ışınının hayalet rengi zemine göre seçilir. */
  | { type: "theme"; dark: boolean }
  | { type: "reset" };

export type ViewerEvent =
  | { type: "ready" }
  /** Model inerken 0-1 arası ilerleme. */
  | { type: "progress"; value: number }
  | { type: "loadFailed" }
  | { type: "partTap"; part: string | null }
  /** Viewer'a odaklıyken Esc: uygulama açık kartı kapatır. */
  | { type: "escape" }
  /** Yarıda kesilen tarama da biter; [id] hangi taramanın bittiğini söyler. */
  | { type: "scanDone"; id: number }
  /** Görünümün gerçek durumu; uygulamanın düğmeleri bunu gösterir. */
  | { type: "state"; xray: boolean; exploded: boolean; isolated: string | null; selected: string | null };
