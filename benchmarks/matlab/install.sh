#!/bin/bash
# Install MATLAB R2026a locally on THIS node, as the organisers' README prescribes (local, non-shared location on each
# node so the licence is set up per node). Run as root on every node; needs internet (compute nodes: through the head's NAT).
#     sudo bash benchmarks/matlab/install.sh            # all nodes, e.g.  pdsh -w compute[1-2] sudo bash /opt/hpc/repo/benchmarks/matlab/install.sh
# Afterwards, ON EACH NODE, activate the licence (needs a display: ssh -X, or the activation client's console prompts):
#     /usr/local/MATLAB/R2026a/bin/glnxa64/MathWorksProductAuthorizer.sh
# Not run anywhere yet: MathWorks hosts were unreachable from the authoring environment.
set -euo pipefail
release=${MATLAB_RELEASE:-R2026a}
dest=${MATLAB_DEST:-/usr/local/MATLAB/$release}
deps=${MATLAB_DEPS:-ubi9}               # Rocky 9
products="MATLAB MATLAB_Coder MATLAB_Compiler MATLAB_Compiler_SDK Optimization_Toolbox Parallel_Computing_Toolbox Statistics_and_Machine_Learning_Toolbox Aerospace_Toolbox"
[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }
rel_lc=$(echo "$release" | tr '[:upper:]' '[:lower:]')
list=$(curl -fsSL "https://raw.githubusercontent.com/mathworks-ref-arch/container-images/main/matlab-deps/$rel_lc/$deps/base-dependencies.txt")
# shellcheck disable=SC2086
dnf install -y --skip-broken $list xorg-x11-xauth | tee /root/matlab-deps-install.log
grep -i -E 'skip|no match' /root/matlab-deps-install.log || true
if [ -x "$dest/bin/matlab" ]; then
    echo "$dest already installed"
else
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/mpm" https://www.mathworks.com/mpm/glnxa64/mpm
    chmod +x "$tmp/mpm"
    # shellcheck disable=SC2086
    "$tmp/mpm" install --release="$release" --destination="$dest" --products $products
    rm -rf "$tmp"
fi
"$dest/bin/matlab" -nodisplay -batch "disp(version)" || echo "MATLAB installed but not licensed yet: run $dest/bin/glnxa64/MathWorksProductAuthorizer.sh on this node"
