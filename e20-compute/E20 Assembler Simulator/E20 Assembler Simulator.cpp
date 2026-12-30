// E20 Assembler Simulator.cpp : This file contains the 'main' function.
// Program execution begins and ends there.

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <unordered_map>
#include <bitset>
#include <cstdint>
#include <cctype>
#include <algorithm>

using namespace std;

// Global Enumerated Class Definition
enum class E20TerminalSet {
    /* Register Instructions */
    OP_ADD, OP_SUB, OP_OR, OP_AND, OP_SLT, OP_JR,
    /* Immediate Instructions */
    OP_SLTI, OP_JEQ, OP_ADDI, OP_J, OP_JAL,
    /* Memory Instructions */
    OP_LW, OP_SW,
    /* Pseudo-Instructions */
    OP_MOVI, OP_NOP, OP_HALT,
    /* Argument Types & Directive */
    REGISTER, INTEGER, IDENTIFIER, DIRECTIVE_FILL,
    /* Punctuation & Control Characters */
    COMMA, COLON, LPAREN, RPAREN, NEWLINE, EOT,
    /* Error Control */
    INVALID
};

// Global Struct Definition I (token representation emitted by the lexer)
struct Token {
    // Implicit Public Scope
    E20TerminalSet type;
    string lexeme;
    int value = 0; // Register index (0..7) or parsed integer immediate
    int line = 0;
};

// Global Struct Definition II (symbol table entry for two-pass resolution)
struct TableEntry {
    // Implicit Public Scope
    /*
        Fields

        addr    - The address of a label definition as indicated by the
                  assembler's location counter (unused while undefined)
        defined - Boolean literal indicating resolution status:
                  false indicates an unresolved future reference ("U") and
                  true indicates the symbol's address has been resolved ("D")
    */
    uint16_t addr = 0;
    bool defined = false;
};

class Assembler {
public:
    /*
        Parameterized constructor for the Assembler class

        @param sourceInput - Either a filepath to a .s source file or a single
                             E20 instruction string (when isFile is false)
        @param isFile      - True for file assembly mode, false for CLI (-i)
                             single-instruction mode
    */
    explicit Assembler(const string& sourceInput, bool isFile)
        : input(sourceInput), fileMode(isFile), locationCounter(0), hasError(false) {
        initKeywordMap();
    }

    // Friend method prototype
    friend ostream& operator<<(ostream& os, const Assembler& a);

    /*
        Executes the resident two-pass absolute assembler as detailed by
        David Salomon:
            - Tokenizes source text into a stream terminated by EOT
            - Pass 1 tracks locationCounter and builds the symbol table
            - Verifies no unresolved ("U") symbols remain
            - Pass 2 resolves symbols and encodes 16-bit E20 machine words
    */
    bool exec() {
        string fullSource;
        if (fileMode) {
            ifstream fin(input);
            if (!fin.is_open()) {
                cerr << "# File Error: could not open '" << input << "'\n";
                return false;
            }
            stringstream ss;
            ss << fin.rdbuf();
            fullSource = ss.str();
        }
        else {
            fullSource = input + "\n";
        }

        // Lex the entire source once into a token stream ending in EOT
        tokens = tokenizeSource(fullSource);
        if (hasError) return false;

        // Pass 1: Build symbol table & validate syntax while advancing locationCounter
        if (!runPass(1)) return false;

        // Verify no undefined ("U") symbols remain before encoding
        for (const auto& [name, entry] : symbolTable) {
            if (!entry.defined) {
                cerr << "# Symbol Error: undefined label '" << name << "'\n";
                return false;
            }
        }

        // Pass 2: Resolve symbols and encode 16-bit E20 machine instructions
        if (!runPass(2)) return false;

        return true;
    }

private:
    /*
        Fields

        input            - Filepath or single instruction string from CLI
        fileMode         - Selects file input (true) vs CLI -i input (false)
        locationCounter  - Address into which the current instruction or .fill
                           directive will be loaded (measured in 16-bit words)
        machineInstrList - Fixed 8192-word array holding assembled machine code
                           ready for display or loading into E20 RAM
        keywords         - Maps lowercase mnemonics and .fill to E20TerminalSet
        symbolTable      - Maps label names to TableEntry ({addr, defined})
        tokens           - Token stream produced by tokenizeSource()
        tokIdx           - Current read index into tokens for LL(1) parsing
        hasError         - Tracks whether a lexical, syntax, or symbol error occurred
    */
    string input;
    bool fileMode;
    uint16_t locationCounter;
    uint16_t machineInstrList[8192]{};
    unordered_map<string, E20TerminalSet> keywords;
    unordered_map<string, TableEntry> symbolTable;
    vector<Token> tokens;
    size_t tokIdx = 0;
    bool hasError;

