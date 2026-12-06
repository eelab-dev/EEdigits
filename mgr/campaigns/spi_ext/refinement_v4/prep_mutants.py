# Prepare the v4 re-audit sets: copy each SPI mutant with the SPI_RATE_FIX block inserted (apply_rate_fix.py logic) and write manifests
# whose source_file is the fixed refinement_v4/simple_spi_top.v. fifo4 mutants are used as they are (the fix is in simple_spi_top.v).
# Run from the repository root inside the container: python3 mgr/campaigns/spi_ext/refinement_v4/prep_mutants.py
import json, subprocess, sys
from pathlib import Path

V4 = Path('mgr/campaigns/spi_ext/refinement_v4')
SETS = {
    'main_simple_spi_top':  'mgr/campaigns/spi_ext/mutants/r1/simple_spi_top/manifest.json',
    'main_fifo4':           'mgr/campaigns/spi_ext/mutants/r1/fifo4/manifest.json',
    'add_simple_spi_top':   'mgr/campaigns/addendum/spi/r1/simple_spi_top/manifest.json',
}
for name, man in SETS.items():
    m = json.load(open(man))
    out = V4 / 'mutants' / name
    (out / 'files').mkdir(parents=True, exist_ok=True)
    if 'simple_spi_top' in name:
        m['source_file'] = str((V4 / 'simple_spi_top.v').resolve())
        partial = []
        for x in m['mutants']:
            dst = out / 'files' / Path(x['mutant_file']).name
            n = subprocess.run([sys.executable, str(V4 / 'apply_rate_fix.py'), x['mutant_file'], str(dst)],
                               capture_output=True, text=True, check=True).stdout.strip()
            if n != '3':
                partial.append(f"{x['mutant_id']}({n}/3)")
            x['mutant_file'] = str(dst.resolve())
        print(f"{name}: {len(m['mutants'])} mutants, fix inserted; partially patched (mutated table line kept): {' '.join(partial) or 'none'}")
    else:
        print(f"{name}: {len(m['mutants'])} mutants, unchanged (fix lives in simple_spi_top.v)")
    m['note'] = (m.get('note', '') + ' | v4 re-audit (SPI_RATE_FIX)').strip(' |')
    json.dump(m, open(out / 'manifest.json', 'w'), indent=2)
