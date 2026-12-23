# Home — build, test, release.  `make help` lists the targets.
#
# One identity (app.env), several flavors (flavors/<name>/): a flavor is the common launcher plus
# its own platform layer, icon and app id. A flavor is buildable once it has a platform.js.
#
#   make ipk                 every buildable flavor
#   make ipk FLAVOR=standalone
SHELL   := /bin/sh
FLAVORS := $(sort $(notdir $(patsubst %/platform.js,%,$(wildcard flavors/*/platform.js))))
FLAVOR  ?= $(FLAVORS)
TAG     ?=

.PHONY: help stage ipk test check manifests release clean

help:
	@echo "make stage      assemble build/<flavor>/ (the app exactly as packaged)"
	@echo "make ipk        dist/<app id>_<version>_all.ipk  (build/unpublished/ for a flavor marked FLAVOR_PUBLISH=no)"
	@echo "make test       off-TV tests on the staged app (navigation bench, editor server, IPK)"
	@echo "make check      syntax + nothing private about to be published"
	@echo "make release    check + test + ipk + Homebrew manifests in dist/   [TAG=v1.2.3]"
	@echo "make clean      remove build/ and dist/"
	@echo "flavors: $(FLAVORS)   (FLAVOR=<name> to pick one)"

stage:
	@for f in $(FLAVOR); do rm -rf "build/$$f" && sh scripts/stage.sh "$$f" "build/$$f" || exit 1; done

ipk: stage
	@for f in $(FLAVOR); do sh scripts/build-ipk.sh "build/$$f" "$$(sh scripts/outdir.sh $$f)" || exit 1; done

test: ipk
	@for f in $(FLAVOR); do \
	  echo "== $$f: navigation bench"; python3 tests/nav/run.py "build/$$f" || exit 1; \
	  echo "== $$f: editor server";    node tests/editor-server/run.js "build/$$f" || exit 1; \
	  echo "== $$f: IPK";              sh tests/ipk/check.sh "build/$$f" "$$(sh scripts/outdir.sh $$f)" || exit 1; \
	done
	@echo "== TV kill switch"; sh tests/scripts/guard.sh 2>/dev/null
	@echo "== release retention"; python3 .github/scripts/test_prune_releases.py

check:
	@sh scripts/check.sh

manifests: ipk
	@for f in $(FLAVOR); do \
	  [ "$$(sh scripts/outdir.sh $$f)" = dist ] || { echo "not published: $$f (FLAVOR_PUBLISH=no in its flavor.env)"; continue; }; \
	  id="$$(sed -n 's/.*"id"[^"]*"\([^"]*\)".*/\1/p' "build/$$f/appinfo.json" | head -n1)"; \
	  v="$$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "build/$$f/appinfo.json" | head -n1)"; \
	  sh scripts/manifest.sh "$$f" "dist/$${id}_$${v}_all.ipk" $(TAG) || exit 1; \
	done

release: clean check test manifests
	@echo "release files:"; ls -l dist

clean:
	rm -rf build dist
