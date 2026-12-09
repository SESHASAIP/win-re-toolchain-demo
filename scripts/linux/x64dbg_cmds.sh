s(){ sleep $1; }
s 6; echo 'init "C:\licensecheck.exe", "2ABC-1234-0F0F-91B6 60"'
s 6
for spec in '1400016d0|[bp fcn.1400016d0 entry] checksum(a={x:ecx}, b={x:edx}, c={x:r8d})' \
            '1400016f0|[bp fcn.1400016d0 ret]   rax={x:eax}  (expected key block D)' \
            '140001788|[bp fcn.140001788 entry] discount(price_cents={d:ecx}, tier={d:edx}, seats={d:r8d})' \
            '1400017ce|[bp fcn.140001788 ret]   rax={d:eax} cents' \
            '140001735|[bp validate+0x44] sscanf about to parse key string at rcx: {s:rcx}'; do
  a=${spec%%|*}; t=${spec#*|}
  echo "bp $a"; s 0.5; echo "SetBreakpointLog $a, \"$t\""; s 0.5; echo "SetBreakpointCondition $a, 0"; s 0.5
done
for i in 1 2 3 4 5 6 7 8; do echo run; s 3; done
echo exit
