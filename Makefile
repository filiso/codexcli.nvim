# Makefile for codexcli.nvim

.PHONY: test lint format check clean install

# Default target
all: check

# Run tests (if we add them later)
test:
	@echo "Running tests..."
	@echo "Tests not implemented yet"

# Lint Lua code (if luacheck is available)
lint:
	@if command -v luacheck >/dev/null 2>&1; then \
		echo "Running luacheck..."; \
		luacheck lua/ plugin/ --config .luacheckrc; \
	else \
		echo "luacheck not found, skipping lint"; \
	fi

# Format code (if stylua is available)
format:
	@if command -v stylua >/dev/null 2>&1; then \
		echo "Formatting with stylua..."; \
		stylua lua/ plugin/; \
	else \
		echo "stylua not found, skipping format"; \
	fi

# Run all checks
check: lint
	@echo "All checks completed"

# Clean temporary files
clean:
	@echo "Cleaning temporary files..."
	@find . -name "*.log" -delete
	@find . -name "*.tmp" -delete
	@find . -name "*~" -delete

# Install development tools (requires npm/cargo)
install-dev-tools:
	@echo "Installing development tools..."
	@if command -v npm >/dev/null 2>&1; then \
		echo "Installing luacheck via npm..."; \
		npm install -g luacheck; \
	fi
	@if command -v cargo >/dev/null 2>&1; then \
		echo "Installing stylua via cargo..."; \
		cargo install stylua; \
	fi

# Help
help:
	@echo "Available targets:"
	@echo "  test     - Run tests"
	@echo "  lint     - Lint Lua code with luacheck"
	@echo "  format   - Format code with stylua"
	@echo "  check    - Run all checks"
	@echo "  clean    - Clean temporary files"
	@echo "  install-dev-tools - Install luacheck and stylua"
	@echo "  help     - Show this help message"