# Instruction parsing shared by both parts. Every line is one of
#     acc = acc + X [if acc < Y]          acc = X - acc [if acc > Y]
.include "lib.inc"

.equ MAXI, 4000                      # instructions

.section .rodata
.balign 16
align16: .fill 16, 1, 0x80           # pshufb control: right-align \len digits
         .byte 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
ascii0:  .fill 16, 1, '0'
nine:    .fill 16, 1, 9
tens:    .rept 8
         .byte 10, 1
         .endr
hundreds: .rept 4
         .word 100, 1
         .endr
tenk:    .rept 4
         .word 10000, 1
         .endr

# signed number of up to 16 digits at rsi -> \out; rsi past it. Clobbers rcx, rdx, xmm0-1
.macro INT64 out
    xor edx, edx
    cmp byte ptr [rsi], '-'
    sete dl
    add rsi, rdx
    neg rdx                          # -1 if negative
    vmovdqu xmm0, [rsi]
    vpsubb xmm0, xmm0, [rip + ascii0]
    vpminub xmm1, xmm0, [rip + nine]
    vpcmpeqb xmm1, xmm1, xmm0
    vpmovmskb ecx, xmm1
    not ecx
    tzcnt ecx, ecx                   # digits (16 at most)
    add rsi, rcx
    lea \out, [rip + align16]
    vpshufb xmm0, xmm0, [\out + rcx]
    vpmaddubsw xmm0, xmm0, [rip + tens]
    vpmaddwd xmm0, xmm0, [rip + hundreds]
    vpackusdw xmm0, xmm0, xmm0
    vpmaddwd xmm0, xmm0, [rip + tenk]
    vmovq \out, xmm0                 # low dword: upper 8 digits
    mov ecx, \out\()d
    shr \out, 32
    imul rcx, rcx, 100000000
    add \out, rcx
    xor \out, rdx
    sub \out, rdx
.endm

# One line at rsi: r12 = X, r13 = Y, r8d = 1 for "X - acc", r9b = '<', '>' or 0.
# rsi moves to the next line.
.macro INSTRUCTION
    xor r8d, r8d
    cmp byte ptr [rsi + 6], 'a'
    setne r8b
    lea rcx, [rsi + 12]              # "acc = acc + X"
    add rsi, 6                       # "acc = X - acc"
    test r8d, r8d
    cmovz rsi, rcx
    INT64 r12
    lea rsi, [rsi + r8 * 2]
    lea rsi, [rsi + r8 * 4]          # " - acc"
    xor r9d, r9d
    xor r13d, r13d
    cmp byte ptr [rsi], ' '
    jne 91f
    movzx r9d, byte ptr [rsi + 8]    # " if acc < Y"
    add rsi, 10
    INT64 r13
91: inc rsi
.endm
