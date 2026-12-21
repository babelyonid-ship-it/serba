# frozen_string_literal: true

# NOTE: Do not remove the parentheses from this require statement!
#       They are necessary so it doesn't match the regex in `scripts/run-fast-specs.sh`,
#       and make the "fast" portion of that suite run slow.
require('fast_spec_helper') # NOTE: Do not remove the parentheses from this require statement!
require 'open3'
require 'tmpdir'

# Guards the per-VM git object pool set up by the `pre_get_sources_script` hook in
# .gitlab/ci/git-object-pool.yml, which the root `default:` and the gem templates reference.
RSpec.describe 'CI per-VM git object pool', feature_category: :tooling do
  root = File.expand_path('../..', __dir__)
  # Psych tags are process-global and the CI YAML loader may have registered `!reference`;
  # unregister it while parsing so `!reference [a, b]` loads as a plain array.
  load_config = ->(path) do
    tag = Psych.load_tags.delete('!reference')
    YAML.safe_load_file(path, aliases: true)
  ensure
    Psych.load_tags['!reference'] = tag if tag
  end

  # The *.yml glob skips .erb templates, which are not valid YAML until rendered.
  ci_files = [File.join(root, '.gitlab-ci.yml')] + Dir.glob(File.join(root, '.gitlab/ci/**/*.yml'))
  jobs = ci_files.flat_map do |path|
    config = load_config.call(path)
    next [] unless config.is_a?(Hash)

    relative_path = path.delete_prefix("#{root}/")
    config.filter_map { |name, job| ["#{relative_path}: #{name}", job] if job.is_a?(Hash) }
  end.freeze

  gitlab_ci = load_config.call(File.join(root, '.gitlab-ci.yml')).freeze
  default_hooks = gitlab_ci.dig('default', 'hooks')
  pool_hook_reference = ['.git-object-pool', 'hooks', 'pre_get_sources_script'].freeze
  default_seed_steps = load_config.call(File.join(root, '.gitlab/ci/git-object-pool.yml'))
    .dig('.git-object-pool', 'hooks', 'pre_get_sources_script')
  default_seed_script = default_seed_steps.join("\n")
  # The hook seeds `$GLCI_GIT_OBJECT_POOL_DIR<path>`; capture `<path>` to check the
  # alternates file the checkout borrows through names the same pool.
  pool_path = default_seed_script[/\bglci_pool="\$GLCI_GIT_OBJECT_POOL_DIR([^"]+)"/, 1]

  # CI YAML `hooks:` only supports `pre_get_sources_script`. `post_get_sources_script` exists
  # only in the runner's config.toml, and GitLab rejects a pipeline that sets it here.
  it 'only uses hook keys that CI YAML supports' do
    expect(default_hooks.keys).to contain_exactly('pre_get_sources_script')
  end

  # The gem child pipelines include only their template, not the root config. The templates
  # start with a `spec:` document for their inputs, the config is the document after it.
  it 'is referenced by the root default and by the gem templates' do
    hooks = %w[gems/gem.gitlab-ci.yml:default gems/gem-pg.gitlab-ci.yml:default].to_h do |entry|
      path, key = entry.split(':')
      tag = Psych.load_tags.delete('!reference')
      config = begin
        YAML.load_stream(File.read(File.join(root, path))).last
      ensure
        Psych.load_tags['!reference'] = tag if tag
      end
      [path, config.dig(key, 'hooks', 'pre_get_sources_script')]
    end
    hooks['.gitlab-ci.yml'] = default_hooks['pre_get_sources_script']

    hooks.each do |path, steps|
      expect(steps).to include(pool_hook_reference), "#{path} does not reference the object pool hook"
    end
  end

  # Runners serve many projects, so they only say where pools live; the pool's name, and the
  # alternate git borrows through, belong to this project. The runner's `git init --template`
  # copies the alternates file into the checkout's .git only.
  it 'borrows from the pool the hook seeds' do
    expect(pool_path).to eq('$CI_PROJECT_DIR/.git')
    expect(default_seed_script)
      .to match(%r{_template_alternates="\$\{RUNNER_TEMP_PROJECT_DIR[^"]*/git-template/objects/info/alternates"})
      .and match(%r{"\$glci_pool/objects"\s*>\s*"\$glci_pool_template_alternates"})
  end

  # A fetch-strategy job's template directory outlives the job on a VM, and an uploaded .git
  # must not borrow.
  it 'clears a stale alternates file and honours the opt-out before attaching' do
    write_at = default_seed_script.index('> "$glci_pool_template_alternates"')

    expect(default_seed_script.index('rm -f "$glci_pool_template_alternates"')).to be < write_at
    expect(default_seed_script.index('"$GLCI_GIT_OBJECT_POOL_ATTACH" != "false"')).to be < write_at
  end

  # Some runners mount the pool read-only, so a retry cannot remove it, and attaching it again
  # repeats the fetch that failed on the first attempt.
  context 'when the pool cannot be removed' do
    let(:tmp_dir) { Dir.mktmpdir }
    let(:pools_dir) { File.join(tmp_dir, 'cache', 'git-object-pools') }
    let(:project_dir) { File.join(tmp_dir, 'builds', 'gitlab-org', 'gitlab') }
    let(:pool) { "#{pools_dir}#{project_dir}/.git" }
    let(:template_alternates) { "#{project_dir}.tmp/git-template/objects/info/alternates" }
    let(:base_env) { { 'PATH' => ENV.fetch('PATH'), 'HOME' => tmp_dir, 'GIT_CONFIG_NOSYSTEM' => '1' } }
    let(:hook_env) do
      base_env.merge(
        'GLCI_GIT_OBJECT_POOL_DIR' => pools_dir,
        'CI_PROJECT_DIR' => project_dir,
        'CI_JOB_ID' => '1',
        'GIT_STRATEGY' => 'clone',
        'GLCI_GIT_OBJECT_POOL' => 'false'
      )
    end

    let(:hook_script) do
      step = default_seed_steps.find { |s| s.include?('glci_pool_attempt=') }

      <<~SH
        rm() { case "$*" in *'#{pool}'*) return 1 ;; esac; command rm "$@"; }
        #{step.sub('/cache/?*)', "#{tmp_dir}/cache/?*)")}
      SH
    end

    let(:run_hook) do
      Open3.capture2e(hook_env, 'sh', '-c', hook_script, chdir: tmp_dir, unsetenv_others: true)
    end

    before do
      work = File.join(tmp_dir, 'work')
      git = ->(*args) { system(base_env, 'git', *args, exception: true, unsetenv_others: true, out: File::NULL) }

      git.call('init', '--quiet', work)
      git.call('-C', work, '-c', 'user.name=CI', '-c', 'user.email=ci@example.com',
        'commit', '--quiet', '--allow-empty', '--no-gpg-sign', '-m', 'pool')
      git.call('clone', '--quiet', '--bare', work, pool)
    end

    after do
      FileUtils.rm_rf(tmp_dir)
    end

    it 'attaches the pool on the first get_sources attempt', :aggregate_failures do
      output, status = run_hook

      expect(status).to be_success
      expect(File.read(template_alternates).chomp).to eq("#{pool}/objects")
      expect(output).to include("Git object pool: attaching #{pool}")
    end

    it 'does not attach it again when a get_sources attempt is retried', :aggregate_failures do
      FileUtils.touch(File.join(pools_dir, '.attempt-1'))

      output, status = run_hook

      expect(status).to be_success
      expect(File).not_to exist(template_alternates)
      expect(output).not_to include('Git object pool removed')
      expect(output).to include('Git object pool: not attached on a get_sources retry')
    end
  end

  # The variable applies to every git process in the job, so fixture repositories created by
  # specs would also see the pool, and their short SHAs stop being unique.
  it 'does not attach the pool through GIT_ALTERNATE_OBJECT_DIRECTORIES' do
    offenders = jobs.filter_map { |name, job| name if job['variables']&.key?('GIT_ALTERNATE_OBJECT_DIRECTORIES') }
    offenders << '.gitlab-ci.yml: variables' if gitlab_ci['variables'].key?('GIT_ALTERNATE_OBJECT_DIRECTORIES')

    expect(offenders).to be_empty
  end

  # The pool is an alternate object store, which `git fetch` reads, so none of this needs
  # native `git clone`. Switching the fleet onto it would also resolve the mutable MR merge
  # ref rather than refs/pipelines/<id>: gitlab-org/gitlab-runner#39641.
  it 'leaves the clone strategy to the runner' do
    expect(gitlab_ci['variables'])
      .not_to include('FF_USE_GIT_NATIVE_CLONE', 'FF_USE_GIT_BUNDLE_URIS', 'GIT_CLONE_EXTRA_FLAGS')
  end

  it 'keeps the object pool hook in every job that overrides hooks' do
    references_default = ->(value, *path) { value == ['default', 'hooks', *path] }
    skipped = ['.gitlab-ci.yml: default', '.gitlab/ci/git-object-pool.yml: .git-object-pool']

    offenders = jobs.filter_map do |name, job|
      hooks = job['hooks']
      next if hooks.nil? || skipped.include?(name) || references_default.call(hooks)

      value = hooks.is_a?(Hash) ? hooks['pre_get_sources_script'] : nil
      next if references_default.call(value, 'pre_get_sources_script')

      steps = Array(value)
      next if steps.any? { |step| references_default.call(step, 'pre_get_sources_script') }
      next if steps.include?(pool_hook_reference)

      name unless (default_seed_steps - steps).empty?
    end

    expect(offenders).to be_empty,
      "These jobs override `hooks` without the object pool `pre_get_sources_script` hook " \
        "(job-level hooks replace the default): #{offenders.join(', ')}"
  end

  it 'never uploads a .git that borrows objects from the object pool' do
    global_strategy = gitlab_ci.dig('variables', 'GIT_STRATEGY')
    repo_root_paths = %w[* . ./ .git]
    no_source_strategies = %w[none empty]

    offenders = jobs.filter_map do |name, job|
      paths = Array(job.dig('artifacts', 'paths')).map(&:to_s)
      next unless paths.any? { |path| repo_root_paths.include?(path) || path.start_with?('.git/') }

      variables = job['variables'] || {}
      next if no_source_strategies.include?(variables.fetch('GIT_STRATEGY', global_strategy))

      name unless variables['GLCI_GIT_OBJECT_POOL_ATTACH'] == 'false'
    end

    expect(offenders).to be_empty,
      "These jobs upload .git as an artifact and must set GLCI_GIT_OBJECT_POOL_ATTACH " \
        "to \"false\": #{offenders.join(', ')}"
  end
end
