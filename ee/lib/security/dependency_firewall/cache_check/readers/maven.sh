# Maven: the local repository.

# Maven: <repo>/<group path>/<artifact>/<version>/<file>. A directory counts only if it holds a jar or pom,
# which skips failed lookups (.lastUpdated). The group is the dotted path.
_dfw_c_maven() {
  find "$1" -type f \( -name '*.jar' -o -name '*.pom' \) 2>/dev/null | awk -v r="$1" '
    { p = substr($0, length(r) + 2); n = split(p, a, "/"); if (n < 4) next
      g = a[1]; for (i = 2; i <= n - 3; i++) g = g "." a[i]
      print "maven " g ":" a[n - 2] " " a[n - 1] }'
}

_dfw_c_maven_roots() {
  {
    echo "${MAVEN_REPO_LOCAL:-}"
    printf '%s\n' "${MAVEN_OPTS:-} ${MAVEN_CLI_OPTS:-}" | tr ' ' '\n' | sed -n 's/^-Dmaven\.repo\.local=//p' | tr -d '"'"'"
    echo "${CI_PROJECT_DIR:-.}/.m2/repository"
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_maven() { _dfw_c_emit maven "$(_dfw_c_maven_roots)"; }

_dfw_c_readers="${_dfw_c_readers:-} maven"
