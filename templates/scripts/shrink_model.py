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
- Dokular en çok `--texture` piksele indirilir ve JPEG olarak yeniden
  kodlanır; saydamlığı kullanılan dokuyu dışa aktarıcı kendisi PNG yapar.
- Draco nicemlemesi düşürülür: konum 12, normal 8, doku koordinatı 10 bit
  (varsayılan 14/10/12). 15 m'lik uçakta konum adımı ~4 mm.

Sahnede düğüm adları, ebeveynler ve dünya kutuları denetlenir; yazılan
GLB'nin düğüm adları ve ağacı da kaynağınkiyle karşılaştırılır. Tutmazsa
çıktı silinir.
"""
import json
import os
import struct
import sys

import bpy
import numpy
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
    # Paylaşılan ya da şekil anahtarlı mesh'te değiştirici uygulanamıyor.
    shared = o.data.users > 1 or o.data.shape_keys is not None
    if shared and tris > opts['--max-tris']:
        print('ATLANDI', o.name, 'paylaşılan ya da şekil anahtarlı')
    if tris > opts['--max-tris'] and not shared and not any(k in o.name for k in keep):
        mod = o.modifiers.new('sadelestir', 'DECIMATE')
        mod.ratio = max(opts['--min-ratio'], opts['--max-tris'] / tris)
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
    tris_after += sum(len(p.vertices) - 2 for p in o.data.polygons)

# 2. Dokular. Ölçek değişikliği görüntüyü "kirli" saymıyor; dışa aktarıcı
# kaynağın baytlarını olduğu gibi yazmasın diye pikseller yeni bir
# görüntüye kopyalanır ve malzemeler ona bağlanır.
for image in list(bpy.data.images):
    if image.size[0] == 0:
        continue
    w, h = image.size
    scale = min(1.0, opts['--texture'] / max(w, h))
    image.scale(max(1, round(w * scale)), max(1, round(h * scale)))
    w, h = image.size
    px = numpy.empty(w * h * 4, numpy.float32)
    image.pixels.foreach_get(px)
    fresh = bpy.data.images.new(image.name + '_k', w, h, alpha=True)
    fresh.colorspace_settings.name = image.colorspace_settings.name
    fresh.pixels.foreach_set(px)
    fresh.file_format = 'JPEG'
    fresh.pack()
    image.user_remap(fresh)
    name = image.name
    bpy.data.images.remove(image)
    fresh.name = name
    print('DOKU', name, (w, h))

# 3. Denetim: aynı düğümler, aynı ebeveynler, kutular ~aynı yerde.
after = snapshot()
problems = []
if set(before) != set(after):
    problems.append(f'düğüm farkı: {set(before) ^ set(after)}')
size = max((b[2][1] - b[2][0]).length for b in before.values() if b[2]) if any(
    b[2] for b in before.values()) else 1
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
    export_image_format='JPEG',
    export_image_quality=opts['--quality'],
    export_draco_mesh_compression_enable=True,
    export_draco_mesh_compression_level=7,
    export_draco_position_quantization=12,
    export_draco_normal_quantization=8,
    export_draco_texcoord_quantization=10,
)


def gltf_tree(path):
    """GLB'deki düğüm adları ve her düğümün ebeveyninin adı."""
    data = open(path, 'rb').read()
    length = struct.unpack('<I', data[12:16])[0]
    doc = json.loads(data[20:20 + length])
    nodes = doc.get('nodes', [])
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []):
            parent[c] = nodes[i].get('name')
    return sorted((n.get('name'), parent.get(i)) for i, n in enumerate(nodes))


# 4. Yazılan dosya kaynakla aynı ağaçta mı (adlar kesilmiş, .001 eklenmiş,
# düğüm düşmüş olabilir).
if gltf_tree(src) != gltf_tree(out):
    os.remove(out)
    print('SORUN düğüm ağacı kaynakla tutmuyor; çıktı silindi')
    sys.exit(1)
print('ÜÇGEN', tris_before, '->', tris_after)
