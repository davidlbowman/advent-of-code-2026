# Advent of Code 2026 - Day 5
#
# Button parsing and the digit-by-digit buttons, shared by both parts.
#   [N] and [*N]       v * a + b          (typing N appends its digits)
#   [/N] and [bksp]    v / a
#   [A->B]             replace digit A by the number B
#   [oct]              rewrite in base 8
.include "lib.inc"

.equ MAXBTN, 40
.equ BTN,    32                      # kind, a, b, c (qwords)
.equ B_LINEAR, 0
.equ B_DIV,    1
.equ B_REPL,   2                     # digit a -> number b, c = 10^digits(b)
.equ B_OCT,    3
.equ B_END,    4

.bss
.balign 64
buttons: .skip (MAXBTN + 1) * BTN

.text
# rsi = input. Fills buttons (ended by B_END); ebx = how many. rsi, rbp kept.
parse_buttons:
    push rsi
    lea r8, [rsi + rbp]
    lea rdi, [rip + buttons]
    xor ebx, ebx
next_open:
    cmp rsi, r8
    jae parsed
    lodsb
    cmp al, '['
    jne next_open
    inc ebx
    cmp ebx, MAXBTN
    ja  too_big
    movzx eax, byte ptr [rsi]
    cmp al, '*'
    je  p_mul
    cmp al, '/'
    je  p_div
    cmp al, 'b'
    je  p_bksp
    cmp al, 'o'
    je  p_oct
    call number
    cmp byte ptr [rsi], '-'
    je  p_repl
    mov dword ptr [rdi], B_LINEAR
    mov [rdi + 8], rdx
    mov [rdi + 16], rax
    jmp stored
p_repl:
    cmp rdx, 10                      # A is a single digit
    jne bad_input
    mov dword ptr [rdi], B_REPL
    mov [rdi + 8], rax
    add rsi, 2
    call number
    mov [rdi + 16], rax
    mov [rdi + 24], rdx
    jmp stored
p_mul:
    inc rsi
    call number
    mov dword ptr [rdi], B_LINEAR
    mov [rdi + 8], rax
    mov qword ptr [rdi + 16], 0
    jmp stored
p_div:
    inc rsi
    call number
    test rax, rax
    jz  bad_input
    mov dword ptr [rdi], B_DIV
    mov [rdi + 8], rax
    jmp stored
p_bksp:
    mov dword ptr [rdi], B_DIV
    mov qword ptr [rdi + 8], 10
    jmp stored
p_oct:
    mov dword ptr [rdi], B_OCT
stored:
    add rdi, BTN
    jmp next_open
parsed:
    mov dword ptr [rdi], B_END
    pop rsi
    ret

# digits at rsi -> rax = value, rdx = 10^digits
number:
    movzx eax, byte ptr [rsi]
    sub eax, '0'
    cmp eax, 9
    ja  bad_input
    mov edx, 10
1:  inc rsi
    movzx ecx, byte ptr [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja  2f
    imul rax, rax, 10
    add rax, rcx
    imul rdx, rdx, 10
    jmp 1b
2:  ret

# rax = value, r10 = B_REPL or B_OCT button -> rax. Clobbers rcx, rdx, rdi, r8, r11.
digits:
    xor r8d, r8d                     # result
    mov edi, 1                       # place value
    cmp ecx, B_OCT
    je  3f
1:  mov r11, rax
    mov rdx, 0xCCCCCCCCCCCCCCCD
    mul rdx
    shr rdx, 3
    lea rcx, [rdx + rdx * 4]
    add rcx, rcx
    sub r11, rcx                     # digit
    mov rax, rdx
    cmp r11, [r10 + 8]
    jne 2f
    mov r11, [r10 + 16]
    imul r11, rdi
    add r8, r11
    imul rdi, [r10 + 24]
    test rax, rax
    jnz 1b
    mov rax, r8
    ret
2:  imul r11, rdi
    add r8, r11
    lea rdi, [rdi + rdi * 4]
    add rdi, rdi
    test rax, rax
    jnz 1b
    mov rax, r8
    ret
3:  mov edx, eax
    and edx, 7
    imul rdx, rdi
    add r8, rdx
    lea rdi, [rdi + rdi * 4]
    add rdi, rdi
    shr rax, 3
    jnz 3b
    mov rax, r8
    ret

.if PART == 1
# Part 1: every value reachable in up to 3 presses.
# Values from the first two presses are kept for expansion; values from the third
# only need to be summed the first time they appear.

.equ SMALL, 1 << 15                  # values below this use a bitmap

.bss
extra:  .skip 8 << 16                # larger values seen: a plain list

BEGIN
    call parse_buttons
    lea r13, [rip + buf + 1024]      # bitmap, on the page the input is already on
    cmp rbp, 1024 - 64
    ja  too_big
    sub rsp, (1 + MAXBTN + MAXBTN * MAXBTN) * 8
    mov qword ptr [rsp], 0           # values to expand
    or  byte ptr [r13], 1
    mov r14d, 1                      # how many
    xor r15d, r15d                   # sum
    xor ebp, ebp                     # next to expand
    xor ebx, ebx                     # larger values seen
    mov r9d, 1                       # end of this level
    mov r12d, 3                      # levels left
level:
    cmp ebp, r9d
    jae level_end
    lea r10, [rip + buttons]
press:
    mov rax, [rsp + rbp * 8]
    mov ecx, [r10]
    cmp ecx, B_LINEAR
    jne 1f
    imul rax, [r10 + 8]
    add rax, [r10 + 16]
    jmp pressed
1:  cmp ecx, B_DIV
    jne 2f
    xor edx, edx
    div qword ptr [r10 + 8]
    jmp pressed
2:  cmp ecx, B_END
    je  value_done
    call digits
pressed:                             # rax = new value
    cmp rax, SMALL
    jae large
    mov edx, eax
    shr edx, 3
    mov edi, eax
    and edi, 7
    movzx ecx, byte ptr [r13 + rdx]
    bts ecx, edi
    jc  next_button
    mov [r13 + rdx], cl
new_value:
    add r15, rax
    cmp r12d, 1
    je  next_button
    mov [rsp + r14 * 8], rax
    inc r14d
next_button:
    add r10, BTN
    jmp press
value_done:
    inc ebp
    jmp level
level_end:
    mov r9d, r14d
    dec r12d
    jnz level
    mov rax, r15
    jmp print_u64

large:
    lea rdi, [rip + extra]
    xor ecx, ecx
1:  cmp ecx, ebx
    jae 2f
    cmp [rdi + rcx * 8], rax
    je  next_button
    inc ecx
    jmp 1b
2:  mov [rdi + rbx * 8], rax
    inc ebx
    jmp new_value

.else
# Part 2: every value reachable on a 4-digit screen.
# Breadth-first over 0..9999 with a byte per value (a queue rather than a stack: the
# next value never waits for the one just found). Buttons are compiled to cheap forms:
#   linear   v * a + b, skipped as soon as v is over the largest limit of any of them
#   divide   multiply by a reciprocal
#   digits   two table lookups, on v / 100 and v % 100 (replace) or v / 64 and v % 64
#            (octal). Replacements by several digits keep the digit-by-digit code.
# A new value is queued without branching on whether it was new.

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

.endif
