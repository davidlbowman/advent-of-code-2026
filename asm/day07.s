# Advent of Code 2026 - Day 7
#
# Name and number parsing plus the name table, shared by both parts.
#
# A name of up to 6 letters packs into 30 bits. The table maps a hash to a 16-bit
# node number; everything about a location lives in its 16-byte node, numbered in
# order of appearance from 1.
.include "lib.inc"

.equ HASHBITS, 11
.equ MAXNODE,  1800                  # keeps the table at most 7/8 full
.equ KEY,      0                     # dword, packed name

.bss
.balign 4096
slots:  .skip 2 << HASHBITS
nodes:  .skip (MAXNODE + 1) * 16

# Constants kept in registers throughout parsing
.macro PARSE_CONSTANTS
    mov r8,  0x4040404040404040      # set in letters, clear in what follows them
    mov r9,  0x1f1f1f1f1f1f
    mov r10, 0x1010101010101010      # set in digits, clear in what follows them
    xor r11d, r11d                   # nodes so far
.endm

# name at rsi -> eax = node * 16; rsi past the name. New nodes run \init (node * 16
# in eax). Clobbers rcx, rdx, rdi.
.macro NAME init:vararg
    mov rdx, [rsi]
    andn rcx, rdx, r8
    tzcnt rcx, rcx
    and ecx, -8                      # 8 * length
    cmp ecx, 48
    ja  too_big
    bzhi rdx, rdx, rcx
    pext rdx, rdx, r9
    shr ecx, 3
    add rsi, rcx
    imul ecx, edx, 0x9E3779B1
    shr ecx, 32 - HASHBITS
91: movzx eax, word ptr [slots + rcx * 2]
    shl eax, 4
    jz  92f
    cmp [nodes + rax + KEY], edx
    je  93f
    inc ecx
    and ecx, (1 << HASHBITS) - 1
    jmp 91b
92: inc r11d
    cmp r11d, MAXNODE
    ja  too_big
    mov [slots + rcx * 2], r11w
    mov eax, r11d
    shl eax, 4
    mov [nodes + rax + KEY], edx
    \init
93:
.endm

# optionally signed number at rsi (up to 8 digits) -> \out (dword); rsi past it.
# Clobbers rcx, rdx, rdi.
.macro INT out
    movzx ecx, byte ptr [rsi]
    xor edi, edi
    cmp ecx, '-'
    sete dil                         # negative
    cmp ecx, '0'
    adc rsi, 0                       # skip a sign
    mov rdx, [rsi]
    andn rcx, rdx, r10
    tzcnt rcx, rcx
    and ecx, -8                      # 8 * digits
    neg ecx
    shlx rdx, rdx, rcx               # last digit to the top byte
    neg ecx
    shr ecx, 3
    add rsi, rcx
    mov rcx, 0x0f0f0f0f0f0f0f0f
    and rdx, rcx
    imul rdx, rdx, 2561
    shr rdx, 8
    mov rcx, 0x00ff00ff00ff00ff
    and rdx, rcx
    imul rdx, rdx, 6553601
    shr rdx, 16
    mov rcx, 0x0000ffff0000ffff
    and rdx, rcx
    mov rcx, 42949672960001
    imul rdx, rcx
    shr rdx, 32
    neg edi
    xor edx, edi                     # negate if negative
    sub edx, edi
    mov \out, edx
.endm

.if PART == 1
# Part 1: position of SHOVEL.
# Positions are resolved while parsing. A line that needs a location not known yet is
# hung on that location's waiting list and picked up when it becomes known, so every
# line is looked at once or twice, and reading stops as soon as SHOVEL is placed.

# node: +0 key, +4 x, +8 y, +12 waiting rule (word), +14 known (word)
# rule: +0 target, +2 other location, +4 next waiting, +6 kind (words), +8 dx, +12 dy
.equ X, 4
.equ Y, 8
.equ WAIT, 12
.equ KNOWN, 14
.equ FROM, 0
.equ BETWEEN, 1
.equ MAXRULE, 4000
.equ SHOVEL, 19 | 8 << 5 | 15 << 10 | 22 << 15 | 5 << 20 | 12 << 25

.bss
rules:  .skip (MAXRULE + 1) * 16

BEGIN
    PARSE_CONSTANTS
    xor r12d, r12d                   # rules hung, * 16
    sub rsp, (MAXNODE + 1) * 4       # stack of newly known nodes
