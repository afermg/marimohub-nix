{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm_10,
  nodejs-slim_24,
  makeWrapper,
  git,
  cacert,
}:

let
  pnpm = pnpm_10.override { nodejs-slim = nodejs-slim_24; };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "marimohub";
  version = "0.3.0";

  src = fetchFromGitHub {
    owner = "marimo-team";
    repo = "marimohub";
    rev = "31d56cb7d7a5130553f5781107a822363c7345f7";
    hash = "sha256-7cszzrkUIer6rY3tV0/tHS+L7Bm4LFk5lZwO1NT53Lo=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    inherit pnpm;
    fetcherVersion = 4;
    hash = "sha256-IfDblHgbQK+AvkNDlAsFI45nQv5VfFiZe+KYd0X5PGk=";
  };

  nativeBuildInputs = [
    pnpm
    pnpmConfigHook
    nodejs-slim_24
    makeWrapper
    git
    cacert
  ];

  env.CI = "true";

  patches = [ ./patches/runtime-integration.patch ];

  postPatch = ''
    # Upstream currently listens on every interface. Add a downstream knob so the
    # NixOS module can default to loopback when a reverse proxy is used.
    substituteInPlace apps/server/src/index.ts \
      --replace-fail \
        'const server = serve({ fetch: app.fetch, port }, (info) => {' \
        'const hostname = process.env.MARIMOHUB_HOST ?? "0.0.0.0";
    const server = serve({ fetch: app.fetch, port, hostname }, (info) => {'
  '';

  buildPhase = ''
    runHook preBuild

    # pnpmConfigHook deliberately skips lifecycle scripts. This is the root
    # prepare script used by the upstream Docker build.
    pnpm exec vp config
    pnpm exec vp run \
      --filter @marimo-hub/web \
      --filter @marimo-hub/server \
      build

    runHook postBuild
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    pnpm --filter @marimo-hub/auth-oidc test
    pnpm --filter @marimo-hub/client test
    pnpm --filter @marimo-hub/compute-container test
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall

    appDir=$out/lib/marimohub
    mkdir -p "$appDir" "$out/bin" "$out/share/marimohub"
    cp -r apps/server/dist "$appDir/server"
    cp -r packages/web/dist "$out/share/marimohub/public"

    makeWrapper ${lib.getExe nodejs-slim_24} "$out/bin/marimohub" \
      --add-flags "$appDir/server/index.mjs" \
      --set-default NODE_ENV production \
      --set-default MARIMOHUB_STATIC_ROOT "$out/share/marimohub/public" \
      --set-default MARIMOHUB_VERSION "${finalAttrs.version}"

    runHook postInstall
  '';

  meta = {
    description = "Self-hostable platform for storing, managing, and running marimo notebooks";
    homepage = "https://github.com/marimo-team/marimohub";
    license = lib.licenses.asl20;
    mainProgram = "marimohub";
    platforms = lib.platforms.linux;
  };
})
