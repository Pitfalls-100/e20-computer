#include <cstddef>
#include <iostream>
#include <string>
#include <vector>
#include <fstream>
#include <iomanip>
#include <regex>
#include <cstdint>
#include <cstdlib>

using namespace std;

// Some helpful constant values that we'll be using.
size_t const static NUM_REGS = 0b1000;
size_t const static MEM_SIZE = 1 << 13;
size_t const static REG_SIZE = 1 << 16;

// Function prototypes
void load_machine_code(ifstream& f, uint16_t mem[]);
void print_state(uint16_t pc, uint16_t regs[], uint16_t memory[],
    size_t memquantity);
void setFilename(string& var);

// Register Struct Definition
struct Register {
    // Public Scope

    // Field
    uint16_t data;
};

// E20 Processor Class Definition
class E20Processor {
public:
    /*
        Paramaterized constructor for the E20 Processor,
        initializes the values of the fields for the
        processor (registers, program counter, memory cells)

        @param ram The instruction filled memory cells of the
                   E20 processor
    */
    E20Processor(uint16_t* memRef) :
        pc(0b0000000000000000), mem(memRef) {
        // Initializng memory cells (or "ram") with binary literal zero values
        //for (size_t cell = 0; cell < MEM_SIZE; cell++) mem[cell] = ram[cell];

        // Initializing registers from the remaining 7 memory cells
        for (size_t regNum = 0; regNum < NUM_REGS; regNum++) {
            regs[regNum].data = 0b0000000000000000;
        }
    }

    // Public Methods

    // These methods are purely for the sake of print_state()'s functionality
    const uint16_t getPC() const { return this->pc; }

    void getRegVals(uint16_t storage[]) const {
        for (size_t regVal = 0; regVal < NUM_REGS; regVal++) {
            storage[regVal] = regs[regVal].data;
        }
    }

    // This method is meant to handle the main functionality of the program
    void run() {
        /// Implementation based on control signal values
        ALU alu;
        ControlModule ctrl;

        while (true) {
            uint16_t instr = mem[pc % MEM_SIZE];

            // Implementing halt pseudo-instruction first
            if ((instr >> 13) == 0b010 && (instr & 0b0001111111111111) == pc) {
                break;
            }

            Signals s = ctrl.decodeInstruction(instr);

            // Assigning registers from machine code (mostly...)
            uint16_t regSrc = 0b000;
            uint16_t regTgt = 0b000;
            uint16_t regDst = 0b000;

            // Indicates an R-type instruction: add, sub, or, and, slt, jr
            if (s.muxALU == 0b0 && s.muxPC != 0b10) {
                regSrc = (instr >> 10) & 0b111;
                regTgt = (instr >> 7) & 0b111;
                regDst = (instr >> 4) & 0b111;
            }

            // Indicates a jal instruction (which must be checked here)
            // as in, specifically at this point of execution within the
            // chained conditinal control-flow
            else if (s.muxDST == 0b10) {
                // Registers must be assigned manually for this instruction
                // as the instruction's functionality is partly left up to the
                // processor (which in this case means *me*, the dev) to handle
                regSrc = 0b000;
                regTgt = 0b000;
                regDst = 0b111;
            }

            // Specifically indicates an addi/movi, stli instruction
            else if ((s.muxALU & s.muxPC) == 0b01 && !(s.muxTGT & s.muxDST)) {
                regSrc = (instr >> 10) & 0b111;
                regDst = (instr >> 7) & 0b111;
            }

            // Indicates a lw, sw, jeq instruction
            else if (s.muxTGT == 0b10 || s.muxPC == 0b10 || s.weDMEM) {
                regSrc = (instr >> 10) & 0b111;
                regTgt = (instr >> 7) & 0b111;
                // Used for lw (the only one here that writes to a register)
                regDst = regTgt;
            }

            // ALU input selection
            int16_t A = regs[regSrc].data;
            int16_t B = 0b0; // For instructions with only one register argument

            B = (s.muxALU == 0b1) ? getImmediate(instr, 7) : regs[regTgt].data;

            // ALU operation
            uint16_t aluOut = 0b0;
            switch (s.funcALU) {
            case 0b000: aluOut = alu.add(A, B); break;
            case 0b001: aluOut = alu.sub(A, B); break;
            case 0b010: aluOut = alu.bitwiseAnd(A, B); break;
            case 0b011: aluOut = alu.bitwiseOr(A, B); break;
            case 0b100: aluOut = alu.slt(A, B); break;
            }

            // Writing to memory (for sw instruction only)
            if (s.weDMEM) {
                mem[aluOut % MEM_SIZE] = regs[regTgt].data;
            }

            // Writing to register
            if (s.weRF && regDst != 0b000) { // Enforcing $0 immutability
                if ((instr >> 13) == 0b100) regs[regDst].data = mem[aluOut % MEM_SIZE];
                else if (s.muxDST == 0b10) regs[regDst].data = pc + 1;
                else regs[regDst].data = aluOut;
            }

            // Incrementing PC
            switch (s.muxPC) {
            case 0b00: pc = regs[regSrc].data; break;
            case 0b01: pc = pc + 1; break;
            case 0b10:
                alu.sub(A, B);
                pc = alu.sendEq() ? pc + 1 + getImmediate(instr, 7) :
                    pc + 1; break;
            case 0b11: pc = getImmediate(instr, 13); break;
            }
        }
    }

private:
    // Nested Private Class - Arithmetic Logic Unit (ALU)
    class ALU {
    public:
        /*
            Parameratized constructor for the ALU of the E20,
            initializs the values of the inputs, the carry-in,
            the carry-out, and the (arithmetic) operation of the ALU
        */
        ALU() : output(new uint16_t) {}

