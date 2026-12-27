PYTHON ?= python3
SEED ?= 42
YOSYS ?= $(shell command -v yosys >/dev/null 2>&1 && echo yosys || echo yowasp-yosys)
OPTIONS = --seed $(SEED) $(if $(SIM),--sim $(SIM))
PIPELINE = $(PYTHON) -u scripts/check_pipeline.py $(OPTIONS)
FRONTEND = $(PYTHON) scripts/check_frontend.py $(OPTIONS)
FETCH = $(PYTHON) scripts/check_fetch.py $(OPTIONS)

.PHONY: test fetch decode core sweep wave view priority-wave view-priority mutation formal synth check clean
# The simulator and mutation run share sim/vectors.txt.
.NOTPARALLEL:
test:
	$(PIPELINE)

core:
	$(PIPELINE) --core-only

sweep:
	$(PIPELINE) --core-only --sweep

fetch:
	$(FETCH)

decode:
	$(FRONTEND) --decode-only

wave:
	$(PIPELINE) --wave
	@echo "Compare sim/baseline.vcd with sim/pipeline.vcd in GTKWave"

# The saved hierarchy and markers match the Icarus bench. Open a disposable
# layout copy so saving a session never adds local paths to the tracked file.
view:
	@command -v gtkwave >/dev/null || { echo "Install GTKWave first (Ubuntu: sudo apt-get install gtkwave)." >&2; exit 1; }
	$(PYTHON) -u scripts/check_pipeline.py --seed $(SEED) --sim iverilog --core-only --wave
	cp docs/waves/sum_branch.gtkw sim/sum_branch.gtkw
	gtkwave -6 -r docs/waves/gtkwaverc sim/pipeline.vcd sim/sum_branch.gtkw

# A short side-by-side trace for the four instructions in tests/priority.hex.
priority-wave:
	@mkdir -p sim
	iverilog -g2012 -Wall -s priority_demo -o sim/priority.vvp rtl/*.v docs/waves/priority_demo.v
	vvp sim/priority.vvp
	diff -u docs/priority.csv sim/priority_demo.csv
	@echo "PASS | priority demo | 8 cycles match docs/priority.csv | x2: 26 vs 18, then 0"

view-priority: priority-wave
	@command -v gtkwave >/dev/null || { echo "Install GTKWave first (Ubuntu: sudo apt-get install gtkwave)." >&2; exit 1; }
	cp docs/waves/priority.gtkw sim/priority.gtkw
	gtkwave -6 -r docs/waves/gtkwaverc sim/priority.vcd sim/priority.gtkw

mutation:
	$(PYTHON) -u scripts/check_suite.py $(OPTIONS) --mutations-only

formal:
	@mkdir -p sim
	$(YOSYS) -ql sim/formal.log formal/fetch.ys
	@echo "PASS | fetch transition proof"
	$(YOSYS) -ql sim/decode_proof.log formal/decode.ys
	@echo "PASS | decoder and immediate proof"
	$(YOSYS) -ql sim/execute_proof.log formal/execute.ys
	@echo "PASS | ALU and execute proof"
	$(YOSYS) -ql sim/forwarding_proof.log formal/forwarding.ys
	@echo "PASS | forwarding priority and interlock proof"
	$(YOSYS) -ql sim/control_proof.log formal/control.ys
	@echo "PASS | front-end stall, bubble and redirect proof"

synth:
	@mkdir -p sim
	$(YOSYS) -ql sim/synth.log scripts/synth.ys
	@echo "PASS | generic synthesis with and without forwarding"

check: test mutation formal synth
	@echo "PASS | pipeline regression | IF + ID + CPU + 2 mutations + 5 proofs + synthesis"

clean:
	rm -rf sim