line:                                # ebx = target, r13 = a, r14 = b
    cmp byte ptr [rsi], 'A'
    jb  bad_input                    # ran out of lines
    NAME
    mov ebx, eax
    add rsi, 4                       # " is "
    movzx eax, byte ptr [rsi]
    cmp al, 'a'
    je  at
    cmp al, 'b'
    je  between

    INT r13d                         # "<dx>,<dy> from A"
    inc rsi
    INT r14d
    add rsi, 6
    NAME
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line                         # nothing new to learn
    cmp word ptr [nodes + rax + KNOWN], 0
    je  1f
    add r13d, [nodes + rax + X]
    add r14d, [nodes + rax + Y]
    jmp place
1:  add r12d, 16
    cmp r12d, MAXRULE * 16
    ja  too_big
    mov [rules + r12], bx
    mov word ptr [rules + r12 + 6], FROM
    mov [rules + r12 + 8], r13d
    mov [rules + r12 + 12], r14d
    movzx ecx, word ptr [nodes + rax + WAIT]
    mov [rules + r12 + 4], cx
    mov ecx, r12d
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp line

at: add rsi, 3                       # "at <x>,<y>"
    INT r13d
    inc rsi
    INT r14d
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line
    jmp place

between:
    add rsi, 8                       # "between A and B"
    NAME
    mov r13d, eax
    add rsi, 5
    NAME
    inc rsi
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne line
    cmp word ptr [nodes + rax + KNOWN], 0
    je  4f                           # wait for eax, then look at r13
    xchg eax, r13d
    cmp word ptr [nodes + rax + KNOWN], 0
    je  4f
    mov ecx, r13d
    mov r13d, [nodes + rax + X]
    mov r14d, [nodes + rax + Y]
    add r13d, [nodes + rcx + X]
    add r14d, [nodes + rcx + Y]
    sar r13d, 1
    sar r14d, 1
    jmp place
4:  add r12d, 16
    cmp r12d, MAXRULE * 16
    ja  too_big
    mov [rules + r12], bx
    mov [rules + r12 + 2], r13w
    mov word ptr [rules + r12 + 6], BETWEEN
    movzx ecx, word ptr [nodes + rax + WAIT]
    mov [rules + r12 + 4], cx
    mov ecx, r12d
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp line

    # ---- node ebx is at (r13d, r14d): record it and everything that follows ----
place:
    xor ebp, ebp                     # stack height
    xor r15d, r15d
set_node:
    mov [nodes + rbx + X], r13d
    mov [nodes + rbx + Y], r14d
    mov word ptr [nodes + rbx + KNOWN], 1
    cmp dword ptr [nodes + rbx + KEY], SHOVEL
    je  found
    cmp word ptr [nodes + rbx + WAIT], 0
    je  5f
    mov [rsp + rbp * 4], ebx
    inc ebp
5:  test r15d, r15d
    jnz waiting                      # in the middle of a list
next_node:
    xor r15d, r15d
    test ebp, ebp
    jz  line
    dec ebp
    mov edi, [rsp + rbp * 4]         # edi = known node
    movzx r15d, word ptr [nodes + rdi + WAIT]
    shl r15d, 4
waiting:                             # r15 = rule
    test r15d, r15d
    jz  next_node
    mov ecx, r15d
    movzx r15d, word ptr [rules + rcx + 4]
    shl r15d, 4
    movzx ebx, word ptr [rules + rcx]
    cmp word ptr [nodes + rbx + KNOWN], 0
    jne waiting
    mov r13d, [nodes + rdi + X]
    mov r14d, [nodes + rdi + Y]
    cmp word ptr [rules + rcx + 6], FROM
    jne 6f
    add r13d, [rules + rcx + 8]
    add r14d, [rules + rcx + 12]
    jmp set_node
6:  movzx eax, word ptr [rules + rcx + 2]
    cmp word ptr [nodes + rax + KNOWN], 0
    je  7f
    add r13d, [nodes + rax + X]
    add r14d, [nodes + rax + Y]
    sar r13d, 1
    sar r14d, 1
    jmp set_node
7:  mov [rules + rcx + 2], di        # now wait for the other one
    movzx edx, word ptr [nodes + rax + WAIT]
    mov [rules + rcx + 4], dx
    shr ecx, 4
    mov [nodes + rax + WAIT], cx
    jmp waiting

found:
    movsxd rax, r13d
    movsxd rdx, r14d
    jmp print_xy

.else
# Part 2: position of X, which no chain of definitions
# reaches. Every line is a linear equation, but the system is very sparse, so:
#   1. "at" and "from" tie two locations together at a fixed offset. A union-find with
#      offsets absorbs them while parsing; node 0 is the origin.
#   2. Each "between" becomes a row 2T - A - B = constant over the group roots.
#   3. A root used by one row only says nothing about the others: drop the row. A root
#      used by two rows is eliminated by merging them. Short merges go first, which
#      keeps rows at a handful of terms.
# Done when a row mentions nothing but X.

