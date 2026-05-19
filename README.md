# DV Assistant

A command-line tool that uses LLM to assist Design Verification engineers.

Given a Verilog RTL module, it automatically generates:
1. **Corner case analysis** — boundary values, reset behavior, overflow conditions, timing edge cases
2. **Risk assessment** — prioritized list of high-risk scenarios with verification strategies
3. **UVM testbench skeleton** — complete SystemVerilog UVM environment ready to simulate

## Motivation

Writing verification plans and testbench skeletons is time-consuming and requires deep domain knowledge. This tool encodes DV engineering expertise into prompts, allowing engineers to get a structured starting point instantly.

## Usage

```bash
python main.py your_module.v
```

**Output files:**
- `your_module_dv_report.txt` — corner case analysis and risk assessment
- `your_module_tb.sv` — UVM testbench skeleton

## Example

Input: `sample.v` (8-bit counter with async reset and enable)

Output: See `sample_dv_report.txt` and `sample_tb.sv` for generated results.

The generated testbench was verified on EDA Playground with VCS + UVM-1.2.

## Setup

```bash
pip install anthropic python-dotenv
```

Create a `.env` file:
ANTHROPIC_API_KEY=your_key_here

## Notes

- Generated testbench may require timing adjustments in the scoreboard reference model depending on reset behavior
- Prompt is optimized for synthesizable RTL modules with clear interface signals