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