# node: +0 key, +4 dx, +8 dy (offset from parent), +12 parent * 16 (word)
.equ OFFX, 4
.equ OFFY, 8
.equ PARENT, 12
# row: +0 terms, +8 / +16 right-hand sides, +24 roots * 16 (words), +48 coefficients
.equ ROW, 96
.equ MAXTERM, 12
.equ RX, 8
.equ RY, 16
.equ ROOTS, 24
.equ COEFS, 48
.equ MAXROW, 1000
.equ KEY_X, 24

.bss
.balign 64
uses:   .skip (MAXNODE + 1) * 16     # per root: up to 7 row numbers, then how many
.equ USED, 14
mids:   .skip (MAXROW + 1) * 8       # T, A, B of each "between"
.balign 64
rows:   .skip (MAXROW + 1) * ROW

.section .rodata
.balign 16
sign_off: .long 0x7fffffff, 0, 0, 0
tiny:   .float 0.0001

# eax = node * 16 -> eax = root * 16, ecx, edx = offset from it. Halves the path.
# Clobbers edi, ebx.
.macro FIND
    xor ecx, ecx
    xor edx, edx
94: movzx edi, word ptr [nodes + rax + PARENT]
    cmp edi, eax
    je  95f
    mov ebx, [nodes + rdi + OFFX]      # zero if the parent is a root
    add ebx, [nodes + rax + OFFX]
    mov [nodes + rax + OFFX], ebx
    add ecx, ebx
    mov ebx, [nodes + rdi + OFFY]
    add ebx, [nodes + rax + OFFY]
    mov [nodes + rax + OFFY], ebx
    add edx, ebx
    movzx edi, word ptr [nodes + rdi + PARENT]
    mov [nodes + rax + PARENT], di
    mov eax, edi
    jmp 94b
95:
.endm

BEGIN
    PARSE_CONSTANTS
    xor r12d, r12d                   # betweens
line:
    cmp byte ptr [rsi], 'A'
    jb  parsed
    NAME mov [nodes + rax + PARENT], ax
    mov ebp, eax                     # target
    add rsi, 4
    movzx eax, byte ptr [rsi]
    cmp al, 'a'
    je  at
    cmp al, 'b'
    je  between
    INT r13d
    inc rsi
    INT r14d
    add rsi, 6
    NAME mov [nodes + rax + PARENT], ax
    inc rsi
    jmp tie
at: add rsi, 3
    INT r13d
    inc rsi
    INT r14d
    inc rsi
    xor eax, eax
tie:                                 # ebp = eax + (r13, r14)
    FIND
    add r13d, ecx
    add r14d, edx
    mov r15d, eax
    mov eax, ebp
    FIND
    sub r13d, ecx                    # root(ebp) = root(eax) + this
    sub r14d, edx
    cmp eax, r15d
    je  line
    test eax, eax
    jnz 1f
    xchg eax, r15d                   # the origin stays a root
    neg r13d
    neg r14d
1:  mov [nodes + rax + PARENT], r15w
    mov [nodes + rax + OFFX], r13d
    mov [nodes + rax + OFFY], r14d
    jmp line
between:
    add rsi, 8
    NAME mov [nodes + rax + PARENT], ax
    mov r13d, eax
    add rsi, 5
    NAME mov [nodes + rax + PARENT], ax
    inc rsi
    cmp r12d, MAXROW
    jae too_big
    mov [mids + r12 * 8], bp
    mov [mids + r12 * 8 + 2], r13w
    mov [mids + r12 * 8 + 4], ax
    inc r12d
    jmp line

parsed:
    mov r14d, r11d
    shl r14d, 4                      # last node * 16
    # ---- X: r15 = its root, offset on the stack ----
    lea rsi, [rip + name_x]
    NAME mov [nodes + rax + PARENT], ax
    cmp r14d, eax
    jb  bad_input                    # never mentioned
    FIND
    mov r15d, eax
    push rcx
    push rdx
    test eax, eax
    jz  x_tied

    # ---- rows ----
    vmovss xmm12, [rip + tiny]
    vmovaps xmm13, [rip + sign_off]
    xor ebp, ebp                     # between
    mov esi, offset rows
    xor r13d, r13d                   # row number
build:
    cmp ebp, r12d
    jae built
    xor r8d, r8d                     # constant
    xor r9d, r9d
    xor r10d, r10d                   # terms
