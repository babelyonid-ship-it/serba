# pip: virtualenvs, the wheel cache, the uv cache, and the Poetry and Pipenv caches.

# pip: a virtualenv lists each install as <name>-<version>.dist-info (the name has no dash, since
# dashes are escaped), and pip's wheel cache keeps built wheels as <name>-<version>-<tags>.whl. The
# server normalizes PyPI names, so they are sent as found. `uvx` keeps its virtual environments in the uv cache
# and uv unpacks wheels there, so the uv cache directory is read the same way. Poetry keeps its wheels as
# artifacts/<hash>/<name>-<version>-<tags>.whl and its virtualenvs in virtualenvs/, and Pipenv keeps its
# virtualenvs in WORKON_HOME, so those are read the same way too.
_dfw_c_pip() {
  find "$1" -type d -name '*.dist-info' -prune -print 2>/dev/null | awk '
    { n = split($0, a, "/"); d = a[n]; sub(/\.dist-info$/, "", d)
      i = index(d, "-"); if (i > 1) print "pypi " substr(d, 1, i - 1) " " substr(d, i + 1) }'
  find "$1" -type f -name '*.whl' 2>/dev/null | awk '
    { n = split($0, a, "/"); split(a[n], f, "-"); if (f[1] != "" && f[2] != "") print "pypi " f[1] " " f[2] }'
}

_dfw_c_pip_roots() {
  {
    echo "${PIP_CACHE_DIR:-}"
    echo "${UV_CACHE_DIR:-}"
    echo "${POETRY_CACHE_DIR:-}"
    echo "${POETRY_VIRTUALENVS_PATH:-}"
    echo "${WORKON_HOME:-}"
    for _dfw_c_d in venv .venv .cache/pip .cache/uv .uv-cache .cache/pypoetry .local/share/virtualenvs; do echo "${CI_PROJECT_DIR:-.}/$_dfw_c_d"; done
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_pip() { _dfw_c_emit pip "$(_dfw_c_pip_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} pip"
