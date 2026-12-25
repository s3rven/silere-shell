# Builds Silere's RPM from this checkout. COPR calls `make -f .copr/Makefile srpm outdir=<dir>` (its "make srpm"
# source method); on a Fedora machine `make -f .copr/Makefile rpm` leaves the package in rpmbuild/RPMS/noarch.
top     := $(shell cd "$(dir $(lastword $(MAKEFILE_LIST)))/.." && pwd)
outdir  ?= $(top)/rpmbuild/SRPMS
work    := $(top)/rpmbuild
release := $(shell sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$(top)/release.json")
# commits past the release tag make a later version: 1.12.0^39.g42fb715. Read when a recipe runs, not when this file
# is parsed, because the tools target is what brings git to COPR's builder
ahead    = $(shell git -c safe.directory='*' -C "$(top)" describe --long --tags --abbrev=7 --match 'v[0-9]*' 2>/dev/null | sed -n 's/^v$(release)-\([0-9][0-9]*\)-\(g[0-9a-f]*\)$$/\1.\2/p')
version  = $(release)$(if $(filter-out 0.%,$(ahead)),^$(ahead))

.PHONY: srpm rpm tools

# COPR's builder starts without git or rpmbuild
tools:
	command -v git >/dev/null 2>&1 && command -v rpmbuild >/dev/null 2>&1 || dnf -y install git-core rpm-build

srpm: tools
	test -n "$(release)"
	mkdir -p "$(work)/SOURCES" "$(work)/SPECS" "$(outdir)"
	git -c safe.directory='*' -C "$(top)" archive --prefix=silere-shell/ -o "$(work)/SOURCES/silere-shell-$(version).tar.gz" HEAD
	sed 's/^Version:.*/Version:        $(version)/' "$(top)/packaging/rpm/silere-shell.spec" > "$(work)/SPECS/silere-shell.spec"
	printf '* %s s3rven <s3rven@users.noreply.github.com> - %s-1\n- See CHANGELOG.md\n' "$$(LC_ALL=C date -u +'%a %b %d %Y')" '$(version)' >> "$(work)/SPECS/silere-shell.spec"
	rpmbuild -bs --define "_topdir $(work)" --define "_srcrpmdir $(outdir)" "$(work)/SPECS/silere-shell.spec"

# earlier builds go first, or the globs here and in the install guide match two versions of the package
rpm:
	rm -f "$(outdir)"/silere-shell-*.src.rpm "$(work)"/RPMS/noarch/silere-shell-*.rpm
	$(MAKE) -f "$(top)/.copr/Makefile" srpm
	rpmbuild --rebuild --define "_topdir $(work)" $(outdir)/silere-shell-*.src.rpm
