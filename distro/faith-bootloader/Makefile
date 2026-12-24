# Faith — StormRaven OS UEFI bootloader. Freestanding C, clang + lld only.
# No GRUB, no systemd-boot, no gnu-efi.
CLANG ?= clang
LLD   ?= ld.lld

CFLAGS := --target=x86_64-unknown-windows -ffreestanding -fno-stack-protector \
          -fshort-wchar -mno-red-zone -Wall -Wextra -Werror -O2

all: Faith.efi

faith.o: faith.c
	$(CLANG) $(CFLAGS) -c faith.c -o faith.o

Faith.efi: faith.o
	$(LLD) -flavor link /subsystem:efi_application /entry:efi_main \
		/out:Faith.efi faith.o

# Host-side SHA-256 known-answer test (does not run any EFI code).
test-sha256: test_sha256.c faith.c
	cc -DFAITH_HOST_TEST -Wall -Wextra -o test_sha256 test_sha256.c
	./test_sha256

clean:
	rm -f faith.o Faith.efi test_sha256

.PHONY: all test-sha256 clean