    /*
        Initializes the lexer's keyword lookup table mapping E20 instruction
        mnemonics, pseudo-instructions, and directives to terminal tokens
    */
    void initKeywordMap() {
        keywords = {
            { "add",   E20TerminalSet::OP_ADD },
            { "sub",   E20TerminalSet::OP_SUB },
            { "or",    E20TerminalSet::OP_OR },
            { "and",   E20TerminalSet::OP_AND },
            { "slt",   E20TerminalSet::OP_SLT },
            { "jr",    E20TerminalSet::OP_JR },
            { "slti",  E20TerminalSet::OP_SLTI },
            { "jeq",   E20TerminalSet::OP_JEQ },
            { "addi",  E20TerminalSet::OP_ADDI },
            { "j",     E20TerminalSet::OP_J },
            { "jal",   E20TerminalSet::OP_JAL },
            { "lw",    E20TerminalSet::OP_LW },
            { "sw",    E20TerminalSet::OP_SW },
            { "movi",  E20TerminalSet::OP_MOVI },
            { "nop",   E20TerminalSet::OP_NOP },
            { "halt",  E20TerminalSet::OP_HALT },
            { ".fill", E20TerminalSet::DIRECTIVE_FILL }
        };
    }

    /*
        Converts a string to lowercase so mnemonic and directive matching is
        case-insensitive
    */
    static string toLower(string s) {
        transform(s.begin(), s.end(), s.begin(),
            [](unsigned char c) { return static_cast<char>(tolower(c)); });
        return s;
    }

    /*
        Tokenizes the full E20 assembly source string using the terminal set
        of the E20 LL(1) grammar. Ignores whitespace, tabs, carriage returns,
        and '#' line comments, and terminates the stream with EOT.

        @param src - Complete E20 assembly source text
    */
    vector<Token> tokenizeSource(const string& src) {
        vector<Token> out;
        int line = 1;
        size_t i = 0;
        size_t n = src.size();

        while (i < n) {
            char c = src[i];

            // Skip spaces, tabs, and carriage returns
            if (c == ' ' || c == '\t' || c == '\r') {
                i++;
                continue;
            }
            // Comments: ignore everything from '#' to end of line
            if (c == '#') {
                while (i < n && src[i] != '\n') i++;
                continue;
            }
            // End-of-line delimiter
            if (c == '\n') {
                out.push_back({ E20TerminalSet::NEWLINE, "\\n", 0, line++ });
                i++;
                continue;
            }
            // Single-character punctuation tokens
            if (c == ',') { out.push_back({ E20TerminalSet::COMMA, ",", 0, line }); i++; continue; }
            if (c == ':') { out.push_back({ E20TerminalSet::COLON, ":", 0, line }); i++; continue; }
            if (c == '(') { out.push_back({ E20TerminalSet::LPAREN, "(", 0, line }); i++; continue; }
            if (c == ')') { out.push_back({ E20TerminalSet::RPAREN, ")", 0, line }); i++; continue; }

            // Register operand: $0 through $7
            if (c == '$') {
                size_t start = i++;
                if (i < n && src[i] >= '0' && src[i] <= '7') {
                    int reg = src[i] - '0';
                    i++;
                    out.push_back({ E20TerminalSet::REGISTER, src.substr(start, i - start), reg, line });
                }
                else {
                    cerr << "# Lex Error (line " << line << "): invalid register\n";
                    hasError = true;
                    out.push_back({ E20TerminalSet::INVALID, "$", 0, line });
                }
                continue;
            }

            // Integer literal (decimal, negative, or 0x hexadecimal)
            if (isdigit(static_cast<unsigned char>(c)) ||
                (c == '-' && i + 1 < n && isdigit(static_cast<unsigned char>(src[i + 1])))) {
                size_t start = i++;
                while (i < n && (isalnum(static_cast<unsigned char>(src[i])) || src[i] == '_')) i++;
                string lex = src.substr(start, i - start);
                try {
                    int val = stoi(lex, nullptr, 0);
                    out.push_back({ E20TerminalSet::INTEGER, lex, val, line });
                }
                catch (...) {
                    cerr << "# Lex Error (line " << line << "): bad integer '" << lex << "'\n";
                    hasError = true;
                    out.push_back({ E20TerminalSet::INVALID, lex, 0, line });
                }
                continue;
            }

            // Mnemonic, .fill directive, or label identifier
            if (isalpha(static_cast<unsigned char>(c)) || c == '_' || c == '.') {
                size_t start = i++;
                while (i < n && (isalnum(static_cast<unsigned char>(src[i])) || src[i] == '_')) i++;
                string lex = src.substr(start, i - start);
                string low = toLower(lex);
                auto it = keywords.find(low);
                if (it != keywords.end()) {
                    out.push_back({ it->second, lex, 0, line });
                }
                else {
                    out.push_back({ E20TerminalSet::IDENTIFIER, lex, 0, line });
                }
                continue;
            }

            // Unrecognized character
            cerr << "# Lex Error (line " << line << "): unexpected char '" << c << "'\n";
            hasError = true;
            out.push_back({ E20TerminalSet::INVALID, string(1, c), 0, line });
            i++;
        }

        // Append ASCII End-Of-Transmission sentinel token
        out.push_back({ E20TerminalSet::EOT, "<EOT>", 0, line });
        return out;
    }

