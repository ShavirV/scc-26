function scc_smoke()
% Licence and Parallel Computing Toolbox check for the cluster nodes. Not the challenge workload.
% Prints SCC_WORKERS=<n> and SCC_PARFOR_SPEEDUP=<x> for the benchmark framework.
    fprintf('MATLAB %s on %s\n', version, getenv('HOSTNAME'));
    assert(license('test', 'Distrib_Computing_Toolbox') == 1, 'Parallel Computing Toolbox licence not available');
    n = str2double(getenv('SCC_WORKERS'));
    if isnan(n) || n < 1, n = feature('numcores'); end
    work = @() sum(svd(rand(300)));
    m = 4 * n;
    tic; s = 0; for i = 1:m, s = s + work(); end; tSerial = toc;
    pool = parpool('Processes', n);
    cleanup = onCleanup(@() delete(pool));
    parfor i = 1:n, work(); end                 % warm the workers up
    tic; p = 0; parfor i = 1:m, p = p + work(); end; tPar = toc;
    assert(isfinite(s) && isfinite(p), 'non-finite result');
    fprintf('SCC_WORKERS=%d\n', pool.NumWorkers);
    fprintf('SCC_PARFOR_SPEEDUP=%.2f\n', tSerial / tPar);
end
