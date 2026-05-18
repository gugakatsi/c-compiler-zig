.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $4, %rsp
    movl $132, -4(%rbp)
    notl -4(%rbp)
    movl -4(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
