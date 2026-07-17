##../writing-a-c-compiler-tests/tests/chapter_9/valid/libraries/no_function_calls/local_stack_variables.c
.globl _f
_f:
    pushq %rbp
    movq %rsp, %rbp
    subq $208, %rsp
    movl %edi, -4(%rbp)
    movl %esi, -8(%rbp)
    movl %edx, -12(%rbp)
    movl %ecx, -16(%rbp)
    movl %r8d, -20(%rbp)
    movl %r9d, -24(%rbp)
    movl 16(%rbp), %r10d
    movl %r10d, -28(%rbp)
    movl 24(%rbp), %r10d
    movl %r10d, -32(%rbp)
    movl 32(%rbp), %r10d
    movl %r10d, -36(%rbp)
    movl $10, -40(%rbp)
    cmpl $1, -4(%rbp)
    movl $0, -44(%rbp)
    sete -44(%rbp)
    movl -44(%rbp), %r10d
    movl %r10d, -48(%rbp)
    cmpl $0, -48(%rbp)
    je .Lfalse_Label_1
    cmpl $2, -8(%rbp)
    movl $0, -52(%rbp)
    sete -52(%rbp)
    movl -52(%rbp), %r10d
    movl %r10d, -56(%rbp)
    cmpl $0, -56(%rbp)
    je .Lfalse_Label_1
    movl $1, -60(%rbp)
    jmp .Lend_Label_2
.Lfalse_Label_1:
    movl $0, -60(%rbp)
.Lend_Label_2:
    movl -60(%rbp), %r10d
    movl %r10d, -64(%rbp)
    cmpl $0, -64(%rbp)
    je .Lfalse_Label_3
    cmpl $3, -12(%rbp)
    movl $0, -68(%rbp)
    sete -68(%rbp)
    movl -68(%rbp), %r10d
    movl %r10d, -72(%rbp)
    cmpl $0, -72(%rbp)
    je .Lfalse_Label_3
    movl $1, -76(%rbp)
    jmp .Lend_Label_4
.Lfalse_Label_3:
    movl $0, -76(%rbp)
.Lend_Label_4:
    movl -76(%rbp), %r10d
    movl %r10d, -80(%rbp)
    cmpl $0, -80(%rbp)
    je .Lfalse_Label_5
    cmpl $4, -16(%rbp)
    movl $0, -84(%rbp)
    sete -84(%rbp)
    movl -84(%rbp), %r10d
    movl %r10d, -88(%rbp)
    cmpl $0, -88(%rbp)
    je .Lfalse_Label_5
    movl $1, -92(%rbp)
    jmp .Lend_Label_6
.Lfalse_Label_5:
    movl $0, -92(%rbp)
.Lend_Label_6:
    movl -92(%rbp), %r10d
    movl %r10d, -96(%rbp)
    cmpl $0, -96(%rbp)
    je .Lfalse_Label_7
    cmpl $5, -20(%rbp)
    movl $0, -100(%rbp)
    sete -100(%rbp)
    movl -100(%rbp), %r10d
    movl %r10d, -104(%rbp)
    cmpl $0, -104(%rbp)
    je .Lfalse_Label_7
    movl $1, -108(%rbp)
    jmp .Lend_Label_8
.Lfalse_Label_7:
    movl $0, -108(%rbp)
.Lend_Label_8:
    movl -108(%rbp), %r10d
    movl %r10d, -112(%rbp)
    cmpl $0, -112(%rbp)
    je .Lfalse_Label_9
    cmpl $6, -24(%rbp)
    movl $0, -116(%rbp)
    sete -116(%rbp)
    movl -116(%rbp), %r10d
    movl %r10d, -120(%rbp)
    cmpl $0, -120(%rbp)
    je .Lfalse_Label_9
    movl $1, -124(%rbp)
    jmp .Lend_Label_10
.Lfalse_Label_9:
    movl $0, -124(%rbp)
.Lend_Label_10:
    movl -124(%rbp), %r10d
    movl %r10d, -128(%rbp)
    cmpl $0, -128(%rbp)
    je .Lfalse_Label_11
    movl $1, -132(%rbp)
    negl -132(%rbp)
    movl -132(%rbp), %r10d
    cmpl %r10d, -28(%rbp)
    movl $0, -136(%rbp)
    sete -136(%rbp)
    movl -136(%rbp), %r10d
    movl %r10d, -140(%rbp)
    cmpl $0, -140(%rbp)
    je .Lfalse_Label_11
    movl $1, -144(%rbp)
    jmp .Lend_Label_12
.Lfalse_Label_11:
    movl $0, -144(%rbp)
.Lend_Label_12:
    movl -144(%rbp), %r10d
    movl %r10d, -148(%rbp)
    cmpl $0, -148(%rbp)
    je .Lfalse_Label_13
    movl $2, -152(%rbp)
    negl -152(%rbp)
    movl -152(%rbp), %r10d
    cmpl %r10d, -32(%rbp)
    movl $0, -156(%rbp)
    sete -156(%rbp)
    movl -156(%rbp), %r10d
    movl %r10d, -160(%rbp)
    cmpl $0, -160(%rbp)
    je .Lfalse_Label_13
    movl $1, -164(%rbp)
    jmp .Lend_Label_14
.Lfalse_Label_13:
    movl $0, -164(%rbp)
.Lend_Label_14:
    movl -164(%rbp), %r10d
    movl %r10d, -168(%rbp)
    cmpl $0, -168(%rbp)
    je .Lfalse_Label_15
    movl $3, -172(%rbp)
    negl -172(%rbp)
    movl -172(%rbp), %r10d
    cmpl %r10d, -36(%rbp)
    movl $0, -176(%rbp)
    sete -176(%rbp)
    movl -176(%rbp), %r10d
    movl %r10d, -180(%rbp)
    cmpl $0, -180(%rbp)
    je .Lfalse_Label_15
    movl $1, -184(%rbp)
    jmp .Lend_Label_16
.Lfalse_Label_15:
    movl $0, -184(%rbp)
.Lend_Label_16:
    movl -184(%rbp), %r10d
    movl %r10d, -188(%rbp)
    cmpl $0, -188(%rbp)
    je .Lfalse_Label_17
    cmpl $10, -40(%rbp)
    movl $0, -192(%rbp)
    sete -192(%rbp)
    movl -192(%rbp), %r10d
    movl %r10d, -196(%rbp)
    cmpl $0, -196(%rbp)
    je .Lfalse_Label_17
    movl $1, -200(%rbp)
    jmp .Lend_Label_18
.Lfalse_Label_17:
    movl $0, -200(%rbp)
.Lend_Label_18:
    movl -200(%rbp), %r10d
    movl %r10d, -204(%rbp)
    cmpl $0, -204(%rbp)
    je .Lfalse_Label_19
    movl $100, -32(%rbp)
    movl -32(%rbp), %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    jmp .Lfalse_Label_19
.Lfalse_Label_19:
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
    movl $0, %eax
    movq %rbp, %rsp
    popq %rbp
    ret
