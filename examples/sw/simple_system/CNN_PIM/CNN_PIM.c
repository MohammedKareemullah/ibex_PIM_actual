/*// pim_matmul.c
#include "simple_system_common.h"
#include <stdint.h>

#define MATRIX_SIZE 64

// =========================
//   PIM instruction config
// =========================
//
// You MUST set these to match your decoder:
//
// - opcode: we assume CUSTOM_0 (0x0b) in hardware
// - funct3, funct7: must match what ibex_decoder uses to raise dec_pim_instr
//
// Example:
//   opcode  = CUSTOM_0
//   funct3  = 0
//   funct7  = 1   // “PIM_MUL” or similar
//
#define PIM_FUNCT3_MUL   0
#define PIM_FUNCT7_MUL   1

// Preprocessor helpers to stringify numbers inside .insn
#define STR_HELPER(x) #x
#define STR(x) STR_HELPER(x)

// =========================
//   Data
// =========================

int32_t matrix[MATRIX_SIZE][MATRIX_SIZE];
int32_t vector[MATRIX_SIZE];
int32_t result_std[MATRIX_SIZE];
int32_t result_pim[MATRIX_SIZE];

void initialize_data(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        vector[i] = i;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            matrix[i][j] = i + j;
        }
    }
}

// =========================
//   Baseline matmul
// =========================

void standard_matmul(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        int32_t acc = 0;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            acc += matrix[i][j] * vector[j];
        }
        result_std[i] = acc;
    }
}

// =========================
//   PIM instruction wrapper
// =========================
//
// Assumed semantics of your PIM op for this example:
//   result = rs1_val * rs2_val
//
// If your PIM does something else (e.g. MAC, add, etc.) just adjust the C
// wrapper and how you use it in pim_matmul().
//

static inline int32_t pim_mul(int32_t a, int32_t b) {
    int32_t rd;

    // Emit a custom R-type instruction:
    //   opcode  = CUSTOM_0
    //   funct3  = PIM_FUNCT3_MUL
    //   funct7  = PIM_FUNCT7_MUL
    //
    // .insn syntax:
    //   .insn r opcode, funct3, rd, rs1, rs2, funct7
    //
    // The preprocessor expands the numbers into the asm string.
    asm volatile (
        ".insn r 0x0b, "
        STR(PIM_FUNCT3_MUL) ", %0, %1, %2, "
        STR(PIM_FUNCT7_MUL) "\n"
        : "=r"(rd)
        : "r"(a), "r"(b)
    );

    return rd;
}

// =========================
//   PIM matmul
// =========================

void pim_matmul(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        int32_t acc = 0;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            int32_t prod = pim_mul(matrix[i][j], vector[j]);
            acc += prod;  // still accumulate in CPU; PIM only does the mul
        }
        result_pim[i] = acc;
    }
}

// =========================
//   Perf counter helpers
// =========================

static inline uint32_t get_cycle_count(void) {
    uint32_t cycles;
    asm volatile ("csrr %0, mcycle" : "=r"(cycles));
    return cycles;
}

static inline uint32_t get_instret_count(void) {
    uint32_t instret;
    asm volatile ("csrr %0, minstret" : "=r"(instret));
    return instret;
}

// =========================
//   Result check
// =========================

int verify_results(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        if (result_std[i] != result_pim[i]) {
            return 0; // mismatch
        }
    }
    return 1; // ok
}

// =========================
//   Main
// =========================

int main(int argc, char **argv) {
    initialize_data();

    pcount_enable(1);

    // ---- Standard matmul ----
    pcount_reset();
    uint32_t c0 = get_cycle_count();
    uint32_t i0 = get_instret_count();

    standard_matmul();

    uint32_t c1 = get_cycle_count();
    uint32_t i1 = get_instret_count();
    uint32_t cycles_std  = c1 - c0;
    uint32_t instret_std = i1 - i0;

    // ---- PIM matmul ----
    pcount_reset();
    uint32_t c2 = get_cycle_count();
    uint32_t i2 = get_instret_count();

    pim_matmul();

    uint32_t c3 = get_cycle_count();
    uint32_t i3 = get_instret_count();
    uint32_t cycles_pim  = c3 - c2;
    uint32_t instret_pim = i3 - i2;

    pcount_enable(0);

    // Verify correctness
    if (!verify_results()) {
        puts("ERROR: PIM result mismatch!\n");
    } else {
        puts("PIM result matches baseline.\n");
    }

    // Print results
    puts("Standard matmul cycles:\n");
    puthex(cycles_std);
    putchar('\n');
    puts("Standard matmul instret:\n");
    puthex(instret_std);
    putchar('\n');

    puts("PIM matmul cycles:\n");
    puthex(cycles_pim);
    putchar('\n');
    puts("PIM matmul instret:\n");
    puthex(instret_pim);
    putchar('\n');

    return 0;
}*/

