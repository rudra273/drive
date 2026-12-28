# Forest conifers

Fir and pine for the forest world, made from three Poly Haven scans (`fir_sapling_medium` a b c for the shapes, `fir_tree_01` for the branch pictures, `pine_tree_01`, CC0). `build/build.sh` rebuilds everything; it needs the scans, see its first line.

- `mesh/fir_{a,b,c}_0`, `fir_{a,b,c}_1`, `pine_1`: light meshes (556-796, 174, 120 triangles) whose branches stand where the scan's branches are. Shader: `worlds/shaders/conifer`.
- `tex/trees.png`: photographed branches and bark. `tex/imp.png`, `imp_n.png`: eight far views of each whole scan, one row per tree, drawn with the common `impostor` shader.
- `MESH_ONLY=1` skips the far views while shaping the meshes. After a mesh change only `bake.gd` is needed, the world keeps paths to the files.
