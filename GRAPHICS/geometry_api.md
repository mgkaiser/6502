# Geometry interfaces

Existing firmware F036 matrix, F039 transform, F03C dot, F03F cross, F042 bulk and F045 segment intersection use the extended descriptor documented in KERNAL.md. CUBEMAT contains demo-local convex quad near clipping, projected winding, face depth sort, uniform scale and translation. These are not yet callable KERNAL polygon services.

## Phase 5.1 hardware contract

Matrix is column-major signed Q8.8, low 16 bits row 0 column 0. Vertex and translation pack X,Y,Z from low to high. Result = floor(matrix * vertex / 256) + translation per component, checked against signed 16-bit range. Start accepted when idle; inputs latched. Busy lasts nine MAC clocks on success; done/error sticky until next accepted start. On error previous result retained. No REU or MMIO integration yet.
