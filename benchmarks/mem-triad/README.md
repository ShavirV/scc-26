# mem-triad

Memory-bandwidth probe used by `validate.yml --tags perf` and to compare compilers, `OMP_PROC_BIND`/`OMP_PLACES`,
THP and SMT settings. Only 4 of 12 memory channels may be populated on the compute nodes (see
`docs/assumptions-and-open-questions.md`), so compare against the measured value on the day, not the datasheet.
Primary metric: `TRIAD_GBS` (best of N repetitions).
