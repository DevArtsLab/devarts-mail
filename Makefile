.PHONY: check

check:
	bash scripts/check-env.sh
	pnpm run typecheck
	pnpm test
