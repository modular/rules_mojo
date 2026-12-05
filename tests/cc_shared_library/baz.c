#include <stdint.h>

int64_t foo(void);

int64_t baz(void) { return foo() + 1; }
