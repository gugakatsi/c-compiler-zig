##../writing-a-c-compiler-tests/tests/chapter_9/valid/libraries/no_function_calls/local_stack_variables_client.c
.globl _main
_main:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    movl $1, -4(%rbp)
    negl -4(%rbp)
    movl $2, -8(%rbp)
    negl -8(%rbp)
    movl $3, -12(%rbp)
    negl -12(%rbp)
    subq $8, %rsp
    movl $1, %edi
    movl $2, %esi
    movl $3, %edx
    movl $4, %ecx
    movl $5, %r8d
    movl $6, %r9d
    movl -12(%rbp), %eax
    pushq %rax
    movl -8(%rbp), %eax
    pushq %rax
    movl -4(%rbp), %eax
    pushq %rax
    call _f
addq $32, %rsp
    movl %eax, -16(%rbp)
    movl -16(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
