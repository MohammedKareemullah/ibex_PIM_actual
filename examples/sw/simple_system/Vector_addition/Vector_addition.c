// Copyright lowRISC contributors.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "simple_system_common.h"

#define VECTOR_SIZE 1024

int32_t vector_a[VECTOR_SIZE];
int32_t vector_b[VECTOR_SIZE];
int32_t result_vector[VECTOR_SIZE];

void initialize_data() {
    int i;
    for (i = 0; i < VECTOR_SIZE; i++) {
        vector_a[i] = i;
        vector_b[i] = i * 2;
    }
}

void standard_vecadd() {
    int i;
    for (i = 0; i < VECTOR_SIZE; i++) {
        result_vector[i] = vector_a[i] + vector_b[i];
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

    pcount_enable(1);
    pcount_reset();

    standard_vecadd();

    pcount_enable(0);

    puts("Baseline Vector Addition Complete.\n");
    puthex(get_cycle_count());
    putchar('\n');

    return 0;
}
