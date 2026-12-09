# MathWorks challenge: MATLAB (nationals, 10 %)

Rules: `MATHWORKS/README.md` in <https://github.com/chpc-tech-eval/scc-nationals26> (read 2026-12-06).
**"Challenge details will be released soon"**: the workload itself is not published. What is known: it "tests your ability to use
MATLAB's parallel computing tools to get the fastest possible execution time on your cluster hardware", MATLAB **R2026a** is the
tested release, and the products to install are MATLAB, MATLAB Coder, MATLAB Compiler, MATLAB Compiler SDK, Optimization Toolbox,
Parallel Computing Toolbox, Statistics and Machine Learning Toolbox, Aerospace Toolbox.

This directory therefore provides the parts that do not depend on the workload:

| File | Purpose |
|---|---|
| `install.sh` | per-node installation exactly as the organisers describe (dependency list for `ubi9`, `mpm`, local path `/usr/local/MATLAB/R2026a`) |
| `run.sh` | `matlab -nodisplay -batch "cd('<dir>'); <function>(<args>);"` under Slurm, timed, with the core count passed as `SCC_WORKERS` |
| `scc_smoke.m` | licence + Parallel Computing Toolbox check (`parpool`, `parfor` speed-up). Not the challenge. |
| `validate.sh` | fails on licence errors or MATLAB errors |

## Setup (once per node, by hand: licence activation is interactive)
```bash
sudo bash /opt/hpc/repo/benchmarks/matlab/install.sh                        # on head, compute1, compute2
/usr/local/MATLAB/R2026a/bin/glnxa64/MathWorksProductAuthorizer.sh         # on each node, signed in with the team's licence
```
`ssh -X` to the head works after `ansible-playbook playbooks/infrastructure.yml --tags ssh` (this branch adds `X11Forwarding yes`
through `ssh_x11_forwarding`, and `xorg-x11-xauth` to the package list). Compute nodes reach MathWorks through the head's NAT.

## Commands
```bash
hpc bench build matlab --stack os-gcc14-ompi5-openblas        # records whether MATLAB is installed; compiles nothing
hpc bench run   matlab --stack os-gcc14-ompi5-openblas --preset smoke --wait
hpc bench run   matlab --stack os-gcc14-ompi5-openblas --preset node-16 --arg SCRIPT_DIR=/home/team/matlab --arg FUNCTION=challenge --arg ARGS="1000"
```
The stack is irrelevant (MATLAB ships its own math libraries and MPI); one fixed name keeps the results together.

## When the challenge is released
- Put the organisers' code in a directory on `/home`, add presets to `benchmark.yml` (cores, time), add the challenge's own
  correctness check to `validate.sh` and its score line to `metrics`.
- Multi-node execution needs either MATLAB Parallel Server (not in the product list above) or independent MATLAB processes per node
  started by Slurm. Which one is intended is unknown until the details are out; the product list suggests a single-node `parpool`
  ("Processes" or "Threads").
- Tuning levers that are always available: `parpool('Threads')` vs `'Processes'`, worker count (16 cores vs 32 hardware threads),
  `maxNumCompThreads`, and MATLAB's BLAS on AMD: R2026a selects its library itself; `version('-blas')` shows which. Do not set
  undocumented MKL environment switches without checking results.

## Status: IMPLEMENTED, NEVER RUN
No MATLAB installation or licence was available where this was written. `install.sh`, `run.sh` and `scc_smoke.m` are untested.
