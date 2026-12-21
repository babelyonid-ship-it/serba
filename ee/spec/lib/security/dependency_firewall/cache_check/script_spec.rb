# frozen_string_literal: true

require 'fast_spec_helper'
require 'zip'

RSpec.describe Security::DependencyFirewall::CacheCheck::Script, :aggregate_failures,
  feature_category: :dependency_firewall do
  let(:directory) { described_class::DIRECTORY }
  let(:work_dir) { Dir.mktmpdir }
  # Cache locations blanked, so the host's own gems and caches (bundle exec sets BUNDLE_PATH) stay out.
  let(:env) do
    %w[BUNDLE_PATH GEM_HOME VIRTUAL_ENV PIP_CACHE_DIR YARN_CACHE_FOLDER GRADLE_USER_HOME MAVEN_REPO_LOCAL MAVEN_OPTS
      GOMODCACHE GOPATH CARGO_HOME POETRY_CACHE_DIR POETRY_VIRTUALENVS_PATH WORKON_HOME UV_CACHE_DIR
      MAVEN_CLI_OPTS].index_with { '' }.merge('HOME' => work_dir, 'CI_PROJECT_DIR' => work_dir)
  end

  after do
    FileUtils.rm_rf(work_dir)
  end

  def write_files(files)
    files.each do |path, content|
      full = File.join(work_dir, path)
      if content.nil?
        FileUtils.mkdir_p(full)
      else
        FileUtils.mkdir_p(File.dirname(full))
        File.binwrite(full, content)
      end
    end
  end

  def run_shell(script)
    Gitlab::Popen.popen(['sh', '-ec', script], work_dir, env)
  end

  describe 'READERS' do
    it 'lists every reader file, so a new reader cannot be left out' do
      files = Dir[File.join(directory, 'readers', '*.sh')].map { |path| File.basename(path, '.sh') }

      expect(described_class::READERS).to match_array(files)
    end

    described_class::READERS.each do |name|
      it "has the #{name} reader define its two functions and register itself once" do
        source = File.read(File.join(directory, 'readers', "#{name}.sh"))

        expect(source).to match(/^_dfw_c_#{name}\(\) \{/)
        expect(source).to match(/^_dfw_c_detect_#{name}\(\)/)
        expect(source.scan(/^_dfw_c_readers=.*\b#{name}"$/).size).to eq(1)
      end
    end
  end

  describe '.library' do
    it 'runs nothing, and registers every reader' do
      output, status = run_shell("#{described_class.library}\necho \"[$_dfw_c_readers]\"")

      expect(status).to eq(0)
      expect(output.delete('[]').split).to eq(described_class::READERS)
    end

    it 'leaves the check itself out, so a hook can write its own' do
      expect(described_class.library).not_to include('_dfw_c_main')
      expect(described_class.library).not_to include('evaluate_cache')
    end

    it 'lists the packages in every cache, which is all a runner hook needs' do
      write_files(
        'node_modules/.package-lock.json' => "{\n  \"packages\": {\n    \"node_modules/lodash\": {\n      " \
          "\"version\": \"4.17.21\"\n    }\n  }\n}\n",
        '.m2/repository/org/example/lib/1.0/lib-1.0.jar' => '',
        'vendor/ruby/ruby/3.2.0/specifications/rack-test-2.1.0.gemspec' => ''
      )

      output, status = run_shell(<<~SH)
        #{described_class.library}
        _dfw_c_dir=$(mktemp -d)
        _dfw_c_list_packages
        cat "$_dfw_c_dir/packages"
        echo "total=$_dfw_c_total skipped=$_dfw_c_skipped"
        rm -rf "$_dfw_c_dir"
      SH

      expect(status).to eq(0)
      expect(output.lines.map(&:chomp)).to eq(
        ['gem rack-test 2.1.0', 'maven org.example:lib 1.0', 'npm lodash 4.17.21', 'total=3 skipped=0'])
    end
  end

  describe '.script' do
    it 'is the library followed by the check' do
      expect(described_class.script).to start_with(described_class.library)
      expect(described_class.script).to end_with(File.read(File.join(directory, 'check.sh')))
    end
  end

  describe '.script in a shell that keeps running' do
    it 'leaves no function or variable behind, whichever readers exist' do
      names = "{ compgen -v; compgen -A function; } | grep -c '^_dfw_c' || true"
      output, status = Gitlab::Popen.popen(['bash', '-c', "#{described_class.script}\n#{names}"], work_dir, env)

      expect(status).to eq(0)
      expect(output.lines.last.to_i).to eq(0)
    end
  end

  describe 'each reader on its own' do
    # Each case: the reader, its fixture files, and the lines it must print for the root.
    # A Yarn Berry cache file: a zip that holds the package under node_modules/@scope/name/, like the real ones.
    berry_zip = ->(*entries) do
      Zip::OutputStream.write_buffer { |zip| entries.each { |entry| zip.put_next_entry(entry) } }.string
    end

    reader_cases = {
      'npm' => {
        files: { 'node_modules/.package-lock.json' => <<~JSON },
          {
            "packages": {
              "node_modules/a/node_modules/b": {
                "version": "1.0.0"
              },
              "node_modules/x-cjs": {
                "name": "x",
                "version": "2.0.0"
              }
            }
          }
        JSON
        root: 'node_modules/.package-lock.json',
        expected: ['npm b 1.0.0', 'npm x 2.0.0']
      },
      'pnpm' => {
        files: {
          'node_modules/.pnpm/lodash@4.17.21/node_modules/lodash/' => nil,
          'node_modules/.pnpm/@scope+pkg@1.0.0/node_modules/@scope/pkg/' => nil,
          'node_modules/.pnpm/react-dom@18.2.0_react@18.2.0/node_modules/react-dom/' => nil,
          'node_modules/.pnpm/lock.yaml' => '',
          'store/v10/index/ab/0123abcd-left-pad@1.3.0.json' => '',
          'store/v10/index/cd/4567ef01-@babel+core@7.0.0.json' => '',
          'store/v10/files/ab/0123abcd' => '',
          'store9/v3/files/5c/8e4c-index.json' => '{"name":"is-odd","version":"3.0.1","files":{}}',
          'store9/v3/files/e0/0fd2-index.json' => '{"name":"@types/node","version":"20.1.0","files":{"a":{}}}',
          'store9/v3/files/aa/bbbb-index.json' => '{"files":{}}',
          'store9/v3/files/aa/cccc' => '{"name":"not-an-index","version":"1.0.0"}',
          'node_modules/.pnpm/lodash@4.17.21/node_modules/lodash/fake-index.json' => '{"name":"fake","version":"9.9.9"}'
        },
        root: '.',
        expected: ['npm @babel/core 7.0.0', 'npm @scope/pkg 1.0.0', 'npm @types/node 20.1.0', 'npm is-odd 3.0.1',
          'npm left-pad 1.3.0', 'npm lodash 4.17.21', 'npm react-dom 18.2.0']
      },
      'maven' => {
        files: { 'repo/org/example/lib/1.0/lib-1.0.jar' => '',
                 'repo/org/example/lib/1.0/lib-1.0.pom.lastUpdated' => '' },
        root: 'repo',
        expected: ['maven org.example:lib 1.0']
      },
      'gradle' => {
        files: { 'files-2.1/com.acme/tool/2.0/abc123/tool-2.0.jar' => '' },
        root: 'files-2.1',
        expected: ['maven com.acme:tool 2.0']
      },
      'pip' => {
        files: { 'venv/lib/Flask-2.0.1.dist-info/' => nil, 'cache/wheels/ab/requests-2.31.0-py3-none-any.whl' => '' },
        root: '.',
        expected: ['pypi Flask 2.0.1', 'pypi requests 2.31.0']
      },
      'yarn' => {
        files: {
          'y/v6/npm-lodash-4.17.21-abcdef0123-integrity/node_modules/lodash/' => nil,
          'y/v6/npm-@typescript-eslint-parser-4.0.0-abcdef0123-integrity/' \
            'node_modules/@typescript-eslint/parser/' => nil,
          'y/left-pad-npm-1.3.0-6382451519-eb835a2e51.zip' => '',
          'y/weird-npm-npm-1.2.3-bbbb123456-10c0.zip' => '',
          'y/abab-npm-2.0.6-2662fba7f0-10c0.zip' => '',
          'y/foo-npm-1.0.0-beta.1-aaaa111111-bbbb222222.zip' => '',
          'y/@babel-helper-string-parser-npm-7.25.9-eade578078-7244b45d8e.zip' =>
            berry_zip.call('node_modules/', 'node_modules/@babel/', 'node_modules/@babel/helper-string-parser/',
              'node_modules/@babel/helper-string-parser/package.json'),
          'y/@scope-bar-npm-1.0.0-cccc333333-dddd444444.zip' => berry_zip.call('node_modules/',
            'node_modules/@other/x/'),
          'y/ms-npm-2.1.3-0382e69409.zip' => '',
          'y/v6/npm-lodash-4.17.21-abcdef0123-integrity/node_modules/lodash/test/evil-9.9.9.tgz' => '',
          'y/v6/npm-lodash-4.17.21-abcdef0123-integrity/node_modules/l/bar-npm-2.0.0-aaaaaaaaaa-bbbbbbbbbb.zip' => '',
          'y/v6/npm-gitdep-1.0.0-abcdef0123/node_modules/gitdep/test/fixtures/evil-9.9.9.tgz' => '',
          'y/v6/npm-gitdep-1.0.0-abcdef0123/node_modules/gitdep/dist/bar-npm-2.0.0-aaaaaaaaaa-bbbbbbbbbb.zip' => '',
          'y/v6/npm-gitdep-1.0.0-abcdef0123/node_modules/gitdep/dist/@x-y-npm-2.0.0-aaaaaaaaaa-bbbbbbbbbb.zip' => '',
          'y/v6/npm-lodash-merge-4.6.2-abcdef0123-integrity/node_modules/lodash.merge/' => nil,
          'y/v6/npm-string-decoder-1.3.0-abcdef0123-integrity/node_modules/string_decoder/' => nil,
          'y/v6/npm-tream-3.3.5-abcdef0123-integrity/node_modules/JSONStream/' => nil,
          'y/v6/npm-@foo-bar-baz-1.0.0-abcdef0123-integrity/node_modules/@foo/bar.baz/' => nil,
          'y/mirror/chalk-5.0.0.tgz' => '',
          'y/mirror/@scope-baz-1.0.0.tgz' => ''
        },
        root: 'y',
        expected: ['npm @typescript-eslint/parser 4.0.0', 'npm left-pad 1.3.0', 'npm lodash 4.17.21',
          'npm lodash.merge 4.6.2', 'npm string_decoder 1.3.0', 'npm JSONStream 3.3.5', 'npm @foo/bar.baz 1.0.0',
          'npm weird-npm 1.2.3', 'npm abab 2.0.6', 'npm foo 1.0.0-beta.1', 'npm @babel/helper-string-parser 7.25.9',
          'npm ms 2.1.3',
          'skipped-scoped-berry-package @scope-bar-npm-1.0.0-cccc333333-dddd444444', 'npm chalk 5.0.0',
          'skipped-scoped-mirror-package @scope-baz-1.0.0']
      },
      'bundler' => {
        files: { 'vendor/ruby/3.2.0/specifications/nokogiri-1.15.0-x86_64-linux.gemspec' => '',
                 'vendor/ruby/3.2.0/specifications/rack-test-2.1.0.gemspec' => '' },
        root: 'vendor',
        expected: ['gem nokogiri 1.15.0', 'gem rack-test 2.1.0']
      },
      'go' => {
        files: {
          'download/github.com/!masterminds/semver/v3/@v/v3.2.1.zip' => '',
          'download/github.com/!masterminds/semver/v3/@v/v3.2.1.mod' => '',
          'download/github.com/!masterminds/semver/v3/@v/v3.2.1.ziphash' => '',
          'download/golang.org/x/text/@v/v0.14.0.zip' => '',
          'download/golang.org/x/text/@v/list' => '',
          'download/example.com/old/@v/v2.0.0+incompatible.zip' => '',
          'download/github.com/!azure/ab-x/v2/@v/v2.0.0-!r!c1.zip' => '',
          'download/example.com/m/@v/v0.0.0-20230101000000-abcdef123456.zip' => '',
          'download/example.com/m/@v/list.zip' => '',
          'download/sumdb/sum.golang.org/lookup/golang.org/x/text@v0.14.0' => ''
        },
        root: 'download',
        expected: ['golang github.com/Masterminds/semver/v3 v3.2.1', 'golang golang.org/x/text v0.14.0',
          'golang example.com/old v2.0.0+incompatible', 'golang github.com/Azure/ab-x/v2 v2.0.0-RC1',
          'golang example.com/m v0.0.0-20230101000000-abcdef123456']
      },
      'cargo' => {
        files: {
          'index.crates.io-1949cf8c6b5b557f/serde_json-1.0.120.crate' => '',
          'index.crates.io-1949cf8c6b5b557f/proc-macro2-1.0.107.crate' => '',
          'index.crates.io-1949cf8c6b5b557f/unicode-ident-1.0.27.crate' => '',
          'index.crates.io-1949cf8c6b5b557f/foo-2.0.0-beta.1.crate' => '',
          'index.crates.io-1949cf8c6b5b557f/bar-1.0.0+build.5.crate' => '',
          'index.crates.io-1949cf8c6b5b557f/notacrate.txt' => ''
        },
        root: '.',
        expected: ['cargo serde_json 1.0.120', 'cargo proc-macro2 1.0.107', 'cargo unicode-ident 1.0.27',
          'cargo foo 2.0.0-beta.1', 'cargo bar 1.0.0+build.5']
      }
    }

    it 'has a case for every reader, so a new reader cannot go untested' do
      expect(reader_cases.keys).to match_array(described_class::READERS)
    end

    {
      '4 spaces' => '    ', 'tabs' => "\t"
    }.each do |label, indent|
      it "lists the npm cache whose lockfile is indented with #{label}" do
        lines = ['{', '"packages": {', '"node_modules/a/node_modules/b": {', '  "version": "1.0.0"', '},',
          '"node_modules/x-cjs": {', '  "name": "x"', '  "version": "2.0.0"', '  "engines": {', '    "node": ">=14"',
          '  }', '}',
          '"node_modules/linked": {', '  "resolved": "pkg", "link": true', '}', '}', '}']
        depth = 0
        text = lines.map do |line|
          depth -= 1 if line.start_with?('}')
          indented = (indent * depth) + line
          depth += 1 if line.end_with?('{')
          indented
        end.join("\n")
        write_files('node_modules/.package-lock.json' => "#{text}\n")

        output, status = run_shell(
          "#{File.read(File.join(directory, 'readers',
            'npm.sh'))}\n_dfw_c_npm '#{File.join(work_dir, 'node_modules/.package-lock.json')}'")

        expect(status).to eq(0)
        expect(output.lines.map(&:chomp).sort).to eq(['npm b 1.0.0', 'npm x 2.0.0'])
      end
    end

    reader_cases.each do |name, example|
      it "lists the #{name} cache" do
        write_files(example[:files])

        output, status = run_shell(
          "#{File.read(File.join(directory, 'readers',
            "#{name}.sh"))}\n_dfw_c_#{name} '#{File.join(work_dir, example[:root])}'")

        expect(status).to eq(0)
        expect(output.lines.map(&:chomp).sort).to eq(example[:expected].sort)
      end
    end
  end

  describe 'cache roots' do
    let(:home_dir) { Dir.mktmpdir }

    after do
      FileUtils.rm_rf(home_dir)
    end

    def list_packages
      output, status = run_shell(<<~SH)
        #{described_class.library}
        _dfw_c_dir=$(mktemp -d)
        _dfw_c_list_packages
        cat "$_dfw_c_dir/packages"
        rm -rf "$_dfw_c_dir"
      SH
      expect(status).to eq(0)
      output.lines.map(&:chomp)
    end

    it 'reads what npx installed in the npm cache of the project' do
      write_files(
        '.npm/_npx/abc123/node_modules/.package-lock.json' => "{\n  \"packages\": {\n    " \
          "\"node_modules/cowsay\": {\n      \"version\": \"1.6.0\"\n    }\n  }\n}\n"
      )

      expect(list_packages).to eq(['npm cowsay 1.6.0'])
    end

    it 'reads the npm cache that npm_config_cache names' do
      write_files(
        'elsewhere/_npx/abc123/node_modules/.package-lock.json' => "{\n  \"packages\": {\n    " \
          "\"node_modules/cowsay\": {\n      \"version\": \"1.6.0\"\n    }\n  }\n}\n"
      )
      env['npm_config_cache'] = File.join(work_dir, 'elsewhere')

      expect(list_packages).to eq(['npm cowsay 1.6.0'])
    end

    it 'reads what uvx installed in the uv cache' do
      write_files('.uv-cache/archive-v0/abc/ruff-0.5.0.dist-info/' => nil)

      expect(list_packages).to eq(['pypi ruff 0.5.0'])
    end

    it 'reads the uv cache that UV_CACHE_DIR names' do
      write_files('uvcache/environments-v2/abc/lib/python3.12/site-packages/ruff-0.5.0.dist-info/' => nil)
      env['UV_CACHE_DIR'] = File.join(work_dir, 'uvcache')

      expect(list_packages).to eq(['pypi ruff 0.5.0'])
    end

    it 'reads the tarballs in the npm cache, which `npm ci --cache .npm --prefer-offline` installs from' do
      entries = [
        '"key":"make-fetch-happen:request-cache:https://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz"',
        '"key":"make-fetch-happen:request-cache:https://registry.npmjs.org/@babel/helper-string-parser/-/' \
          'helper-string-parser-7.25.9.tgz"',
        '"key":"make-fetch-happen:request-cache:https://registry.npmjs.org/left-pad"',
        '"key":"make-fetch-happen:request-cache:https://gitlab.example/api/v4/projects/1/packages/npm/' \
          'private-lib/-/private-lib-2.0.0-beta.1.tgz"'
      ]
      lines = entries.map { |key| "abc123\t{#{key},\"integrity\":\"sha512-x\",\"time\":1,\"size\":1}" }
      deleted = '"key":"make-fetch-happen:request-cache:https://registry.npmjs.org/gone/-/gone-9.9.9.tgz"'
      lines << "abc123\t{#{deleted},\"integrity\":\"sha512-x\",\"time\":1}"
      lines << "abc123\t{#{deleted},\"integrity\":null,\"time\":2}"
      write_files(
        '.npm/_cacache/index-v5/55/ce/331f' => "#{lines.first(2).join("\n")}\n",
        '.npm/_cacache/index-v5/b8/65/804a' => "#{lines.drop(2).join("\n")}\n",
        '.npm/_cacache/index-v5/c1/22/905b' =>
          "abc123\t{\"key\":\"make-fetch-happen:request-cache:https://gitlab.example/api/v4/projects/1/packages/" \
          "npm/@sc/pkg/-/@sc/pkg-1.0.0.tgz\",\"integrity\":\"sha512-x\"}\n" \
          "abc123\t{\"key\":\"make-fetch-happen:request-cache:https://reg.example/@sc%2fpkg2/-/pkg2-2.0.0.tgz\"," \
          "\"integrity\":\"sha512-x\"}\n"
      )

      expect(list_packages).to match_array(['npm @babel/helper-string-parser 7.25.9', 'npm @sc/pkg 1.0.0',
        'npm @sc/pkg2 2.0.0', 'npm left-pad 1.3.0', 'npm private-lib 2.0.0-beta.1'])
    end

    it 'reads the Go module cache and the Cargo registry cache of the project' do
      write_files(
        '.go/pkg/mod/cache/download/golang.org/x/text/@v/v0.14.0.zip' => '',
        '.cargo/registry/cache/index.crates.io-1949cf8c6b5b557f/itoa-1.0.11.crate' => ''
      )

      expect(list_packages).to match_array(['cargo itoa 1.0.11', 'golang golang.org/x/text v0.14.0'])
    end

    it 'reads the caches that GOMODCACHE and CARGO_HOME name' do
      write_files(
        'gomod/cache/download/golang.org/x/text/@v/v0.14.0.zip' => '',
        'cargohome/registry/cache/index.crates.io-1949cf8c6b5b557f/itoa-1.0.11.crate' => ''
      )
      env['GOMODCACHE'] = File.join(work_dir, 'gomod')
      env['CARGO_HOME'] = File.join(work_dir, 'cargohome')

      expect(list_packages).to match_array(['cargo itoa 1.0.11', 'golang golang.org/x/text v0.14.0'])
    end

    it 'reads the Poetry cache and virtualenvs, and the Pipenv virtualenvs' do
      write_files(
        '.cache/pypoetry/artifacts/0e/9e/1b/fd9e312f/requests-2.32.3-py3-none-any.whl' => '',
        '.cache/pypoetry/artifacts/e0/8e/ba/60a2fba7/charset_normalizer-3.5.3-cp314-cp314-macosx.whl' => '',
        '.cache/pypoetry/virtualenvs/t-pA5CbREe-py3.14/lib/python3.14/site-packages/urllib3-2.6.3.dist-info/' => nil,
        '.local/share/virtualenvs/pipenv-2kzSsMA7/lib/python3.14/site-packages/idna-3.22.dist-info/' => nil
      )

      expect(list_packages).to match_array(['pypi charset_normalizer 3.5.3', 'pypi idna 3.22', 'pypi requests 2.32.3',
        'pypi urllib3 2.6.3'])
    end

    it 'reads the first GOPATH entry' do
      write_files(
        'gopath/pkg/mod/cache/download/golang.org/x/text/@v/v0.14.0.zip' => '',
        'other/pkg/mod/cache/download/golang.org/x/net/@v/v0.20.0.zip' => ''
      )
      env['GOPATH'] = "#{File.join(work_dir, 'gopath')}:#{File.join(work_dir, 'other')}"

      expect(list_packages).to eq(['golang golang.org/x/text v0.14.0'])
    end

    it 'reads the caches that POETRY_CACHE_DIR, POETRY_VIRTUALENVS_PATH and WORKON_HOME name' do
      write_files(
        'poetry-cache/artifacts/0e/9e/1b/fd9e312f/requests-2.32.3-py3-none-any.whl' => '',
        'poetry-venvs/t-pA5CbREe-py3.14/lib/python3.14/site-packages/urllib3-2.6.3.dist-info/' => nil,
        'workon/pipenv-2kzSsMA7/lib/python3.14/site-packages/idna-3.22.dist-info/' => nil
      )
      env['POETRY_CACHE_DIR'] = File.join(work_dir, 'poetry-cache')
      env['POETRY_VIRTUALENVS_PATH'] = File.join(work_dir, 'poetry-venvs')
      env['WORKON_HOME'] = File.join(work_dir, 'workon')

      expect(list_packages).to match_array(['pypi idna 3.22', 'pypi requests 2.32.3', 'pypi urllib3 2.6.3'])
    end

    it 'reads what pnpx installed in the pnpm cache and the store of the project' do
      write_files(
        '.pnpm-cache/dlx/abc/def/node_modules/.pnpm/cowsay@1.6.0/node_modules/cowsay/' => nil,
        '.pnpm-store/v10/index/ab/0123abcd-left-pad@1.3.0.json' => ''
      )

      expect(list_packages).to eq(['npm cowsay 1.6.0', 'npm left-pad 1.3.0'])
    end

    context 'when the packages are outside the project directory' do
      let(:env) { super().merge('HOME' => home_dir) }

      it 'does not read them, since a restored CI cache is always inside it' do
        [
          '.m2/repository/org/example/lib/1.0/lib-1.0.jar',
          '.gradle/caches/modules-2/files-2.1/com.acme/tool/2.0/abc/tool-2.0.jar',
          '.cache/pip/ab/requests-2.31.0-py3-none-any.whl'
        ].each do |path|
          FileUtils.mkdir_p(File.dirname(File.join(home_dir, path)))
          FileUtils.touch(File.join(home_dir, path))
        end
        FileUtils.mkdir_p(
          File.join(home_dir, '.cache/yarn/npm-lodash-4.17.21-abcdef0123-integrity/node_modules/lodash'))

        expect(list_packages).to be_empty
      end

      it 'does not read a cache that a variable in the image points outside the project to' do
        {
          'bundle/ruby/3.2.0/specifications/rack-test-2.1.0.gemspec' => 'BUNDLE_PATH',
          'm2/org/example/lib/1.0/lib-1.0.jar' => 'MAVEN_REPO_LOCAL',
          'gradle/caches/modules-2/files-2.1/com.acme/tool/2.0/abc/tool-2.0.jar' => 'GRADLE_USER_HOME',
          'pip/ab/requests-2.31.0-py3-none-any.whl' => 'PIP_CACHE_DIR',
          'uv/archive-v0/abc/ruff-0.5.0.dist-info/x' => 'UV_CACHE_DIR',
          'pnpm/store/v10/index/ab/0123abcd-left-pad@1.3.0.json' => 'PNPM_HOME',
          'yarn/npm-lodash-4.17.21-abcdef0123-integrity/node_modules/lodash/x' => 'YARN_CACHE_FOLDER',
          'gomod/cache/download/golang.org/x/text/@v/v0.14.0.zip' => 'GOMODCACHE',
          'cargohome/registry/cache/idx/itoa-1.0.11.crate' => 'CARGO_HOME',
          'poetry/artifacts/ab/requests-2.32.3-py3-none-any.whl' => 'POETRY_CACHE_DIR',
          'venvs/pipenv-x/lib/python3.14/site-packages/idna-3.22.dist-info/x' => 'WORKON_HOME',
          'gopath/pkg/mod/cache/download/golang.org/x/text/@v/v0.14.0.zip' => 'GOPATH',
          'pvenvs/t-x/lib/python3.14/site-packages/idna-3.22.dist-info/x' => 'POETRY_VIRTUALENVS_PATH'
        }.each do |path, variable|
          FileUtils.mkdir_p(File.dirname(File.join(home_dir, path)))
          FileUtils.touch(File.join(home_dir, path))
          env[variable] = File.join(home_dir, path.split('/').first)
        end

        expect(list_packages).to be_empty
      end

      it 'does not read an npm cache that resolves outside the project through a symlink or `..`' do
        index = File.join(home_dir, 'npmcache/_cacache/index-v5/55/ce')
        FileUtils.mkdir_p(index)
        File.write(File.join(index, '331f'),
          "abc123\t{\"key\":\"make-fetch-happen:request-cache:https://registry.npmjs.org/left-pad/-/" \
            "left-pad-1.3.0.tgz\",\"integrity\":\"sha512-x\"}\n")
        FileUtils.mkdir_p(File.join(home_dir, 'npmcache/_npx/abc123/node_modules'))
        File.write(File.join(home_dir, 'npmcache/_npx/abc123/node_modules/.package-lock.json'),
          "{\n  \"packages\": {\n    \"node_modules/cowsay\": {\n      \"version\": \"1.6.0\"\n    }\n  }\n}\n")
        FileUtils.ln_s(File.join(home_dir, 'npmcache'), File.join(work_dir, '.npm'))
        env['npm_config_cache'] = File.join(work_dir, '..', File.basename(home_dir), 'npmcache')

        expect(list_packages).to be_empty
      end
    end
  end

  describe 'shell quality' do
    before do
      skip 'shellcheck is not installed' unless system('shellcheck', '--version', out: File::NULL, err: File::NULL)
    end

    def shellcheck(source)
      Tempfile.create(['dfw-cache-check', '.sh']) do |file|
        file.write(source)
        file.flush

        Gitlab::Popen.popen(['shellcheck', '--shell=sh', file.path])
      end
    end

    it 'passes shellcheck as assembled' do
      output, status = shellcheck(described_class.script)

      expect(status).to eq(0), "shellcheck reported issues:\n#{output}"
    end

    described_class::READERS.each do |name|
      it "passes shellcheck for the #{name} reader on its own" do
        output, status = shellcheck(File.read(File.join(described_class::DIRECTORY, 'readers', "#{name}.sh")))

        expect(status).to eq(0), "shellcheck reported issues:\n#{output}"
      end
    end
  end

  describe 'running the check' do
    let(:bin_dir) { Dir.mktmpdir }
    let(:work_dir) { Dir.mktmpdir }
    let(:env) do
      # Cache locations blanked, so the host's own gems and caches (bundle exec sets BUNDLE_PATH) stay out.
      cache_locations = %w[BUNDLE_PATH GEM_HOME VIRTUAL_ENV PIP_CACHE_DIR YARN_CACHE_FOLDER GRADLE_USER_HOME
        GOMODCACHE GOPATH CARGO_HOME POETRY_CACHE_DIR POETRY_VIRTUALENVS_PATH WORKON_HOME UV_CACHE_DIR
        MAVEN_REPO_LOCAL MAVEN_OPTS MAVEN_CLI_OPTS].index_with { '' }

      cache_locations.merge(
        'PATH' => "#{bin_dir}:#{ENV['PATH']}", 'HOME' => work_dir, 'CI_PROJECT_DIR' => work_dir,
        'CI_JOB_ID' => 'spec', 'CI_API_V4_URL' => 'http://gitlab.example/api/v4',
        'CI_PROJECT_ID' => '1', 'CI_JOB_TOKEN' => 'token')
    end

    def stub_curl(body: nil, fail_with: nil, status: 200)
      # Like the real request: the body goes to the -o file, the headers to the -D file, the status to stdout.
      # It reads the config on stdin first, as `curl -K -` does. Without that, the printf that feeds it can hit
      # a closed pipe, and with pipefail that fails the request.
      script = fail_with ? "cat >/dev/null; echo '#{fail_with}' >&2; exit 22" : <<~SH
        cat >/dev/null
        while [ $# -gt 0 ]; do
          case "$1" in -o) out=$2 ;; -D) headers=$2 ;; esac
          shift
        done
        printf 'HTTP/1.1 #{status} X\r\nX-Request-Id: 01SPECREQUESTID\r\n\r\n' >"$headers"
        printf '%s' '#{body}' >"$out"
        printf '%s' '#{status}'
      SH
      File.write(File.join(bin_dir, 'curl'), "#!/bin/sh\n#{script}\n")
      File.chmod(0o755, File.join(bin_dir, 'curl'))
    end

    def write_npm_lockfile
      FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
      File.write(File.join(work_dir, 'node_modules', '.package-lock.json'), <<~JSON)
        {
          "packages": {
            "node_modules/lodash": {
              "version": "4.17.21"
            },
            "node_modules/@scope/pkg": {
              "version": "1.0.0"
            }
          }
        }
      JSON
    end

    def write_cache_files(files)
      files.each do |path, content|
        full = File.join(work_dir, path)
        if content.nil?
          FileUtils.mkdir_p(full)
        else
          FileUtils.mkdir_p(File.dirname(full))
          File.binwrite(full, content)
        end
      end
    end

    def run_cache_check
      # -e like the runner, so a failing command that the script does not guard would end the job.
      Gitlab::Popen.popen(['sh', '-ec', "#{described_class.script}\necho job-continues"], work_dir, env)
    end

    after do
      FileUtils.rm_rf([bin_dir, work_dir])
    end

    # Does not wait, and counts the waits.
    before do
      File.write(File.join(bin_dir, 'sleep'), "#!/bin/sh\necho \"$1\" >>'#{bin_dir}/sleeps'\n")
      File.chmod(0o755, File.join(bin_dir, 'sleep'))
    end

    context 'when the cache policy is in a variable' do
      let(:blocked_body) do
        '{"outcome":"blocked","evaluated":2,"findings":[{"ecosystem":"npm","name":"lodash",' \
          '"version":"4.17.21","outcome":"blocked","reason":"Package lodash violates deny-mit"}]}'
      end

      def run_with_policy(names, variables = {}, shell = %w[sh -ec])
        Gitlab::Popen.popen(
          [*shell, "_dfw_c_policy_vars='#{names}'\n#{described_class.script}\necho job-continues"], work_dir,
          env.merge(variables))
      end

      before do
        write_npm_lockfile
        stub_curl(body: blocked_body)
      end

      it 'skips the check when the variable is push, even when an artifact supplied node_modules' do
        output, status = run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => 'push')

        expect(status).to eq(0)
        expect(output).to eq("job-continues\n")
      end

      it 'says why when debugging' do
        output, = run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => 'push', 'DEPENDENCY_FIREWALL_DEBUG' => 'true')

        expect(output).to include('no cache is restored (the cache policy is push)')
      end

      %w[pull pull-push].each do |policy|
        it "checks the job when the variable is #{policy}" do
          output, status = run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => policy)

          expect(status).to eq(1)
          expect(output).to include('lodash@4.17.21 from the CI cache')
        end
      end

      it 'checks the job when the variable is empty or not set, as Runner restores then' do
        expect(run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => '').second).to eq(1)
        expect(run_with_policy('CACHE_POLICY').second).to eq(1)
      end

      it 'checks the job when a CI variable tries to supply the list of policy variables' do
        output, status = run_with_policy('', '_dfw_c_policy_vars' => 'CACHE_POLICY', 'CACHE_POLICY' => 'push')

        expect(status).to eq(1)
        expect(output).to include('lodash@4.17.21 from the CI cache')
      end

      it 'checks the job when the variable holds something that is not exactly push' do
        expect(run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => 'Push').second).to eq(1)
        expect(run_with_policy('CACHE_POLICY', 'CACHE_POLICY' => 'push ').second).to eq(1)
      end

      it 'skips the check only when every variable is push' do
        both_push = { 'CACHE_POLICY' => 'push', 'MAVEN_POLICY' => 'push' }

        expect(run_with_policy('CACHE_POLICY MAVEN_POLICY', both_push).second).to eq(0)
        expect(run_with_policy('CACHE_POLICY MAVEN_POLICY', both_push.merge('MAVEN_POLICY' => 'pull')).second).to eq(1)
        expect(run_with_policy('CACHE_POLICY MAVEN_POLICY', both_push.merge('CACHE_POLICY' => 'pull')).second).to eq(1)
      end

      it 'does not evaluate a name that is not a variable name, and checks the job' do
        output, status = run_with_policy('X$(touch${IFS}injected)', 'CACHE_POLICY' => 'push')

        expect(status).to eq(1)
        expect(File.exist?(File.join(work_dir, 'injected'))).to be(false)
        expect(output).to include('lodash@4.17.21')
      end

      it 'works the same in bash with the runner\'s strictest options and in dash' do
        [%w[bash -eo pipefail -c], %w[dash -ec]].each do |shell|
          expect(run_with_policy('CACHE_POLICY', { 'CACHE_POLICY' => 'push' }, shell))
            .to eq(["job-continues\n", 0])
          expect(run_with_policy('CACHE_POLICY', { 'CACHE_POLICY' => 'pull' }, shell).second).to eq(1)
        end
      end

      %w[push pull].each do |policy|
        it "leaves no variable or function behind when the policy is #{policy}" do
          names = "{ compgen -v; compgen -A function; } | grep -c '^_dfw_c' || true"
          output, = Gitlab::Popen.popen(
            ['bash', '-c', "_dfw_c_policy_vars='CACHE_POLICY'\n#{described_class.script}\n#{names}"], work_dir,
            env.merge('CACHE_POLICY' => policy))

          expect(output.lines.last.to_i).to eq(0)
        end
      end
    end

    it 'fails the job on a blocked package and names it as coming from the cache' do
      write_npm_lockfile
      stub_curl(body: '{"outcome":"blocked","evaluated":2,"findings":[{"ecosystem":"npm","name":"lodash",' \
                  '"version":"4.17.21","outcome":"blocked","reason":"Package lodash violates deny-mit"}]}')

      output, status = run_cache_check

      expect(status).to eq(1)
      expect(output).to include('lodash@4.17.21 from the CI cache', 'clear the runner cache')
      expect(output).not_to include('job-continues')
    end

    context 'with several package managers in the cache' do
      let(:requests_dir) { File.join(bin_dir, 'requests') }

      before do
        write_npm_lockfile
        jar_dir = File.join(work_dir, '.m2', 'repository', 'org', 'example', 'lib', '1.0')
        FileUtils.mkdir_p(jar_dir)
        FileUtils.touch(File.join(jar_dir, 'lib-1.0.jar'))
        gradle_dir = File.join(work_dir, '.gradle', 'caches', 'modules-2', 'files-2.1', 'com.acme', 'tool', '2.0',
          'h')
        FileUtils.mkdir_p(gradle_dir)
        FileUtils.touch(File.join(gradle_dir, 'tool-2.0.jar'))
        write_cache_files(
          'venv/lib/python3.11/site-packages/Flask-2.0.1.dist-info/' => nil,
          '.cache/pip/wheels/ab/cd/requests-2.31.0-py3-none-any.whl' => '',
          '.yarn-cache/v6/npm-@babel-core-7.0.0-beta.1-abcdef0123-integrity/node_modules/@babel/core/' => nil,
          '.yarn-cache/v6/npm-@typescript-eslint-parser-4.0.0-abcdef0123-integrity/' \
            'node_modules/@typescript-eslint/parser/' => nil,
          '.yarn/cache/left-pad-npm-1.3.0-6382451519-eb835a2e51.zip' => '',
          'vendor/ruby/ruby/3.2.0/specifications/rack-test-2.1.0.gemspec' => '',
          'vendor/ruby/ruby/3.2.0/specifications/nokogiri-1.15.0-x86_64-linux.gemspec' => ''
        )

        # Keeps each request body in its own file, since the requests run in parallel, and blocks only
        # the Maven one.
        FileUtils.mkdir_p(requests_dir)
        File.write(File.join(bin_dir, 'curl'), <<~SH)
          #!/bin/sh
          while [ $# -gt 0 ]; do
            case "$1" in -o) out=$2 ;; -D) headers=$2 ;; --data-binary) body=${2#@} ;; esac
            shift
          done
          cp "$body" '#{requests_dir}'/$$
          if grep -q '"ecosystem":"maven"' "$body"; then
            printf '%s' '{"outcome":"blocked","evaluated":2,"findings":[]}' >"$out"
          else
            printf '%s' '{"outcome":"allowed","evaluated":2,"findings":[]}' >"$out"
          fi
          printf '%s' 200
        SH
        File.chmod(0o755, File.join(bin_dir, 'curl'))
      end

      it 'sends one request per ecosystem and still fails on the one that is blocked' do
        output, status = run_cache_check

        requests = Dir[File.join(requests_dir, '*')].map { |file| Gitlab::Json::SafeParser.parse(File.read(file)) }
        ecosystems = requests.map { |request| request['packages'].pluck('ecosystem').uniq }

        expect(ecosystems).to contain_exactly(['npm'], ['maven'], ['pypi'], ['gem'])
        packages = requests.flat_map { |request| request['packages'] }.map { |pkg| pkg.values_at('name', 'version') }
        expect(packages).to contain_exactly(
          ['lodash', '4.17.21'], ['@scope/pkg', '1.0.0'], ['@babel/core', '7.0.0-beta.1'], ['left-pad', '1.3.0'],
          ['@typescript-eslint/parser', '4.0.0'],
          ['org.example:lib', '1.0'], ['com.acme:tool', '2.0'],
          %w[Flask 2.0.1], %w[requests 2.31.0],
          %w[rack-test 2.1.0], %w[nokogiri 1.15.0]
        )
        expect(status).to eq(1)
        expect(output).to include('checked 11 of 11 packages')
        expect(output).not_to include('job-continues')
      end
    end

    context 'with the runner\'s strictest shell options' do
      def run_in_bash
        Gitlab::Popen.popen(['bash', '-eo', 'pipefail', '-c', "#{described_class.script}\necho job-continues"],
          work_dir, env)
      end

      it 'lets a job with no cache continue, since a failing glob must not end it' do
        stub_curl(fail_with: 'must not be called')

        output, status = run_in_bash

        expect(status).to eq(0)
        expect(output).to eq("job-continues\n")
      end

      it 'still fails the job on a blocked package' do
        write_npm_lockfile
        stub_curl(body: '{"outcome":"blocked","evaluated":2,"findings":[]}')

        output, status = run_in_bash

        expect(status).to eq(1)
        expect(output).not_to include('job-continues')
      end

      it 'fails open when a tool the script needs is missing' do
        write_npm_lockfile
        stub_curl(body: '{"outcome":"blocked","evaluated":2,"findings":[]}')
        # A PATH that holds the shells and nothing else, so awk and the rest are missing.
        %w[bash sh env cat].each do |tool|
          path = ENV['PATH'].split(':').map { |dir| File.join(dir, tool) }.find { |file| File.executable?(file) }
          FileUtils.ln_s(path, File.join(bin_dir, tool))
        end

        output, status = Gitlab::Popen.popen(
          ['bash', '-eo', 'pipefail', '-c', "#{described_class.script}\necho job-continues"], work_dir,
          env.merge('PATH' => bin_dir))

        expect(status).to eq(0)
        expect(output).to include('were not checked', 'job-continues')
      end
    end

    context 'with cache entries that need care' do
      let(:requests_dir) { File.join(bin_dir, 'requests') }
      let(:count_leaked_names) { "compgen -v | grep -c '^_dfw_c'; compgen -A function | grep -c '^_dfw_c'" }

      before do
        FileUtils.mkdir_p(requests_dir)
        File.write(File.join(bin_dir, 'curl'), <<~SH)
          #!/bin/sh
          echo "$*" >>'#{bin_dir}/argv.log'
          while [ $# -gt 0 ]; do
            case "$1" in -o) out=$2 ;; -D) headers=$2 ;; --data-binary) body=${2#@} ;; esac
            shift
          done
          cp "$body" '#{requests_dir}'/$$
          printf '%s' '{"outcome":"allowed","evaluated":1,"findings":[]}' >"$out"
          printf '%s' 200
        SH
        File.chmod(0o755, File.join(bin_dir, 'curl'))
      end

      def sent_packages
        Dir[File.join(requests_dir, '*')].flat_map { |file| Gitlab::Json::SafeParser.parse(File.read(file))['packages'] }
          .map { |pkg| pkg.values_at('name', 'version') }
      end

      it 'checks an npm alias as the package it points at' do
        FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
        File.write(File.join(work_dir, 'node_modules', '.package-lock.json'), <<~JSON)
          {
            "packages": {
              "node_modules/string-width-cjs": {
                "name": "string-width",
                "version": "4.2.3"
              }
            }
          }
        JSON

        run_cache_check

        expect(sent_packages).to eq([%w[string-width 4.2.3]])
      end

      it 'drops an over-long name and says so, so one bad entry cannot make the server refuse the rest' do
        FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
        File.write(File.join(work_dir, 'node_modules', '.package-lock.json'), <<~JSON)
          {
            "packages": {
              "node_modules/lodash": {
                "version": "4.17.21"
              },
              "node_modules/#{'a' * 300}": {
                "version": "1.0.0"
              }
            }
          }
        JSON

        output, = run_cache_check

        expect(sent_packages).to eq([['lodash', '4.17.21']])
        expect(output).to include('1 entries restored from the CI cache were skipped')
      end

      it 'reads a cache root that is a symlink to a directory inside the project' do
        FileUtils.mkdir_p(File.join(work_dir, 'shared', 'org', 'example', 'lib', '1.0'))
        FileUtils.touch(File.join(work_dir, 'shared', 'org', 'example', 'lib', '1.0', 'lib-1.0.jar'))
        FileUtils.mkdir_p(File.join(work_dir, '.m2'))
        FileUtils.ln_s(File.join(work_dir, 'shared'), File.join(work_dir, '.m2', 'repository'))

        run_cache_check

        expect(sent_packages).to eq([['org.example:lib', '1.0']])
      end

      it 'does not read a cache root that is a symlink to a directory outside the project' do
        real = Dir.mktmpdir
        FileUtils.mkdir_p(File.join(real, 'org', 'example', 'lib', '1.0'))
        FileUtils.touch(File.join(real, 'org', 'example', 'lib', '1.0', 'lib-1.0.jar'))
        FileUtils.mkdir_p(File.join(work_dir, '.m2'))
        FileUtils.ln_s(real, File.join(work_dir, '.m2', 'repository'))

        output, = run_cache_check

        expect(sent_packages).to be_empty
        expect(output).not_to include('org.example')
      ensure
        FileUtils.rm_rf(real)
      end

      it 'reads the dependencies of an npm workspace in the root lockfile' do
        FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
        File.write(File.join(work_dir, 'node_modules', '.package-lock.json'), <<~JSON)
          {
            "packages": {
              "node_modules/app": {
                "resolved": "packages/app",
                "link": true
              },
              "node_modules/lodash": {
                "version": "4.17.21"
              },
              "packages/app": {
                "version": "1.0.0"
              },
              "packages/app/node_modules/left-pad": {
                "version": "1.3.0"
              },
              "packages/app/node_modules/@scope/pkg": {
                "version": "2.0.0"
              }
            }
          }
        JSON

        run_cache_check

        expect(sent_packages).to contain_exactly(%w[lodash 4.17.21], %w[left-pad 1.3.0], %w[@scope/pkg 2.0.0])
      end

      it 'keeps the job token out of the process list' do
        write_npm_lockfile

        run_cache_check

        expect(File.read(File.join(bin_dir, 'argv.log'))).not_to include('token')
      end

      it 'leaves no variables, functions or temporary directories behind' do
        write_npm_lockfile
        # Its own TMPDIR, so a check running in another process is not counted
        scratch_dir = Dir.mktmpdir

        output, = Gitlab::Popen.popen(
          ['bash', '-c', "#{described_class.script}\n#{count_leaked_names}"], work_dir,
          env.merge('TMPDIR' => scratch_dir))

        expect(output.lines.last(2)).to eq(%W[0\n 0\n])
        expect(Dir[File.join(scratch_dir, '*')]).to be_empty
        FileUtils.rm_rf(scratch_dir)
      end
    end

    context 'when the endpoint answers with an error' do
      before do
        write_npm_lockfile
      end

      it 'names the status, the server\'s error code and the request id, and lets the job continue' do
        stub_curl(status: 503,
          body: '{"message":"Could not be completed.","code":"dependency_firewall_evaluation_failed"}')

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(output).to include('HTTP 503, dependency_firewall_evaluation_failed, request id 01SPECREQUESTID',
          'job-continues')
        expect(File.exist?(File.join(bin_dir, 'sleeps'))).to be(false)
      end

      it 'falls back to the server\'s message when there is no code' do
        stub_curl(status: 429, body: '{"message":"Retry later"}')

        output, = run_cache_check

        expect(output).to include('HTTP 429, Retry later, request id 01SPECREQUESTID',
          'WARNING: 2 of 2 packages restored from the CI cache were not evaluated')
      end

      it 'tries a 429 again and uses the answer that follows' do
        write_npm_lockfile
        File.write(File.join(bin_dir, 'curl'), <<~SH)
          #!/bin/sh
          cat >/dev/null
          while [ $# -gt 0 ]; do
            case "$1" in -o) out=$2 ;; -D) headers=$2 ;; esac
            shift
          done
          echo x >>'#{bin_dir}/posts'
          printf 'X-Request-Id: 01SPECREQUESTID\r\n' >"$headers"
          if [ "$(wc -l <'#{bin_dir}/posts')" -lt 3 ]; then
            printf '%s' '{"message":"Retry later"}' >"$out"; printf '%s' 429
          else
            printf '%s' '{"outcome":"allowed","evaluated":2,"findings":[]}' >"$out"; printf '%s' 200
          fi
        SH
        File.chmod(0o755, File.join(bin_dir, 'curl'))

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(File.readlines(File.join(bin_dir, 'posts')).size).to eq(3)
        expect(File.read(File.join(bin_dir, 'sleeps'))).to eq("30\n30\n")
        expect(output).to include('checked 2 of 2 packages')
        expect(output).not_to include('WARNING')
      end

      it 'stops after two more tries when the 429 stays' do
        write_npm_lockfile
        File.write(File.join(bin_dir, 'curl'), <<~SH)
          #!/bin/sh
          cat >/dev/null
          while [ $# -gt 0 ]; do
            case "$1" in -o) out=$2 ;; -D) headers=$2 ;; esac
            shift
          done
          echo x >>'#{bin_dir}/posts'
          printf 'X-Request-Id: 01SPECREQUESTID\r\n' >"$headers"
          printf '%s' '{"message":"Retry later"}' >"$out"; printf '%s' 429
        SH
        File.chmod(0o755, File.join(bin_dir, 'curl'))

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(File.readlines(File.join(bin_dir, 'posts')).size).to eq(3)
        expect(output).to include('HTTP 429, Retry later', 'WARNING: 2 of 2')
      end

      it 'names the request id when a 200 does not hold a verdict, such as a page from a proxy' do
        stub_curl(body: '<html>hi</html>')

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(output).to include('unexpected response (HTTP 200, request id 01SPECREQUESTID)')
      end
    end

    context 'with DEPENDENCY_FIREWALL_DEBUG set to true' do
      let(:env) { super().merge('DEPENDENCY_FIREWALL_DEBUG' => 'true') }

      before do
        write_npm_lockfile
        stub_curl(body: '{"outcome":"allowed","evaluated":2,"findings":[]}')
      end

      it 'prints the caches found, the packages per ecosystem, and each request' do
        output, status = run_cache_check

        expect(status).to eq(0)
        expect(output).to include('(debug): caches found: npm', '(debug): packages per ecosystem: npm=2',
          'HTTP 200', 'request id 01SPECREQUESTID')
      end
    end

    it 'prints no debug lines by default' do
      write_npm_lockfile
      stub_curl(body: '{"outcome":"allowed","evaluated":2,"findings":[]}')

      output, = run_cache_check

      expect(output).not_to include('debug')
    end

    it 'lets the job continue when everything is allowed' do
      write_npm_lockfile
      stub_curl(body: '{"outcome":"allowed","evaluated":2,"findings":[]}')

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(output).to include('checked 2 of 2 packages', 'job-continues')
    end

    it 'lets the job continue on a warned outcome' do
      write_npm_lockfile
      stub_curl(body: '{"outcome":"warned","evaluated":2,"findings":[]}')

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(output).to include('job-continues')
    end

    it 'fails open and says so when the endpoint cannot be reached' do
      write_npm_lockfile
      stub_curl(fail_with: 'curl: (22) The requested URL returned error: 503')

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(output).to include('were not checked', 'checked 0 of 2 packages', 'WARNING: 2 of 2', 'job-continues')
      expect(File.exist?(File.join(bin_dir, 'sleeps'))).to be(false)
    end

    it 'does not retry a transport error that only holds the number 429' do
      write_npm_lockfile
      stub_curl(fail_with: 'curl: (28) Operation timed out after 120001 milliseconds with 429 bytes received')

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(output).to include('with 429 bytes received', 'WARNING: 2 of 2')
      expect(File.exist?(File.join(bin_dir, 'sleeps'))).to be(false)
    end

    it 'prints no warning when every package was checked' do
      write_npm_lockfile
      stub_curl(body: '{"outcome":"allowed","evaluated":2,"findings":[]}')

      output, = run_cache_check

      expect(output).not_to include('WARNING')
    end

    it 'stops sending after a whole wave of four requests failed' do
      FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
      entries = (1..2501).map { |i| %("node_modules/pkg#{i}": {\n      "version": "1.0.0"\n    }) }
      File.write(File.join(work_dir, 'node_modules', '.package-lock.json'),
        %({\n  "packages": {\n    #{entries.join(",\n    ")}\n  }\n}\n))
      counter = File.join(bin_dir, 'requests')
      File.write(File.join(bin_dir, 'curl'),
        "#!/bin/sh\necho x >>#{counter}\necho 'curl: (7) refused' >&2\nexit 7\n")
      File.chmod(0o755, File.join(bin_dir, 'curl'))

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(File.read(counter).lines.size).to eq(4)
      expect(output).to include('checked 0 of 2501 packages', 'WARNING: 2501 of 2501')
    end

    it 'keeps sending after a wave that worked, so a blocked package in a later chunk fails the job' do
      FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
      entries = (1..2501).map { |i| %("node_modules/pkg#{i}": {\n      "version": "1.0.0"\n    }) }
      File.write(File.join(work_dir, 'node_modules', '.package-lock.json'),
        %({\n  "packages": {\n    #{entries.join(",\n    ")}\n  }\n}\n))
      counter = File.join(bin_dir, 'requests')
      File.write(File.join(bin_dir, 'curl'), <<~SH)
        #!/bin/sh
        while [ $# -gt 0 ]; do
          case "$1" in -o) out=$2 ;; -D) headers=$2 ;; --data-binary) body=${2#@} ;; esac
          shift
        done
        echo x >>#{counter}
        if grep -q '"name":"pkg999"' "$body"; then outcome=blocked; else outcome=allowed; fi
        printf '{"outcome":"%s","evaluated":1,"findings":[]}' "$outcome" >"$out"
        printf '%s' 200
      SH
      File.chmod(0o755, File.join(bin_dir, 'curl'))

      output, status = run_cache_check

      expect(status).to eq(1)
      expect(File.read(counter).lines.size).to eq(6)
      expect(output).to include('checked 2501 of 2501 packages')
    end

    it 'starts no new wave after a chunk gave up on a 429' do
      FileUtils.mkdir_p(File.join(work_dir, 'node_modules'))
      entries = (1..2501).map { |i| %("node_modules/pkg#{i}": {\n      "version": "1.0.0"\n    }) }
      File.write(File.join(work_dir, 'node_modules', '.package-lock.json'),
        %({\n  "packages": {\n    #{entries.join(",\n    ")}\n  }\n}\n))
      counter = File.join(bin_dir, 'requests')
      File.write(File.join(bin_dir, 'curl'), <<~SH)
        #!/bin/sh
        while [ $# -gt 0 ]; do
          case "$1" in -o) out=$2 ;; -D) headers=$2 ;; --data-binary) body=${2#@} ;; esac
          shift
        done
        echo x >>#{counter}
        if grep -q '"name":"pkg1","' "$body"; then
          printf '%s' '{"message":"Retry later"}' >"$out"; printf '%s' 429
        else
          printf '%s' '{"outcome":"allowed","evaluated":1,"findings":[]}' >"$out"; printf '%s' 200
        fi
      SH
      File.chmod(0o755, File.join(bin_dir, 'curl'))

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(File.read(counter).lines.size).to eq(6)
      expect(output).to include('checked 1500 of 2501 packages', 'WARNING: 1001 of 2501')
    end

    it 'sends the job token in the config on stdin, and the evaluate_cache URL' do
      write_npm_lockfile
      File.write(File.join(bin_dir, 'curl'), <<~SH)
        #!/bin/sh
        cat >#{bin_dir}/stdin
        printf '%s\\n' "$@" >#{bin_dir}/argv
        while [ $# -gt 0 ]; do
          case "$1" in -o) out=$2 ;; -D) headers=$2 ;; esac
          shift
        done
        printf '%s' '{"outcome":"allowed","evaluated":2,"findings":[]}' >"$out"
        printf '%s' 200
      SH
      File.chmod(0o755, File.join(bin_dir, 'curl'))

      run_cache_check

      expect(File.read(File.join(bin_dir, 'stdin'))).to eq(%(header = "JOB-TOKEN: token"\n))
      argv = File.read(File.join(bin_dir, 'argv')).lines.map(&:chomp)
      expect(argv).to include('http://gitlab.example/api/v4/projects/1/dependency_firewall/evaluate_cache')
      expect(argv).not_to include('--cacert')
      expect(argv.join).not_to include('token')
    end

    it 'trusts the GitLab CA file when the job has one' do
      write_npm_lockfile
      env['CI_SERVER_TLS_CA_FILE'] = '/builds/ca.crt'
      File.write(File.join(bin_dir, 'curl'), <<~SH)
        #!/bin/sh
        printf '%s\\n' "$@" >#{bin_dir}/argv
        while [ $# -gt 0 ]; do
          case "$1" in -o) out=$2 ;; -D) headers=$2 ;; esac
          shift
        done
        printf '%s' '{"outcome":"allowed","evaluated":2,"findings":[]}' >"$out"
        printf '%s' 200
      SH
      File.chmod(0o755, File.join(bin_dir, 'curl'))

      run_cache_check

      expect(File.read(File.join(bin_dir, 'argv')).lines.map(&:chomp)).to include('--cacert', '/builds/ca.crt')
    end

    context 'when only wget is available' do
      let(:tools) do
        %w[awk sort find split wc grep sed tr head tail cat mktemp env mkdir rm date sh]
      end

      let(:env) { super().merge('PATH' => bin_dir) }

      before do
        tools.each do |tool|
          path = ENV['PATH'].split(':').map { |dir| File.join(dir, tool) }.find { |f| File.executable?(f) }
          FileUtils.ln_s(path, File.join(bin_dir, tool))
        end
        write_npm_lockfile
      end

      def stub_wget(status:, body:)
        # GNU wget -S prints the response headers on stderr and writes the body to the -O file.
        File.write(File.join(bin_dir, 'wget'), <<~SH)
          #!/bin/sh
          case "$1" in --help) echo 'GNU Wget 1.25.0'; exit 0 ;; esac
          printf '%s\\n' "$@" >#{bin_dir}/wget-argv
          while [ $# -gt 0 ]; do
            case "$1" in -O) out=$2 ;; esac
            shift
          done
          printf '  HTTP/1.1 #{status} X\n  X-Request-Id: 01SPECWGET\n' >&2
          printf '%s' '#{body}' >"$out"
          #{status == 200 ? 'exit 0' : 'exit 8'}
        SH
        File.chmod(0o755, File.join(bin_dir, 'wget'))
      end

      it 'fails the job on a blocked package' do
        stub_wget(status: 200, body: '{"outcome":"blocked","evaluated":2,"findings":[{"ecosystem":"npm",' \
                                 '"name":"lodash","version":"4.17.21","outcome":"blocked","reason":"deny-mit"}]}')

        output, status = run_cache_check

        expect(status).to eq(1)
        expect(output).to include('lodash@4.17.21 from the CI cache')
      end

      it 'tries each request once, and trusts the GitLab CA file when the job has one' do
        env['CI_SERVER_TLS_CA_FILE'] = '/builds/ca.crt'
        stub_wget(status: 200, body: '{"outcome":"allowed","evaluated":2,"findings":[]}')

        run_cache_check

        expect(File.read(File.join(bin_dir, 'wget-argv')).lines.map(&:chomp))
          .to include('-t', '1', '--ca-certificate=/builds/ca.crt')
      end

      it 'does not send the job token with BusyBox wget, which cannot verify certificates' do
        File.write(File.join(bin_dir, 'wget'),
          "#!/bin/sh\ncase \"$1\" in --help) echo 'BusyBox v1.36.1 multi-call binary.'; exit 0 ;; esac\n" \
            "touch #{bin_dir}/wget-posted\n")
        File.chmod(0o755, File.join(bin_dir, 'wget'))

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(output).to include('BusyBox wget cannot verify the GitLab certificate', 'job-continues')
        expect(File.exist?(File.join(bin_dir, 'wget-posted'))).to be(false)
      end

      it 'names the status line of an error, and lets the job continue' do
        stub_wget(status: 429, body: '{"message":"Retry later"}')

        output, status = run_cache_check

        expect(status).to eq(0)
        expect(output).to include('HTTP/1.1 429', 'WARNING: 2 of 2', 'job-continues')
        expect(File.read(File.join(bin_dir, 'sleeps'))).to eq("30\n30\n")
      end
    end

    it 'sends nothing when the cache holds no packages' do
      stub_curl(fail_with: 'must not be called')

      output, status = run_cache_check

      expect(status).to eq(0)
      expect(output).not_to include('Dependency Firewall')
      expect(output).to include('job-continues')
    end
  end
end
