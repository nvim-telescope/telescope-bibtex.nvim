DEPDIR ?= .deps
CURL ?= curl -sL --create-dirs

# Nvim whose runtime is used for type checking
NVIM_VERSION ?= stable
EMMYLUA_VERSION ?= 0.25.1
TELESCOPE_REF ?= master

ifeq ($(shell uname -s),Darwin)
    NVIM_ARCH ?= macos-arm64
    LUALS_ARCH ?= darwin-arm64
else
    NVIM_ARCH ?= linux-x86_64
    LUALS_ARCH ?= linux-x64
endif

NVIM := $(DEPDIR)/nvim-$(NVIM_VERSION)
TELESCOPE := $(DEPDIR)/telescope.nvim

.PHONY: nvim
nvim: $(NVIM)

$(NVIM):
	rm -rf $@ $@.tmp
	mkdir -p $@.tmp
	$(CURL) --fail https://github.com/neovim/neovim/releases/download/$(NVIM_VERSION)/nvim-$(NVIM_ARCH).tar.gz \
		| tar -xz --strip-components=1 -C $@.tmp
	mv $@.tmp $@

.PHONY: telescope
telescope: $(TELESCOPE)

$(TELESCOPE):
	git clone --filter=blob:none --depth 1 --branch $(TELESCOPE_REF) \
		https://github.com/nvim-telescope/telescope.nvim $@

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
lint: $(EMMYLUALS) $(NVIM) $(TELESCOPE)
	VIMRUNTIME="$(NVIM)/share/nvim/runtime" $(EMMYLUALS)/emmylua_check --warnings-as-errors .

.PHONY: clean
clean:
	rm -rf $(DEPDIR)
