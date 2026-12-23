/*
 * Faith — StormRaven OS UEFI bootloader.
 *
 * StormRaven's own bootloader, written from scratch for StormRaven OS.
 * No GRUB code, no systemd-boot code, no gnu-efi: the handful of UEFI
 * types/protocols used are defined here from the UEFI specification.
 *
 * What Faith does (v1):
 *   1. Opens the ESP it was loaded from (LoadedImage -> DeviceHandle).
 *   2. Reads \EFI\StormRaven\faith.conf (key=value, see README.md).
 *   3. Optionally verifies SHA-256 of kernel and initrd against the
 *      hashes pinned in faith.conf. Mismatch = fail closed, no boot.
 *   4. Shows a boot menu line with a countdown (Enter = boot now,
 *      Esc = abort back to firmware).
 *   5. LoadImage()s the kernel by file path on the ESP (so the Linux
 *      EFI stub inherits the ESP as its device and can open the
 *      initrd named in the command line), passes the command line
 *      (initrd=... root=UUID=... ...) as LoadOptions, StartImage().
 *
 * Honest v1 limits:
 *   - x86_64 UEFI only. No BIOS/Legacy boot, no chainloading other OSes,
 *     no filesystem drivers beyond the firmware's own ESP (FAT) access.
 *   - Unsigned: Secure Boot must be disabled (or Faith enrolled in MOK
 *     by the machine owner) until StormRaven has a signing key whose
 *     certificate firmware trusts. Faith does not bypass Secure Boot.
 *   - One boot entry. No editing the command line at the menu.
 *   - Hash check is integrity-against-config, not a signature: whoever
 *     can rewrite the ESP can rewrite faith.conf too. It catches
 *     corruption and accidental mismatch, not a hostile ESP writer.
 *   - Kernel must be an EFI-stub bzImage (CONFIG_EFI_STUB), which the
 *     Ubuntu kernel StormRaven ships is.
 */

typedef unsigned char      UINT8;
typedef unsigned short     UINT16;
typedef unsigned int       UINT32;
typedef unsigned long long UINT64;
typedef unsigned long long UINTN;
typedef long long          INTN;
typedef UINT16             CHAR16;
typedef void              *EFI_HANDLE;
typedef UINT64             EFI_STATUS;
typedef void              *EFI_EVENT;

#define EFI_SUCCESS            0
#define EFI_ERROR(s)           ((INTN)(s) < 0)
#define EFI_NOT_FOUND          (EFI_STATUS)(0x8000000000000000ULL | 14)
#define EFI_INVALID_PARAMETER  (EFI_STATUS)(0x8000000000000000ULL | 2)
#define EFI_LOAD_ERROR         (EFI_STATUS)(0x8000000000000000ULL | 1)
#define EFI_SECURITY_VIOLATION (EFI_STATUS)(0x8000000000000000ULL | 26)

typedef struct {
  UINT32 Data1;
  UINT16 Data2;
  UINT16 Data3;
  UINT8  Data4[8];
} EFI_GUID;

typedef struct {
  UINT64 Signature;
  UINT32 Revision;
  UINT32 HeaderSize;
  UINT32 CRC32;
  UINT32 Reserved;
} EFI_TABLE_HEADER;

typedef struct _EFI_SIMPLE_TEXT_INPUT_PROTOCOL {
  void *Reset;
  EFI_STATUS (*ReadKeyStroke)(struct _EFI_SIMPLE_TEXT_INPUT_PROTOCOL *, void *);
  EFI_EVENT WaitForKey;
} EFI_SIMPLE_TEXT_INPUT_PROTOCOL;

typedef struct {
  UINT16 ScanCode;
  CHAR16 UnicodeChar;
} EFI_INPUT_KEY;

