# Advent of Code 2026 - Day 1
# Part 1: product of the three most frequent IDs.
# Part 2: product of the three least frequent IDs.
#
# Histogram the IDs, then rank them. Runs of 3-digit lines are converted eight at
# a time; anything else takes the scalar path. Counts are turned into a key whose
# minimum is what the part wants (absent IDs get the largest key), so both parts
# share one vector scan that only drops to scalar code for a new top three.
.include "lib.inc"

.equ MAXID, 1 << 18                  # larger IDs are rejected

.bss
.balign 4096
counts: .skip MAXID * 4 + 64

.section .rodata
.balign 4
weights: .byte 100, 10, 1, 0
.if PART == 1
.equ WORST, 0                        # key = -count
.else
bias:    .long 0x7fffffff            # key = count - 1, offset to signed
.equ WORST, 0x7fffffff
.endif

BEGIN
    lea r8, [rsi + rbp]              # end
    lea r9, [rip + counts]
    mov ebx, 999                     # largest ID seen
    mov eax, 0x0a0a0a0a
    vmovd xmm4, eax
    vpbroadcastd ymm4, xmm4
    mov eax, 0x30303030
    vmovd xmm5, eax
    vpbroadcastd ymm5, xmm5
    vpbroadcastd ymm6, [rip + weights]
    vpcmpeqw ymm7, ymm7, ymm7
    vpsrlw ymm7, ymm7, 15            # words of 1

.balign 32
block:                               # eight "ddd\n" records
    lea rax, [rsi + 32]
    cmp rax, r8
    ja  scalar
    vmovdqu ymm0, [rsi]
    vpcmpeqb ymm1, ymm0, ymm4
    vpmovmskb ecx, ymm1
    cmp ecx, 0x88888888
    jne scalar
    mov rsi, rax
    vpsubb ymm0, ymm0, ymm5
    vpmaddubsw ymm0, ymm0, ymm6
    vpmaddwd ymm0, ymm0, ymm7
    vextracti128 xmm1, ymm0, 1
.irp reg, xmm0, xmm1
    vmovq rax, \reg
    vpextrq rcx, \reg, 1
    mov edx, eax
    shr rax, 32
    inc dword ptr [r9 + rdx * 4]
    inc dword ptr [r9 + rax * 4]
    mov edx, ecx
    shr rcx, 32
    inc dword ptr [r9 + rdx * 4]
    inc dword ptr [r9 + rcx * 4]
.endr
    jmp block

scalar:                              # any digits, any separators
    cmp rsi, r8
    jae rank
    movzx eax, byte ptr [rsi]
    inc rsi
    sub eax, '0'
    cmp eax, 9
    ja  scalar
1:  movzx ecx, byte ptr [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja  2f
    lea eax, [rax + rax * 4]
    lea eax, [rcx + rax * 2]
    inc rsi
    cmp eax, MAXID
    jae too_big
    jmp 1b
2:  inc dword ptr [r9 + rax * 4]
    cmp ebx, eax
    cmovb ebx, eax
    jmp block

rank:                                # (key, id): r10/r11 < r12/r13 < r14/r15
    mov r10d, WORST
    mov r12d, r10d
    mov r14d, r10d
    xor r11d, r11d
    xor r13d, r13d
    xor r15d, r15d
    vmovd xmm3, r14d
    vpbroadcastd ymm3, xmm3
.if PART == 1
    vpxor xmm2, xmm2, xmm2
.else
    vpbroadcastd ymm2, [rip + bias]
.endif
    xor edi, edi
.balign 32
scan:
.if PART == 1
    vpsubd ymm0, ymm2, [r9 + rdi * 4]
.else
    vpaddd ymm0, ymm2, [r9 + rdi * 4]
.endif
    vpcmpgtd ymm1, ymm3, ymm0
    vmovmskps ecx, ymm1
    test ecx, ecx
    jnz improve
scan_next:
    add edi, 8
    cmp edi, ebx
    jbe scan
    cmp r14d, WORST
    je  bad_input                    # fewer than three distinct IDs
    mov eax, r11d
    imul rax, r13
    imul rax, r15
    jmp print_u64

improve:
    tzcnt edx, ecx
    blsr ecx, ecx
    add edx, edi                     # id
    mov eax, [r9 + rdx * 4]
.if PART == 1
    neg eax
.else
    add eax, 0x7fffffff
.endif
    cmp eax, r14d
    jge 3f
    mov r14d, eax
    mov r15d, edx
    cmp eax, r12d
    jge 3f
    xchg r14d, r12d
    xchg r15d, r13d
    cmp eax, r10d
    jge 3f
    xchg r12d, r10d
    xchg r13d, r11d
3:  test ecx, ecx
    jnz improve
    vmovd xmm3, r14d
    vpbroadcastd ymm3, xmm3
    jmp scan_next
