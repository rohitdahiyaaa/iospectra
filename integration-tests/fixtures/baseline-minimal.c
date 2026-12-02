/*
 * Copyright 2026 Rohit Dahiya
 * SPDX-License-Identifier: Apache-2.0
 */

__declspec(noinline) int transform(int value) { return value * 3 + 7; }
__declspec(noinline) int removedAlpha(int value) { return value ^ 0x35; }
__declspec(noinline) int removedBeta(int value) { if (value == 5) { return 19; } return value - 2; }
void entry(void) { volatile int result = transform(9) + removedAlpha(9) + removedBeta(9); (void)result; for (;;) {} }
