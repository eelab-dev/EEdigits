# Insert the macro-guarded clock-divider fix (SPI_RATE_FIX, datasheet 3.5.2) into simple_spi_top.v or a mutant of it.
# Each of the three wrong table lines is replaced by `ifdef SPI_RATE_FIX <fixed line> `else <original line> `endif.
# Lines that a mutant has changed are left as they are (reported), so the mutation is preserved.
# usage: python3 apply_rate_fix.py <in.v> <out.v>   -> prints the number of lines patched (3 = all)
import sys
FIX = {
    "4'b0010: clkcnt <= #1 12'h3;   // 16  -- original M68HC11 coding": ("12'h3", "12'h7", "divide by 16 (was 12'h3: divide by 8)"),
    "4'b0100: clkcnt <= #1 12'h1f;  // 8":                               ("12'h1f", "12'h3", "divide by 8 (was 12'h1f: divide by 64)"),
    "4'b0101: clkcnt <= #1 12'h7;   // 64":                              ("12'h7", "12'h1f", "divide by 64 (was 12'h7: divide by 16)"),
}
src, dst = sys.argv[1], sys.argv[2]
out, n = [], 0
for line in open(src, newline='').read().split('\n'):
    key = line.strip()
    if key in FIX:
        old, new, why = FIX[key]
        indent = line[:len(line) - len(line.lstrip())]
        fixed = indent + key.split('//')[0].replace(old, new).rstrip() + "   // SPI_RATE_FIX: datasheet 3.5.2, " + why
        out += ["`ifdef SPI_RATE_FIX", fixed, "`else", line, "`endif"]
        n += 1
    else:
        out.append(line)
open(dst, 'w', newline='').write('\n'.join(out))
print(n)