#include "simple_system_common.h"
#include <stdint.h>

#define MATRIX_SIZE 64

// =========================
//   PIM instruction config
// =========================
#define PIM_FUNCT3_MUL   0
#define PIM_FUNCT7_MUL   1

// Preprocessor helpers to stringify numbers inside .insn
#define STR_HELPER(x) #x
#define STR(x) STR_HELPER(x)

// =========================
//   Data
// =========================

int32_t matrix[MATRIX_SIZE][MATRIX_SIZE];
int32_t vector[MATRIX_SIZE];
int32_t result_std[MATRIX_SIZE];
int32_t result_pim[MATRIX_SIZE];

void initialize_data(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        vector[i] = i;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            matrix[i][j] = i + j;
        }
    }
}

// =========================
//   Baseline matmul
// =========================

void standard_matmul(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        int32_t acc = 0;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            acc += matrix[i][j] * vector[j];
        }
        result_std[i] = acc;
    }
}

// =========================
//   PIM instruction wrapper
// =========================

static inline int32_t pim_mul(int32_t a, int32_t b) {
    int32_t rd;

    // FIX: The .insn r format is: .insn r opcode, funct3, funct7, rd, rs1, rs2
    // We move FUNCT7 before the registers.
    asm volatile (
        ".insn r CUSTOM_0, "
        STR(PIM_FUNCT3_MUL) ", "
        STR(PIM_FUNCT7_MUL) ", %0, %1, %2"
        : "=r"(rd)
        : "r"(a), "r"(b)
    );

    return rd;
}

// =========================
//   PIM matmul
// =========================

void pim_matmul(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        int32_t acc = 0;
        for (int j = 0; j < MATRIX_SIZE; j++) {
            int32_t prod = pim_mul(matrix[i][j], vector[j]);
            acc += prod;  // still accumulate in CPU; PIM only does the mul
        }
        result_pim[i] = acc;
    }
}

// =========================
//   Perf counter helpers
// =========================

static inline uint32_t get_cycle_count(void) {
    uint32_t cycles;
    asm volatile ("csrr %0, mcycle" : "=r"(cycles));
    return cycles;
}

static inline uint32_t get_instret_count(void) {
    uint32_t instret;
    asm volatile ("csrr %0, minstret" : "=r"(instret));
    return instret;
}

// =========================
//   Result check
// =========================

int verify_results(void) {
    for (int i = 0; i < MATRIX_SIZE; i++) {
        if (result_std[i] != result_pim[i]) {
            return 0; // mismatch
        }
    }
    return 1; // ok
}

// =========================
//   Main
// =========================

int main(int argc, char **argv) {
    initialize_data();

    pcount_enable(1);

    // ---- Standard matmul ----
    pcount_reset();
    uint32_t c0 = get_cycle_count();
    uint32_t i0 = get_instret_count();

    standard_matmul();

    uint32_t c1 = get_cycle_count();
    uint32_t i1 = get_instret_count();
    uint32_t cycles_std  = c1 - c0;
    uint32_t instret_std = i1 - i0;

    // ---- PIM matmul ----
    pcount_reset();
    uint32_t c2 = get_cycle_count();
    uint32_t i2 = get_instret_count();

    pim_matmul();

    uint32_t c3 = get_cycle_count();
    uint32_t i3 = get_instret_count();
    uint32_t cycles_pim  = c3 - c2;
    uint32_t instret_pim = i3 - i2;

    pcount_enable(0);

    // Verify correctness
    if (!verify_results()) {
        puts("ERROR: PIM result mismatch!\n");
    } else {
        puts("PIM result matches baseline.\n");
    }

    // Print results
    puts("Standard matmul cycles:\n");
    puthex(cycles_std);
    putchar('\n');
    puts("Standard matmul instret:\n");
    puthex(instret_std);
    putchar('\n');

    puts("PIM matmul cycles:\n");
    puthex(cycles_pim);
    putchar('\n');
    puts("PIM matmul instret:\n");
    puthex(instret_pim);
    putchar('\n');

    return 0;
}
