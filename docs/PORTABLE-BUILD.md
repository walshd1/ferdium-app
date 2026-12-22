# Windows portable build (fork)

This fork adds a first-class Windows portable mode on top of upstream
Ferdium. This page is the build and deployment reference for it.

## Prerequisites

- Node and pnpm exactly as pinned in `package.json` `engines`
  (`nvm install <node version>`, `npm i -g pnpm@<pnpm version>`).
- Recipes packaged once per submodule update:

  ```powershell
  git submodule update --init --recursive
  cd recipes; pnpm install; pnpm package; cd ..
  ```

## Install dependencies with the hoisted layout

electron-builder's dependency collector crashes **silently** (a native stack
overflow, no error output) on pnpm's default symlinked `node_modules` on some
Windows machines. Always install with the hoisted layout on a machine that
builds:

```powershell
pnpm install --config.node-linker=hoisted --config.shamefully-hoist=true
```

A plain `pnpm install` recreates the symlinked layout and the crash.
`scripts/deploy-to-stick.ps1` checks for this and refuses to build on the
wrong layout. Dev workflows (`pnpm dev`, `pnpm start`, `pnpm test`) behave
identically on either layout.

## Build and deploy

Day-to-day (fast, copies only changed files, data folder untouched):

```powershell
.\scripts\deploy-to-stick.ps1 -Destination E:\Ferdium -Build
```

Distributable zip (for seeding a new drive or sharing):

```powershell
.\scripts\deploy-to-stick.ps1 -Zip
# or: pnpm build --win zip --x64 --publish never
```

`--publish never` matters: electron-builder otherwise tries to publish
artifacts itself when it detects a CI-like environment.

## How portable mode works

- The zip ships an empty `FerdiumAppData` folder next to `Ferdium.exe`
  (injected by `build-helpers/embed-portable-marker.js`). That folder is the
  portable-mode marker **and** the data folder: settings, `server.sqlite`
  (services and workspaces), `Partitions` (logins), and `recipes/dev`
  (custom recipes) all live directly inside it.
- On the first portable run with an empty data folder, Ferdium offers to
  import existing data found on the host machine (never modified).
- Portable mode writes nothing persistent to the host: no `ferdium://`
  registry entry, no jump list, no launch-on-startup (including the
  first-run auto-enable), and close means quit by default. A watchdog shuts
  the app down safely if the drive is pulled or fails.
- The `FERDIUM_APPDATA_DIR` environment variable remains the explicit
  override on every platform (also the integration point for a
  PortableApps.com launcher).

## Verifying a build

Help → About Ferdium shows the Git branch and SHA the build was made from.
After deploying, confirm the SHA matches the commit you built.
