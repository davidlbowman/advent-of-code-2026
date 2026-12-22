---
name: aoc
description: Solve today's Advent of Code 2026 puzzle in x86-64 assembly, end to end. Grabs the input from Windows Downloads, gets the puzzle, writes and tests the solution, reports the answer, then records the solve time in the README and commits.
argument-hint: "[day] [pasted part 2 text]"
disable-model-invocation: true
---

# /aoc: solve an Advent of Code 2026 puzzle

The rules of this repo (see README.md):

- **The user does not read the puzzle and does not read the code.** Don't explain the algorithm or show assembly unless they ask. Give them the answer to submit, and that's all they need.
- Every solution is **x86-64 Linux assembly**: GNU `as` with `.intel_syntax noprefix`, raw syscalls, no libc, linked with `ld`. Each day is one file, `asm/dayNN.s`, that holds both parts: `./run` builds one of them by setting `PART` to 1 or 2, and `.if PART == 1` / `.else` / `.endif` separate what differs. `.include "lib.inc"` (in `asm/`) reads the input and prints the answer. Follow the style of `asm/day01.s` (parts that share most code) or `asm/day02.s` (parts that don't).
- Puzzle inputs are never committed (`inputs/` is gitignored). Don't put puzzle text in the repo either.

Arguments: `$ARGUMENTS`

## 1. Work out the day and the part

- If the arguments start with a number, that's the day.
- Otherwise, look at the Progress table in README.md. If the last day has a time for part 1 but not for part 2, the job is **part 2** of that day. If it has both, the job is **part 1** of the next day.
- If the arguments contain pasted puzzle text (`--- Part Two ---` or `--- Day N: ... ---`), that settles which part it is.

## 2. Get the input (part 1 only; part 2 uses the same input)

The user downloads it to their Windows Downloads folder: `/mnt/c/Users/david/Downloads/`. Take the newest file whose name starts with `input`; the browser may name it `input (1)`, `input (2)` and so on.

- Make sure it's new: if its contents are the same as an earlier `inputs/dayNN.txt`, it's a stale download. Stop and ask the user to download today's input.
- Copy it to `inputs/dayNN.txt` (NN is the two-digit day). Look at its shape (line count, characters used, ranges of the values) before writing code.

## 3. Get the puzzle text

- **Part 1:** run `python3 -I .claude/skills/aoc/fetch_puzzle.py <day>`. Without a login the page shows part 1 only. If the puzzle hasn't unlocked yet, tell the user and stop. If text was pasted with `/aoc`, use that instead.
- **Part 2:** the page doesn't show it without a login, so the user pastes it with `/aoc`. If it isn't in the arguments or the conversation, ask the user to paste the Part Two text. That's the only thing to ask for.

Save the worked example from the puzzle to `inputs/dayNN.example.txt`.

## 4. Solve

1. Write part 1 in `asm/dayNN.s`. Add part 2 to the same file, sharing code with part 1 where that helps, and check that part 1 still gives its accepted answer.
2. Run it on the example: `./run <day> <part> inputs/dayNN.example.txt`. It must print the expected example answer.
3. Run it on the real input: `./run <day> <part>`.
4. **Cross-check** the real answer in a different way (a short Python script or shell pipeline in the scratchpad, not committed), and look out for edge cases the puzzle leaves open, such as ties. If the two answers differ, find out why before reporting.
5. If the program is slow (over ~10 seconds), improve the algorithm instead of waiting.

Reply with the answer in bold at the top, then a line or two on how it was checked. Keep it short.

## 5. After the user says whether it was right

- **Wrong:** count it (the clock keeps running), reread the puzzle for what was misread, fix it and report a new answer. Use any hint the site gave ("too high" or "too low").
- **Correct:** record the time and commit:
  1. Run `python3 -I .claude/skills/aoc/timeline.py`. A part's time starts at the user message that delivered the puzzle (the `/aoc` call, or the paste of Part Two) and ends at the reply with the answer that was accepted. Use the log's timestamps, never an estimate.
  2. Update the Progress table in README.md: a star and the time for the part (like `⭐ 56s` or `⭐ 4m 12s`), the day's total once both parts are done, and the count of wrong answers. Add a row for a new day.
  3. Commit (`Day N part P`) and push to `origin main`. Make sure `git status` shows nothing from `inputs/` or `build/`.

After part 1 is accepted and committed, tell the user to paste Part Two with `/aoc`.
