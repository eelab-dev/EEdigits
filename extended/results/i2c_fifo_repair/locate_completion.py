"""Locate the first completed byte in the directed I2C program using Icarus."""
from pathlib import Path
import subprocess
import sys
import tempfile


campaign = Path(sys.argv[1]) / "i2c/refinement_v2"
source = Path(__file__).with_name("i2c_harness.sv").read_text()
# Use the same bus driver as the formal experiment, with an explicit clock.
driver, checks = source.split("  always @(posedge clk) begin\n    assert(!scl_o", 1)
driver = driver.replace("(* gclk *) reg clk;", "reg clk = 0; always #5 clk = !clk;")
monitor = """
  always @(posedge clk) begin
    if (request && !write && ack && slot >= 13) begin
      $display("step=%0d status=%02x irq=%b", tick, read_data, irq);
      if (read_data[0] && !read_data[1] && irq) $finish;
    end
    if (tick == 319) begin
      $display("No completed-byte poll with IRQ through step 319");
      $finish;
    end
  end
endmodule
"""
files = ["i2c_master_defines.v", "i2c_master_bit_ctrl_formal.v",
         "i2c_master_byte_ctrl_formal.v", "i2c_master_top_formal.v"]
paths = [campaign / name for name in files]
if len(sys.argv) > 3:
    paths[-1] = campaign / "runs" / sys.argv[3] / files[-1]
with tempfile.TemporaryDirectory() as temp:
    work = Path(temp)
    (work / "driver.sv").write_text("`timescale 1ns/1ps\n" + driver + monitor)
    subprocess.run(["iverilog", "-g2012", "-DFULL_TRANSFER", "-s", "repair_i2c", "-o", "trial",
                    "-I", str(campaign), *map(str, paths), "driver.sv"],
                   cwd=work, check=True)
    run = subprocess.run(["vvp", "trial"], cwd=work, stdout=subprocess.PIPE, text=True)
    print(run.stdout)
    Path(sys.argv[2]).write_text(run.stdout)
    sys.exit(run.returncode)
