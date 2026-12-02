/*
 * Copyright 2026 Rohit Dahiya
 * SPDX-License-Identifier: Apache-2.0
 */

__declspec(noinline) int transform(int value) { if (value == 13) { return value - 4; } return value * 3 + 8; }
__declspec(noinline) int addedAlpha(int value) { if (value < 0) { return 4 - value; } return value + 3; }
__declspec(noinline) int addedBeta(int value) { return value * value + 11; }
void entry(void) { volatile int result = transform(9) + addedAlpha(9) + addedBeta(9); (void)result; for (;;) {} }
