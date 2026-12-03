#!/bin/sh
# Runs a command with some environment variables set.
#
# Bazel doesn't path map the values of an action's `env`, but it does path map
# command line arguments. So instead of passing environment variables to the
# action, they are passed as arguments to this shim, which exports them and then
# execs the real command.
#
# Usage: env_shim.sh [--env=NAME=VALUE]... -- command [args...]
#
# NOTE: This only uses shell builtins, since the PATH is generally not available.
set -eu

while [ "$#" -gt 0 ]; do
    case "$1" in
        --env=*)
            export "${1#--env=}"
            shift
            ;;
        --)
            shift
            break
            ;;
        *)
            echo "env_shim.sh: unexpected argument: $1" >&2
            exit 1
            ;;
    esac
done

if [ "$#" -eq 0 ]; then
    echo "env_shim.sh: no command given" >&2
    exit 1
fi

exec "$@"
