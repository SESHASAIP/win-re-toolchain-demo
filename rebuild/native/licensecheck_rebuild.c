/* Clean-room-style rebuild of licensecheck.exe from rebuild/native/SPEC.md (RE evidence only). */
#include <winsock2.h>
#include <windows.h>
#include <shlobj.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned spec_checksum(unsigned a, unsigned b, unsigned c) {            /* SPEC §3 */
    return ((a * 31u + b * 17u + c * 7u) ^ 0x5A17u) & 0xFFFFu;
}

static int spec_validate(const char *key, int *tier) {                          /* SPEC §2 */
    unsigned a, b, c, d, t;
    if (strlen(key) != 19) return 0;
    if (sscanf(key, "%4x-%4x-%4x-%4x", &a, &b, &c, &d) != 4) return 0;
    if (spec_checksum(a, b, c) != d) return 0;
    t = (a >> 12) & 0xFu;
    if (t - 1u >= 3u) return 0;
    *tier = (int)t;
    return 1;
}

static int spec_discount(int price, int tier, int seats) {                      /* SPEC §4 */
    int pct = tier == 2 ? 15 : (tier == 3 ? 30 : 0);
    if (seats > 49) pct += 5;
    if (pct > 32) pct = 32;
    return price - (pct * price) / 100;
}

static void side_file(const char *key, int tier) {                              /* SPEC §6.1 */
    char dir[MAX_PATH + 32], path[MAX_PATH + 48], body[256];
    if (FAILED(SHGetFolderPathA(NULL, CSIDL_APPDATA, NULL, 0, dir))) return;
    strcat(dir, "\\LicenseCheck");
    CreateDirectoryA(dir, NULL);
    snprintf(path, sizeof path, "%s\\config.ini", dir);
    HANDLE h = CreateFileA(path, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return;
    DWORD n = (DWORD)snprintf(body, sizeof body, "[license]\r\nkey=%s\r\ntier=%d\r\n", key, tier), w;
    WriteFile(h, body, n, &w, NULL);
    CloseHandle(h);
}

static void side_registry(int tier) {                                           /* SPEC §6.2 */
    HKEY k; DWORD v = (DWORD)tier;
    if (RegCreateKeyExA(HKEY_CURRENT_USER, "Software\\LicenseCheckDemo", 0, NULL, 0, KEY_WRITE, NULL, &k, NULL) != ERROR_SUCCESS) return;
    RegSetValueExA(k, "Tier", 0, REG_DWORD, (const BYTE *)&v, sizeof v);
    RegSetValueExA(k, "Activated", 0, REG_SZ, (const BYTE *)"yes", 4);
    RegCloseKey(k);
}

static void side_network(int tier) {                                            /* SPEC §6.3 */
    WSADATA w; struct sockaddr_in sa; char msg[64];
    if (WSAStartup(0x202, &w)) return;
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s != INVALID_SOCKET) {
        memset(&sa, 0, sizeof sa);
        sa.sin_family = AF_INET; sa.sin_port = htons(8089); sa.sin_addr.s_addr = inet_addr("127.0.0.1");
        if (connect(s, (struct sockaddr *)&sa, sizeof sa) == 0)
            send(s, msg, snprintf(msg, sizeof msg, "ACTIVATE tier=%d\n", tier), 0);
        closesocket(s);
    }
    WSACleanup();
}

int main(int argc, char **argv) {                                               /* SPEC §1, §5 */
    const char *key = argc > 1 ? argv[1] : "2ABC-1234-0F0F-91B6";
    int seats = argc > 2 ? atoi(argv[2]) : 10, tier = 0;
    if (!spec_validate(key, &tier)) { printf("Invalid license key: %s\n", key); return 1; }
    printf("License OK, tier=%d\n", tier);
    printf("Price for %d seats: %d cents\n", seats, spec_discount(seats * 9900, tier, seats));
    side_file(key, tier); side_registry(tier); side_network(tier);
    return 0;
}
