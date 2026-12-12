DEPDIR ?= .deps
CURL ?= curl -sL --create-dirs

# Nvim under test ("test"), set by the CI matrix
NVIM_VERSION ?= nightly
# Nvim running the test harness and the linter ("host")
NVIM_HOST_VERSION := stable
TEST_FILE ?= tests/automated

# telescope.nvim branch to test against (master needs plenary.nvim, next doesn't)
TELESCOPE_REF ?= next
# telescope.nvim branch whose annotations are used by the linter
TELESCOPE_LINT_REF := next

EMMYLUA_VERSION ?= 0.25.1

ifeq ($(OS),Windows_NT)
    NVIM_ARCH ?= win64
    EXE := .exe
else ifeq ($(shell uname -s),Darwin)
    NVIM_ARCH ?= macos-arm64
    LUALS_ARCH ?= darwin-arm64
else
    NVIM_ARCH ?= linux-x86_64
    LUALS_ARCH ?= linux-x64
endif

# Each version is downloaded once to $(DEPDIR)/nvim-<version>: the release build and the test
# harness modules from the same git ref (cached, "make clean" to update).
NVIM_TEST_FILES := assert.lua harness.lua reporter.lua runner.lua testutil.lua \
	client/rpc_stream.lua client/session.lua client/uv_stream.lua \
	functional/testnvim.lua functional/testnvim/exec_lua.lua
comma := ,
space := $(subst ,, )

NVIM := $(DEPDIR)/nvim-$(NVIM_VERSION)
NVIM_BIN := $(NVIM)/bin/nvim$(EXE)
NVIM_HOST := $(DEPDIR)/nvim-$(NVIM_HOST_VERSION)
NVIM_HOST_BIN := $(NVIM_HOST)/bin/nvim$(EXE)

.PHONY: nvim
nvim: $(NVIM_BIN) $(NVIM_HOST_BIN)

# Downloads to a temp dir, renamed after all downloads succeed.
$(DEPDIR)/nvim-%/bin/nvim$(EXE):
	rm -rf $(DEPDIR)/nvim-$* $(DEPDIR)/nvim-$*.tmp
	mkdir -p $(DEPDIR)/nvim-$*.tmp
ifeq ($(OS),Windows_NT)
	$(CURL) --fail https://github.com/neovim/neovim/releases/download/$*/nvim-$(NVIM_ARCH).zip \
		-o $(DEPDIR)/nvim-$*.zip
# Windows' own tar (bsdtar) reads zip files; `unzip` is not always available.
	"$${SYSTEMROOT:-C:/Windows}/System32/tar.exe" -xf $(DEPDIR)/nvim-$*.zip --strip-components=1 \
		-C $(DEPDIR)/nvim-$*.tmp
	rm $(DEPDIR)/nvim-$*.zip
else
	$(CURL) --fail https://github.com/neovim/neovim/releases/download/$*/nvim-$(NVIM_ARCH).tar.gz \
		| tar -xz --strip-components=1 -C $(DEPDIR)/nvim-$*.tmp
endif
	$(CURL) --fail --parallel --output "$(DEPDIR)/nvim-$*.tmp/test/#1" \
		"https://raw.githubusercontent.com/neovim/neovim/$*/test/{$(subst $(space),$(comma),$(strip $(NVIM_TEST_FILES)))}"
	mv $(DEPDIR)/nvim-$*.tmp $(DEPDIR)/nvim-$*

# Plugin dependencies, one checkout per branch (cached, "make clean" to update).
$(DEPDIR)/telescope-%:
	git clone --filter=blob:none --depth 1 --branch $* https://github.com/nvim-telescope/telescope.nvim $@

$(DEPDIR)/plenary.nvim:
	git clone --filter=blob:none --depth 1 https://github.com/nvim-lua/plenary.nvim $@

TELESCOPE := $(DEPDIR)/telescope-$(TELESCOPE_REF)
ifeq ($(TELESCOPE_REF),master)
    PLENARY := $(DEPDIR)/plenary.nvim
endif

.PHONY: deps
deps: $(TELESCOPE) $(PLENARY)

.PHONY: test
# The specs run their code in $(NVIM_BIN) (see tests/sut.lua, tests/helper.lua).
test: $(NVIM_BIN) $(NVIM_HOST_BIN) $(TELESCOPE) $(PLENARY)
	NVIM_LOG_FILE="$(DEPDIR)/nvim.log" NVIM_PRG="$(NVIM_BIN)" \
		TELESCOPE_PATH="$(TELESCOPE)" PLENARY_PATH="$(PLENARY)" \
		"$(NVIM_HOST_BIN)" --clean -l "$(NVIM_HOST)/test/runner.lua" --helper=tests/helper.lua $(TEST_FILE)

EMMYLUALS := $(DEPDIR)/emmylua_check-$(LUALS_ARCH)
EMMYLUALS_TARBALL := $(EMMYLUALS).tar.gz
EMMYLUALS_URL := https://github.com/emmyluals/emmylua-analyzer-rust/releases/download/$(EMMYLUA_VERSION)/$(notdir $(EMMYLUALS_TARBALL))

.PHONY: emmyluals
emmyluals: $(EMMYLUALS)

$(EMMYLUALS):
	$(CURL) $(EMMYLUALS_URL) -o $(EMMYLUALS_TARBALL)
	mkdir $@
	tar -xf $(EMMYLUALS_TARBALL) -C $@
	rm -rf $(EMMYLUALS_TARBALL)

.PHONY: lint
# Checked against the runtime of the host Nvim and the annotations of telescope (see .emmyrc.json).
lint: $(EMMYLUALS) $(NVIM_HOST_BIN) $(DEPDIR)/telescope-$(TELESCOPE_LINT_REF)
	VIMRUNTIME="$(NVIM_HOST)/share/nvim/runtime" $(EMMYLUALS)/emmylua_check --warnings-as-errors .

.PHONY: clean
clean:
	rm -rf $(DEPDIR)
