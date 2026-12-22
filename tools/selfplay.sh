#!/usr/bin/env bash
# The computer against itself, half the cores at once: tools/selfplay.sh [games] [chess level] [checkers level]
# Levels: 0 Easy, 1 Normal, 2 Hard.
set -euo pipefail
cd "$(dirname "$0")/.."
games=${1:-40}
mkdir -p build
odin build src/selfplay -collection:versus=. -out:build/selfplay.bin -o:speed
seq 1 "$games" | xargs -P "$(( ($(nproc) + 1) / 2 ))" -I{} build/selfplay.bin {} 1 "${2:-1}" "${3:-1}" |
  awk -v t="$games games, chess level ${2:-1}, checkers level ${3:-1}" '{n[$1]++; m+=$2; c+=$3}
    END {print t; for (o in n) print "  " o ": " n[o]; printf "  average moves %.0f, checkers left %.1f\n", m/NR, c/NR}'
