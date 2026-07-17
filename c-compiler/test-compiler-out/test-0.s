##../writing-a-c-compiler-tests/tests/chapter_9/valid/libraries/no_function_calls/division_client.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    movl $10, %edi
    movl $2, %esi
    movl $100, %edx
    movl $4, %ecx
    call _f
    movl %eax, -4(%rbp)
    movl -4(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
