.PHONY: lint test check
check: lint test
lint:
	yamllint .
	ansible-lint
	shellcheck $$(find . \( -name '*.sh' -o -name '*.sbatch' \) -not -path './.ansible/*' -not -path './.venv/*')
	ruff check .
	for p in playbooks/*.yml; do ansible-playbook "$$p" --syntax-check || exit 1; done
test:
	python -m pytest -q
	python bin/hpc bench check
	python bin/hpc sw check
