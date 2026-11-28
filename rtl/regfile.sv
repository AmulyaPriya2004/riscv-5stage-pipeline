// 32 x 32-bit register file, two read ports and one write port.
// x0 always reads as zero.
//
// The book writes the register file in the first half of the cycle and
// reads it in the second half. Here the write happens on the clock edge,
// so a write and a read of the same register in the same cycle is
// bypassed: the read port returns the value being written.

module regfile (
  input  logic        clk,
  input  logic        rst,

  input  logic [4:0]  rs1_addr,
  input  logic [4:0]  rs2_addr,
  output logic [31:0] rs1_data,
  output logic [31:0] rs2_data,

  input  logic        we,
  input  logic [4:0]  rd_addr,
  input  logic [31:0] rd_data
);

  logic [31:0] regs [0:31];

  always_ff @(posedge clk) begin
    if (rst) begin
      for (int i = 0; i < 32; i++)
        regs[i] <= 32'd0;
    end else if (we && rd_addr != 5'd0) begin
      regs[rd_addr] <= rd_data;
    end
  end

  assign rs1_data = (rs1_addr == 5'd0)                  ? 32'd0   :
                    (we && rd_addr == rs1_addr)         ? rd_data :
                                                          regs[rs1_addr];

  assign rs2_data = (rs2_addr == 5'd0)                  ? 32'd0   :
                    (we && rd_addr == rs2_addr)         ? rd_data :
                                                          regs[rs2_addr];

endmodule
