import os
import sys
import anthropic
from dotenv import load_dotenv

load_dotenv()
client = anthropic.Anthropic(api_key=os.getenv("ANTHROPIC_API_KEY"))

def call_api(prompt):
    message = client.messages.create(
        model="claude-sonnet-4-5",
        max_tokens=4096,
        messages=[{"role": "user", "content": prompt}]
    )
    return message.content[0].text

def generate_report(rtl_code):
    prompt = f"""You are a senior Design Verification engineer with 10+ years of experience.
Analyze the following RTL module and provide:

1. CORNER CASES: List all corner cases that must be verified, including:
   - Boundary values
   - Reset behavior  
   - Enable/disable transitions
   - Overflow conditions
   - Timing edge cases

2. HIGH RISK ITEMS: Which scenarios are highest risk and why (use Priority 1/2/3)

RTL Module:
{rtl_code}

Be specific and technical."""
    return call_api(prompt)

def generate_testbench(rtl_code):
    prompt = f"""You are a senior Design Verification engineer with 10+ years of experience.
Generate a complete SystemVerilog UVM testbench for the following RTL module.

Output ONLY the SystemVerilog code, no explanation, no markdown, no code blocks.
Start directly with the interface definition.

Include:
- Interface with clocking blocks and assertions
- Sequence item with constraints
- Driver
- Monitor  
- Scoreboard with reference model
- Agent
- Environment
- Base test with reset sequence
- Three test classes: overflow test, reset test, random test

RTL Module:
{rtl_code}"""
    return call_api(prompt)

def main():
    filepath = sys.argv[1] if len(sys.argv) > 1 else "sample.v"
    base = filepath.replace(".v", "")

    with open(filepath, "r") as f:
        rtl_code = f.read()

    print(f"Analyzing: {filepath}\n")
    print("=" * 60)

    print("Step 1/2: Generating DV report...")
    report = generate_report(rtl_code)
    print(report)

    report_file = base + "_dv_report.txt"
    with open(report_file, "w", encoding="utf-8") as f:
        f.write(report)
    print(f"\nReport saved to: {report_file}")

    print("\nStep 2/2: Generating testbench...")
    tb = generate_testbench(rtl_code)

    sv_file = base + "_tb.sv"
    with open(sv_file, "w", encoding="utf-8") as f:
        f.write(tb)
    print(f"Testbench saved to: {sv_file}")
    print("\nDone!")

if __name__ == "__main__":
    main()