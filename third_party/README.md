# Third-party transform toolboxes

`filters.m`'s `shearlet` method detects a real transform toolbox on the
MATLAB path via `exist(...)`. There is no approximation fallback -- if the
toolbox isn't found, `filters.m` errors immediately
(`filters:missingDependency`), same as `classical`/`haar`/`daubechies`/
`meyer` erroring without the Image Processing/Wavelet Toolbox.

## Shearlet -- ShearLab 3D (vendored here)

`third_party/ShearLab3Dv11/` contains the `2D/` and `Util/` subset of
[ShearLab 3D v1.1](http://shearlab.math.lmu.de/software), downloaded
directly from the authors' site. It is licensed **GPLv3** (see
`ShearLab3Dv11/licenseGPL30.m` and `ShearLab3Dv11/copyright.m`) with no
registration gate, is pure MATLAB (no mex/compile step for the CPU path
used here), and its API (`SLgetShearletSystem2D`, `SLsheardec2D`,
`SLshearrec2D`) is exactly what `filters.m` calls. 3D/, Complex/, CUDA,
and the example-data folders were left out since this project only uses
2D grayscale images.

`wiener_benchmark.m` adds `third_party/ShearLab3Dv11` (and subfolders) to
the path automatically if the folder exists. If you use `filters.m`
directly without going through the test bench, add it yourself:

```matlab
addpath(genpath(fullfile("third_party", "ShearLab3Dv11")));
```

If you use or cite this code, cite (per `ShearLab3Dv11/copyright.m`):
G. Kutyniok, W.-Q. Lim, R. Reisenhofer, "ShearLab 3D: Faithful Digital
Shearlet Transforms Based on Compactly Supported Shearlets," ACM Trans.
Math. Software 42 (2016).

## Curvelet / contourlet -- removed

Curvelet (CurveLab-backed) and contourlet (Nonsubsampled Contourlet
Toolbox-backed) filters were explored earlier in the project but were
removed from `filters.m` entirely. Both toolboxes were license-gated or
had unverified redistribution licenses, making them impractical
dependencies for a reproducible team project. The 6 filters in
`filters.m` (classical, fourier, haar, daubechies, meyer, shearlet) only
need the ShearLab toolbox documented above.