    /* LL(1) Recursive-Descent Parser Helpers */

    // Returns the current lookahead token without advancing tokIdx
    const Token& peek() const { return tokens[tokIdx]; }

    // Returns the current token and advances tokIdx to the next token
    const Token& consume() { return tokens[tokIdx++]; }

    /*
        Verifies the lookahead token matches the expected terminal type.
        Consumes it on match; otherwise emits a syntax error.
    */
    bool expect(E20TerminalSet expected, Token& out) {
        if (peek().type == expected) {
            out = consume();
            return true;
        }
        cerr << "# Syntax Error (line " << peek().line << "): unexpected token '"
            << peek().lexeme << "'\n";
        hasError = true;
        return false;
    }

    /*
        Accepts either an INTEGER immediate or an IDENTIFIER label operand
    */
    bool expectImmOrId(Token& out) {
        if (peek().type == E20TerminalSet::INTEGER || peek().type == E20TerminalSet::IDENTIFIER) {
            out = consume();
            return true;
        }
        cerr << "# Syntax Error (line " << peek().line << "): expected immediate or label, got '"
            << peek().lexeme << "'\n";
        hasError = true;
        return false;
    }

    /*
        Inserts an unresolved ("U") symbol entry on first reference during Pass 1
    */
    void recordSymbolUse(const string& name) {
        if (symbolTable.find(name) == symbolTable.end()) {
            symbolTable[name] = { 0, false }; // "U"
        }
    }

    /*
        Resolves an immediate or previously validated label token to its
        16-bit numeric value during Pass 2
    */
    uint16_t resolveSymbol(const Token& tok) {
        if (tok.type == E20TerminalSet::INTEGER) return static_cast<uint16_t>(tok.value);
        return symbolTable[tok.lexeme].addr;
    }

    /*
        Runs a full pass over the token stream starting from locationCounter = 0

        @param pass - 1 for symbol resolution and syntax checking;
                      2 for machine-code encoding into machineInstrList
    */
    bool runPass(int pass) {
        tokIdx = 0;
        locationCounter = 0;

        while (peek().type != E20TerminalSet::EOT) {
            // Skip blank lines
            if (peek().type == E20TerminalSet::NEWLINE) {
                consume();
                continue;
            }

            // Optional <label> -> IDENTIFIER COLON
            if (peek().type == E20TerminalSet::IDENTIFIER) {
                Token label = consume();
                Token colon;
                if (!expect(E20TerminalSet::COLON, colon)) return false;

                if (pass == 1) {
                    auto it = symbolTable.find(label.lexeme);
                    if (it != symbolTable.end() && it->second.defined) {
                        cerr << "# Symbol Error (line " << label.line
                            << "): duplicate label '" << label.lexeme << "'\n";
                        return false;
                    }
                    symbolTable[label.lexeme] = { locationCounter, true }; // "D"
                }

                // Allow standalone label lines (IDENTIFIER: \n) without incrementing LC
                if (peek().type == E20TerminalSet::NEWLINE || peek().type == E20TerminalSet::EOT) {
                    if (peek().type == E20TerminalSet::NEWLINE) consume();
                    continue;
                }
            }

            // Parse <valid instruction> or <directive>
            if (!parseStatement(pass)) return false;

            // Enforce end-of-line separator after each statement
            if (peek().type == E20TerminalSet::NEWLINE) {
                consume();
            }
            else if (peek().type != E20TerminalSet::EOT) {
                cerr << "# Syntax Error (line " << peek().line << "): expected newline, got '"
                    << peek().lexeme << "'\n";
                return false;
            }
        }
        return true;
    }

