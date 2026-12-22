# Advent of Code 2026 - Day 5, Part 2: every value reachable on a 4-digit screen.
# Breadth-first over 0..9999 with a byte per value (a queue rather than a stack: the
# next value never waits for the one just found). Buttons are compiled to cheap forms:
#   linear   v * a + b, skipped as soon as v is over the largest limit of any of them
#   divide   multiply by a reciprocal
#   digits   two table lookups, on v / 100 and v % 100 (replace) or v / 64 and v % 64
#            (octal). Replacements by several digits keep the digit-by-digit code.
# A new value is queued without branching on whether it was new.
.include "day05/buttons.inc"

.equ LIMIT, 9999

.bss
.balign 64
linear: .skip (MAXBTN + 1) * 16      # a, b, limit (dwords)
divs:   .skip (MAXBTN + 1) * 8       # reciprocal
repls:  .skip (MAXBTN + 1) * 8       # table address
slow:   .skip (MAXBTN + 1) * 8       # button address
octal:  .skip 64 * 4                 # words: low half, high half
tables: .skip MAXBTN * 600           # words: high pair, low pair, value < 100
.balign 4096
seen:   .skip LIMIT + 1
.balign 64
queue:  .skip (LIMIT + 1) * 2 + 64

BEGIN
    call parse_buttons
    lea r10, [rip + buttons]
    lea r11, [rip + linear]
    lea r12, [rip + divs]
    lea r13, [rip + repls]
    lea r14, [rip + slow]
    lea r15, [rip + tables]
    xor ebp, ebp                     # largest limit + 1
    xor ebx, ebx                     # octal button present?
compile:
    mov ecx, [r10]
    cmp ecx, B_DIV
    je  c_div
    cmp ecx, B_REPL
    je  c_repl
    cmp ecx, B_OCT
    je  c_oct
    cmp ecx, B_END
    je  compiled
    mov rcx, [r10 + 16]              # linear: usable while v * a + b <= LIMIT
    mov eax, LIMIT
    sub rax, rcx
    jl  c_next                       # never
    mov rsi, [r10 + 8]
    mov edi, LIMIT
    test rsi, rsi
    jz  1f
    xor edx, edx
    div rsi
    mov edi, eax
    mov eax, LIMIT
    cmp edi, eax
    cmova edi, eax
1:  mov [r11], esi
    mov [r11 + 4], ecx
    inc edi                          # stored as limit + 1; 0 ends the list
    mov [r11 + 8], edi
    add r11, 16
    cmp ebp, edi
    cmovb ebp, edi
    jmp c_next
c_div:
    mov rcx, [r10 + 8]
    mov eax, 1                       # divisor over LIMIT: always 0
    cmp rcx, LIMIT
    ja  2f
    mov rax, 1 << 32
    add rax, rcx
    dec rax
    xor edx, edx
    div rcx                          # ceil(2^32 / a), exact for v <= 9999
2:  mov [r12], rax
    add r12, 8
    jmp c_next
c_oct:
    mov ebx, 1
    lea rdi, [rip + octal]
    xor esi, esi
3:  mov eax, esi
    shr eax, 3
    imul eax, eax, 10
    mov edx, esi
    and edx, 7
    add eax, edx
    mov [rdi + rsi * 4], ax
    imul eax, eax, 100
    mov [rdi + rsi * 4 + 2], ax
    inc esi
    cmp esi, 64
    jb  3b
    jmp c_next
c_repl:
    cmp qword ptr [r10 + 24], 10
    je  4f
    mov [r14], r10
    add r14, 8
    jmp c_next
4:  mov [r13], r15
    add r13, 8
    xor esi, esi                     # digit pair 0..99
    mov r8d, [r10 + 8]
    mov r9d, [r10 + 16]
