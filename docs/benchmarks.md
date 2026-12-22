# Benchmarks: assembly against Blood

How long each program takes from start to finish, in microseconds (1,000 = 1 millisecond). Lower is better.

| Day | Assembly | Blood | Blood takes |
|-----|---:|---:|---:|
| 1, part 1 | 115 | 152 | 1.3× as long |
| 1, part 2 | 113 | 144 | 1.3× as long |
| 2, part 1 | 81 | 136 | 1.7× as long |
| 2, part 2 | 84 | 140 | 1.7× as long |
| 3, part 1 | 178 | 256 | 1.4× as long |
| 3, part 2 | 238 | 329 | 1.4× as long |
| 4, part 1 | 102 | 163 | 1.6× as long |
| 4, part 2 | 125 | 172 | 1.4× as long |
| 5, part 1 | 88 | 150 | 1.7× as long |
| 5, part 2 | 152 | 231 | 1.5× as long |
| 6, part 1 | 173 | 222 | 1.3× as long |
| 6, part 2 | 137 | 191 | 1.4× as long |
| 7, part 1 | 140 | 184 | 1.3× as long |
| 7, part 2 | 194 | 257 | 1.3× as long |
| 8, part 1 | 82 | 140 | 1.7× as long |
| 8, part 2 | 84 | 141 | 1.7× as long |
| 9, part 1 | 144 | 192 | 1.3× as long |
| 9, part 2 | 231 | 316 | 1.4× as long |
| 10, part 1 | 101 | 152 | 1.5× as long |
| 10, part 2 | 1,636 | 3,134 | 1.9× as long |
| 11, part 1 | 85 | 140 | 1.6× as long |
| 11, part 2 | 137 | 186 | 1.4× as long |
| 12, part 1 | 230 | 291 | 1.3× as long |
| **All** | **4,649** | **7,420** | **1.6× as long** |

These are median times on a Ryzen 9 9950X3D2 under WSL2, with Blood built as a static musl binary. Just starting and stopping a program takes about 70 of those microseconds in assembly and about 120 in Blood. Blood's default build, which links glibc dynamically, adds about 300 more.