    /*
        Parses one instruction or directive using the disjoint FIRST() sets
        of the E20 grammar. In Pass 1, records symbol uses; in Pass 2, encodes
        the 16-bit E20 machine word at machineInstrList[locationCounter].
    */
    bool parseStatement(int pass) {
        Token dummy, rA, rB, rC, imm;
        E20TerminalSet op = peek().type;

        switch (op) {
        // R-type: op $dst, $srcA, $srcB
        case E20TerminalSet::OP_ADD:
        case E20TerminalSet::OP_SUB:
        case E20TerminalSet::OP_OR:
        case E20TerminalSet::OP_AND:
        case E20TerminalSet::OP_SLT: {
            consume();
            if (!expect(E20TerminalSet::REGISTER, rA) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expect(E20TerminalSet::REGISTER, rB) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expect(E20TerminalSet::REGISTER, rC)) return false;
            if (pass == 2) {
                uint16_t func = (op == E20TerminalSet::OP_ADD) ? 0 :
                    (op == E20TerminalSet::OP_SUB) ? 1 :
                    (op == E20TerminalSet::OP_OR) ? 2 :
                    (op == E20TerminalSet::OP_AND) ? 3 : 4;
                machineInstrList[locationCounter] = (0 << 13) | (rB.value << 10) |
                    (rC.value << 7) | (rA.value << 4) | func;
            }
            locationCounter++;
            return true;
        }

        // J-type (register): jr $r
        case E20TerminalSet::OP_JR: {
            consume();
            if (!expect(E20TerminalSet::REGISTER, rA)) return false;
            if (pass == 2) {
                machineInstrList[locationCounter] = (0 << 13) | (rA.value << 10) | 8;
            }
            locationCounter++;
            return true;
        }

        // I-type: op $rA, $rB, imm|label (jeq uses PC-relative offset)
        case E20TerminalSet::OP_SLTI:
        case E20TerminalSet::OP_ADDI:
        case E20TerminalSet::OP_JEQ: {
            consume();
            if (!expect(E20TerminalSet::REGISTER, rA) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expect(E20TerminalSet::REGISTER, rB) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expectImmOrId(imm)) return false;
            if (pass == 1 && imm.type == E20TerminalSet::IDENTIFIER) recordSymbolUse(imm.lexeme);
            if (pass == 2) {
                uint16_t opcode = (op == E20TerminalSet::OP_ADDI) ? 1 :
                    (op == E20TerminalSet::OP_JEQ) ? 6 : 7;
                int16_t val = static_cast<int16_t>(resolveSymbol(imm));
                if (op == E20TerminalSet::OP_JEQ && imm.type == E20TerminalSet::IDENTIFIER) {
                    val = static_cast<int16_t>(val - (locationCounter + 1));
                }

                /*
                
                    For some reason, the encodings for this specific instruction are actually
                    backwards, so I'll add a special check to fix it (this is fine though since
                    microarchitectually, all that's happening with the registers-- which are the
                    only encodings that need to be fixed/swaped --is R[regA] == R[regB] which
                    can exectued as R[regB] == R[regA])

                */
                if (op == E20TerminalSet::OP_JEQ) {
                    machineInstrList[locationCounter] = (opcode << 13) | (rA.value << 10) |
                        (rB.value << 7) | (val & 0x7F);
                }

                else {
                    machineInstrList[locationCounter] = (opcode << 13) | (rB.value << 10) |
                                                        (rA.value << 7) | (val & 0x7F);
                }
            }
            locationCounter++;
            return true;
        }

        // M-type: lw/sw $rDst, imm($rAddr)
        case E20TerminalSet::OP_LW:
        case E20TerminalSet::OP_SW: {
            consume();
            if (!expect(E20TerminalSet::REGISTER, rA) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expectImmOrId(imm) || !expect(E20TerminalSet::LPAREN, dummy) ||
                !expect(E20TerminalSet::REGISTER, rB) || !expect(E20TerminalSet::RPAREN, dummy))
                return false;
            if (pass == 1 && imm.type == E20TerminalSet::IDENTIFIER) recordSymbolUse(imm.lexeme);
            if (pass == 2) {
                uint16_t opcode = (op == E20TerminalSet::OP_LW) ? 4 : 5;
                uint16_t val = resolveSymbol(imm);
                machineInstrList[locationCounter] = (opcode << 13) | (rB.value << 10) |
                    (rA.value << 7) | (val & 0x7F);
            }
            locationCounter++;
            return true;
        }

        // J-type (immediate/label): j/jal imm|label
        case E20TerminalSet::OP_J:
        case E20TerminalSet::OP_JAL: {
            consume();
            if (!expectImmOrId(imm)) return false;
            if (pass == 1 && imm.type == E20TerminalSet::IDENTIFIER) recordSymbolUse(imm.lexeme);
            if (pass == 2) {
                uint16_t opcode = (op == E20TerminalSet::OP_J) ? 2 : 3;
                uint16_t addr = resolveSymbol(imm);
                machineInstrList[locationCounter] = (opcode << 13) | (addr & 0x1FFF);
            }
            locationCounter++;
            return true;
        }

        // Pseudo-instruction i: movi $rA, imm|label -> addi $rA, $0, imm
        case E20TerminalSet::OP_MOVI: {
            consume();
            if (!expect(E20TerminalSet::REGISTER, rA) || !expect(E20TerminalSet::COMMA, dummy) ||
                !expectImmOrId(imm)) return false;
            if (pass == 1 && imm.type == E20TerminalSet::IDENTIFIER) recordSymbolUse(imm.lexeme);
            if (pass == 2) {
                uint16_t val = resolveSymbol(imm);
                machineInstrList[locationCounter] = (1 << 13) | (0 << 10) |
                    (rA.value << 7) | (val & 0x7F);
            }
            locationCounter++;
            return true;
        }

        // Pseudo-instruction ii: nop -> add $0, $0, $0
        case E20TerminalSet::OP_NOP: {
            consume();
            if (pass == 2) machineInstrList[locationCounter] = 0x0000;
            locationCounter++;
            return true;
        }

        // Pseudo-instruction iii: halt -> j locationCounter
        case E20TerminalSet::OP_HALT: {
            consume();
            if (pass == 2) {
                machineInstrList[locationCounter] = (2 << 13) | (locationCounter & 0x1FFF);
            }
            locationCounter++;
            return true;
        }

        // Assembler directive: .fill imm|label (raw 16-bit word, no opcode)
        case E20TerminalSet::DIRECTIVE_FILL: {
            consume();
            if (!expectImmOrId(imm)) return false;
            if (pass == 1 && imm.type == E20TerminalSet::IDENTIFIER) recordSymbolUse(imm.lexeme);
            if (pass == 2) {
                machineInstrList[locationCounter] = resolveSymbol(imm);
            }
            locationCounter++;
            return true;
        }
        
        default:
            cerr << "# Syntax Error (line " << peek().line << "): unexpected token '"
                << peek().lexeme << "'\n";
            return false;
        }
    }
};

