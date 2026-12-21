# Built by build-duo-session-image in .gitlab/ci/duo-session-image.gitlab-ci.yml.
ARG BASE_IMAGE
FROM ${BASE_IMAGE}

# The SRT sandbox's dependencies, for flows with `coding_environment: none`. Those
# flows skip setup_script in agent-config.yml, so without these in the image they
# run unsandboxed. They also miss setup_script's gVisor bwrap patch, so on gVisor
# runners they still run unsandboxed. Keep the packages and the SRT version in step
# with setup_script.
RUN apt-get update -qq \
  && apt-get install -y -qq --no-install-recommends bubblewrap socat ripgrep jq \
  && rm -rf /var/lib/apt/lists/* \
  && npm install -g @anthropic-ai/sandbox-runtime@0.0.77 --ignore-scripts \
  && for c in srt bwrap socat rg jq; do command -v "$c" > /dev/null || { echo "$c is not in PATH after install" >&2; exit 1; }; done

ARG REPOSITORY_URL
ARG COMMIT_SHA

# The branch ref is required: a fetch only offers an alternate's refs as haves, so a
# repository without refs makes every session download the whole history again.
RUN git init --quiet --bare /opt/duo/ref.git \
  && git -C /opt/duo/ref.git fetch --quiet --no-tags "${REPOSITORY_URL}" "${COMMIT_SHA}:refs/heads/master"
