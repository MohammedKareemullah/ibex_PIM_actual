// baseline_matmul.c
#include "simple_system_common.h"

#define MATRIX_SIZE 64

// A sample matrix and vector
int32_t matrix[MATRIX_SIZE][MATRIX_SIZE];
int32_t vector[MATRIX_SIZE];
int32_t result[MATRIX_SIZE];

void initialize_data() {
    int i, j;
    for (i = 0; i < MATRIX_SIZE; i++) {
        vector[i] = i;
        for (j = 0; j < MATRIX_SIZE; j++) {
            matrix[i][j] = i + j;
        }
    }
}

void standard_matmul() {
    int i, j;
    for (i = 0; i < MATRIX_SIZE; i++) {
        result[i] = 0;
        for (j = 0; j < MATRIX_SIZE; j++) {
            result[i] += matrix[i][j] * vector[j];
        }
    }
}


static inline unsigned int get_cycle_count(void) {
    unsigned int cycles;
    asm volatile ("csrr %0, mcycle" : "=r"(cycles));
    return cycles;
}

static inline unsigned int get_instret_count(void) {
    unsigned int instret;
    asm volatile ("csrr %0, minstret" : "=r"(instret));
    return instret;
}


int main(int argc, char **argv) {
    initialize_data();

    // Start performance counters
    pcount_enable(1);
    pcount_reset();

    // Run the matrix multiplication
    standard_matmul();

    // Stop performance counters
    pcount_enable(0);

    // Print results for verification
    puts("Standard Matrix Multiplication Complete.\n");
    puthex(get_cycle_count());
    putchar('\n');
    puthex(get_instret_count());
    putchar('\n');

    return 0;
}
