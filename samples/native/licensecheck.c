/* licensecheck.c - ground-truth sample for the RE demo (Win32 console app).
 * Feature: license-key validation + tiered discount rule.
 * Side effects: writes %APPDATA%\LicenseCheck\config.ini, writes HKCU\Software\LicenseCheckDemo,
 * opens one TCP connection to 127.0.0.1:8089 (local only) to "report activation". */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <shlobj.h>
#include <stdio.h>
#include <string.h>

#define SECRET_SALT 0x5A17u

/* Key format: AAAA-BBBB-CCCC-DDDD (hex). Valid if:
 *   1) block D == checksum(A,B,C) = ((A*31 + B*17 + C*7) ^ SECRET_SALT) & 0xFFFF
 *   2) block A's top nibble encodes the tier: 0x1=BASIC, 0x2=PRO, 0x3=ENTERPRISE */
__attribute__((noinline)) unsigned int compute_checksum(unsigned int a, unsigned int b, unsigned int c) {
    return ((a * 31u + b * 17u + c * 7u) ^ SECRET_SALT) & 0xFFFFu;
}

__attribute__((noinline)) int validate_license(const char *key, int *tier_out) {
    unsigned int a, b, c, d;
    if (strlen(key) != 19) return 0;
    if (sscanf(key, "%4x-%4x-%4x-%4x", &a, &b, &c, &d) != 4) return 0;
    if (compute_checksum(a, b, c) != d) return 0;
    int tier = (a >> 12) & 0xF;
    if (tier < 1 || tier > 3) return 0;
    *tier_out = tier;
    return 1;
}

/* Discount rule: BASIC 0%, PRO 15%, ENTERPRISE 30%; +5% extra if seats >= 50; capped at 32%. Returns cents. */
__attribute__((noinline)) int apply_discount(int price_cents, int tier, int seats) {
    int pct = (tier == 2) ? 15 : (tier == 3) ? 30 : 0;
    if (seats >= 50) pct += 5;
    if (pct > 32) pct = 32;
    return price_cents - (price_cents * pct) / 100;
}

static void write_config(const char *key, int tier) {
    char path[MAX_PATH];
    if (SUCCEEDED(SHGetFolderPathA(NULL, CSIDL_APPDATA, NULL, 0, path))) {
        strcat(path, "\\LicenseCheck");
        CreateDirectoryA(path, NULL);
        strcat(path, "\\config.ini");
        HANDLE h = CreateFileA(path, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
        if (h != INVALID_HANDLE_VALUE) {
            char buf[256]; DWORD w;
            int n = snprintf(buf, sizeof buf, "[license]\r\nkey=%s\r\ntier=%d\r\n", key, tier);
            WriteFile(h, buf, n, &w, NULL);
            CloseHandle(h);
        }
    }
}

static void write_registry(int tier) {
    HKEY k;
    if (RegCreateKeyExA(HKEY_CURRENT_USER, "Software\\LicenseCheckDemo", 0, NULL, 0, KEY_WRITE, NULL, &k, NULL) == ERROR_SUCCESS) {
        DWORD t = (DWORD)tier;
        RegSetValueExA(k, "Tier", 0, REG_DWORD, (const BYTE *)&t, sizeof t);
        RegSetValueExA(k, "Activated", 0, REG_SZ, (const BYTE *)"yes", 4);
        RegCloseKey(k);
    }
}

static void report_activation(int tier) {
    WSADATA wsa; SOCKET s; struct sockaddr_in addr;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return;
    s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s != INVALID_SOCKET) {
        addr.sin_family = AF_INET; addr.sin_port = htons(8089);
        addr.sin_addr.s_addr = inet_addr("127.0.0.1");
        if (connect(s, (struct sockaddr *)&addr, sizeof addr) == 0) {
            char msg[64]; int n = snprintf(msg, sizeof msg, "ACTIVATE tier=%d\n", tier);
            send(s, msg, n, 0);
        }
        closesocket(s);
    }
    WSACleanup();
}

int main(int argc, char **argv) {
    const char *key = argc > 1 ? argv[1] : "2ABC-1234-0F0F-91B6";
    int seats = argc > 2 ? atoi(argv[2]) : 10;
    int tier = 0;
    if (!validate_license(key, &tier)) {
        printf("Invalid license key: %s\n", key);
        return 1;
    }
    printf("License OK, tier=%d\n", tier);
    printf("Price for %d seats: %d cents\n", seats, apply_discount(9900 * seats, tier, seats));
    write_config(key, tier);
    write_registry(tier);
    report_activation(tier);
    return 0;
}