        // Methods - Arithmetic Operations of the ALU
        uint16_t add(int16_t A, int16_t B) {
            /*

            Previous implementation of this method

            this->output = (A + B) & 0b1111111111111111;
            return this->output;

            */

            *output = rippleOp(A, B);
            return *output;
        }

        uint16_t sub(int16_t A, int16_t B) {
            /*

            Previous implementation of this method

            this->output = (A - B) & 0b1111111111111111;
            return this->output;

            if (B < A) return rippleOp(B, ~A, 1);

            */
            *output = rippleOp(A, ~B, 0b1);
            return *output;
        }

        uint16_t bitwiseAnd(uint16_t A, uint16_t B) {
            *output = A & B;
            return *output;
        }

        uint16_t bitwiseOr(uint16_t A, uint16_t B) {
            *output = A | B;
            return *output;
        }

        uint16_t slt(uint16_t A, uint16_t B) {
            *output = (A < B) ? 0b0000000000000001 :
                0b0000000000000000;
            return *output;
        }

        /*

            A public method that should be for configuring the control module,
            but is instead used for a particular branch (jump) instruction

        */
        uint16_t sendEq() const {
            return (*output == 0b0) ? 0b0000000000000001 : 0b0000000000000000;
        }

        /*

            A public default (no argument) destructor for the ALU class that
            is inovked at the end of the E20 processor's run() method; this
            destructor was only created to reclaim the heap space used by the
            data member "output" of the ALU class

        */
        ~ALU() {
            delete this->output;
            this->output = nullptr;
        }

    private:
        /*
            A private method that simulates a collection of 16 1-bit full
            adders that perform a ripple cary arithmetic operation
            (addition/subtraction)

            @param A - A 16 bit integer argument
            @param B - A 16 bit integer argument
            @param cin - A 1 bit integer carry
        */
        uint16_t rippleOp(uint16_t A, uint16_t B, uint16_t cin = 0b0) {
            uint16_t result = 0;
            uint16_t carry = cin;

            for (int i = 0; i < 16; i++) {
                uint16_t a = (A >> i) & 1;
                uint16_t b = (B >> i) & 1;

                uint16_t sum = a ^ b ^ carry;
                uint16_t cout = (a & b) | (a & carry) | (b & carry);

                result |= (sum << i);
                carry = cout;
            }

            return result & 0b1111111111111111;
        }

        /*

        Field

            output - The arithmetic result of the ALU
        */
        uint16_t* output;
    };

    // Nested Private Struct - Signals
    struct Signals {
        /*

        Fields - As a note, for each wire, selection between sources or signals
                 is done through a multiplexor (implemented as a ternary expr)

        */

        // funcALU - 3 bit wire that determines the operation the ALU performs
        uint16_t funcALU;
        // muxALU - a 1 bit wire that selects one of two inputs to the ALU
        uint16_t muxALU;
        // muxPC - a 2 bit wire that selects one of four signals as the pc
        uint16_t muxPC;
        // muxRF - a 1 bit wire that selects one of two register inputs
        uint16_t muxRF;
        // muxTGT - a 2 bit wire that selects one of three signals as input
        uint16_t muxTGT;
        // muxDST - a 2 bit wire that selects one of three possible register
        // selectors, indicating where to write the instruction's result
        uint16_t muxDST;
        // weRF - a 1 bit wire that (de)asserts the write port of the register
        // file
        uint16_t weRF;
        // weDMEM - a 1 bit wire that (de)asserts the write port of memory
        uint16_t weDMEM;
    };

    // Nested Private Class - Control Module
    class ControlModule {
    public:
        // Public Scope

