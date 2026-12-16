## Makefile

all:

REPO_USER    := conao3
PACKAGE_NAME := print-debug
REPO_NAME    := print-debug.el

EMACS        ?= emacs
ELS          := $(PACKAGE_NAME).el
EMACS_BATCH  := $(EMACS) -Q --batch

ifneq ($(OFFLINE),1)
EMACS_BATCH  := cask exec $(EMACS_BATCH)
BUILD_DEPS   := .cask
endif

GIT_HOOKS    := pre-commit

##################################################

.PHONY: all git-hook help build test clean

all: git-hook help

git-hook: $(GIT_HOOKS:%=.git/hooks/%)

.git/hooks/%: git-hooks/%
	cp -a $< $@

help:
	$(info )
	$(info Commands)
	$(info ========)
	$(info   - make          # Install git-hook to your local .git folder)
	$(info   - make build    # Compile Elisp files)
	$(info   - make test     # Compile Elisp files and test $(PACKAGE_NAME))
	$(info )
	$(info Cleaning)
	$(info ========)
	$(info   - make clean    # Clean compiled files)
	$(info )
	$(info Tests use Cask by default.)
	$(info Use OFFLINE=1 with Cort and its dependencies on EMACSLOADPATH.)
	$(info See https://github.com/$(REPO_USER)/$(REPO_NAME)#contribution)
	$(info )

##############################

%.elc: %.el $(BUILD_DEPS)
	$(EMACS_BATCH) --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $<

.cask: Cask
	cask install
	touch $@

##############################

build: $(ELS:%.el=%.elc)

test: build
	$(EMACS_BATCH) -L . -l $(PACKAGE_NAME)-tests.el -f cort-test-run

clean:
	rm -rf $(ELS:%.el=%.elc) .cask
