.PHONY: check

check:
	pnpm run typecheck
	pnpm test