        /*

            Public method for decoding the instruction sent by the program
            counter's selection during the processor's execution of the run()
            method. This method selects the values of the control signals to be
            used during program execution.

            @param binInstruction - A

        */
        Signals decodeInstruction(uint16_t binInstruction) {
            Signals s{};

            // Start by exctracting 3-bit opcode using a bit mask
            uint16_t opCode = getOpcode(binInstruction);

            // Determine the number of register arguments through opcode
            if (!opCode) {
                /*
                    This means the instruction has 3 register arguments,
                    so the immediate value must be read to determine the
                    instructions opCode (as these instructions all share the
                    same machine code representation)
                */
                uint16_t imm = binInstruction & 0b1111;

                // Using a switch case statement as there are only a discrete
                // of asm instructions with the given opcode
                switch (imm) {
                case 0b0000: // Indicates an "add/nop" instruction
                    s = { 0b000, 0b0, 0b01, 0b0, 0b00, 0b01, 0b1, 0b0 };
                    break;

                case 0b0001: // Indicates a "sub" instruciton
                    s = { 0b001, 0b0, 0b01, 0b0, 0b00, 0b01, 0b1, 0b0 };
                    break;

                case 0b0010: // Indicates an "or" instruction
                    s = { 0b011, 0b0, 0b01, 0b0, 0b00, 0b01, 0b1, 0b0 };
                    break;

                case 0b0011: // Indicates an "and" instruction
                    s = { 0b010, 0b0, 0b01, 0b0, 0b00, 0b01, 0b1, 0b0 };
                    break;

                case 0b0100: // Indicates a "slt" instruction
                    s = { 0b100, 0b0, 0b01, 0b0, 0b00, 0b01, 0b1, 0b0 };
                    break;

                case 0b1000: // Indicates a "jr" instruciton
                    s = { 0b000, 0b0, 0b00, 0b0, 0b00, 0b00, 0b0, 0b0 };
                    break;
                }
            }

            // Instructions with two register arguments
            else if (opCode == 0b111) {
                // Indicates a "stli" instruction
                s = { 0b100, 0b1, 0b01, 0b0, 0b00, 0b00, 0b1, 0b0 };
            }

            else if (opCode == 0b100) {
                // Indicates a "lw" instruction
                s = { 0b000, 0b1, 0b01, 0b0, 0b10, 0b00, 0b1, 0b0 };
            }

            else if (opCode == 0b101) {
                // Indicates a "sw" instruction
                s = { 0b000, 0b1, 0b01, 0b0, 0b00, 0b00, 0b0, 0b1 };
            }

            else if (opCode == 0b110) {
                // Indicates a "jeq" instruction (!)
                s = { 0b001, 0b0, 0b10, 0b0, 0b00, 0b00, 0b0, 0b0 };
            }

            else if (opCode == 0b001) {
                // Indicates an "addi/movi" instruction
                s = { 0b000, 0b1, 0b01, 0b0, 0b00, 0b00, 0b1, 0b0 };
            }

            // Instructions with one no register arguments
            else if (opCode == 0b010) {
                // Indicates a "j/halt" (pseudo)instruction
                s = { 0b000, 0b1, 0b11, 0b0, 0b00, 0b00, 0b0, 0b0 };
            }

            else if (opCode == 0b011) {
                // Indicates a "jal" instruction
                s = { 0b000, 0b1, 0b11, 0b0, 0b00, 0b10, 0b1, 0b0 };
            }

            return s;
        }

        // (Private) Methods

        /*

            Private method for the control module that uses a bit mask
            and the bitwise-shift operators to retrive and return the
            binary literal representation of the machine code instruction's
            opcode (the instruction will always be 16-bits if it is valid
            E20 machine code instruction, so I will shift both the bit mask
            and the resulting binary literal by 13)

            @param binInstruction The machine code instruction passed to the
                                  control module through it's paramatrized
                                  constructor
        */
        uint16_t getOpcode(uint16_t binInstruction) {
            return (binInstruction >> 13) & 0b111;
        }
    };

    // Private Method
    /*
        A private helper method for the E20 processor that uses a
        bit mask and bitwise-shift operators to perform variable
        sign-extension; to be used only with the getImmediate()
        method

        @param value - The immediate value to operate on
        @param bits - The num of bit-places to sign-extend
    */
    int16_t signExtend(int16_t value, int16_t bits) {
        int16_t shift = 32 - bits;
        return (value << shift) >> shift;
    }

    /*
            A private method for the E20 processor that uses a bit
            mask and bitwise-shift operators to retireve and return the
            binary literal represntation of the machine code's immediate value
            (this method is used for 4-bit, 7-bit, and 13-bit immediate values)

            @param bitInstruction - The machine code instruction passed to the
                                    control module through it's
                                    decodeInstruction() method
            @param bitWidth - The bitWidth of the immediate value to be
                              extracted
        */
    int16_t getImmediate(int16_t binInstruction, int16_t bitWidth) {
        int16_t raw = binInstruction & ((1u << bitWidth) - 1);
        return (bitWidth == 7 || bitWidth == 13) ? signExtend(raw, bitWidth) :
            raw;
    }

