#!/bin/bash
# check-baseline.sh FILE...: fail if a launcher (ELF or PE) holds an instruction beyond baseline
# x86-64 (SSE2), which a CPU without it stops on with "Illegal instruction". 0.13.0 carried the
# build runner's AVX-512 and crashed on the Steam Deck; any AVX, SSE3/SSSE3/SSE4, BMI, POPCNT,
# LZCNT, MOVBE or CX16 would do the same on some CPU. Needs binutils' objdump.
set -o pipefail
status=0
for f in "$@"; do
  bad=$(objdump -d --no-show-raw-insn "$f" | awk -F'\t' '
    NF >= 2 {
      n = split($2, w, " ")
      i = 1
      while (i < n && w[i] ~ /^(lock|rep|repz|repnz|repe|repne|data16|addr32|bnd|notrack|[cdefgs]s|\{.*\})$/) i++
      m = w[i]; ops = $2
      if ((m ~ /^v/ && m !~ /^ver[rw]$/) ||                                      # AVX, AVX2, FMA, F16C, AVX-512
          m ~ /^k(mov|and|or|xor|xnor|not|shift|unpck|ortest|test|add)/ ||       # AVX-512 mask registers
          ops ~ /%([yz]mm[0-9]|xmm(1[6-9]|2[0-9]|3[01])|k[0-7]([^0-9]|$))/ ||
          m ~ /^(addsubp[sd]|h(add|sub)p[sd]|lddqu|movddup|movs[hl]dup|fisttp.*)$/ ||                    # SSE3
          m ~ /^(pabs[bwd]|palignr|ph(add|sub)(w|d|sw)|pmaddubsw|pmulhrsw|pshufb|psign[bwd])$/ ||        # SSSE3
          m ~ /^(blendv?p[sd]|dpp[sd]|extractps|insertps|movntdqa|mpsadbw|packusdw|pblendvb|pblendw)$/ || # SSE4.1
          m ~ /^(pcmpeqq|pextr[bdq]|pinsr[bdq]|phminposuw|pm(ax|in)(sb|sd|uw|ud)|pmov[sz]x.*|pmuldq|pmulld|ptest|round[sp][sd])$/ ||
          m ~ /^(pcmp[ei]str[im]|pcmpgtq|crc32.*|extrq|insertq|movnts[sd])$/ ||                         # SSE4.2, SSE4a
          m ~ /^(popcnt|lzcnt|tzcnt|movbe|cmpxchg16b|andn|bextr|blsi|blsmsk|blsr|bzhi|mulx|pdep|pext|rorx|sarx|shlx|shrx|adcx|adox)$/ ||
          m ~ /^(aes.*|pclmulqdq|sha(1|256).*|rdrand|rdseed)$/)
        print m
    }' | sort | uniq -c | sort -rn)
  if [ -n "$bad" ]; then
    echo "::error::$f has instructions beyond baseline x86-64 (built for the build machine's CPU?):"
    echo "$bad" | head -20
    status=1
  else
    echo "$f: baseline x86-64 only ($(objdump -d --no-show-raw-insn "$f" | grep -c $'^ *[0-9a-f]*:\t') instructions)"
  fi
done
exit $status
