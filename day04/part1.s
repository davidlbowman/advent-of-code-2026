# Advent of Code 2026 - Day 4, Part 1
# For each line, the smallest period consistent with its known symbols ('?' is
# anything). Collect the set of distances at which two known symbols disagree; p is
# a period when no multiple of p is in that set. Lines of up to 8 symbols test all
# seven distances at once and look the answer up in a 128-entry table.
.include "lib.inc"

.section .rodata
.balign 32
shifts1: .byte 1, 2, 3, 4, 5, 6, 7, -1
         .byte 2, 3, 4, 5, 6, 7, -1, -1
         .byte 3, 4, 5, 6, 7, -1, -1, -1
         .byte 4, 5, 6, 7, -1, -1, -1, -1
shifts2: .byte 5, 6, 7, -1, -1, -1, -1, -1
         .byte 6, 7, -1, -1, -1, -1, -1, -1
         .byte 7, -1, -1, -1, -1, -1, -1, -1
         .fill 8, 1, -1
newline: .fill 32, 1, 10
unknown: .fill 32, 1, '?'
# period[set]: bit d - 1 of the index = "distance d disagrees"
period:
.set D, 0
.rept 128
  .set P, 8
  .irp m, 0x4007, 0x2006, 0x1005, 0x0804, 0x2403, 0x2a02, 0x7f01   # multiples, p
    .if (D & (\m >> 8)) == 0
      .set P, \m & 15
    .endif
  .endr
  .byte P
  .set D, D + 1
.endr

BEGIN
    cmp byte ptr [rsi + rbp - 1], 10
    je  1f
    mov byte ptr [rsi + rbp], 10     # make sure the last line ends
    inc rbp
1:  vmovdqa ymm8, [rip + newline]
    vmovdqa ymm9, [rip + unknown]
    vmovdqa ymm10, [rip + shifts1]
    vmovdqa ymm11, [rip + shifts2]
    vpxor xmm12, xmm12, xmm12
    vpcmpeqd ymm13, ymm13, ymm13
    lea r9, [rip + period]
    mov rdi, rsi                     # rdi = buffer
    add rbp, rsi                     # rbp = end
    xor r15d, r15d                   # total
.balign 32
block:                               # newlines of the next 64 bytes in rbx
    vpcmpeqb ymm0, ymm8, [rdi]
    vpcmpeqb ymm1, ymm8, [rdi + 32]
    vpmovmskb ebx, ymm0
    vpmovmskb eax, ymm1
    shl rax, 32
    or  rbx, rax
    jz  block_next
line:                                # rsi = line start
    tzcnt rcx, rbx
    add rcx, rdi                     # rcx = its newline
    mov edx, ecx
    sub edx, esi                     # length
    lea r8d, [rdx - 1]
    cmp r8d, 7
    ja  odd_line                     # 0, or more than 8
    vmovq xmm0, qword ptr [rsi]
    shl edx, 3
    vpcmpeqb xmm1, xmm0, xmm9
    vpandn xmm0, xmm1, xmm0          # unknown = 0
    vmovq rax, xmm0
    bzhi rax, rax, rdx               # past the end = 0 too
    vmovq xmm0, rax
    vpbroadcastq ymm0, xmm0
    vpshufb ymm1, ymm0, ymm10        # symbols 1-4 further on
    vpshufb ymm2, ymm0, ymm11        # 5-7 further on
    vpminub ymm3, ymm0, ymm1
    vpminub ymm4, ymm0, ymm2
    vpcmpeqb ymm3, ymm3, ymm12       # either unknown
    vpcmpeqb ymm4, ymm4, ymm12
    vpcmpeqb ymm1, ymm1, ymm0        # or equal
    vpcmpeqb ymm2, ymm2, ymm0
    vpor ymm1, ymm1, ymm3
    vpor ymm2, ymm2, ymm4
    vpcmpeqq ymm1, ymm1, ymm13
    vpcmpeqq ymm2, ymm2, ymm13
    vmovmskpd eax, ymm1
    vmovmskpd edx, ymm2
    shl edx, 4
    or  eax, edx
    xor eax, 0xff                    # distances that disagree (bit 7 never set)
    movzx eax, byte ptr [r9 + rax]
    add r15, rax
line_done:
    lea rsi, [rcx + 1]
    blsr rbx, rbx
    jnz line
block_next:
    add rdi, 64
    cmp rdi, rbp
    jb  block_check
    jmp done
block_check:
    jmp block
done:
    mov rax, r15
    jmp print_u64

odd_line:                            # rsi = start, edx = length
    cmp rcx, rbp
    jae done
    test edx, edx
    jz  line_done
    mov r10d, 1                      # p
try:
    cmp r10d, edx
    jae found
    mov r11d, r10d                   # a multiple of p
multiple:
    lea r12, [rsi + r11]             # compare line[i] with line[i + multiple]
    mov r13, rsi
pair:
    mov al, [r13]
    cmp al, '?'
    je  1f
    mov r14b, [r12]
    cmp r14b, '?'
    je  1f
    cmp al, r14b
    jne try_next
1:  inc r13
    inc r12
    cmp r12, rcx
    jb  pair
    add r11d, r10d
    cmp r11d, edx
    jb  multiple
found:
    add r15, r10
    jmp line_done
try_next:
    inc r10d
    jmp try