/*
    External Class Method: Output Operator

    Displays the assembled machine code words formatted as Verilog RAM
    assignments (ram[i] = 16'b...)
*/
ostream& operator<<(ostream& os, const Assembler& a) {
    for (uint16_t i = 0; i < a.locationCounter; i++) {
        os << "ram[" << i << "] = 16'b" << bitset<16>(a.machineInstrList[i]) << '\n';
    }
    return os;
}

/*
    Main function
    Takes command-line args for file mode (default) or single-instruction (-i) mode
*/
int main(int argc, char* argv[]) {
    string fileRefOrInstr;
    bool fileMode = true;

    if (argc == 1) {
        cout << "Enter a filepath to an .s file: ";
        cin >> fileRefOrInstr;
        if (fileRefOrInstr.size() < 2 || fileRefOrInstr.substr(fileRefOrInstr.size() - 2) != ".s") {
            cerr << "# Error: filename must end with .s\n";
            return 1;
        }
    }
    else {
        for (int i = 1; i < argc; i++) {
            string arg(argv[i]);
            if (arg == "-h" || arg == "--help") {
                cout << "usage: " << argv[0] << " [-h] [-i] filename/instruction\n";
                return 0;
            }
            else if (arg == "-i") {
                fileMode = false;
            }
            else {
                if (!fileRefOrInstr.empty() && !fileMode) fileRefOrInstr += " ";
                fileRefOrInstr += arg;
            }
        }
    }

    // Main assembler execution flow
    Assembler asmblr(fileRefOrInstr, fileMode);
    if (!asmblr.exec()) return 1;
    cout << asmblr;
    return 0;
}

//ra0Eequ6ucie6Jei0koh6phishohm