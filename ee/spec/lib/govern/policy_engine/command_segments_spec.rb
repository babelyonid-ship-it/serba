# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Govern::PolicyEngine::CommandSegments, feature_category: :ai_governance do
  describe '.for' do
    # Expected segments are glab's CommandForms output for the same commands (gitlab-org/cli!4471).
    glab_forms = {
      'npm publish' => ['npm publish'],
      "npm   publish\t--tag next" => ["npm   publish\t--tag next", 'npm publish --tag next'],
      'npm test && npm publish || echo failed' =>
        ['npm test && npm publish || echo failed', 'npm test', 'npm publish', 'echo failed'],
      'make build; cat log | grep error & npm publish' =>
        ['make build; cat log | grep error & npm publish', 'make build', 'cat log', 'grep error', 'npm publish'],
      "npm ci\nnpm publish" => ["npm ci\nnpm publish", 'npm ci', 'npm publish'],
      'cd app && npm publish' => ['cd app && npm publish', 'cd app', 'npm publish'],
      "echo 'a && npm publish'" => ["echo 'a && npm publish'"],
      'git commit -m "fix; npm publish | later"' =>
        ['git commit -m "fix; npm publish | later"', "git commit -m 'fix; npm publish | later'"],
      %q("npm" 'publish') => [%q("npm" 'publish'), 'npm publish'],
      %q(echo "it's; fine") => [%q(echo "it's; fine"), %q(echo 'it'\''s; fine')],
      %q(echo "say \"hi\"" \; npm publish) => [%q(echo "say \"hi\"" \; npm publish),
        %q(echo 'say "hi"' ';' npm publish)],
      %q(echo "a\\b") => [%q(echo "a\\b"), %q(echo 'a\b')],
      "npm \\\npublish" => ["npm \\\npublish", 'npm publish'],
      "npm ci # then publish\nnpm publish" => ["npm ci # then publish\nnpm publish", 'npm ci', 'npm publish'],
      'bash -c "npm publish"' => ['bash -c "npm publish"', "bash -c 'npm publish'", 'npm publish'],
      "bash -c 'npm publish'" => ["bash -c 'npm publish'", 'npm publish'],
      'sh -c "cd app && npm publish"' =>
        ['sh -c "cd app && npm publish"', "sh -c 'cd app && npm publish'", 'cd app && npm publish', 'cd app',
          'npm publish'],
      "bash -euo pipefail -c 'npm publish'" => ["bash -euo pipefail -c 'npm publish'", 'npm publish'],
      "bash -co pipefail 'npm publish'" => ["bash -co pipefail 'npm publish'", 'npm publish'],
      "bash -oo pipefail errexit -c 'npm publish'" => ["bash -oo pipefail errexit -c 'npm publish'", 'npm publish'],
      "bash --rcfile team.rc -c 'npm publish'" => ["bash --rcfile team.rc -c 'npm publish'", 'npm publish'],
      %q(bash -c "sh -c 'npm publish'") =>
        [%q(bash -c "sh -c 'npm publish'"), %q(bash -c 'sh -c '\''npm publish'\'''), "sh -c 'npm publish'",
          'npm publish'],
      'bash deploy.sh' => ['bash deploy.sh'],
      'NODE_ENV=production TOKEN+=x npm publish' => ['NODE_ENV=production TOKEN+=x npm publish', 'npm publish'],
      '--tag=next npm' => ['--tag=next npm'],
      'env -i -u HOME NODE_ENV=production npm publish' =>
        ['env -i -u HOME NODE_ENV=production npm publish', 'npm publish'],
      '/usr/bin/env FOO=1 npm publish' => ['/usr/bin/env FOO=1 npm publish', 'npm publish'],
      'if true; then npm publish; fi' => ['if true; then npm publish; fi', 'true', 'npm publish'],
      'echo "<"& npm publish' => ['echo "<"& npm publish', "echo '<'", 'npm publish'],
      'echo \\>& npm publish' => ['echo \\>& npm publish', "echo '>'", 'npm publish'],
      '' => [''],
      '; && env' => ['; && env'],
      %q($'npm' $'pub\x6cish' $'it\'s\tok') =>
        [%q($'npm' $'pub\x6cish' $'it\'s\tok'), "npm publish 'it'\\''s\tok'"],
      %q($'\u006epm' $'\U00000070ublish') => [%q($'\u006epm' $'\U00000070ublish'), 'npm publish'],
      '$"npm" publish' => ['$"npm" publish', 'npm publish']
    }

    # These check this implementation's behaviour and aren't glab vectors.
    implementation_forms = {
      'echo a#b && npm publish' => ['echo a#b && npm publish', 'echo a#b', 'npm publish'],
      "echo \"a\\\nb\" && npm publish" => ["echo \"a\\\nb\" && npm publish", 'echo ab', 'npm publish'],
      "bash --norc -c 'npm publish'" => ["bash --norc -c 'npm publish'", 'npm publish'],
      "bash -c -- 'npm publish'" => ["bash -c -- 'npm publish'", 'npm publish'],
      "sh -c - 'npm publish'" => ["sh -c - 'npm publish'", 'npm publish'],
      'bash -c' => ['bash -c'],
      'bash -x' => ['bash -x'],
      'env -- npm publish' => ['env -- npm publish', 'npm publish'],
      'env - npm publish' => ['env - npm publish', 'npm publish'],
      'env -i -- NODE_ENV=1 npm publish' => ['env -i -- NODE_ENV=1 npm publish', 'npm publish'],
      'npm test 2>&1 && npm publish' => ['npm test 2>&1 && npm publish', 'npm test 2>&1', 'npm publish'],
      'npm publish &>log' => ['npm publish &>log'],
      'npm publish>log' => ['npm publish>log', 'npm publish >log'],
      'npm publish&>log' => ['npm publish&>log', 'npm publish &>log'],
      'npm publish > log' => ['npm publish > log', 'npm publish >log'],
      'npm publish >"my log"' => ['npm publish >"my log"', "npm publish >'my log'"],
      '2>/dev/null npm publish' => ['2>/dev/null npm publish', 'npm publish'],
      '{fd}>/dev/null npm publish' => ['{fd}>/dev/null npm publish', 'npm publish'],
      '{}>}>}>} npm publish' => ['{}>}>}>} npm publish', 'npm publish'],
      'npm publish {}>}>}' => ['npm publish {}>}>}', 'npm publish {}>} >}'],
      'echo {a} && npm publish' => ['echo {a} && npm publish', 'echo {a}', 'npm publish'],
      "cat <<<'a b' && npm publish" => ["cat <<<'a b' && npm publish", "cat <<<'a b'", 'npm publish'],
      '"2">log npm publish' => ['"2">log npm publish', '2 >log npm publish'],
      "echo a'>'b && npm publish" => ["echo a'>'b && npm publish", "echo 'a>b'", 'npm publish'],
      "echo 'a && npm publish" => ["echo 'a && npm publish", "echo 'a && npm publish'"],
      'echo "a && npm publish' => ['echo "a && npm publish', "echo 'a && npm publish'"],
      'npm publish \\' => ['npm publish \\', 'npm publish'],
      "$'npm' publish" => ["$'npm' publish", 'npm publish'],
      %q(echo $'it\\'s' && env npm publish) => [
        %q(echo $'it\\'s' && env npm publish), %q(echo 'it'\\''s'), 'npm publish'
      ],
      %q($'a\\tb\\qc' && npm publish) => [%q($'a\\tb\\qc' && npm publish), "'a\tb\\qc'", 'npm publish'],
      %q($'np\x6d' publish) => [%q($'np\x6d' publish), 'npm publish'],
      %q($'\156pm' publish) => [%q($'\156pm' publish), 'npm publish'],
      %q($'\xg') => [%q($'\xg'), %q('\xg')],
      %q($'\xc3\xa9\xff' && npm publish) => [%q($'\xc3\xa9\xff' && npm publish), "\u00e9\ufffd", 'npm publish'],
      %q($'\xe3\x80') => [%q($'\xe3\x80'), "\ufffd\ufffd"],
      %q($'\ud800') => [%q($'\ud800'), "\ufffd"],
      %q($'\UFFFFFFFF') => [%q($'\UFFFFFFFF'), "\ufffd"],
      %q($'\777') => [%q($'\777'), %q('\777')],
      "$'\\x00'; npm publish" => ["$'\\x00'; npm publish", "\u0000", 'npm publish'],
      'echo $HOME && npm publish' => ['echo $HOME && npm publish', 'echo $HOME', 'npm publish'],
      "echo $'a && npm publish" => ["echo $'a && npm publish", "echo 'a && npm publish'"]
    }

    glab_forms.merge(implementation_forms).each do |command, segments|
      it "splits #{command.inspect} into #{segments.inspect}" do
        expect(described_class.for(command)).to eq(segments)
      end
    end

    it 'unwraps shells up to three levels deep', :aggregate_failures do
      wrap = ->(levels) { (1..levels).reduce('npm publish') { |script, _| "sh -c #{Shellwords.escape(script)}" } }

      expect(described_class.for(wrap.call(3))).to include('npm publish')
      expect(described_class.for(wrap.call(4))).to include("sh -c 'npm publish'")
      expect(described_class.for(wrap.call(4))).not_to include('npm publish')
    end
  end

  # The policy_8 vectors from glab's testdata, where wrapped commands match once normalised.
  describe 'policy_8 vectors' do
    patterns = [
      '(^|[;&|]\s*)(npm|yarn|pnpm)\s+publish(\s|$)',
      '(^|[;&|]\s*)cargo\s+publish(\s|$)',
      '(^|[;&|]\s*)gem\s+push(\s|$)',
      '(^|[;&|]\s*)twine\s+upload(\s|$)',
      '(^|[;&|]\s*)docker\s+push(\s|$)',
      '(^|[;&|]\s*)docker\s+buildx\s+build\s.*--push(\s|$)',
      '(^|[;&|]\s*)helm\s+push(\s|$)'
    ].map { |pattern| Regexp.new(pattern) }

    {
      'npm publish' => true,
      'npm publish --dry-run' => true,
      'cd packages/ui && pnpm publish' => true,
      'npm test; yarn publish' => true,
      'cargo publish' => true,
      'gem push pkg-1.0.0.gem' => true,
      'twine upload dist/*' => true,
      'docker push registry.example.com/app:1' => true,
      'docker buildx build . --push' => true,
      'helm push chart.tgz oci://registry.example.com/charts' => true,
      'npm install' => false,
      'npm run publish-docs' => false,
      'echo npm publishing' => false,
      'docker pull registry.example.com/app:1' => false,
      'git push origin main' => false,
      'NPM PUBLISH' => false,
      'bash -c "npm publish"' => true,
      'env NODE_ENV=production npm publish' => true
    }.each do |command, matches|
      it "#{matches ? 'matches' : 'does not match'} #{command.inspect} on any segment" do
        segments = described_class.for(command)

        expect(segments.any? { |segment| patterns.any? { |pattern| pattern.match?(segment) } }).to be(matches)
      end
    end
  end
end
