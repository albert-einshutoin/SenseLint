PYTHON ?= python3
SCRATCH ?= $(if $(VERIFY_TMP),$(VERIFY_TMP)/target/spm,.build)
FLAGS = --scratch-path "$(SCRATCH)" --disable-automatic-resolution --jobs 1
CLI = $(SCRATCH)/release/senselint

.PHONY: ci ci-pr ci-plan docs release dist proof compare security

ci: docs
	$(PYTHON) -B -m unittest script.test_plan script.test_stream
	$(PYTHON) -B script/products/contracts.py
	swift test $(FLAGS)
	$(MAKE) release
	$(PYTHON) -B verify.py "$(CLI)"
	$(PYTHON) -B -m research.evidence "$(CLI)"
	$(PYTHON) -B script/package.py "$(CLI)" --check

ci-pr ci-plan:
	@plan=$$($(PYTHON) -B script/plan.py) || plan=ci; \
	case "$$plan" in docs) ;; *) plan=ci ;; esac; \
	echo "make $$plan"; \
	if [ "$@" = ci-pr ]; then $(MAKE) "$$plan"; fi

docs:
	$(PYTHON) -B script/docs.py

release:
	swift build -c release $(FLAGS)

security:
	$(PYTHON) -B -m unittest script.test_stream
	swift test $(FLAGS) --filter 'FactValidationTests|ObservationTests'
	$(MAKE) release
	$(PYTHON) -B verify.py "$(CLI)"

dist: ci
	$(PYTHON) -B script/package.py "$(CLI)"

proof: release
	mkdir -p "$(SCRATCH)/proof/target"
	VERIFY_TMP="$(abspath $(SCRATCH))/proof" $(PYTHON) -B -m research.apply.rules "$(CLI)"

compare:
	mkdir -p "$(SCRATCH)"
	swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library Sources/SenseLint/*.swift research/observation/Probe.swift -o "$(SCRATCH)/observe"
	$(PYTHON) -B -m research.observation.compare "$(SCRATCH)/observe"
