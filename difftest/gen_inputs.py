# Generates differential-test inputs (key, seats). Valid keys are built with the checksum
# formula AS RECOVERED by the RE stages (rz-ghidra / x64dbg), not from the original source.
import json, random
random.seed(7)
def ck(a,b,c): return ((a*31 + b*17 + c*7) ^ 0x5A17) & 0xFFFF
def key(a,b,c,d=None, fmt="%04X-%04X-%04X-%04X"): return fmt % (a,b,c, ck(a,b,c) if d is None else d)
cases = []
for tier in (1,2,3):
    for _ in range(8):
        a = (tier<<12) | random.randrange(0x1000); b=random.randrange(0x10000); c=random.randrange(0x10000)
        cases.append([key(a,b,c), str(random.choice([1,10,49,50,51,200]))])
for top in (0,4,7,0xF):                                  # invalid tier nibble, valid checksum
    a=(top<<12)|0x123; cases.append([key(a,0x4567,0x89AB), "10"])
for i in range(6):                                        # wrong checksum
    a=0x2000|random.randrange(0x1000); b=random.randrange(0x10000); c=random.randrange(0x10000)
    cases.append([key(a,b,c,(ck(a,b,c)+1+i)&0xFFFF), "10"])
k = key(0x2ABC,0x1234,0x0F0F)
cases += [[k.lower(),"10"], [k,"0"], [k,"-5"], [k,"abc"], [k,"50"], [k,"49"], [k,"100000"], [k,"300000"],  # seats edge / overflow
          [k[:-1],"10"], [k+"0","10"], [k.replace("-","_"),"10"], [k.replace("-",""),"10"], ["","10"],
          ["ZZZZ-1234-0F0F-91B6","10"], ["2ABC-1234-0F0F-91BZ","10"], ["2ABC--1234-0F0F-91","10"],
          [" 2ABC-1234-0F0F-91B","10"], ["+ABC-1234-0F0F-91B6","10"]]
a=0x3FFF; cases.append([key(a,0xFFFF,0xFFFF),"50"]); cases.append([key(0x1000,0,0),"1"]); cases.append([key(0x3000,0,0),"51"])
cases.append(["DEFAULT", None])                          # no args -> built-in default key
json.dump(cases, open("inputs.json","w"), indent=0); print(len(cases), "cases")
