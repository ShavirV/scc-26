.PHONY: lint test check
check: lint test
lint:
	yamllint .
	ansible-lint
	shellcheck $$(find . -name '*.sh' -not -path './.ansible/*')
	ruff check .
	ansible-playbook playbooks/site.yml --syntax-check
test:
	python -m pytest -q
	python bin/hpc bench check
	python bin/hpc sw check
