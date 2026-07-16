##../writing-a-c-compiler-tests/tests/chapter_9/valid/no_arguments/precedence.c
.globl _three
_three:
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
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    call _three
    movl %eax, -4(%rbp)
    cmpl $0, -4(%rbp)
    movl $0, -8(%rbp)
    sete -8(%rbp)
    movl -8(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