.irp k, 0, 2, 4
    movzx eax, word ptr [mids + rbp * 8 + \k]
    FIND
  .if \k == 0
    add ecx, ecx
    add edx, edx
    sub r8d, ecx
    sub r9d, edx
    mov ecx, 0x40000000              # 2.0
  .else
    add r8d, ecx
    add r9d, edx
    mov ecx, 0xbf800000              # -1.0
  .endif
    call add_term
.endr
    inc ebp
    vcvtsi2sd xmm0, xmm14, r8d
    vcvtsi2sd xmm1, xmm14, r9d
    vmovsd [rsi + RX], xmm0
    vmovsd [rsi + RY], xmm1
    call tidy                        # r10 = terms with a nonzero coefficient
    test r10d, r10d
    jz  build
    cmp r10d, 1
    jne 2f
    movzx eax, word ptr [rsi + ROOTS]
    cmp eax, r15d
    je  solved
2:  xor ecx, ecx                     # register the row with its roots
3:  movzx eax, word ptr [rsi + ROOTS + rcx * 2]
    movzx edx, word ptr [uses + rax + USED]
    cmp edx, 7
    jae too_big
    lea edi, [rax + rdx * 2]
    mov [uses + rdi], r13w
    inc edx
    mov [uses + rax + USED], dx
    inc ecx
    cmp ecx, r10d
    jb  3b
    inc r13d
    add esi, ROW
    jmp build
built:

    # ---- eliminate ----
    mov r12d, 5                      # longest pair of rows to merge in this pass
pass:
    inc r12d
    cmp r12d, 2 * MAXTERM + 2
    ja  bad_input                    # X is not determined (or needs a denser method)
    mov r13d, 16                     # root * 16
root:
    movzx eax, word ptr [uses + r13 + USED]
    dec eax
    cmp eax, 1
    ja  root_next                    # 0, or 3 and up
    cmp r13d, r15d
    je  root_next
    movzx ebx, word ptr [uses + r13]
    lea esi, [rbx + rbx * 2]
    shl esi, 5
    add esi, offset rows             # rsi = pivot row, ebx = its number
    test eax, eax
    jz  drop
    movzx ebp, word ptr [uses + r13 + 2]
    lea edi, [rbp + rbp * 2]
    shl edi, 5
    add edi, offset rows             # rdi = other row, ebp = its number
    mov eax, [rsi]
    mov ecx, [rdi]
    lea edx, [rax + rcx]
    cmp edx, r12d
    ja  root_next
    cmp eax, ecx                     # the shorter one is folded into the longer
    jbe merge
    xchg rsi, rdi
    xchg ebx, ebp
merge:
    vmovd xmm8, ebx
    vpbroadcastw xmm8, xmm8          # pivot number
    vmovd xmm9, ebp
    vpbroadcastw xmm9, xmm9          # other number
    mov eax, r13d
    call find_term                   # of rdi -> edx
    vmovss xmm3, [rdi + COEFS + rdx * 4]
    mov dword ptr [rdi + COEFS + rdx * 4], 0
    xchg rsi, rdi
    call find_term
    xchg rsi, rdi
    vdivss xmm3, xmm3, [rsi + COEFS + rdx * 4]   # factor
    vcvtss2sd xmm4, xmm4, xmm3
    vmulsd xmm0, xmm4, [rsi + RX]
    vmovsd xmm1, [rdi + RX]
    vsubsd xmm1, xmm1, xmm0
    vmovsd [rdi + RX], xmm1
    vmulsd xmm0, xmm4, [rsi + RY]
    vmovsd xmm1, [rdi + RY]
    vsubsd xmm1, xmm1, xmm0
    vmovsd [rdi + RY], xmm1
    xor r9d, r9d                     # term of the pivot row
fold:
    movzx eax, word ptr [rsi + ROOTS + r9 * 2]
    cmp eax, r13d
    je  fold_next
    vmulss xmm5, xmm3, [rsi + COEFS + r9 * 4]
    call find_term
    cmp edx, [rdi]
    jae fold_new
    vmovss xmm6, [rdi + COEFS + rdx * 4]
    vsubss xmm6, xmm6, xmm5
    call unuse_pivot
    vandps xmm7, xmm6, xmm13
    vcomiss xmm7, xmm12
    ja  4f
    vxorps xmm6, xmm6, xmm6          # cancelled: the other row loses this root
    vmovdqa xmm10, xmm8
    vmovdqa xmm8, xmm9
    call unuse_pivot
    vmovdqa xmm8, xmm10
