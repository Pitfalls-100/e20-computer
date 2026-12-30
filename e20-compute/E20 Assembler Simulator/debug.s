# E20 Assembler Test Program: Covers every instruction, pseudoinstruction,
#                             and .fill, it can be changed to test whatever
#                             (valid) program you can think of/need to test

main:
    # 2-register immediate instructions & pseudoinstructions
    movi $1, 5           # pseudo: addi $1, $0, 5
    # negative immediate: $2 = 3 (0b1111110 = -2 in 7-bit 2's comp)
    addi $2, $1, -2      
    slti $3, $2, 10      # $3 = 1 (3 < 10)

    # 3-register arithmetic & logic instructions (opcode 000)
    add  $4, $1, $2      # func 0000: $4 = 5 + 3 = 8
    sub  $5, $1, $2      # func 0001: $5 = 5 - 3 = 2
    or   $6, $1, $2      # func 0010: $6 = 5 | 3 = 7
    and  $7, $1, $2      # func 0011: $7 = 5 & 3 = 1
    slt  $6, $2, $1      # func 0100: $6 = (3 < 5) = 1

    # Memory instructions
    sw   $4, 0($0)       # store $4 (8) at address 0
    lw   $5, 0($0)       # load address 0 into $5 (8)

    # Control flow instructions
    jeq  $4, $5, equal   # relative offset: target(12) - pc(10) - 1 = 1
    nop                  # pseudo: add $0, $0, $0 (skipped)

equal:
    jal  func            # save return addr (13) in $7, jump to addr 14
    j    done            # unconditional jump to done (addr 16)

func:
    addi $1, $1, 1       # $1 = 6
    jr   $7              # func 1000: jump back to register $7

done:
    halt                 # pseudo: j done (addr 16)

data_pos:
    .fill 42             # positive 16-bit integer
data_neg:
    .fill -1             # negative 16-bit integer (two's complement)
data_lbl:
    .fill func           # address of label func (14)

#--
#--Expected MACHINE CODE output
# ram[0] = 16'b0010000010000101;		// main: movi $1,5
# ram[1] = 16'b0010010101111110;		// addi $2,$1,-2
# ram[2] = 16'b1110100110001010;		// slti $3,$2,10
# ram[3] = 16'b0000010101000000;		// add $4,$1,$2
# ram[4] = 16'b0000010101010001;		// sub $5,$1,$2
# ram[5] = 16'b0000010101100010;		// or $6,$1,$2
# ram[6] = 16'b0000010101110011;		// and $7,$1,$2
# ram[7] = 16'b0000100011100100;		// slt $6,$2,$1
# ram[8] = 16'b1010001000000000;		// sw $4,0($0)
# ram[9] = 16'b1000001010000000;		// lw $5,0($0)
# ram[10] = 16'b1101001010000001;		// jeq $4,$5,equal
# ram[11] = 16'b0000000000000000;		// nop
# ram[12] = 16'b0110000000001110;		// equal: jal func
# ram[13] = 16'b0100000000010000;		// j done
# ram[14] = 16'b0010010010000001;		// func: addi $1,$1,1
# ram[15] = 16'b0001110000001000;		// jr $7
# ram[16] = 16'b0100000000010000;		// done: halt
# ram[17] = 16'b0000000000101010;		// data_pos: .fill 42
# ram[18] = 16'b1111111111111111;		// data_neg: .fill -1
# ram[19] = 16'b0000000000001110;		// data_lbl: .fill func
#--