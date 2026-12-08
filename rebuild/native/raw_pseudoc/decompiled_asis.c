// rz-ghidra output concatenated verbatim (no edits)

uint32_t fcn.1400016d0(int64_t arg1, int64_t arg2, int64_t arg3)
{
    return ((int32_t)arg2 * 0x11 + (int32_t)arg3 * 7 + (int32_t)arg1 * 0x1f ^ 0x5a17U) & 0xffff;
}



// WARNING: [rz-ghidra] Detected overlap for variable var_24h
// WARNING: [rz-ghidra] Detected overlap for variable var_20h
// WARNING: [rz-ghidra] Detected overlap for variable var_1ch

undefined8 fcn.1400016f1(int64_t arg1, int64_t arg2)
{
    int32_t iVar1;
    int64_t iVar2;
    undefined8 uVar3;
    uint32_t uVar4;
    int64_t var_38h;
    int64_t var_30h;
    long long unsigned int var_28h;
    uint32_t var_20h;
    uint32_t var_1ch [3];
    
    iVar2 = sub.msvcrt.dll_strlen();
    uVar3 = 0;
    if (iVar2 == 0x13) {
        iVar1 = fcn.140001450(arg1, "%4x-%4x-%4x-%4x", (int64_t)var_1ch, (int64_t)&var_20h);
        uVar3 = 0;
        if (iVar1 == 4) {
            iVar1 = fcn.1400016d0((uint64_t)var_1ch[0], (uint64_t)var_20h, (uint64_t)var_28h._4_4_);
            uVar3 = 0;
            if ((iVar1 == (int32_t)var_28h) && (uVar4 = var_1ch[0] >> 0xc & 0xf, uVar4 - 1 < 3)) {
                *(uint32_t *)arg2 = uVar4;
                uVar3 = 1;
            }
        }
    }
    return uVar3;
}



int32_t fcn.140001788(int64_t arg1, long long unsigned int arg2, long long unsigned int arg3)
{
    uint32_t uVar1;
    
    uVar1 = 0xf;
    if (((int32_t)arg2 != 2) && (uVar1 = 0, (int32_t)arg2 == 3)) {
        uVar1 = 0x1e;
    }
    if (0x31 < (int32_t)arg3) {
        uVar1 = uVar1 + 5;
    }
    if (0x20 < uVar1) {
        uVar1 = 0x20;
    }
    return (int32_t)arg1 - (int32_t)(uVar1 * (int32_t)arg1) / 100;
}



// WARNING: Variable defined which should be unmapped: dwOptions
// WARNING: Variable defined which should be unmapped: samDesired
// WARNING: Variable defined which should be unmapped: lpSecurityAttributes
// WARNING: Variable defined which should be unmapped: phkResult
// WARNING: Variable defined which should be unmapped: lpdwDisposition
// WARNING: [rz-ghidra] Invalid atomic type LPSECURITY_ATTRIBUTES
// WARNING: [rz-ghidra] Failed to match type const LPSECURITY_ATTRIBUTES for variable lpSecurityAttributes to Decompiler
// type: Unknown type identifier LPSECURITY_ATTRIBUTES
// WARNING: [rz-ghidra] Removing arg arg_74h because it doesn't fit into ProtoModel
// WARNING: [rz-ghidra] Detected overlap for variable var_3ch
// WARNING: [rz-ghidra] Detected overlap for variable var_24h
// WARNING: [rz-ghidra] Detected overlap for variable var_20h
// WARNING: [rz-ghidra] Detected overlap for variable var_1ch
// WARNING: [rz-ghidra] Invalid atomic type LPWSADATA
// WARNING: [rz-ghidra] Failed to match type LPWSADATA for variable lpWSAData to Decompiler type: Unknown type
// identifier LPWSADATA