4:  vmovss [rdi + COEFS + rdx * 4], xmm6
    jmp fold_next
fold_new:                            # the other row takes the pivot's place
    mov edx, [rdi]
    cmp edx, MAXTERM
    jae too_big
    mov [rdi + ROOTS + rdx * 2], ax
    vxorps xmm6, xmm6, xmm6
    vsubss xmm6, xmm6, xmm5
    vmovss [rdi + COEFS + rdx * 4], xmm6
    inc edx
    mov [rdi], edx
    vpcmpeqw xmm0, xmm8, [uses + rax]
    vpmovmskb ecx, xmm0
    tzcnt ecx, ecx
    add ecx, eax
    mov [uses + rcx], bp
fold_next:
    inc r9d
    cmp r9d, [rsi]
    jb  fold
    mov word ptr [uses + r13 + USED], 0
    mov rsi, rdi
    mov r10d, [rsi]
    call tidy
    cmp r10d, 1
    jne root_next
    movzx eax, word ptr [rsi + ROOTS]
    cmp eax, r15d
    je  solved
root_next:
    add r13d, 16
    cmp r13d, r14d
    jbe root
    jmp pass

drop:
    vmovd xmm8, ebx
    vpbroadcastw xmm8, xmm8
    xor r9d, r9d
5:  movzx eax, word ptr [rsi + ROOTS + r9 * 2]
    call unuse_pivot
    inc r9d
    cmp r9d, [rsi]
    jb  5b
    jmp root_next

solved:                              # one term: coefficient * X = constant
    vcvtss2sd xmm2, xmm2, [rsi + COEFS]
    vmovsd xmm0, [rsi + RX]
    vmovsd xmm1, [rsi + RY]
    vdivsd xmm0, xmm0, xmm2
    vdivsd xmm1, xmm1, xmm2
    vcvtsd2si rax, xmm0
    vcvtsd2si rbx, xmm1
    pop rdx
    pop rcx
    movsxd rdx, edx
    movsxd rcx, ecx
    add rdx, rbx
    add rax, rcx
    jmp print_xy
x_tied:
    pop rdx
    pop rax
    movsxd rdx, edx
    movsxd rax, eax
    jmp print_xy

# add coefficient ecx (float bits) for root eax to the row at rsi, r10 terms so far
add_term:
    test eax, eax
    jz  7f                           # the origin: position 0
    vmovd xmm0, ecx
    xor edx, edx
6:  cmp edx, r10d
    jae 8f
    cmp [rsi + ROOTS + rdx * 2], ax
    je  9f
    inc edx
    jmp 6b
8:  mov [rsi + ROOTS + rdx * 2], ax
    vmovss [rsi + COEFS + rdx * 4], xmm0
    inc r10d
7:  ret
9:  vaddss xmm0, xmm0, [rsi + COEFS + rdx * 4]
    vmovss [rsi + COEFS + rdx * 4], xmm0
    ret

# squeeze zero coefficients out of the row at rsi with r10 terms; r10 = new count
tidy:
    xor ecx, ecx
    xor edx, edx
10: cmp ecx, r10d
    jae 11f
    movzx eax, word ptr [rsi + ROOTS + rcx * 2]
    mov edi, [rsi + COEFS + rcx * 4]
    mov [rsi + ROOTS + rdx * 2], ax
    mov [rsi + COEFS + rdx * 4], edi
    inc ecx
    add edi, edi                     # +0 and -0 both vanish
    cmp edi, 1
    sbb edx, -1
    jmp 10b
11: mov r10d, edx
    mov [rsi], edx
    ret

# edx = index of root eax in the row at rdi, or its term count or more if absent
find_term:
    vmovd xmm0, eax
    vpbroadcastw ymm0, xmm0
    vpcmpeqw ymm0, ymm0, [rdi + ROOTS]
    vpmovmskb edx, ymm0
    tzcnt edx, edx                   # 32 if absent; leftovers lie past the count
    shr edx, 1
    ret

# remove the row broadcast in xmm8 from the list of root eax
unuse_pivot:
    vpcmpeqw xmm0, xmm8, [uses + rax]
    vpmovmskb ecx, xmm0
    tzcnt ecx, ecx
    add ecx, eax                     # its entry
    movzx r10d, word ptr [uses + rax + USED]
    dec r10d
    mov [uses + rax + USED], r10w
    lea r10d, [rax + r10 * 2]
    movzx r10d, word ptr [uses + r10]
    mov [uses + rcx], r10w           # last one fills the gap
    ret

.section .rodata
name_x: .ascii "X\n      "

.endif
