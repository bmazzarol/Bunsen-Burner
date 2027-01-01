# Contributing

## Dev environment

Enter the dev shell from the repository root:

```bash
nix-shell
```

`shell.nix` provides the SDK that `global.json` pins, plus node and git, and
bootstraps on entry: it restores the dotnet tools, wires the husky git hooks
when the repo has them, and runs `npm ci` while `node_modules` is missing.

Two choices inside `shell.nix` are deliberate:

- The 11 SDK comes from a **nixpkgs revision pinned in the file**, not from the
  machine's channel: channels differ between machines, and a channel whose
  `dotnet-sdk_11` lacks the pinned version turns every build into
  `sdk-not-found`.
- The net10 runtime comes from the **machine's channel**, because the pinned
  revision's bundled runtimes demand a newer glibc than some dev machines
  ship. The husky, csharpier and test-host processes are all net10 and bind to
  the channel's runtime.

The SDK is pinned in `global.json` (`11.0.101`, `rollForward: latestPatch`)
because the analysers in these repos are built against Roslyn 5.12: an older
compiler rejects them with `CS9057`, no matter how often you rebuild. CI
installs the `11.0.x` channel, and `latestPatch` keeps local runs on the same
feature band.

Outside the shell, plain `dotnet` fails with the same `sdk-not-found`
deterministically - that is the pin doing its job, not a broken machine.

## Commits

Git hooks run through husky: `pre-commit` formats C#, lints markdown, runs the
tests and builds the docs; `commit-msg` enforces conventional commits. Commit
from inside `nix-shell`, so the tools and the npm dependencies are present.

## Build and test

From a project directory, inside the shell:

```bash
dotnet build --configuration Release      # library, tests, docs, benchmarks
dotnet test                               # all test projects
dotnet test <Project>.Tests/<Project>.Tests.csproj    # one project
dotnet build <Project>.Docs/<Project>.Docs.csproj     # docfx, warnings as errors
```

Docs are built by an MSBuild target in `Common.Docs.props`; there is no
docfx command to invoke yourself.

## Files shared across the managed repos

`global.json`, `shell.nix`, `CONTRIBUTING.md` and the workflow templates are
byte-identical across every managed repository. `ci-sync.sh` propagates the
workflows, hooks and markdownlint config; the rest is replicated by hand: edit
one copy, copy it to the others, and bump the submodule pointers. A difference
between two copies is drift, not customisation.
