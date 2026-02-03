// Copyright lowRISC contributors.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "simple_system_common.h"

#define IMAGE_WIDTH 64
#define IMAGE_HEIGHT 64
#define PIXEL_VALUES 256

uint8_t image[IMAGE_WIDTH][IMAGE_HEIGHT];
uint32_t histogram[PIXEL_VALUES];
uint8_t lookup_table[PIXEL_VALUES];

void initialize_data() {
    int i, j;
    for (i = 0; i < IMAGE_WIDTH; i++) {
        for (j = 0; j < IMAGE_HEIGHT; j++) {
            image[i][j] = (i + j) % PIXEL_VALUES;
        }
    }
}

void standard_histogram_equalization() {
    int i, j;
    uint32_t total_pixels = IMAGE_WIDTH * IMAGE_HEIGHT;

    // Step 1: Calculate the histogram
    for (i = 0; i < PIXEL_VALUES; i++) {
        histogram[i] = 0;
    }
    for (i = 0; i < IMAGE_WIDTH; i++) {
        for (j = 0; j < IMAGE_HEIGHT; j++) {
            histogram[image[i][j]]++;
        }
    }

    // Step 2: Create the lookup table
    uint32_t cumulative_sum = 0;
    for (i = 0; i < PIXEL_VALUES; i++) {
        cumulative_sum += histogram[i];
        lookup_table[i] = (uint8_t)((255 * cumulative_sum) / total_pixels);
    }

    // Step 3: Apply the lookup table to the image
    for (i = 0; i < IMAGE_WIDTH; i++) {
        for (j = 0; j < IMAGE_HEIGHT; j++) {
            image[i][j] = lookup_table[image[i][j]];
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

    // Run the histogram equalization
    standard_histogram_equalization();

    // Stop performance counters
    pcount_enable(0);

    // Print cycle count
    puts("Baseline Histogram Equalization Complete.\n");
    puthex(get_cycle_count());
    putchar('\n');

    return 0;
}
