"""Supercell figure: strongest updraft (column maximum of W) and accumulated rain, at the last time in the file.

The organisers' WRF/scripts/vizqss.py (nationals repository, 2026-12-06) is a byte-for-byte copy of compare.py and
plots nothing, so this is our own script following their description: "a map of the strongest updraft and a map of
peak rain at the end of the run", written to supercell.png. If they publish the real vizqss.py, use that one.

Usage: python vizqss.py <wrfout file>
"""
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from netCDF4 import Dataset  # noqa: E402

nc = Dataset(sys.argv[1])
t = -1
dx_km = float(nc.getncattr("DX")) / 1000.0
dy_km = float(nc.getncattr("DY")) / 1000.0
wmax = nc["W"][t].max(axis=0)                    # (south_north, west_east): strongest updraft in each column, m/s
rain = nc["RAINNC"][t]                           # accumulated grid-scale rain, mm
when = b"".join(nc["Times"][t]).decode()
extent = [0, wmax.shape[1] * dx_km, 0, wmax.shape[0] * dy_km]

fig, axes = plt.subplots(1, 2, figsize=(13, 5.5))
for ax, field, label, cmap in ((axes[0], wmax, "Strongest updraft in the column (m/s)", "magma"),
                               (axes[1], rain, "Accumulated rain (mm)", "Blues")):
    m = ax.imshow(field, origin="lower", extent=extent, cmap=cmap, aspect="equal")
    fig.colorbar(m, ax=ax, label=label)
    ax.set_title("%s\nmax %.1f" % (label, float(field.max())))
    ax.set_xlabel("x (km)")
    ax.set_ylabel("y (km)")
fig.suptitle("WRF em_quarter_ss supercell, %d x %d columns, dx = %.0f m, %s"
             % (wmax.shape[1], wmax.shape[0], dx_km * 1000, when))
fig.savefig("supercell.png", dpi=150, bbox_inches="tight")
print("wrote supercell.png for", when)
