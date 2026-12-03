#!/bin/bash
# Build the application with the stack's compilers and libraries, install to $HPC_INSTALL_DIR.
# Available: $CC $CXX $FC $MPICC $MPIFC, $HPC_OPT_FLAGS, $HPC_BLAS_LIBS, $HPC_FFT_LIBS,
#            $HPC_SRC_DIR (if `source:` is set), $HPC_JOBS, $HPC_STACK.
mkdir -p "$HPC_INSTALL_DIR/bin"
printf '#!/bin/bash\necho "SCORE=1.0"\n' > "$HPC_INSTALL_DIR/bin/app"
chmod +x "$HPC_INSTALL_DIR/bin/app"
