#!/usr/bin/env python3
"""Hand-written mutation sweep for simple_spi_top: which harness kills which mutant.
Run inside the eedigits container (or any host with sby, yosys and a solver).  Never writes to the source tree."""
import os, re, shutil, subprocess, sys, tempfile
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "examples", "spi_core")
MUT = {
 "M01_ack_no_toggle":   ("ack_o <= #1 wb_acc & !ack_o;", "ack_o <= #1 wb_acc;"),
 "M02_spcr_no_master":  ("spcr <= #1 dat_i | 8'h10;", "spcr <= #1 dat_i;"),
 "M03_sper_addr":       ("if (adr_i == 2'b11)\n          sper <= #1 dat_i;", "if (adr_i == 2'b10)\n          sper <= #1 dat_i;"),
 "M04_inta_ignores_ie": ("inta_o <= #1 spif & spie;", "inta_o <= #1 spif;"),
 "M05_sck_not_cleared": ("          sck_o <= #1 1'b0;\n      end\n    else\n      begin\n         wfre", "      end\n    else\n      begin\n         wfre"),
 "M06_miso_ignored":    ("treg <= #1 {treg[6:0], miso_i};", "treg <= #1 {treg[6:0], 1'b0};"),
 "M07_bcnt_7bits":      ("bcnt  <= #1 3'h7;   // set transfer counter", "bcnt  <= #1 3'h6;   // set transfer counter"),
 "M08_mosi_bit6":       ("assign mosi_o = treg[7];", "assign mosi_o = treg[6];"),
 "M09_spcr_reset":      ("spcr <= #1 8'h10;  // set master bit", "spcr <= #1 8'h00;  // set master bit"),
 "M10_rx_din":          (".din   ( treg    ),", ".din   ( dat_i   ),"),
 "M11_ack_reset_val":   ("ack_o <= #1 1'b0;\n    else\n      ack_o <= #1 wb_acc", "ack_o <= #1 1'b1;\n    else\n      ack_o <= #1 wb_acc"),
 "M12_msb_first_lost":  ("treg  <= #1 wfdout; // load transfer register", "treg  <= #1 {wfdout[0],wfdout[7:1]}; // load transfer register"),
 "M13_spif_stuck":      ("spif <= #1 (tirq | spif) & ~(wr_spsr & dat_i[7]);", "spif <= #1 (tirq | spif);"),
 "M14_cpol_ignored":    ("sck_o <= #1 cpol;   // set sck", "sck_o <= #1 1'b0;   // set sck"),
}
HARN = {
 "orig":   ("simple_spi_top_prove.sby", 40),
 "v2_regmap": ("v2_regmap.sby", 40),
 "v2_xfer":   ("v2_xfer.sby", 60),
}
def run(sbyname, workdir):
    r = subprocess.run(["sby","-f","-d",workdir+"/w",sbyname],
                       capture_output=True,text=True,timeout=600,cwd=workdir+"/formal")
    log=r.stdout+r.stderr
    return "FAIL" if "DONE (FAIL" in log else "PASS" if "DONE (PASS" in log else "ERROR"
src = open(ROOT+"/simple_spi_top.v").read()
print("mutant".ljust(22), *[h.ljust(10) for h in HARN])
for mid,(a,b) in MUT.items():
    if a not in src: print(mid, "PATTERN NOT FOUND"); continue
    t = tempfile.mkdtemp(prefix="mut_")
    for f in os.listdir(ROOT):
        p=os.path.join(ROOT,f)
        if os.path.isfile(p): shutil.copy(p,t)
    shutil.copytree(ROOT+"/formal", t+"/formal")
    open(t+"/simple_spi_top.v","w").write(src.replace(a,b,1))
    res=[]
    for h,(sby,k) in HARN.items():
        # use the harness's own depth; solver yices
        res.append(run(sby,t))
    print(mid.ljust(22), *[("KILLED" if r=="FAIL" else "survived" if r=="PASS" else r).ljust(10) for r in res], flush=True)
    shutil.rmtree(t, ignore_errors=True)
