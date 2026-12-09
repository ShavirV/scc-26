# WRF build check and benchmark 2: scaled supercell (nationals, 3 % + 1 % visualisation)

Rules: `WRF/WRF.md` sections 4 and 6 in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06). Shared WRF notes
(version, broken instructions, build matrix, build switches) are in [`../wrf-conus12km/README.md`](../wrf-conus12km/README.md).

| | |
|---|---|
| Build check (`check`) | stock `em_quarter_ss` (42 x 42 x 41, 12 s steps, 60 min). Pass: `rsl.error.0000` ends with `SUCCESS COMPLETE WRF` and `wrfout_d01_*` exists. **Submit the last 20 lines of `rsl.error.0000`** (kept as `rsl.error.0000.tail20`). |
| Benchmark 2 (`scaled-*`) | the same case with six namelist edits, first value of each list only: `run_minutes 120`, `e_we 657`, `e_sn 657`, `dx 125`, `dy 125`, `time_step 0`, `time_step_fract_num 3`, `time_step_fract_den 4` -> 657 x 657 x 41 (about 18 M cells), 0.75 s steps, 9600 steps |
| May NOT change | grid, time step, simulated time, physics; "leave everything else as it is" |
| Result | wall time, mean s/step (as benchmark 1) |
| Correctness | `compare.py <reference-file> wrfout_d01_0001-01-01_00:00:00`: averages about 0, standard deviations "within a reasonable range" |
| Visualisation | `vizqss.py wrfout_d01_0001-01-01_00:00:00` -> `supercell.png` |

## Commands
```bash
hpc bench build wrf-supercell --stack os-gcc14-ompi5-apps
hpc bench run   wrf-supercell --stack os-gcc14-ompi5-apps --preset check --wait        # the build check
hpc bench run   wrf-supercell --stack os-gcc14-ompi5-apps --preset scaled-short         # 160 steps of the big grid: layout tuning
hpc bench run   wrf-supercell --stack os-gcc14-ompi5-apps --preset scaled-48 --arg REFERENCE=/path/reference_wrfout
```
`run.sh` builds a fresh run directory from the build's copy of `test/em_quarter_ss`, applies the edits with a helper that fails if a
key is missing, prints the diff against the stock namelist, runs `ideal.exe` (1 process) and then `wrf.exe`. `validate.sh` re-derives
the list of changed keys and fails if it is not exactly the eight prescribed ones (layout/tiling/quilting keys are exempt).

## Things to know
- **`ideal.exe` is serial and memory-hungry** at 657 x 657. Slurm runs the job script on the first node of the allocation; with
  three nodes that is `compute1` (128 GB). On a head-only job (64 GB) check `MemAvailable`, which `run.sh` prints, or pass
  `--arg IDEAL_NODE=compute1`.
- **Disk:** a history frame every 30 simulated minutes, each about 18 M cells x many 3-D fields: several GB per frame, five frames.
  `/home` is the head's NFS export. History output cost shows up as `io_write_s`; quilting (`--arg IO_QUILT=1,2`) is the allowed lever.
- `namelist.input` has `run_minutes` AND `end_minute = 120`; WRF uses the `run_*` values, so only `run_minutes` matters, as
  prescribed.
- The stock namelist keeps `khdif = kvdif = 500` and the 2 km-era damping at 125 m spacing. "Leave everything else as it is" is
  followed literally. If the scaled run aborts with CFL errors, that is a question for the organisers, not a setting to tune.

## Helper scripts
- `compare.py`: the organisers' script with its one bug fixed (their header line has five columns and four titles and raises
  `TypeError`). Same numbers.
- `vizqss.py`: **our own.** The organisers' `scripts/vizqss.py` is a copy of `compare.py` and draws nothing. Ours follows their
  description (strongest updraft, rain at the end of the run, `supercell.png`). Use theirs if they publish a corrected one.

## Status
- **Compiled and validated (build check only)** in the authoring container (GCC 13.3, Open MPI 4.1.6, parallel HDF5 1.14.6,
  NetCDF-C 4.9.3, NetCDF-Fortran 4.6.2, all from this repository's recipes): `dmpar` build of `em_quarter_ss` from the pinned
  release tarball; configure option 34 was found from the menu; `wrf.exe` and `ideal.exe` produced. The `check` preset (stock
  case, 4 ranks) ended with `wrf: SUCCESS COMPLETE WRF`, 299 timed steps, `wrfout_d01_0001-01-01_00:00:00` written, validation
  passed. `compare.py` and `vizqss.py` ran on that output (figure checked by eye).
- Build time there: about 40 minutes on 3 cores. `module_first_rk_step_part1.F` alone compiles for 10+ minutes on one core with
  gfortran: the build is not hung.
- **Never run:** every `scaled-*` preset (18 M cells do not fit that container), the eight-key edit on a real run (the helper and
  the validation rule were unit-tested on the namelist only), `dm+sm`, `WRF_OPT=stack`, AOCC/flang, GCC 14, Slurm, the cluster.

## Open questions for the organisers
- Where does the benchmark 2 `<reference-file>` come from, and what standard deviation is "reasonable"?
- Is the published `vizqss.py` going to be replaced?
- How are the speed marks awarded ("to be decided" in the text)?