5:  imul eax, esi, 103
    shr eax, 10                      # tens
    lea edx, [rax + rax * 4]
    add edx, edx
    mov ecx, esi
    sub ecx, edx                     # units
    cmp ecx, r8d
    cmove ecx, r9d
    mov edx, eax
    cmp edx, r8d
    cmove edx, r9d
    imul edx, edx, 10
    lea edi, [rdx + rcx]             # both digits replaced
    test eax, eax
    cmovz edx, eax
    add edx, ecx                     # as a number: no leading zero
    mov [r15 + rsi * 2 + 200], di    # low pair
    mov [r15 + rsi * 2 + 400], dx    # whole value below 100
    imul edx, edx, 100
    mov [r15 + rsi * 2], dx          # high pair
    inc esi
    cmp esi, 100
    jb  5b
    add r15, 600
c_next:
    add r10, BTN
    jmp compile

compiled:
    # r9 = queue head, r8 = tail, rsi = v, r11 = sum
    mov eax, offset divs
    sub r12, rax
    shr r12d, 3                      # number of divisions
    mov eax, offset repls
    sub r13, rax
    shr r13d, 3                      # number of table replacements
    neg ebx
    and ebx, 4096                    # octal applies below this (5 digits never fit)
    mov r9d, offset queue
    lea r8, [r9 + 2]                 # starts with the value 0
    mov byte ptr [seen], 1
    xor r11d, r11d

.macro VISIT                         # eax = value
    movzx edx, byte ptr [seen + rax]
    mov [r8], ax
    mov byte ptr [seen + rax], 1
    xor edx, 1
    lea r8, [r8 + rdx * 2]
.endm

.balign 32
pop:
    cmp r9, r8
    je  done
    movzx esi, word ptr [r9]
    add r9, 2
    add r11, rsi
    cmp esi, ebp
    jb  do_linear
linear_done:
    xor ecx, ecx
6:  cmp ecx, r12d
    jae 7f
    mov rax, [divs + rcx * 8]
    imul rax, rsi
    shr rax, 32
    VISIT
    inc ecx
    jmp 6b
7:  test r13d, r13d
    jz  repl_done
    xor ecx, ecx
    cmp esi, 100
    jb  small_repl
    imul edi, esi, 5243
    shr edi, 19                      # v / 100
    imul eax, edi, 100
    mov r10d, esi
    sub r10d, eax                    # v % 100
8:  mov rdx, [repls + rcx * 8]
    movzx eax, word ptr [rdx + rdi * 2]
    movzx edx, word ptr [rdx + r10 * 2 + 200]
    add eax, edx
    VISIT
    inc ecx
    cmp ecx, r13d
    jb  8b
repl_done:
    xor eax, eax                     # too large: redo 0, which is always seen
    cmp esi, ebx
    cmovb eax, esi
    mov edx, eax
    shr eax, 6
    and edx, 63
    movzx eax, word ptr [octal + rax * 4 + 2]
    movzx edx, word ptr [octal + rdx * 4]
    add eax, edx
    VISIT
    cmp qword ptr [slow], 0
    je  pop
    jmp do_slow
done:
    mov rax, r11
    jmp print_u64

small_repl:
    mov rdx, [repls + rcx * 8]
    movzx eax, word ptr [rdx + rsi * 2 + 400]
    VISIT
    inc ecx
    cmp ecx, r13d
    jb  small_repl
    jmp repl_done

do_linear:
    mov ecx, offset linear
9:  mov edx, [rcx + 8]
    test edx, edx
    jz  linear_done
    xor eax, eax                     # over this one's limit: press it on 0 instead
    cmp esi, edx
    cmovb eax, esi
    imul eax, [rcx]
    add eax, [rcx + 4]
    VISIT
    add rcx, 16
    jmp 9b

do_slow:                             # replacements by more than one digit
    push rbx
    push r12
    push r13
    lea r12, [rip + slow]
    mov r13, r11
    mov rbx, r8
11: mov r10, [r12]
    test r10, r10
    jz  12f
    mov eax, esi
    mov ecx, B_REPL
    call digits
    mov r8, rbx
    cmp rax, LIMIT
    ja  13f
    VISIT
    mov rbx, r8
13: add r12, 8
    jmp 11b
12: mov r11, r13
    mov r8, rbx
    pop r13
    pop r12
    pop rbx
    jmp pop
