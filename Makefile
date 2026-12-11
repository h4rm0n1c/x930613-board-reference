.DEFAULT_GOAL := help
SHELL := /bin/bash

# Host-only targets. None of them programs hardware, loads a driver or
# touches a PCIe device. See TESTING.md for the separate hardware procedures.

.PHONY: help check docs-check sim test sim-dma-host-pipeline sim-platform-allocation-path sim-platform-control sim-platform-event-cdc sim-platform-events sim-platform-runtime-retirement-event led-build platform-build platform-generate driver-build
help:
	@printf '%s\n' \
	  'check       docs-check + test + sim (host only; no hardware)' \
	  'docs-check  links, writing limits, licence and content checks' \
	  'test        Python host tests' \
	  'sim         every simulation script (Icarus and Verilator)' \
	  'led-build   Quartus compile of the LED bring-up image; never programs' \
	  'platform-build Quartus compile of the PCIe/DDR platform (HIP X0, Gen2 x8); writes build/, never programs' \
	  'platform-generate Qsys generation only; needs Quartus, no fit' \
	  'driver-build compile the lab control driver against installed kernel headers; never loads it' \
	  'Individual simulations: sim-dma-host-pipeline sim-platform-allocation-path sim-platform-control sim-platform-event-cdc sim-platform-events sim-platform-runtime-retirement-event'

check: docs-check test sim

docs-check:
	@python3 tools/check-docs.py
	@python3 tools/check-licensing.py

test:
	@python3 tests/test-platform-bad-page-map.py
	@python3 tests/test-platform-event-host.py
	@python3 tests/test-platform-pcie-reader.py
	@python3 tests/test-platform-qsys.py
	@python3 tests/test-platform-temperature.py
	@python3 tests/test-qsfp-diagnostic-host.py
	@python3 tests/test-qsfp-mmio.py
	@python3 tests/test-temperature-status.py

sim: sim-dma-host-pipeline sim-platform-allocation-path sim-platform-control sim-platform-event-cdc sim-platform-events sim-platform-runtime-retirement-event

sim-dma-host-pipeline:
	@bash scripts/sim-dma-host-pipeline.sh

sim-platform-allocation-path:
	@bash scripts/sim-platform-allocation-path.sh

sim-platform-control:
	@bash scripts/sim-platform-control.sh

sim-platform-event-cdc:
	@bash scripts/sim-platform-event-cdc.sh

sim-platform-events:
	@bash scripts/sim-platform-events.sh

sim-platform-runtime-retirement-event:
	@bash scripts/sim-platform-runtime-retirement-event.sh

led-build:
	@bash scripts/build-led-bringup.sh

platform-build:
	@bash scripts/build-platform.sh

platform-generate:
	@PLATFORM_GENERATE_ONLY=1 bash scripts/build-platform.sh

driver-build:
	@bash scripts/build-platform-driver.sh
