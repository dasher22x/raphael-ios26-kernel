# iOS 26 screen loader (raphael)

Built by `.github/workflows/loader26.yml`; the results are artifacts only, nothing is released.

- `bgmtl-inject.dylib`: Chlorophyll's inject (ry-diffusion/Chlorophyll @ 3f17929, MIT) for `backboardd`, compiled from the
  same source and patches (0001, 0002: as in run head e2e3339) as the published `Chlorophyll-ios26.tar.gz`, and linked to the
  `libbgair` / `libdrm` in it. 0003 adds a guard that counts unhealthy Metal launches across reboots (3, then CPU renderer).
- `bgmtl-env.dylib`: the Metal gate that loads before the inject (UniXNU raphael @ 0bab83a, built from its own script).
- `sweetpb26.dylib`: PosterBoard on the HFS+ root (ry-diffusion/Bergamota @ 3ec24ca), fetched at build time.
