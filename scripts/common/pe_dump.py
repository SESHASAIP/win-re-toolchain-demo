import pefile, sys, datetime, math
p = sys.argv[1]; pe = pefile.PE(p)
fh, oh = pe.FILE_HEADER, pe.OPTIONAL_HEADER
print(f"File: {p}")
print(f"Machine: {hex(fh.Machine)} ({pefile.MACHINE_TYPE.get(fh.Machine)})  Sections: {fh.NumberOfSections}  TimeDateStamp: {datetime.datetime.fromtimestamp(fh.TimeDateStamp, datetime.UTC).replace(tzinfo=None)} UTC")
print(f"Characteristics: {[f for f,v in pefile.image_characteristics if fh.Characteristics & v]}")
print(f"Magic: {hex(oh.Magic)} (PE32+)  Subsystem: {pefile.SUBSYSTEM_TYPE.get(oh.Subsystem)}  ImageBase: {hex(oh.ImageBase)}  EntryPoint RVA: {hex(oh.AddressOfEntryPoint)}")
print(f"DllCharacteristics: {[f for f,v in pefile.dll_characteristics if oh.DllCharacteristics & v]}")
print(f"Symbol table entries (COFF): {fh.NumberOfSymbols}  -> {'NOT stripped' if fh.NumberOfSymbols else 'stripped'}")
print("\n== Sections ==")
print(f"{'Name':10}{'VA':>10}{'VSize':>10}{'RawSize':>10}{'Entropy':>9}  Flags")
for s in pe.sections:
    fl = ''.join(c for c, m in (('R',0x40000000),('W',0x80000000),('X',0x20000000)) if s.Characteristics & m)
    print(f"{s.Name.rstrip(b'\0').decode():10}{hex(s.VirtualAddress):>10}{hex(s.Misc_VirtualSize):>10}{hex(s.SizeOfRawData):>10}{s.get_entropy():9.2f}  {fl}")
print("\n== Imports ==")
for e in getattr(pe, 'DIRECTORY_ENTRY_IMPORT', []):
    names = [i.name.decode() if i.name else f"ord{i.ordinal}" for i in e.imports]
    print(f"{e.dll.decode()} ({len(names)}): {', '.join(names)}")
print("\n== Exports ==")
ex = getattr(pe, 'DIRECTORY_ENTRY_EXPORT', None)
print('\n'.join(s.name.decode() for s in ex.symbols) if ex else "(none)")
print("\n== Interesting strings (.rdata) ==")
import re
data = open(p,'rb').read()
for m in re.finditer(rb'[\x20-\x7e]{6,}', data):
    s = m.group().decode()
    if re.search(r'licen|key|tier|Software|127\.|ACTIVATE|config|Price|%4x', s, re.I): print(f"  {hex(m.start())}: {s}")