    /*

    Fields

        pc - The program counter of the processor
        regs - An array of pointers to the 7 "special"
               memory cells of the processor, where $0
               (or the first register) is immutable
        mem - The 8912 memory cells of the E20 processor
    */

    uint16_t pc;
    Register regs[NUM_REGS];
    uint16_t* mem;
};

/*
    Main function
    Takes command-line args as documented below
*/
int main(int argc, char* argv[]) {
    /*
        Parse the command-line arguments
    */
    string filename = "";
    bool do_help = false;
    bool arg_error = false;

    if (argc == 1) setFilename(filename);

    else {
        for (int i = 1; i < argc; i++) {
            string arg(argv[i]);

            if (arg.rfind("-", 0) == 0) {
                if (arg == "-h" || arg == "--help") do_help = true;
                else arg_error = true;
            }

            else {
                if (filename == "") {
                    filename = argv[i];
                }
                else arg_error = true;
            }
        }
    }

    /* Display error message if appropriate */
    if (arg_error || do_help || filename == "") {
        cerr << "usage " << argv[0] << " [-h] filename" << endl << endl;
        cerr << "Simulate E20 machine" << endl << endl;
        cerr << "positional arguments: " << endl;
        cerr << "filename    The file containing machine code, typically "
            << "with .bin suffix" << endl << endl;

        cerr << "optional arguments: " << endl;
        cerr << "-h, --help  show this help message and exit " << endl;
        return 1;
    }

    ifstream f(filename);
    if (!f.is_open()) {
        cerr << "Can't open file " << filename << endl;
        return 1;
    }

    // TODO: your code here. Load f and parse using load_machine_code
    uint16_t* ram = new uint16_t[MEM_SIZE]();
    /*

        As an alternative to the use of a default initalizer for the
        dynamically allocated array "ram", I could use the following
        standard for-loop

        for (int elem = 0; elem < MEM_SIZE; elem++) ram[elem] = 0b0000000000000;

    */
    load_machine_code(f, ram);

    // TODO: your code here. Do simulation.
    E20Processor cpu(ram);
    cpu.run();
    uint16_t regVals[NUM_REGS];
    cpu.getRegVals(regVals);

    // TODO: your code here. print the final state of the simulator before
    // ending, using print_state
    print_state(cpu.getPC(), regVals, ram, MEM_SIZE);

    // Some (heap) cleanup work before ending the program
    delete[] ram;
    ram = nullptr;

    return 0;
}

/*
    Loads an E20 machine code file into the list
    provided by mem. We assume that mem is
    large enough to hold the values in the machine
    code file.

    @param f Open file to read from
    @param mem Array represetnting memory into which to read program
*/
void load_machine_code(ifstream& f, uint16_t mem[]) {
    regex machine_code_re("^ram\\[(\\d+)\\] = 16'b(\\d+);.*$");
    size_t expectedaddr = 0;
    string line;

    while (getline(f, line)) {
        smatch sm;
        if (!regex_match(line, sm, machine_code_re)) {
            cerr << "Can't parse line: " << line << endl;
            exit(1);
        }

        size_t addr = stoi(sm[1], nullptr, 10);
        uint16_t instr = stoi(sm[2], nullptr, 2);

        if (addr != expectedaddr) {
            cerr << "Memory addresses encountered out of sequence: " << addr
                << endl;
            exit(1);
        }

        if (addr >= MEM_SIZE) {
            cerr << "Program too big for memory" << endl;
            exit(1);
        }

        expectedaddr++;
        mem[addr] = instr;
    }
}

/*
    Prints the current state of the simulator, including
    the current program counter, the current register values,
    and the first memquantity elements of memory.

    @param pc The final value of the program counter
    @param regs Final value of all registers
    @param memory Final value of memory
    @param memquantity How many words of memory to dump
*/
void print_state(uint16_t pc, uint16_t regs[], uint16_t memory[],
    size_t memquantity) {
    cout << setfill(' ');
    cout << "Final state:" << endl;
    cout << "\tpc=" << setw(5) << pc << endl;

    for (size_t reg = 0; reg < NUM_REGS; reg++)
        cout << "\t$" << reg << "=" << setw(5) << regs[reg] << endl;

    cout << setfill('0');
    bool cr = false;

    for (size_t count = 0; count < memquantity; count++) {
        cout << hex << setw(4) << memory[count] << " ";
        cr = true;

        if (count % 8 == 7) {
            cout << endl;
            cr = false;
        }
    }

    if (cr)
        cout << endl;
}

void setFilename(string& var) {
    cout << "Enter a filepath to an executable .bin here: ";
    cin >> var;
    cout << endl;
}

//ra0Eequ6ucie6Jei0koh6phishohm9