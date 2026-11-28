// Load/store alignment logic for the MEM stage.
//
// Stores: places the byte/half/word on the right byte lanes and makes
//         the byte enables.
// Loads:  picks the byte/half out of the 32-bit word that came back
//         from memory and sign or zero extends it.
//
// Misaligned accesses are not supported (no exceptions in this core).

module load_store_unit (
  input  logic [2:0]  funct3,
  input  logic [1:0]  byte_offset,   // addr[1:0]

  // store path
  input  logic [31:0] store_data,
  output logic [31:0] wdata,
  output logic [3:0]  byte_en,

  // load path
  input  logic [31:0] rdata,
  output logic [31:0] load_data
);

  // ---------------- stores ----------------
  // funct3[1:0]: 00 = sb, 01 = sh, 10 = sw

  assign wdata = (funct3[1:0] == 2'b00) ? {4{store_data[7:0]}}  :
                 (funct3[1:0] == 2'b01) ? {2{store_data[15:0]}} :
                                          store_data;

  assign byte_en = (funct3[1:0] == 2'b00) ? (4'b0001 << byte_offset)          :
                   (funct3[1:0] == 2'b01) ? (byte_offset[1] ? 4'b1100 : 4'b0011) :
                                            4'b1111;

  // ---------------- loads ----------------
  // move the addressed byte/half down to bit 0

  /* verilator lint_off UNUSEDSIGNAL */
  logic [31:0] rdata_shifted;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [7:0]  load_byte;
  logic [15:0] load_half;

  assign rdata_shifted = rdata >> {byte_offset, 3'b000};
  assign load_byte     = rdata_shifted[7:0];
  assign load_half     = rdata_shifted[15:0];

  assign load_data = (funct3 == 3'b000) ? {{24{load_byte[7]}}, load_byte}  :  // lb
                     (funct3 == 3'b001) ? {{16{load_half[15]}}, load_half} :  // lh
                     (funct3 == 3'b100) ? {24'd0, load_byte}               :  // lbu
                     (funct3 == 3'b101) ? {16'd0, load_half}               :  // lhu
                                          rdata;                              // lw

endmodule