undefined8 fcn.1400017cf(int64_t arg1, int64_t arg2)
{
    uint32_t uVar1;
    int32_t iVar2;
    uint32_t uVar3;
    uint32_t uVar4;
    undefined8 uVar5;
    char *arg1_00;
    int64_t in_R8;
    int64_t in_R9;
    DWORD dwOptions;
    REGSAM samDesired;
    undefined8 lpSecurityAttributes;
    PHKEY phkResult;
    LPDWORD lpdwDisposition;
    uint32_t var_3ch;
    char *hKey;
    int64_t var_2ch;
    
    fcn.140001a80();
    arg1_00 = "2ABC-1234-0F0F-91B6";
    uVar4 = 10;
    if ((1 < (int32_t)arg1) && (arg1_00 = *(char **)(arg2 + 8), 2 < (int32_t)arg1)) {
        uVar4 = sub.msvcrt.dll_atoi(*(undefined8 *)(arg2 + 0x10));
    }
    var_2ch._0_4_ = 0;
    iVar2 = fcn.1400016f1((int64_t)arg1_00, (int64_t)&var_2ch);
    uVar1 = (uint32_t)var_2ch;
    if (iVar2 == 0) {
        fcn.140001472(0x14001105d, (int64_t)arg1_00, in_R8, in_R9);
        uVar5 = 1;
    } else {
        fcn.140001472(0x140011076, (uint64_t)(uint32_t)var_2ch, in_R8, in_R9);
        uVar3 = fcn.140001788((uint64_t)(uVar4 * 0x26ac), (uint64_t)uVar1, (uint64_t)uVar4);
        fcn.140001472(0x14001108b, (uint64_t)uVar4, (uint64_t)uVar3, in_R9);
        fcn.1400014d1((int64_t)arg1_00, (uint64_t)uVar1);
        _dwOptions = _dwOptions & 0xffffffff00000000;
        iVar2 = (*(code *)0x16576)(0xffffffff80000001, "Software\\LicenseCheckDemo", 0, 0, _dwOptions, 0x20006, 0, &hKey
                                   , 0);
        if (iVar2 == 0) {
            var_3ch = uVar1;
            (*(code *)0x16588)(hKey, "Tier", 0, 4, &var_3ch, 4);
            (*(code *)0x16588)(hKey, "Activated", 0, 1, data.1400110d2, 4);
            (*(code *)0x16568)(hKey);
        }
        fcn.140001600((uint64_t)uVar1);
        uVar5 = 0;
    }
    return uVar5;
}



// WARNING: [rz-ghidra] Invalid atomic type LPWSADATA
// WARNING: [rz-ghidra] Failed to match type LPWSADATA for variable lpWSAData to Decompiler type: Unknown type
// identifier LPWSADATA

void fcn.140001600(int64_t arg1)
{
    int32_t iVar1;
    undefined4 uVar2;
    undefined8 uVar3;
    undefined2 extraout_AX;
    undefined2 extraout_var;
    undefined4 extraout_var_00;
    int64_t var_208h;
    sockaddr *name;
    undefined8 lpWSAData;
    
    iVar1 = (*(code *)0x16912)(0x202, &lpWSAData);
    if (iVar1 == 0) {
        (*(code *)0x16954)(2, 1, 6);
        uVar3 = CONCAT44(extraout_var_00, CONCAT22(extraout_var, extraout_AX));
        if (CONCAT44(extraout_var_00, CONCAT22(extraout_var, extraout_AX)) != -1) {
            name._0_2_ = 2;
            name._2_2_ = (*(code *)0x16938)(0x1f99);
            name._4_4_ = (*(code *)0x16940)("127.0.0.1");
            iVar1 = (*(code *)0x1692e)(uVar3, &name, 0x10);
            if (iVar1 == 0) {
                uVar2 = fcn.1400014b4((int64_t)&var_208h, 0x40, 0x140011027, arg1 & 0xffffffff);
                (*(code *)0x1694c)(uVar3, &var_208h, uVar2, 0);
            }
            (*(code *)0x16920)(uVar3);
        }
        (*(code *)0x16904)();
    }
    return;
}
