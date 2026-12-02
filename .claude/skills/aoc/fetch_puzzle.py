#!/usr/bin/env python3
"""Fetch the public text of an Advent of Code 2026 puzzle as plain text.

usage: fetch_puzzle.py <day>
Without a login only part 1 is visible, so part 2 has to be pasted in.
Exits 2 if the puzzle hasn't unlocked yet.
"""
import html, re, sys, urllib.error, urllib.request

day = int(sys.argv[1])
req = urllib.request.Request(
    f"https://adventofcode.com/2026/day/{day}",
    headers={"User-Agent": "aoc-skill (personal puzzle solver; one request per day)"},
)
try:
    page = urllib.request.urlopen(req, timeout=20).read().decode()
except urllib.error.HTTPError as e:
    sys.exit(f"HTTP {e.code}: day {day} is probably not unlocked yet" if e.code == 404 else f"HTTP {e.code}")

articles = re.findall(r"<article.*?</article>", page, re.S)
if not articles:
    print(f"no puzzle text found for day {day}", file=sys.stderr)
    sys.exit(2)
for a in articles:
    a = re.sub(r"</(p|h2|pre|li)>", "\n\n", a)
    a = re.sub(r"<[^>]+>", "", a)
    print(re.sub(r"\n{3,}", "\n\n", html.unescape(a)).strip(), end="\n\n")
