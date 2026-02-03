// Copyright lowRISC contributors.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "simple_system_common.h"

#define IMAGE_SIZE 32
#define KERNEL_SIZE 3

int32_t input_image[IMAGE_SIZE][IMAGE_SIZE];
int32_t kernel[KERNEL_SIZE][KERNEL_SIZE];
int32_t output_image[IMAGE_SIZE][IMAGE_SIZE];

void initialize_data() {
    int i, j;
    for (i = 0; i < IMAGE_SIZE; i++) {
        for (j = 0; j < IMAGE_SIZE; j++) {
            input_image[i][j] = i + j;
        }
    }
    for (i = 0; i < KERNEL_SIZE; i++) {
        for (j = 0; j < KERNEL_SIZE; j++) {
            kernel[i][j] = 1;
        }
    }
}

void standard_conv() {
    int i, j, k, l;
    for (i = 1; i < IMAGE_SIZE - 1; i++) {
        for (j = 1; j < IMAGE_SIZE - 1; j++) {
            int32_t sum = 0;
            for (k = -1; k <= 1; k++) {
                for (l = -1; l <= 1; l++) {
                    sum += input_image[i + k][j + l] * kernel[k + 1][l + 1];
                }
            }
            output_image[i][j] = sum;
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

    pcount_enable(1);
    pcount_reset();

    standard_conv();

    pcount_enable(0);

    puts("Baseline Convolutional Kernel Complete.\n");
    puthex(get_cycle_count());
    putchar('\n');

    return 0;
}
