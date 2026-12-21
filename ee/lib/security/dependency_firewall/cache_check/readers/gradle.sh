# Gradle: the modules cache. It reports Maven coordinates.

# Gradle: <user home>/caches/modules-2/files-2.1/<group>/<artifact>/<version>/<hash>/<file>. Same coordinates as Maven.
_dfw_c_gradle() {
  find "$1" -type f \( -name '*.jar' -o -name '*.pom' \) 2>/dev/null | awk -v r="$1" '
    { p = substr($0, length(r) + 2); if (split(p, a, "/") == 5) print "maven " a[1] ":" a[2] " " a[3] }'
}

_dfw_c_gradle_roots() {
  {
    echo "${GRADLE_USER_HOME:-}"
    echo "${CI_PROJECT_DIR:-.}/.gradle"
  } | sed 's|/*$||' | sort -u
}

_dfw_c_detect_gradle() { _dfw_c_emit gradle "$(_dfw_c_gradle_roots)" /caches/modules-2/files-2.1; }

_dfw_c_readers="${_dfw_c_readers:-} gradle"
