"""Şablon modelini ilk açılış için küçültür; düğümler ve adları aynı kalır.

    blender -b --python shrink_model.py -- giriş.glb çıkış.glb \
        [--max-tris 15000] [--min-ratio 0.25] [--texture 1024] [--quality 78] \
        [--keep tire,glass]

Yavaş bağlantıda model ilk açılışın en ağır parçası. Üç şey yapılır:

- Üçgeni `--max-tris`'ten çok olan parçalar o sayıya doğru sadeleştirilir
  (en çok `--min-ratio`'ya kadar). Gidon, zincir, motor içi gibi kaynakta
  çok sık örülmüş parçalar; ekranda fark edilmiyor. Adında `--keep`'teki
  sözlerden biri geçen parçalara dokunulmaz: bisikletin dişli lastikleri
  sadeleşince delik açılıyor, F-16'nın motor kabuğunda içteki kanatlar
  dışarı taşıyor.
- Dokular en çok `--texture` piksele indirilir. Saydamlığı kullanılmayan
  PNG'ler JPEG olur.
- Draco nicemlemesi düşürülür: konum 12, normal 8, doku koordinatı 10 bit
  (varsayılan 14/10/12). 15 m'lik uçakta konum adımı ~4 mm.

Sonunda düğüm adlarının ve dünya kutularının değişmediği denetlenir; biri
değiştiyse dosya yazılmaz.
"""
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:]
src, out = argv[0], argv[1]
opts = {'--max-tris': 15000, '--min-ratio': 0.25, '--texture': 1024,
        '--quality': 78, '--keep': ''}
for i in range(2, len(argv), 2):
    opts[argv[i]] = type(opts[argv[i]])(argv[i + 1])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scene = bpy.context.scene


def world_box(o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return (Vector(map(min, *pts)), Vector(map(max, *pts)))


def snapshot():
    return {
        o.name: (o.type, o.parent.name if o.parent else None,
                 world_box(o) if o.type == 'MESH' else None)
        for o in scene.objects
    }


before = snapshot()

# 1. Sık örülmüş parçaları sadeleştir.
tris_before = tris_after = 0
for o in scene.objects:
    if o.type != 'MESH':
        continue
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    tris_before += tris
    keep = [k for k in opts['--keep'].split(',') if k]
    if tris > opts['--max-tris'] and not any(k in o.name for k in keep):
        mod = o.modifiers.new('sadelestir', 'DECIMATE')
        mod.ratio = max(opts['--min-ratio'], opts['--max-tris'] / tris)
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
    tris_after += sum(len(p.vertices) - 2 for p in o.data.polygons)

# 2. Dokular. Kaynaktaki baytlar olduğu gibi gitmesin diye her doku
# yeniden kodlanır (JPEG kalitesi `--quality`).
any_alpha = False
for image in bpy.data.images:
    if image.size[0] == 0:
        continue
    w, h = image.size
    scale = min(1.0, opts['--texture'] / max(w, h))
    alpha = False
    if image.file_format == 'PNG':
        px = [0.0] * (w * h * 4)
        image.pixels.foreach_get(px)
        alpha = min(px[3::4]) < 0.999
        any_alpha = any_alpha or alpha
    image.scale(max(1, round(w * scale)), max(1, round(h * scale)))
    image.file_format = 'PNG' if alpha else 'JPEG'
    print('DOKU', image.name, (w, h), '->', tuple(image.size), image.file_format)

# 3. Denetim: aynı düğümler, aynı ebeveynler, kutular ~aynı yerde.
after = snapshot()
problems = []
if set(before) != set(after):
    problems.append(f'düğüm farkı: {set(before) ^ set(after)}')
size = max((b[2][1] - b[2][0]).length for b in before.values() if b[2]) or 1
for name, (kind, parent, box) in before.items():
    if name not in after:
        continue
    if after[name][1] != parent:
        problems.append(f'{name}: ebeveyn değişti')
    if box and after[name][2]:
        moved = max((box[0] - after[name][2][0]).length,
                    (box[1] - after[name][2][1]).length)
        if moved > 0.01 * size:
            problems.append(f'{name}: kutu {moved:.3f} kaydı')
if problems:
    print('SORUN', *problems, sep='\n  ')
    sys.exit(1)

bpy.ops.export_scene.gltf(
    filepath=out,
    export_format='GLB',
    # Saydam doku yoksa hepsi JPEG ve yeniden kodlanır; varsa olduğu gibi.
    export_image_format='AUTO' if any_alpha else 'JPEG',
    export_jpeg_quality=opts['--quality'],
    export_draco_mesh_compression_enable=True,
    export_draco_mesh_compression_level=7,
    export_draco_position_quantization=12,
    export_draco_normal_quantization=8,
    export_draco_texcoord_quantization=10,
)
print('ÜÇGEN', tris_before, '->', tris_after)
