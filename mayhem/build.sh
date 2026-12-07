#!/usr/bin/env bash
# mayhem/build.sh — build mrustc + minicargo twice, with upstream's own Makefiles:
#   1. an oracle build with the project's NORMAL flags -> bin/test/{mrustc,minicargo} (mayhem/test.sh)
#   2. the fuzz build with ASan+UBSan (halting) + SanCov + DWARF 3 -> bin/{mrustc,minicargo}
# The two builds keep separate object dirs (.obj/test/, .obj/fuzz/ — upstream's .gitignore ignores
# `.*` and `/bin`), so a re-run only recompiles what changed. Upstream archives
# (bin/mrustc.a, bin/common_lib.a) have fixed names, so they are removed before each phase and
# re-archived from that phase's objects.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"

reset_archives() { rm -f bin/mrustc bin/mrustc.debug bin/mrustc.a bin/common_lib.a bin/minicargo bin/minicargo.debug; }

# 1) Oracle build: upstream's default flags (-O2 -g), unsanitized.
reset_archives
make -j"$MAYHEM_JOBS" CXX="$CXX" OBJDIR=.obj/test/ \
     CXXFLAGS_EXTRA="$COVERAGE_FLAGS" LINKFLAGS_EXTRA="$COVERAGE_FLAGS" bin/mrustc
make -j"$MAYHEM_JOBS" -C tools/minicargo CXX="$CXX" OBJDIR=.obj/test/ \
     CXXFLAGS_EXTRA="$COVERAGE_FLAGS" LINKFLAGS_EXTRA="$COVERAGE_FLAGS"
mkdir -p bin/test
mv -f bin/mrustc bin/minicargo bin/test/

# 2) Fuzz build: the whole project instrumented (sanitizers + SanCov), DWARF <= 3, not stripped
#    (STRIP/OBJCOPY no-ops so symbols stay in the binary for triage).
reset_archives
# Two UBSan checks are relaxed because at HEAD they fire on nearly every valid crate, before any
# fuzzed byte matters (upstream db7213ba notes both as known, never-dereferenced UB):
#   null            reference binding to a null GenericParams (hir_typeck/static.cpp:1725)
#   pointer-overflow `next = it+1` on an empty statement vector (mir/optimise.cpp:5309)
# ASan still reports any real null dereference / out-of-bounds access; the rest of UBSan stays halting.
FUZZ_CXXFLAGS="$SANITIZER_FLAGS -fno-sanitize=null,pointer-overflow -fsanitize=fuzzer-no-link $DEBUG_FLAGS"
mkdir -p .obj/fuzz
# LeakSanitizer off at build time (leaks are not the bug class fuzzed here).
$CXX $FUZZ_CXXFLAGS -c mayhem/lsan_off.cc -o .obj/fuzz/lsan_off.o
FUZZ_LDFLAGS="$FUZZ_CXXFLAGS $SRC/.obj/fuzz/lsan_off.o"
make -j"$MAYHEM_JOBS" CXX="$CXX" OBJDIR=.obj/fuzz/ STRIP=true OBJCOPY=true \
     CXXFLAGS_EXTRA="$FUZZ_CXXFLAGS" LINKFLAGS_EXTRA="$FUZZ_LDFLAGS" bin/mrustc
make -j"$MAYHEM_JOBS" -C tools/minicargo CXX="$CXX" OBJDIR=.obj/fuzz/ STRIP=true OBJCOPY=true \
     CXXFLAGS_EXTRA="$FUZZ_CXXFLAGS" LINKFLAGS_EXTRA="$FUZZ_LDFLAGS"
ls -l bin/mrustc bin/minicargo bin/test/mrustc bin/test/minicargo
