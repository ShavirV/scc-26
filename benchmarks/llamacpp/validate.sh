#!/bin/bash
# What can be checked without the organisers' scripts: the pinned release was built, the tool produced a number, and for
# the serving test no request failed and the servers really processed the prompts.
src="$HPC_INSTALL_DIR/SOURCE.txt"
grep -q 'd81235049384534c167caea52b85a694f6103d14' "$src" 2>/dev/null || { echo "build is not llama.cpp v0.6.0 (d812350)"; exit 1; }
score=$(sed -n 's/^SCORE=//p' stdout.txt | tail -n1)
[ -n "$score" ] || { echo "no SCORE line"; exit 1; }
case "${HPC_ARG_MODE:-}" in
bench|batched)
    awk -v s="$score" 'BEGIN {exit !(s > 0)}' || { echo "speed is zero"; exit 1; }
    echo "NOTE: the competition score is speed x min(1, PPL_baseline/PPL)^7.3: run the 'ppl' preset with the same MODEL and FLAGS"
    ;;
ppl)
    grep -q '^PPL=' stdout.txt || { echo "no perplexity"; exit 1; }
    awk -v s="$score" 'BEGIN {if (s < 0.999) printf "WARNING: quality factor %.4f < 1: this model/flag set loses %.1f%% of its speed score\n", s, (1 - s) * 100}'
    ;;
serve)
    [ "${HPC_ARG_CLIENT:-practice}" = "practice" ] || exit 0
    failed=$(sed -n 's/^FAILED=//p' stdout.txt | tail -n1)
    [ "${failed:-1}" = "0" ] || { echo "$failed request(s) failed: any failed request fails Test 3"; exit 1; }
    ptok=$(sed -n 's/^PROMPT_TOKENS_TOTAL=//p' stdout.txt | tail -n1)
    [ "${ptok:-0}" -gt 0 ] || { echo "servers report no processed prompt tokens (--metrics missing?)"; exit 1; }
    for f in server-*.cmd; do grep -q -- '--metrics' "$f" || { echo "$f: server started without --metrics"; exit 1; }; done
    ;;
esac
exit 0