typedef struct _EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL {
  void *Reset;
  EFI_STATUS (*OutputString)(struct _EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *, CHAR16 *);
  void *TestString;
  void *QueryMode;
  void *SetMode;
  void *SetAttribute;
  EFI_STATUS (*ClearScreen)(struct _EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *);
  void *SetCursorPosition;
  void *EnableCursor;
  void *Mode;
} EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef enum {
  AllocateAnyPages, AllocateMaxAddress, AllocateAddress, MaxAllocateType
} EFI_ALLOCATE_TYPE;
typedef enum {
  EfiReservedMemoryType, EfiLoaderCode, EfiLoaderData, EfiBootServicesCode,
  EfiBootServicesData, EfiRuntimeServicesCode, EfiRuntimeServicesData,
  EfiConventionalMemory, EfiUnusableMemory, EfiACPIReclaimMemory,
  EfiACPIMemoryNVS, EfiMemoryMappedIO, EfiMemoryMappedIOPortSpace,
  EfiPalCode, EfiPersistentMemory, EfiUnacceptedMemoryType, EfiMaxMemoryType
} EFI_MEMORY_TYPE;
typedef enum { TimerCancel, TimerPeriodic, TimerRelative } EFI_TIMER_DELAY;

typedef struct _EFI_BOOT_SERVICES {
  EFI_TABLE_HEADER Hdr;
  void *RaiseTPL, *RestoreTPL;
  EFI_STATUS (*AllocatePages)(EFI_ALLOCATE_TYPE, EFI_MEMORY_TYPE, UINTN, UINT64 *);
  EFI_STATUS (*FreePages)(UINT64, UINTN);
  void *GetMemoryMap;
  EFI_STATUS (*AllocatePool)(EFI_MEMORY_TYPE, UINTN, void **);
  EFI_STATUS (*FreePool)(void *);
  EFI_STATUS (*CreateEvent)(UINT32, UINTN, void *, void *, EFI_EVENT *);
  EFI_STATUS (*SetTimer)(EFI_EVENT, EFI_TIMER_DELAY, UINT64);
  EFI_STATUS (*WaitForEvent)(UINTN, EFI_EVENT *, UINTN *);
  void *SignalEvent;
  EFI_STATUS (*CloseEvent)(EFI_EVENT);
  void *CheckEvent;
  void *InstallProtocolInterface, *ReinstallProtocolInterface, *UninstallProtocolInterface;
  EFI_STATUS (*HandleProtocol)(EFI_HANDLE, EFI_GUID *, void **);
  void *Reserved;
  void *RegisterProtocolNotify;
  void *LocateHandle;
  void *LocateDevicePath;
  void *InstallConfigurationTable;
  EFI_STATUS (*LoadImage)(UINT8, EFI_HANDLE, void *, void *, UINTN, EFI_HANDLE *);
  EFI_STATUS (*StartImage)(EFI_HANDLE, UINTN *, CHAR16 **);
  void *Exit;
  void *UnloadImage;
  void *ExitBootServices;
  void *GetNextMonotonicCount;
  EFI_STATUS (*Stall)(UINTN);
  void *SetWatchdogTimer;
  void *ConnectController, *DisconnectController;
  EFI_STATUS (*OpenProtocol)(EFI_HANDLE, EFI_GUID *, void **, EFI_HANDLE, EFI_HANDLE, UINT32);
  void *CloseProtocol, *OpenProtocolInformation;
  void *ProtocolsPerHandle, *LocateHandleBuffer;
  EFI_STATUS (*LocateProtocol)(EFI_GUID *, void *, void **);
  void *InstallMultipleProtocolInterfaces, *UninstallMultipleProtocolInterfaces;
  void *CalculateCrc32;
  void *CopyMem, *SetMem;
  void *CreateEventEx;
} EFI_BOOT_SERVICES;

typedef struct {
  EFI_TABLE_HEADER Hdr;
  CHAR16 *FirmwareVendor;
  UINT32 FirmwareRevision;
  EFI_HANDLE ConsoleInHandle;
  EFI_SIMPLE_TEXT_INPUT_PROTOCOL *ConIn;
  EFI_HANDLE ConsoleOutHandle;
  EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
  EFI_HANDLE StandardErrorHandle;
  EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL *StdErr;
  void *RuntimeServices;
  EFI_BOOT_SERVICES *BootServices;
  UINTN NumberOfTableEntries;
  void *ConfigurationTable;
} EFI_SYSTEM_TABLE;

