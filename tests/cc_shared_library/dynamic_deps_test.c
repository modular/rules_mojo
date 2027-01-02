#include <stdint.h>

// From :foo, a mojo_shared_library.
int64_t foo(void);
int bar(void);
// From :baz_shared, which links :foo dynamically.
int64_t baz(void);

int main(void) { return foo() + bar() == 43 && baz() == 43 ? 0 : 1; }
