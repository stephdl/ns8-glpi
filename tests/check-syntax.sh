#!/bin/bash

#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Check the syntax of the shell, PHP and Python files of the repository.
# The same script runs in CI and on a developer machine before a push.
# Every check runs even after a failure, so one run shows all the problems.

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 1

failed=0
shell_bash=()
shell_sh=()
php_files=()
python_files=()

# Tracked and new files, without the ignored ones and without the deleted ones
while IFS= read -r -d '' file; do
    [ -f "${file}" ] || continue
    kind=""
    first=""
    # Binary files such as images are not scripts
    if [ "$(head -c 2 "${file}")" = "#!" ]; then
        first=$(head -n 1 "${file}")
    fi
    case "${first}" in
        *bash*) kind=bash ;;
        *"/sh" | *"env sh") kind="sh" ;;
        *python3*) kind=python ;;
        *php*) kind=php ;;
    esac
    if [ -z "${kind}" ]; then
        case "${file}" in
            *.sh) kind=bash ;;
            *.py) kind=python ;;
            *.php) kind=php ;;
        esac
    fi
    # A step without a known type would be skipped in silence
    if [ -z "${kind}" ] && [ -x "${file}" ] && [[ "${file}" == imageroot/* ]]; then
        echo "ERROR: ${file} is executable but has no known type"
        failed=1
    fi
    case "${kind}" in
        bash) shell_bash+=("${file}") ;;
        sh) shell_sh+=("${file}") ;;
        python) python_files+=("${file}") ;;
        php) php_files+=("${file}") ;;
    esac
done < <(git ls-files -z --cached --others --exclude-standard)

shell_count=$((${#shell_bash[@]} + ${#shell_sh[@]}))
echo "Files found: shell ${shell_count}, php ${#php_files[@]}, python ${#python_files[@]}"

# A type with no file means the search is broken, not that the code is clean
if [ "${shell_count}" -eq 0 ] || [ "${#php_files[@]}" -eq 0 ] || [ "${#python_files[@]}" -eq 0 ]; then
    echo "ERROR: no file found for one of the types"
    failed=1
fi

for tool in shellcheck php python3; do
    if ! command -v "${tool}" > /dev/null; then
        echo "ERROR: ${tool} is not installed"
        failed=1
    fi
done

if command -v shellcheck > /dev/null; then
    echo "== shellcheck"
    if [ "${#shell_bash[@]}" -gt 0 ]; then
        shellcheck -S warning -s bash "${shell_bash[@]}" || failed=1
    fi
    if [ "${#shell_sh[@]}" -gt 0 ]; then
        shellcheck -S warning -s sh "${shell_sh[@]}" || failed=1
    fi
fi

if command -v php > /dev/null; then
    echo "== php -l"
    for file in "${php_files[@]}"; do
        php -l "${file}" > /dev/null || { echo "ERROR: ${file}"; failed=1; }
    done
fi

if command -v python3 > /dev/null; then
    echo "== python compile"
    # compile() writes no file, unlike py_compile that creates __pycache__
    for file in "${python_files[@]}"; do
        python3 -I -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "${file}" \
            || { echo "ERROR: ${file}"; failed=1; }
    done
fi

if [ "${failed}" -ne 0 ]; then
    echo "Syntax check FAILED"
    exit 1
fi
echo "Syntax check passed"
