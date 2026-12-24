# syntax=docker/dockerfile:1

# Nix for the sandbox's platform. Files are only copied out of this stage,
# so building for another platform needs no emulation.
ARG NIX_VERSION
FROM nixos/nix:${NIX_VERSION} AS nix-target

FROM --platform=$BUILDPLATFORM nixos/nix:${NIX_VERSION} AS build
ARG NIX_VERSION
ARG TARGETARCH
# nixpkgs-unstable as of 2026-12-17: devenv 2.4.0, direnv 2.38.2. When changing
# the commit, update `provides` in devenv.yaml.
ARG NIXPKGS_REV=1e69be93f90631933f1b6cb823bc985c152d2575
ENV NIX_CONFIG="experimental-features = nix-command flakes"
COPY --from=nix-target /nix /target/nix

# Collect the packages in a fresh store at /out. `nix copy` also registers them
# in that store's database, which plain file copies would not.
# --max-jobs 0: take everything from the cache, never compile here.
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) system=x86_64-linux ;; \
      arm64) system=aarch64-linux ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    pkgs="github:NixOS/nixpkgs/${NIXPKGS_REV}#legacyPackages.${system}"; \
    devenv=$(nix build --max-jobs 0 --no-link --print-out-paths "$pkgs.devenv^out"); \
    direnv=$(nix build --max-jobs 0 --no-link --print-out-paths "$pkgs.direnv^out"); \
    nix=$(ls -d /target/nix/store/*-nix-"${NIX_VERSION}"); \
    nix=${nix#/target}; \
    mkdir -p /out/nix; \
    nix copy --no-check-sigs --to 'local?root=/out' "$devenv" "$direnv"; \
    nix copy --no-check-sigs --from 'local?root=/target' --to 'local?root=/out' "$nix"; \
    # Garbage collection roots, so that `nix store gc` keeps the tools themselves
    mkdir -p /out/nix/var/nix/gcroots/devenv-kit /out/usr/local/bin; \
    for path in "$nix" "$devenv" "$direnv"; do \
      ln -s "$path" /out/nix/var/nix/gcroots/devenv-kit/; \
    done; \
    for bin in "/target$nix"/bin/*; do \
      ln -s "$nix/bin/${bin##*/}" /out/usr/local/bin/; \
    done; \
    ln -s "$devenv/bin/devenv" "$direnv/bin/direnv" /out/usr/local/bin/; \
    # Single-user installation: the agent user owns the store
    chmod 0755 /out/nix/store; \
    chown -hR 1000:1000 /out/nix

# Not `COPY --chmod` in the final stage: it would apply the file mode to /etc and
# the other parent folders too, and those replace the workload's.
COPY nix.conf scripts/load.bash scripts/setup.sh /src/
RUN install -D -m 0644 /src/nix.conf /out/etc/nix/nix.conf \
 && install -D -m 0644 /src/load.bash /out/usr/local/lib/devenv-kit/load.bash \
 && install -D -m 0755 /src/setup.sh /out/usr/local/lib/devenv-kit/setup.sh

FROM scratch
COPY --from=build /out /
# Appended to the workload's PATH: tools installed with `nix profile install`
ENV PATH=/home/agent/.nix-profile/bin
