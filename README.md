# CI Boilerplate

A repository of CI, embedded firmware build, test scripts, and development
tooling for a hardware-oriented project. It provides a set of shell scripts,
Docker development container setup, and workflow helpers for building firmware,
running tests, and generating configuration files.

## Repository overview

- `ci/` - shared CI helper scripts, linting, formatting, and pipeline tools
- `dev-docker/` - Dockerfile and artifacts for the development container
- `scripts/` - main build, test, setup, and utility scripts
- `config.json` - user-defined runtime configuration for build/test helpers

## Prerequisites

- Linux host or WSL
- `bash`, `git`, `docker`, `docker-compose`
- `jq` (required by `scripts/setup.sh`)
- `wget`, `apt` (for container bootstrap and helper installs)

## Local setup

From the repository root:

```bash
./scripts/setup.sh
```

This script performs environment checks, creates local environment files, builds
the Docker development image, and generates test environment data.

## Development container

A development container is available via `dev-docker/Dockerfile` and the
`.devcontainer` setup.

To open the repository in the dev container:

1. Open VS Code in the repository root
2. Run `Dev Containers: Open Folder in Container`
3. Use the container shell to execute repository scripts

Alternatively, launch the image manually:

```bash
./scripts/run-dev-container.sh
```

## Building firmware

Use `scripts/build-fw.sh` to build one or more firmware targets.

```bash
./scripts/build-fw.sh -t <target>
```

Available build targets are defined in `scripts/firmware/fw_list.json`.

To build all firmware targets:

```bash
./scripts/build-fw.sh -t ALL
```

## Building .NET applications

Use `scripts/dotnet/build-exes.sh` to build .NET executable targets for Windows
or Linux.

```bash
./scripts/dotnet/build-exes.sh -t <target> [-c linux|win]
```

Available .NET targets are defined in `scripts/dotnet/exes_list.json`.

## Running tests

The repository uses `scripts/run-tests.sh` to execute serial and parallel test sets.

```bash
./scripts/run-tests.sh -t <test_code>
```

Available test codes are defined in `scripts/test/tests.json`.

Common examples:

```bash
./scripts/run-tests.sh -t ALL-serial
./scripts/run-tests.sh -t ALL-parallel
./scripts/run-tests.sh -t foo
```

## Useful scripts

- `scripts/setup.sh` - initial environment setup
- `scripts/run-dev-container.sh` - launch the development container
- `scripts/build-fw.sh` - firmware build helper
- `scripts/run-tests.sh` - test runner wrapper

## Configuration

- `config.json` contains runtime and build configuration for the project.
- `ci/functions.sh` provides common shell helpers used across scripts.

## Changelog

Changelog generation is configured via `cliff.toml` and follows conventional
commit grouping.

## Notes

- Scripts are designed to run from the repository root
- Many helper scripts assume a Docker-based workflow for target builds and tests
- The dev container installs .NET SDK 10 and PowerShell for .NET-related tooling
