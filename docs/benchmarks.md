# Benchmarks: assembly against Blood

The story behind these numbers is in the [README](../README.md#the-sequel-assembly-against-blood).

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
