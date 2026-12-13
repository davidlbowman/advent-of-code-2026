# Advent of Code 2026, solved by AI in x86-64 assembly

> **No human wrote, read, or reviewed any code in this repo, and no human read the puzzles.**

This repo is an experiment in solving Advent of Code entirely with AI:

- **The human** pastes each puzzle into the AI without reading it, drops in the puzzle input, and submits whatever number comes back.
- **The AI** ([Claude Code](https://claude.com/claude-code)) reads the puzzle, picks the approach, writes the solution, tests it, and commits it.
- **The language** is x86-64 Linux assembly, chosen to be as hard for a human to read as possible. It uses no C library and no runtime: each program opens the input, parses it, solves the puzzle and prints the answer using raw kernel calls. There is no standard library, so every hash map, sort and number parser is written by hand.

The human doesn't know assembly and isn't going to learn it. If the answer is accepted, the code is done.

## Progress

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

## Running

You need Linux on x86-64 and GNU binutils (`as`, `ld`).

```sh
./run <day> [part] [input-file]
./run 1          # day 1, part 1, reads inputs/day01.txt
./run 1 2        # day 1, part 2
```

Puzzle inputs are not committed, at the [Advent of Code author's request](https://adventofcode.com/about). Put your own input at `inputs/dayNN.txt`.

## Layout

```
dayNN/part1.s   solution for part 1
dayNN/part2.s   solution for part 2
run             builds a solution with as/ld and runs it
.claude/skills/aoc/   the /aoc skill that runs each day
inputs/         your puzzle inputs (gitignored)
build/          build output (gitignored)
```
