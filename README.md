# Advent of Code 2026, solved by AI in x86-64 assembly (and then in Blood)

> **No human wrote, read, or reviewed any code in this repo, and no human read the puzzles.**

This repo is an experiment in solving Advent of Code entirely with AI:

- **The human** pastes each puzzle into the AI without reading it, drops in the puzzle input, and submits whatever number comes back.
- **The AI** ([Claude Code](https://claude.com/claude-code)) reads the puzzle, picks the approach, writes the solution, tests it, and commits it.
- **The language** is x86-64 Linux assembly, chosen to be as hard for a human to read as possible. It uses no C library and no runtime: each program opens the input, parses it, solves the puzzle and prints the answer using raw kernel calls. There is no standard library, so every hash map, sort and number parser is written by hand.

The human doesn't know assembly and isn't going to learn it. If the answer is accepted, the code is done.

At least, that was the plan. After day 12 the human asked for more: make every day as fast as humanly possible, write it all again in a brand-new language called Blood, and say which is faster. [That story is below](#the-sequel-assembly-against-blood).

## Progress

All 12 days are solved, with no wrong answers. These are the times to the first accepted solution, before any of the speed work.

| Day | Part 1 | Part 2 | Total | Wrong answers |
|-----|--------|--------|-------|:-------------:|
| 1   | ⭐ 56s | ⭐ 13s | 1m 9s | 0             |
| 2   | ⭐ 31s | ⭐ 18s | 49s   | 0             |
| 3   | ⭐ 34s | ⭐ 43s | 1m 17s | 0             |
| 4   | ⭐ 30s | ⭐ 44s | 1m 14s | 0             |
| 5   | ⭐ 55s | ⭐ 24s | 1m 19s | 0             |
| 6   | ⭐ 1m 8s | ⭐ 1m 14s | 2m 22s | 0             |
| 7   | ⭐ 1m 24s | ⭐ 2m 24s | 3m 48s | 0             |
| 8   | ⭐ 31s | ⭐ 39s | 1m 10s | 0             |
| 9   | ⭐ 1m 14s | ⭐ 1m 37s | 2m 51s | 0             |
| 10  | ⭐ 57s | ⭐ 7m 43s | 8m 40s | 0             |
| 11  | ⭐ 35s | ⭐ 3m 12s | 3m 47s | 0             |
| 12  | ⭐ 3m 20s | ⭐ 16s | 3m 36s | 0             |

**How time is measured:** from the moment the puzzle is pasted into the AI to the moment it replies with the answer. The times come from the timestamps in the Claude Code session log, not a stopwatch. The time spent submitting the answer on the website isn't counted. A wrong answer is a number the website rejected, and the clock keeps running until the AI produces the accepted one.

## The daily workflow

The whole process is one command, the [`/aoc`](.claude/skills/aoc/SKILL.md) skill for Claude Code:

1. Download the day's input.
2. Type `/aoc`. The AI picks the day, gets the puzzle, writes the assembly, tests it and prints the answer.
3. Submit the answer and say whether it was right. The AI records the time and commits.
4. For part 2, paste the Part Two text with `/aoc`, since the site shows it only to logged-in users.

## The sequel: assembly against Blood

**Act 1: assembly was not automatically fast.** The first versions were written to get an accepted answer quickly, and it showed: day 10 part 2 took 45 ms, day 6 part 1 took 24 ms. The AI rewrote all 23 programs, and together they went from 122 ms to under 5 ms, about 26 times faster. The largest gains came from better algorithms, not from clever instructions. After that, most of the programs were so short that starting the process and touching fresh memory cost more than solving the puzzle.

**Act 2: the same again in Blood.** [Blood](https://github.com/anomalyco/blood) is a new compiled language, still at version 0.0.19. The AI had never written any, so it read the documentation and the standard library's source, then ported all 23 programs with the same algorithms. The first ports gave the right answers but were often two to four times slower than the assembly at solving. Three things closed most of that gap:

- **Staying off the heap.** Blood's first memory allocation costs about 45 µs in the static build, longer than many of these puzzles take to solve. Most of the programs now never allocate.
- **Linking statically.** This cut the time of a small program from about 0.4 ms to 0.2 ms.
- **Helping the compiler drop safety checks.** Blood checks every array access unless it can prove the access is safe, so one of the hottest loops, in day 10, is written to make that provable. Many checks remain, and they are part of why Blood is still behind.

At one point Blood appeared to be beating the assembly. It wasn't: some of its work was happening before the stopwatch started. The timer was fixed, and the lead disappeared.

**The verdict: assembly is faster.** Every one of the 23 programs finishes sooner in assembly, though for day 10 part 1 the solving itself is a tie. A typical Blood program takes about 1.5 times as long in total, or 1.3 times counting only the solving. That is close for a language that checks its memory accesses, and unlike the assembly, a human could probably read it. None has.

### The numbers

Median time in microseconds, on a Ryzen 9 9950X3D2 under WSL2. The first three columns cover the whole process, from start to exit; an empty assembly program takes about 70 and an empty Blood program about 120. "Solving only" runs from the program's first instruction (Blood: the start of `main`) to the answer, including reading the input.

| Day | First version | Fast assembly | Blood | Assembly, solving only | Blood, solving only |
|-----|---:|---:|---:|---:|---:|
| 1, part 1 | 1,007 | 115 | 152 | 10 | 10 |
| 1, part 2 | 953 | 113 | 144 | 9 | 10 |
| 2, part 1 | 120 | 81 | 136 | 6 | 7 |
| 2, part 2 | 120 | 84 | 140 | 9 | 10 |
| 3, part 1 | 290 | 178 | 256 | 47 | 52 |
| 3, part 2 | 7,531 | 238 | 329 | 119 | 153 |
| 4, part 1 | 227 | 102 | 163 | 19 | 26 |
| 4, part 2 | 1,058 | 125 | 172 | 18 | 34 |
| 5, part 1 | 123 | 88 | 150 | 9 | 14 |
| 5, part 2 | 472 | 152 | 231 | 48 | 75 |
| 6, part 1 | 24,427 | 173 | 222 | 36 | 40 |
| 6, part 2 | 444 | 137 | 191 | 38 | 41 |
| 7, part 1 | 590 | 140 | 184 | 35 | 39 |
| 7, part 2 | 5,021 | 194 | 257 | 60 | 72 |
| 8, part 1 | 115 | 82 | 140 | 6 | 8 |
| 8, part 2 | 117 | 84 | 141 | 7 | 8 |
| 9, part 1 | 3,359 | 144 | 192 | 33 | 44 |
| 9, part 2 | 8,995 | 231 | 316 | 89 | 130 |
| 10, part 1 | 173 | 101 | 152 | 19 | 19 |
| 10, part 2 | 45,265 | 1,636 | 3,134 | 1,394 | 2,820 |
| 11, part 1 | 120 | 85 | 140 | 9 | 9 |
| 11, part 2 | 2,110 | 137 | 186 | 31 | 44 |
| 12, part 1 | 19,256 | 230 | 291 | 115 | 137 |
| **All** | **121,891** | **4,649** | **7,420** | **2,164** | **3,802** |

Blood is built as a static musl binary. Its default build links glibc dynamically, which adds about 0.3 ms to every start.

## Running

You need Linux on x86-64 and GNU binutils (`as`, `ld`).

```sh
./run <day> [part] [input-file]
./run 1          # day 1, part 1, reads inputs/day01.txt
./run 1 2        # day 1, part 2
./run blood 1 2  # the same in Blood
```

The Blood versions need Blood 0.0.19 and clang. Install `musl-dev` as well (or point `BLOOD_MUSL_SYSROOT` at a copy) to get the fast-starting static build; without it, `run` uses the default one.

Puzzle inputs are not committed, at the [Advent of Code author's request](https://adventofcode.com/about). Put your own input at `inputs/dayNN.txt`.

## Layout

```
dayNN/part1.s   solution for part 1
dayNN/part2.s   solution for part 2
dayNN/*.inc     code both parts share
lib.inc         start-up, input and output for all assembly programs
blood/          the same solutions in Blood, one file per day
run             builds a solution and runs it
.claude/skills/aoc/   the /aoc skill that runs each day
inputs/         your puzzle inputs (gitignored)
build/          build output (gitignored)
```
