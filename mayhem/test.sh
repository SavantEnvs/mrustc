#!/usr/bin/env bash
# mayhem/test.sh — known-answer tests for the unsanitized oracle build (bin/test/, built by build.sh).
# Each case runs mrustc or minicargo on a fixed input and asserts the output it must produce:
# generated metadata/C, a cross-crate --extern load, specific compile-error messages, and the
# build plan minicargo prints for a manifest. Emits CTRF; exit non-zero iff a case failed.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

MRUSTC="$SRC/bin/test/mrustc"
MINICARGO="$SRC/bin/test/minicargo"
T="$SRC/mayhem/tests"
for b in "$MRUSTC" "$MINICARGO"; do
  [ -x "$b" ] || { echo "missing $b (run mayhem/build.sh)" >&2; emit_ctrf mrustc-kat 0 1; exit 1; }
done
export MRUSTC_TARGET_VER=1.54
W="$(mktemp -d "${TMPDIR:-/tmp}/mrustc-test.XXXXXX")"
trap 'rm -rf "$W"' EXIT
cd "$W"

passed=0; failed=0
ok()   { echo "PASS: $1"; passed=$((passed+1)); }
bad()  { echo "FAIL: $1"; failed=$((failed+1)); }

# 1. Full compile of a no_core rlib: crate metadata + generated C with the mangled `f`.
"$MRUSTC" "$T/e.rs" --crate-type rlib --crate-name e -o libe.rlib > full.log 2>&1
rc=$?
if [ $rc -eq 0 ] && [ -s libe.rlib.hir ] \
   && grep -q '^int32_t  ZRG1c1e1f0g(' libe.rlib.c && grep -q 'rv = arg0;' libe.rlib.c; then ok "rlib-compile"; else bad "rlib-compile (rc=$rc)"; tail -5 full.log; fi

# 2. Load that metadata with --extern and call into it.
"$MRUSTC" "$T/use_e.rs" --crate-type rlib --crate-name u --extern e=libe.rlib -Z stop-after=mir -o u.rlib > ext.log 2>&1
rc=$?
if [ $rc -eq 0 ] && grep -q 'MIR Validate' ext.log; then ok "extern-crate"; else bad "extern-crate (rc=$rc)"; tail -5 ext.log; fi

# 3. A missing item in the extern crate is reported as an error naming it.
"$MRUSTC" "$T/use_e_missing.rs" --crate-type rlib --crate-name u --extern e=libe.rlib -Z stop-after=mir -o u.rlib > ext2.log 2>&1
rc=$?
if [ $rc -ne 0 ] && grep -q 'error:.*nonexistent_fn' ext2.log; then ok "extern-missing-item"; else bad "extern-missing-item (rc=$rc)"; tail -5 ext2.log; fi

# 4. Type mismatch is diagnosed with both types.
"$MRUSTC" "$T/type_mismatch.rs" --crate-type rlib --crate-name fuzz -Z stop-after=mir -o x.rlib > tm.log 2>&1
rc=$?
if [ $rc -ne 0 ] && grep -q 'Type mismatch between ::"fuzz"::A.* and ::"fuzz"::B' tm.log; then ok "type-mismatch"; else bad "type-mismatch (rc=$rc)"; tail -5 tm.log; fi

# 5. An unresolved path is diagnosed during resolve.
"$MRUSTC" "$T/unresolved.rs" --crate-type rlib --crate-name fuzz -Z stop-after=mir -o x.rlib > ur.log 2>&1
rc=$?
if [ $rc -ne 0 ] && grep -q 'error:.*nope' ur.log; then ok "unresolved-path"; else bad "unresolved-path (rc=$rc)"; tail -5 ur.log; fi

# 6. minicargo -n prints the exact build plan for a manifest (lib then bin, default feature on).
mkdir -p pkg && cp "$SRC/mayhem/minicargo-toml/testsuite/Cargo.toml" pkg/
(cd pkg && "$MINICARGO" . -n -o out) > mc.log 2>&1
rc=$?
if [ $rc -eq 0 ] \
   && grep -q -- "--cfg feature=\"a\" --crate-name fuzzpkg --crate-type rlib --crate-tag 0_1_0_H1 --edition 2018" mc.log \
   && grep -q -- "--crate-name tool --crate-type bin --crate-tag 0_1_0_H1 --extern fuzzpkg=out/libfuzzpkg-0_1_0_H1.rlib" mc.log \
   && ! grep -q 'feature="b"' mc.log; then ok "minicargo-plan"; else bad "minicargo-plan (rc=$rc)"; cat mc.log; fi

# 7. A malformed manifest is rejected with the TOML parser's message.
mkdir -p badpkg && cp "$T/bad.toml" badpkg/Cargo.toml
(cd badpkg && "$MINICARGO" . -n -o out) > mcb.log 2>&1
rc=$?
if [ $rc -ne 0 ] && grep -q 'Cargo.toml:1: Unexpected token after key - SquareOpen' mcb.log; then ok "minicargo-bad-toml"; else bad "minicargo-bad-toml (rc=$rc)"; cat mcb.log; fi

cd "$SRC"
emit_ctrf mrustc-kat "$passed" "$failed"
