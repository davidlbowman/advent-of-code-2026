# Advent of Code 2026 - Day 10, Part 1: product over regions of the summed
# robot-to-shelter distances.
# Per region, one breadth-first flood from all shelters at once, in the input buffer
# itself: visited cells turn into walls. Neighbours are queued without branching.
# Regions must be enclosed by walls.
.include "lib.inc"

.bss
.balign 64
queue:  .skip BUFSZ * 8              # position, distance (dwords)

BEGIN
    mov r14d, 1                      # product
    xor r12d, r12d                   # region start
    vpbroadcastb ymm2, [rip + shelter]
region:
    cmp r12, rbp
    jae done
    cmp byte ptr [rsi + r12], 10
    jne 1f
    inc r12
    jmp region
1:  mov r13, r12                     # line length
2:  inc r13
    cmp r13, rbp
    jae 3f
    cmp byte ptr [rsi + r13], 10
    jne 2b
3:  sub r13, r12
    inc r13                          # r13 = stride
    mov r15, r12
4:  add r15, r13                     # r15 = region end
    cmp r15, rbp
    jae 5f
    cmp byte ptr [rsi + r15], 10
    jne 4b
5:  cmp r15, rbp
    cmova r15, rbp

    lea r8, [rip + queue]            # r8 = head, r9 = tail
    mov r9, r8
6:  vpcmpeqb ymm0, ymm2, [rsi + r12] # shelters
    vpmovmskb eax, ymm0
    mov rdx, r15
    sub rdx, r12
    cmp rdx, 32
    jae 7f
    bzhi eax, eax, edx
7:  test eax, eax
    jz  8f
    tzcnt edx, eax
    blsr eax, eax
    add edx, r12d
    mov [r9], rdx
    mov byte ptr [rsi + rdx], '#'
    add r9, 8
    jmp 7b
8:  add r12, 32
    cmp r12, r15
    jb  6b

    xor ebx, ebx                     # sum of distances
    mov rdx, r13
    neg rdx
    jmp 10f
.balign 32
9:  mov r10, [r8]
    add r8, 8
    mov ecx, r10d
    add rcx, rsi
    mov rax, 1 << 32
    add r10, rax                     # neighbours are one step further
    mov r11, r10
    shr r11, 32
.irp d, 1, -1, r13, rdx
    movzx eax, byte ptr [rcx + \d]
    mov byte ptr [rcx + \d], '#'
    xor edi, edi
    cmp eax, '@'
    cmove edi, r11d                  # a robot: add its distance
    add ebx, edi
    lea rdi, [r10 + \d]              # position and distance
    mov [r9], rdi
    xor edi, edi
    cmp eax, '#'
    setne dil                        # queued only if it was open
    lea r9, [r9 + rdi * 8]
.endr
10: cmp r8, r9
    jb  9b
    imul r14, rbx
    mov r12, r15
    jmp region
done:
    mov rax, r14
    jmp print_u64

.section .rodata
shelter: .ascii "S"
