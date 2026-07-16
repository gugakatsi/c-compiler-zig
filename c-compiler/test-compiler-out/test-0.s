##../writing-a-c-compiler-tests/tests/chapter_9/valid/no_arguments/multiple_declarations.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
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
.globl _f
_f:
    pushq %rbp
    movq %rsp, %rbp
    subq $0, %rsp
    movl $3, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
