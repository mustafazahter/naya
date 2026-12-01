import * as THREE from "three";

/**
 * Parçaya kenar parlaması (rim glow) ekler. Malzemenin kopyasına küçük bir
 * shader eki konur; güç 0 iken görünüm değişmez. Tam ekran son işleme
 * (bloom, outline pass) yerine bu yolu seçtik: telefonda da her karede tek
 * çizim, fazladan geçiş yok.
 */
export class Glow {
  /** 0 = parlama yok. Tarama ve vurgu bunu değiştirir. */
  readonly strength = { value: 0 };
  readonly color: { value: THREE.Color };

  constructor(color: THREE.Color) {
    this.color = { value: color };
  }

  /** [material]'in bu parçaya özel, parlayabilen kopyası. */
  apply(material: THREE.Material): THREE.Material {
    const copy = material.clone();
    copy.onBeforeCompile = (shader) => {
      shader.uniforms.glowStrength = this.strength;
      shader.uniforms.glowColor = this.color;
      shader.fragmentShader = shader.fragmentShader
        .replace(
          "#include <common>",
          "#include <common>\nuniform float glowStrength;\nuniform vec3 glowColor;",
        )
        .replace(
          "#include <emissivemap_fragment>",
          [
            "#include <emissivemap_fragment>",
            // Kenara yaklaştıkça artan ışık: parça hacmini kaybetmeden öne çıkar.
            "float nayaRim = 1.0 - abs(dot(normal, normalize(vViewPosition)));",
            "totalEmissiveRadiance += glowColor * glowStrength * (0.3 + 2.4 * pow(nayaRim, 2.0));",
          ].join("\n"),
        );
    };
    // Bütün parlayan kopyalar aynı shader'ı kullansın; her biri için ayrı
    // derleme olmasın.
    copy.customProgramCacheKey = () => "naya-glow";
    return copy;
  }
}

/**
 * Teşhis taramasının lazer perdesi: parlak bir ana perde ve arkasında
 * gittikçe sönen üç yankı. Perdede ince tarama çizgileri ve parlak bir
 * çekirdek var. Normal karışım: açık ve koyu zeminde de görünür.
 * Grup yerel z ekseni boyunca ilerler; `scale.z` -1 ise yankılar öbür
 * yanda kalır (gidip gelen taramada).
 */
export function scanBand(height: number, depth: number, color: THREE.Color, spacing: number): THREE.Group {
  const group = new THREE.Group();
  const layers = [1, 0.42, 0.2, 0.08];
  layers.forEach((strength, i) => {
    const material = new THREE.ShaderMaterial({
      uniforms: {
        bandColor: { value: color },
        opacity: { value: 0 },
        core: { value: i === 0 ? 1 : 0 },
      },
      vertexShader: /* glsl */ `
        varying vec2 vUv;
        void main() {
          vUv = uv;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }`,
      fragmentShader: /* glsl */ `
        uniform vec3 bandColor;
        uniform float opacity;
        uniform float core;
        varying vec2 vUv;
        void main() {
          // Kenarlara doğru söner.
          float y = smoothstep(0.0, 0.18, vUv.y) * smoothstep(1.0, 0.82, vUv.y);
          float x = smoothstep(0.0, 0.3, vUv.x) * smoothstep(1.0, 0.7, vUv.x);
          // İnce yatay tarama çizgileri.
          float lines = 0.7 + 0.3 * step(0.5, fract(vUv.y * 90.0));
          // Ana perdenin ortasından geçen parlak yatay çizgiler.
          float glint = core * (pow(1.0 - abs(vUv.y - 0.5) * 2.0, 18.0) * 0.6);
          vec3 tint = mix(bandColor, vec3(1.0), 0.25 * core + glint);
          gl_FragColor = vec4(tint, opacity * y * x * (0.34 * lines + glint));
        }`,
      transparent: true,
      depthWrite: false,
      side: THREE.DoubleSide,
    });
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(depth, height), material);
    mesh.position.z = -i * spacing;
    mesh.renderOrder = 10 - i;
    mesh.userData.strength = strength;
    group.add(mesh);
  });
  return group;
}

/** Perdenin görünürlüğü (0-1); yankılar kendi oranlarıyla. */
export function setBandOpacity(band: THREE.Group, value: number): void {
  for (const child of band.children) {
    const mesh = child as THREE.Mesh;
    (mesh.material as THREE.ShaderMaterial).uniforms.opacity.value = value * (mesh.userData.strength as number);
  }
}
