// pim_cnn.c
#include "simple_system_common.h"

#define INPUT_SIZE 32
#define KERNEL_SIZE 3
#define OUTPUT_SIZE (INPUT_SIZE - KERNEL_SIZE + 1)

// A sample input image and kernel (filter)
int32_t input[INPUT_SIZE][INPUT_SIZE];
int32_t kernel[KERNEL_SIZE][KERNEL_SIZE];
int32_t output[OUTPUT_SIZE][OUTPUT_SIZE];

// The PIM assembly macros
#define PIM_ADD(rd, rs1, rs2) \
    .insn r 0x4b, 0, 0, rd, rs1, rs2

#define PIM_MUL(rd, rs1, rs2) \
    .insn r 0x4b, 1, 0, rd, rs1, rs2

void initialize_data() {
    int i, j;
    for (i = 0; i < INPUT_SIZE; i++) {
        for (j = 0; j < INPUT_SIZE; j++) {
            input[i][j] = i + j;
        }
    }
    for (i = 0; i < KERNEL_SIZE; i++) {
        for (j = 0; j < KERNEL_SIZE; j++) {
            kernel[i][j] = 1; // A simple kernel
        }
    }
}

void pim_convolution() {
    int i, j, k, l;

    // Outer loops to iterate over the output image
    for (i = 0; i < OUTPUT_SIZE; i++) {
        for (j = 0; j < OUTPUT_SIZE; j++) {
            int32_t sum = 0;
            // Inner loops to perform the dot product (element-wise multiply and sum)
            // This is the part that will use your PIM instructions
            for (k = 0; k < KERNEL_SIZE; k++) {
                for (l = 0; l < KERNEL_SIZE; l++) {
                    int32_t input_val = input[i + k][j + l];
                    int32_t kernel_val = kernel[k][l];
                    int32_t product;
                    
                    // Use PIM.MUL to perform the element-wise multiplication
                    asm volatile(
                        "PIM_MUL %0, %1, %2"
                        : "=r"(product)
                        : "r"(input_val), "r"(kernel_val)
                    );

                    // Use PIM.ADD to accumulate the sum
                    asm volatile(
                        "PIM_ADD %0, %1, %2"
                        : "=r"(sum)
                        : "r"(sum), "r"(product)
                    );
                }
            }
            // Store the result in the output matrix
            output[i][j] = sum;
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

    // Run the PIM-based convolution
    pim_convolution();

    // Stop performance counters
    pcount_enable(0);

    // Print results for verification
    puts("PIM Convolution Operation Complete.\n");
    puthex(get_cycle_count());
    putchar('\n');
    puthex(get_instret_count());
    putchar('\n');

    return 0;
}
