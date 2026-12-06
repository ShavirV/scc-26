"""Difference statistics between a reference wrfout and ours, for the main fields at the last time in each file.

Same computation as the organisers' WRF/scripts/compare.py (nationals repository, 2026-12-06). Their copy stops with
"TypeError: not enough arguments for format string": the header has five columns and four titles. The only change
here is the missing "Std Dev" title. Check on the day whether they have published a corrected script and use theirs.

Usage: python compare.py <reference wrfout> <your wrfout>
"""
import sys

from netCDF4 import Dataset

a, b = Dataset(sys.argv[1]), Dataset(sys.argv[2])
names = ["U", "V", "W", "T", "PH", "QVAPOR", "QRAIN", "MU"]
print("%-8s %12s %12s %13s %12s" % ("Variable", "Minimum", "Maximum", "Average", "Std Dev"))
for v in names:
    if v in a.variables and v in b.variables:
        d = a[v][-1].astype("f8") - b[v][-1].astype("f8")   # last time in each file
        print("%-8s %12.5g %12.5g %13.5g %12.5g" % (v, d.min(), d.max(), d.mean(), d.std()))
