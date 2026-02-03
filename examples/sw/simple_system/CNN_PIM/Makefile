# Copyright lowRISC contributors.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Generate a baremetal application

# Name of the program $(PROGRAM).c will be added as a source file
PROGRAM = CNN_PIM
PROGRAM_DIR := $(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))
# Any extra source files to include in the build. Use the upper case .S
# extension for assembly files
COMMON_SRCS = $(wildcard $(COMMON_DIR)/*.c)
EXTRA_SRCS := 
PROGRAM_CFLAGS = -march=rv32imc_zicsr -mabi=ilp32


#$(PROGRAM_DIR)/../common/simple_system_common.c

include ${PROGRAM_DIR}/../common/common.mk