typedef struct {
  UINT32 Revision;
  EFI_HANDLE ParentHandle;
  EFI_SYSTEM_TABLE *SystemTable;
  EFI_HANDLE DeviceHandle;
  void *FilePath;
  void *Reserved;
  UINT32 LoadOptionsSize;
  void *LoadOptions;
  void *ImageBase;
  UINT64 ImageSize;
  EFI_MEMORY_TYPE ImageCodeType;
  EFI_MEMORY_TYPE ImageDataType;
  void *Unload;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct _EFI_FILE_PROTOCOL EFI_FILE_PROTOCOL;
typedef struct {
  UINT64 Revision;
  EFI_STATUS (*OpenVolume)(void *, EFI_FILE_PROTOCOL **);
} EFI_SIMPLE_FILE_SYSTEM_PROTOCOL;

struct _EFI_FILE_PROTOCOL {
  UINT64 Revision;
  EFI_STATUS (*Open)(EFI_FILE_PROTOCOL *, EFI_FILE_PROTOCOL **, CHAR16 *, UINT64, UINT64);
  EFI_STATUS (*Close)(EFI_FILE_PROTOCOL *);
  EFI_STATUS (*Delete)(EFI_FILE_PROTOCOL *);
  EFI_STATUS (*Read)(EFI_FILE_PROTOCOL *, UINTN *, void *);
  EFI_STATUS (*Write)(EFI_FILE_PROTOCOL *, UINTN *, void *);
  void *GetPosition, *SetPosition;
  EFI_STATUS (*GetInfo)(EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN *, void *);
  void *SetInfo, *Flush;
  EFI_STATUS (*OpenEx)(EFI_FILE_PROTOCOL *, EFI_FILE_PROTOCOL **, CHAR16 *, UINT64, UINT64, void *);
  void *ReadEx, *WriteEx, *FlushEx;
};

typedef struct {
  UINT64 Size;
  UINT64 FileSize;
  UINT64 PhysicalSize;
  UINT8 CreateTime[16], LastAccessTime[16], ModificationTime[16];
  UINT64 Attribute;
  CHAR16 FileName[1];
} EFI_FILE_INFO;

typedef struct {
  UINT8 Type;
  UINT8 SubType;
  UINT16 Length;
} EFI_DEVICE_PATH_PROTOCOL;

#define EFI_FILE_MODE_READ 0x0000000000000001ULL
#define EVT_TIMER          0x80000000U
#define TPL_APPLICATION    4

static EFI_GUID LoadedImageGuid =
  {0x5B1B31A1, 0x9562, 0x11d2, {0x8E,0x3F,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID SimpleFsGuid =
  {0x964E5B22, 0x6459, 0x11d2, {0x8E,0x39,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID FileInfoGuid =
  {0x09576E92, 0x6D3F, 0x11d2, {0x8E,0x39,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID DevicePathGuid =
  {0x09576E91, 0x6D3F, 0x11d2, {0x8E,0x39,0x00,0xA0,0xC9,0x69,0x72,0x3B}};

static EFI_SYSTEM_TABLE *ST;
static EFI_BOOT_SERVICES *BS;

/* ---- tiny freestanding helpers ------------------------------------------- */
static UINTN s_len(const char *s) { UINTN n = 0; while (s[n]) n++; return n; }
static int s_eq(const char *a, const char *b) {
  UINTN i = 0; while (a[i] && a[i] == b[i]) i++; return a[i] == b[i];
}
static void mem_set(void *d, UINT8 v, UINTN n) {
  UINT8 *p = d; for (UINTN i = 0; i < n; i++) p[i] = v;
}
static void mem_cpy(void *d, const void *s, UINTN n) {
  UINT8 *dp = d; const UINT8 *sp = s;
  for (UINTN i = 0; i < n; i++) dp[i] = sp[i];
}
/* Compiler may emit calls to these even freestanding. */
#ifndef FAITH_HOST_TEST
void *memset(void *d, int v, UINTN n) { mem_set(d, (UINT8)v, n); return d; }
void *memcpy(void *d, const void *s, UINTN n) { mem_cpy(d, s, n); return d; }
#endif

static void print16(const CHAR16 *s) { ST->ConOut->OutputString(ST->ConOut, (CHAR16 *)s); }
static void print(const char *s) {
  CHAR16 buf[256]; UINTN i = 0;
  while (s[i] && i < 250) {
    if (s[i] == '\n') { buf[i++] = '\r'; if (i >= 250) break; }
    buf[i] = (CHAR16)(UINT8)s[i]; i++;
  }
  buf[i] = 0; print16(buf);
}
static void print_uint(UINTN v) {
  char tmp[24]; int i = 0;
  if (!v) { print("0"); return; }
  while (v) { tmp[i++] = (char)('0' + (v % 10)); v /= 10; }
  char out[24]; int j = 0;
  while (i) out[j++] = tmp[--i];
  out[j] = 0; print(out);
}

/* ---- SHA-256 (FIPS 180-4), own implementation ---------------------------- */
typedef struct { UINT32 h[8]; UINT64 len; UINT8 buf[64]; UINTN buflen; } sha256_ctx;
static const UINT32 K256[64] = {
  0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
  0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
  0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
  0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
  0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
  0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
  0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
  0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2 };
#define ROR(x,n) (((x) >> (n)) | ((x) << (32 - (n))))
static void sha256_block(sha256_ctx *c, const UINT8 *p) {
  UINT32 w[64];
  for (int i = 0; i < 16; i++)
    w[i] = ((UINT32)p[i*4] << 24) | ((UINT32)p[i*4+1] << 16) |
           ((UINT32)p[i*4+2] << 8) | (UINT32)p[i*4+3];
  for (int i = 16; i < 64; i++) {
    UINT32 s0 = ROR(w[i-15],7) ^ ROR(w[i-15],18) ^ (w[i-15] >> 3);
    UINT32 s1 = ROR(w[i-2],17) ^ ROR(w[i-2],19) ^ (w[i-2] >> 10);
    w[i] = w[i-16] + s0 + w[i-7] + s1;
  }
  UINT32 a=c->h[0],b=c->h[1],d=c->h[3],e=c->h[4],f=c->h[5],g=c->h[6],h=c->h[7],cc=c->h[2];
  for (int i = 0; i < 64; i++) {
    UINT32 S1 = ROR(e,6) ^ ROR(e,11) ^ ROR(e,25);
    UINT32 ch = (e & f) ^ (~e & g);
    UINT32 t1 = h + S1 + ch + K256[i] + w[i];
    UINT32 S0 = ROR(a,2) ^ ROR(a,13) ^ ROR(a,22);
    UINT32 maj = (a & b) ^ (a & cc) ^ (b & cc);
    UINT32 t2 = S0 + maj;
    h=g; g=f; f=e; e=d+t1; d=cc; cc=b; b=a; a=t1+t2;
  }
  c->h[0]+=a; c->h[1]+=b; c->h[2]+=cc; c->h[3]+=d;
  c->h[4]+=e; c->h[5]+=f; c->h[6]+=g; c->h[7]+=h;
}
static void sha256_init(sha256_ctx *c) {
  c->h[0]=0x6a09e667; c->h[1]=0xbb67ae85; c->h[2]=0x3c6ef372; c->h[3]=0xa54ff53a;
  c->h[4]=0x510e527f; c->h[5]=0x9b05688c; c->h[6]=0x1f83d9ab; c->h[7]=0x5be0cd19;
  c->len = 0; c->buflen = 0;
}
static void sha256_update(sha256_ctx *c, const UINT8 *data, UINTN n) {
  c->len += n;
  while (n) {
    UINTN take = 64 - c->buflen; if (take > n) take = n;
    mem_cpy(c->buf + c->buflen, data, take);
    c->buflen += take; data += take; n -= take;
    if (c->buflen == 64) { sha256_block(c, c->buf); c->buflen = 0; }
  }
}
static void sha256_final(sha256_ctx *c, UINT8 out[32]) {
  UINT64 bits = c->len * 8;
  UINT8 pad = 0x80; sha256_update(c, &pad, 1);
  /* sha256_update bumped len; padding loop must not use it again. */
  UINT8 zero = 0;
  while (c->buflen != 56) {
    UINTN before = c->buflen;
    c->buf[c->buflen++] = zero;
    if (c->buflen == 64) { sha256_block(c, c->buf); c->buflen = 0; }
    if (c->buflen == before) break; /* unreachable safety */
  }
  for (int i = 7; i >= 0; i--) c->buf[c->buflen++] = (UINT8)(bits >> (i * 8));
  sha256_block(c, c->buf);
  for (int i = 0; i < 8; i++)
    for (int j = 0; j < 4; j++)
      out[i*4+j] = (UINT8)(c->h[i] >> (24 - j * 8));
}
static int hexval(char ch) {
  if (ch >= '0' && ch <= '9') return ch - '0';
  if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
  if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
  return -1;
}

/* ---- ESP file access ------------------------------------------------------ */
static EFI_FILE_PROTOCOL *EspRoot;

static EFI_STATUS open_path(const char *path, EFI_FILE_PROTOCOL **out) {
  CHAR16 w[256]; UINTN i = 0;
  while (path[i] && i < 255) { w[i] = (CHAR16)(UINT8)path[i]; i++; }
  w[i] = 0;
  return EspRoot->Open(EspRoot, out, w, EFI_FILE_MODE_READ, 0);
}
/* Read whole file into pool. Caller frees. */
static EFI_STATUS read_file(const char *path, UINT8 **data, UINTN *size) {
  EFI_FILE_PROTOCOL *f;
  EFI_STATUS st = open_path(path, &f);
  if (EFI_ERROR(st)) return st;
  UINTN info_size = sizeof(EFI_FILE_INFO) + 512;
  EFI_FILE_INFO *info = 0;
  st = BS->AllocatePool(EfiLoaderData, info_size, (void **)&info);
  if (EFI_ERROR(st)) { f->Close(f); return st; }
  st = f->GetInfo(f, &FileInfoGuid, &info_size, info);
  if (EFI_ERROR(st)) { BS->FreePool(info); f->Close(f); return st; }
  UINTN sz = (UINTN)info->FileSize;
  BS->FreePool(info);
  UINT8 *buf = 0;
  st = BS->AllocatePool(EfiLoaderData, sz + 1, (void **)&buf);
  if (EFI_ERROR(st)) { f->Close(f); return st; }
  UINTN got = sz;
  st = f->Read(f, &got, buf);
  f->Close(f);
  if (EFI_ERROR(st) || got != sz) { BS->FreePool(buf); return EFI_LOAD_ERROR; }
  buf[sz] = 0;
  *data = buf; *size = sz;
  return EFI_SUCCESS;
}
/* Verify pinned SHA-256 hex (64 chars) for a file. Empty pin = skip. */
static EFI_STATUS verify_hash(const char *path, const char *pin_hex, const char *what) {
  if (!pin_hex[0]) return EFI_SUCCESS;
  if (s_len(pin_hex) != 64) { print("Faith: bad sha256 pin for "); print(what); print("\n"); return EFI_INVALID_PARAMETER; }
  UINT8 *data; UINTN size;
  EFI_STATUS st = read_file(path, &data, &size);
  if (EFI_ERROR(st)) { print("Faith: cannot read "); print(what); print("\n"); return st; }
  sha256_ctx c; sha256_init(&c); sha256_update(&c, data, size);
  UINT8 digest[32]; sha256_final(&c, digest);
  BS->FreePool(data);
  for (int i = 0; i < 32; i++) {
    int hi = hexval(pin_hex[i*2]), lo = hexval(pin_hex[i*2+1]);
    if (hi < 0 || lo < 0 || digest[i] != (UINT8)((hi << 4) | lo)) {
      print("Faith: SHA-256 MISMATCH for "); print(what);
      print(" — refusing to boot (fail closed).\n");
      return EFI_SECURITY_VIOLATION;
    }
  }
  print("Faith: SHA-256 verified: "); print(what); print("\n");
  return EFI_SUCCESS;
}

/* ---- config --------------------------------------------------------------- */
typedef struct {
  char title[128];
  char kernel[192];
  char initrd[192];
  char cmdline[512];
  char kernel_sha256[80];
  char initrd_sha256[80];
  UINTN timeout; /* seconds */
} faith_config;

static void copy_val(char *dst, UINTN cap, const char *src, UINTN n) {
  if (n >= cap) n = cap - 1;
  mem_cpy(dst, src, n); dst[n] = 0;
  while (n && (dst[n-1] == ' ' || dst[n-1] == '\t' || dst[n-1] == '\r')) dst[--n] = 0;
}
static void parse_config(char *text, faith_config *cfg) {
  mem_set(cfg, 0, sizeof(*cfg));
  copy_val(cfg->title, sizeof(cfg->title), "StormRaven OS", 13);
  copy_val(cfg->kernel, sizeof(cfg->kernel), "\\EFI\\StormRaven\\vmlinuz", 24);
  copy_val(cfg->initrd, sizeof(cfg->initrd), "\\EFI\\StormRaven\\initrd.img", 27);
  cfg->timeout = 5;
  char *p = text;
  while (*p) {
    char *line = p;
    while (*p && *p != '\n') p++;
    UINTN linelen = (UINTN)(p - line);
    if (*p == '\n') p++;
    while (linelen && (line[0] == ' ' || line[0] == '\t')) { line++; linelen--; }
    if (!linelen || line[0] == '#') continue;
    UINTN eq = 0; while (eq < linelen && line[eq] != '=') eq++;
    if (eq >= linelen) continue;
    UINTN keylen = eq;
    while (keylen && (line[keylen-1] == ' ' || line[keylen-1] == '\t')) keylen--;
    char key[32]; copy_val(key, sizeof(key), line, keylen);
    const char *val = line + eq + 1; UINTN vallen = linelen - eq - 1;
    while (vallen && (*val == ' ' || *val == '\t')) { val++; vallen--; }
    if (s_eq(key, "title")) copy_val(cfg->title, sizeof(cfg->title), val, vallen);
    else if (s_eq(key, "kernel")) copy_val(cfg->kernel, sizeof(cfg->kernel), val, vallen);
    else if (s_eq(key, "initrd")) copy_val(cfg->initrd, sizeof(cfg->initrd), val, vallen);
    else if (s_eq(key, "cmdline")) copy_val(cfg->cmdline, sizeof(cfg->cmdline), val, vallen);
    else if (s_eq(key, "kernel_sha256")) copy_val(cfg->kernel_sha256, sizeof(cfg->kernel_sha256), val, vallen);
    else if (s_eq(key, "initrd_sha256")) copy_val(cfg->initrd_sha256, sizeof(cfg->initrd_sha256), val, vallen);
    else if (s_eq(key, "timeout")) {
      UINTN t = 0; for (UINTN i = 0; i < vallen && val[i] >= '0' && val[i] <= '9'; i++)
        t = t * 10 + (UINTN)(val[i] - '0');
      cfg->timeout = t > 60 ? 60 : t;
    }
  }
}

/* Build <ESP device path> + <file path node> + <end node> for LoadImage. */
static EFI_STATUS build_file_device_path(EFI_HANDLE esp_handle, const char *path,
                                         void **out_dp) {
  EFI_DEVICE_PATH_PROTOCOL *esp_dp = 0;
  EFI_STATUS st = BS->HandleProtocol(esp_handle, &DevicePathGuid, (void **)&esp_dp);
  if (EFI_ERROR(st)) return st;
  UINTN esp_len = 0;
  for (;;) {
    UINT16 node_len = esp_dp->Length;
    if (node_len < 4) return EFI_INVALID_PARAMETER;
    if (esp_dp->Type == 0x7f && esp_dp->SubType == 0xff) break; /* end node */
    esp_len += node_len;
    esp_dp = (EFI_DEVICE_PATH_PROTOCOL *)((UINT8 *)esp_dp + node_len);
  }
  UINTN path_chars = s_len(path);
  UINTN file_node_len = 4 + (path_chars + 1) * 2;
  UINT8 *dp = 0;
  st = BS->AllocatePool(EfiLoaderData, esp_len + file_node_len + 4, (void **)&dp);
  if (EFI_ERROR(st)) return st;
  /* Re-walk to copy (esp_dp now points at end node; recompute base). */
  EFI_DEVICE_PATH_PROTOCOL *base = 0;
  BS->HandleProtocol(esp_handle, &DevicePathGuid, (void **)&base);
  mem_cpy(dp, base, esp_len);
  UINT8 *node = dp + esp_len;
  node[0] = 0x04; /* MEDIA_DEVICE_PATH */
  node[1] = 0x04; /* MEDIA_FILEPATH_DP */
  node[2] = (UINT8)(file_node_len & 0xff);
  node[3] = (UINT8)(file_node_len >> 8);
  CHAR16 *w = (CHAR16 *)(node + 4);
  for (UINTN i = 0; i < path_chars; i++) w[i] = (CHAR16)(UINT8)path[i];
  w[path_chars] = 0;
  UINT8 *end = node + file_node_len;
  end[0] = 0x7f; end[1] = 0xff; end[2] = 4; end[3] = 0;
  *out_dp = dp;
  return EFI_SUCCESS;
}

/* Menu countdown. Returns 1 to boot, 0 if user aborted with Esc. */
static int menu_countdown(const faith_config *cfg) {
  print("\n  Faith — StormRaven OS bootloader\n\n");
  print("  > "); print(cfg->title); print("\n\n");
  if (!cfg->timeout) return 1;
  EFI_EVENT timer;
  if (EFI_ERROR(BS->CreateEvent(EVT_TIMER, TPL_APPLICATION, 0, 0, &timer)))
    return 1; /* no timer: boot rather than hang */
  for (UINTN remain = cfg->timeout; remain > 0; remain--) {
    print("\r  Booting in "); print_uint(remain);
    print("s — Enter: boot now, Esc: abort   ");
    BS->SetTimer(timer, TimerRelative, 10000000ULL); /* 1s in 100ns units */
    EFI_EVENT events[2] = { ST->ConIn->WaitForKey, timer };
    UINTN which = 0;
    if (EFI_ERROR(BS->WaitForEvent(2, events, &which))) break;
    if (which == 0) {
      EFI_INPUT_KEY key;
      if (!EFI_ERROR(ST->ConIn->ReadKeyStroke(ST->ConIn, &key))) {
        if (key.ScanCode == 0x17) { /* Esc */
          print("\nFaith: aborted by user.\n");
          BS->CloseEvent(timer);
          return 0;
        }
        break; /* any other key (incl. Enter): boot now */
      }
    }
  }
  BS->CloseEvent(timer);
  print("\n");
  return 1;
}

EFI_STATUS efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *system_table) {
  ST = system_table;
  BS = ST->BootServices;

  EFI_LOADED_IMAGE_PROTOCOL *loaded = 0;
  EFI_STATUS st = BS->HandleProtocol(image, &LoadedImageGuid, (void **)&loaded);
  if (EFI_ERROR(st) || !loaded->DeviceHandle) {
    print("Faith: cannot locate own loaded image / ESP device.\n");
    return EFI_LOAD_ERROR;
  }
  EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = 0;
  st = BS->HandleProtocol(loaded->DeviceHandle, &SimpleFsGuid, (void **)&fs);
  if (EFI_ERROR(st)) { print("Faith: ESP has no SimpleFileSystem.\n"); return st; }
  st = fs->OpenVolume(fs, &EspRoot);
  if (EFI_ERROR(st)) { print("Faith: cannot open ESP volume.\n"); return st; }

  faith_config cfg;
  UINT8 *cfg_data; UINTN cfg_size;
  st = read_file("\\EFI\\StormRaven\\faith.conf", &cfg_data, &cfg_size);
  if (EFI_ERROR(st))
    st = read_file("\\EFI\\BOOT\\faith.conf", &cfg_data, &cfg_size);
  if (EFI_ERROR(st)) {
    print("Faith: no faith.conf on ESP (\\EFI\\StormRaven\\faith.conf). "
          "Refusing to guess a kernel. Failing closed.\n");
    BS->Stall(5000000);
    return EFI_NOT_FOUND;
  }
  parse_config((char *)cfg_data, &cfg);
  BS->FreePool(cfg_data);

  if (!menu_countdown(&cfg)) return EFI_SUCCESS;

  st = verify_hash(cfg.kernel, cfg.kernel_sha256, "kernel");
  if (EFI_ERROR(st)) { BS->Stall(5000000); return st; }
  if (cfg.initrd[0]) {
    st = verify_hash(cfg.initrd, cfg.initrd_sha256, "initrd");
    if (EFI_ERROR(st)) { BS->Stall(5000000); return st; }
  }

  /* Command line for the kernel EFI stub: initrd first (stub consumes
   * initrd= and loads it from this same ESP), then config cmdline
   * (root=UUID=... etc.). */
  char cmdline[1024]; UINTN cl = 0;
  const char *parts[4];
  parts[0] = cfg.initrd[0] ? "initrd=" : "";
  parts[1] = cfg.initrd;
  parts[2] = cfg.cmdline[0] ? " " : "";
  parts[3] = cfg.cmdline;
  for (int i = 0; i < 4; i++)
    for (UINTN j = 0; parts[i][j] && cl < sizeof(cmdline) - 1; j++)
      cmdline[cl++] = parts[i][j];
  cmdline[cl] = 0;
  CHAR16 *load_options = 0;
  st = BS->AllocatePool(EfiLoaderData, (cl + 1) * 2, (void **)&load_options);
  if (EFI_ERROR(st)) return st;
  for (UINTN i = 0; i < cl; i++) load_options[i] = (CHAR16)(UINT8)cmdline[i];
  load_options[cl] = 0;

  void *kernel_dp = 0;
  st = build_file_device_path(loaded->DeviceHandle, cfg.kernel, &kernel_dp);
  if (EFI_ERROR(st)) { print("Faith: cannot build kernel device path.\n"); return st; }

  EFI_HANDLE kernel_image;
  st = BS->LoadImage(0, image, kernel_dp, 0, 0, &kernel_image);
  if (EFI_ERROR(st)) {
    print("Faith: LoadImage(kernel) failed. Kernel missing or not an "
          "EFI-stub image?\n");
    BS->Stall(5000000);
    return st;
  }
  EFI_LOADED_IMAGE_PROTOCOL *kernel_loaded = 0;
  st = BS->HandleProtocol(kernel_image, &LoadedImageGuid, (void **)&kernel_loaded);
  if (!EFI_ERROR(st)) {
    kernel_loaded->LoadOptions = load_options;
    kernel_loaded->LoadOptionsSize = (UINT32)((cl + 1) * 2);
  }
  print("Faith: starting "); print(cfg.title); print(" ...\n");
  st = BS->StartImage(kernel_image, 0, 0);
  print("Faith: kernel returned instead of booting.\n");
  BS->Stall(5000000);
  return st;
}
