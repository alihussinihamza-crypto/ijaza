"""يخفّف الشبكة الخام إلى عدد مثلثات يحتمله الهاتف، مع حفظ إحداثيات الخامة. يحتاج pymeshlab (و libopengl0)."""
import sys, numpy as np, pymeshlab
work, target = sys.argv[1], int(sys.argv[2])
src, out = work + '/raw', work + '/low'
v = np.fromfile(src + '/v.bin', dtype=np.float32).reshape(-1, 3).astype(np.float64)
uv = np.fromfile(src + '/uv.bin', dtype=np.float32).reshape(-1, 2).astype(np.float64)
i = np.fromfile(src + '/i.bin', dtype=np.int32).reshape(-1, 3)
print('loaded', v.shape, uv.shape, i.shape, 'bounds', v.min(0), v.max(0))
# Godot flips V on import (1 - v): keep it as Godot has it, and write it back the same way.
mesh = pymeshlab.Mesh(vertex_matrix=v, face_matrix=i, v_tex_coords_matrix=uv)
ms = pymeshlab.MeshSet()
ms.add_mesh(mesh, 'officer')
ms.compute_texcoord_transfer_vertex_to_wedge()
ms.meshing_merge_close_vertices(threshold=pymeshlab.PercentageValue(0.0005))
print('welded', ms.current_mesh().vertex_number(), ms.current_mesh().face_number())
ms.meshing_decimation_quadric_edge_collapse_with_texture(targetfacenum=target, qualitythr=0.5, extratcoordw=2.0, preserveboundary=False, optimalplacement=True, preservenormal=True)
ms.meshing_remove_unreferenced_vertices()
m = ms.current_mesh()
print('result', m.vertex_number(), m.face_number())
np.save(out + '_v.npy', m.vertex_matrix().astype(np.float32))
np.save(out + '_f.npy', m.face_matrix().astype(np.int32))
np.save(out + '_wuv.npy', m.wedge_tex_coord_matrix().astype(np.float32))
print('saved', out)
