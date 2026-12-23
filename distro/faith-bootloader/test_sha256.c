/* Host known-answer test for Faith's SHA-256. Not shipped in the EFI. */
#include <stdio.h>
#include <string.h>
#include "faith.c"

static int check(const char *name, const UINT8 digest[32], const char *want) {
  char got[65];
  for (int i = 0; i < 32; i++) snprintf(got + i * 2, 3, "%02x", digest[i]);
  if (strcmp(got, want) != 0) {
    printf("FAIL %s\n  got  %s\n  want %s\n", name, got, want);
    return 1;
  }
  printf("ok %s\n", name);
  return 0;
}

int main(void) {
  sha256_ctx c;
  UINT8 d[32];
  int fail = 0;

  sha256_init(&c);
  sha256_update(&c, (const UINT8 *)"abc", 3);
  sha256_final(&c, d);
  fail |= check("abc", d,
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");

  sha256_init(&c);
  sha256_final(&c, d);
  fail |= check("empty", d,
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");

  /* 1,000,000 x 'a', chunked to exercise the streaming buffer. */
  sha256_init(&c);
  UINT8 buf[1000];
  memset(buf, 'a', sizeof(buf));
  for (int i = 0; i < 1000; i++) sha256_update(&c, buf, sizeof(buf));
  sha256_final(&c, d);
  fail |= check("million-a", d,
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0");

  return fail;
}
