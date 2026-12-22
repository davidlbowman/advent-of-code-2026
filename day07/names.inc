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
