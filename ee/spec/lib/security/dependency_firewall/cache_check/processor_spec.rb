# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::CacheCheck::Processor, feature_category: :dependency_firewall do
  let(:config) do
    {
      default: { before_script: ['project setup'] },
      build: { script: ['make'], cache: { paths: ['node_modules/'] } },
      windows: { script: ['make'], tags: ['windows'], cache: { paths: ['node_modules/'] } }
    }
  end

  let(:empty_policy_line) { "_dfw_c_policy_vars=''" }

  subject(:processed) { described_class.new(config, before_script: ['cache check']).perform }

  it 'runs the check before the project default of each script job' do
    expect(processed[:build][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
  end

  it 'adds no after_script' do
    expect(processed[:build]).not_to have_key(:after_script)
  end

  it 'leaves Windows jobs alone' do
    expect(processed[:windows]).not_to have_key(:before_script)
  end

  describe 'which jobs restore a cache' do
    let(:cache) { { paths: ['node_modules/'] } }
    let(:config) do
      {
        default: { before_script: ['project setup'] },
        deploy: { script: ['make'], cache: cache, needs: [{ job: 'build', artifacts: true }] }
      }
    end

    it 'checks a job with a cache' do
      expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
    end

    it 'checks a job with a list of caches' do
      config[:deploy][:cache] = [cache, { paths: ['.m2/'], policy: 'pull' }]

      expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
    end

    it 'checks a job that inherits the default cache' do
      config[:default][:cache] = cache
      config[:deploy].delete(:cache)

      expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
    end

    it 'checks a job that inherits the deprecated top-level cache' do
      config[:cache] = cache
      config[:deploy].delete(:cache)

      expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
    end

    it 'leaves a job alone when it opts out of the top-level cache' do
      config[:cache] = cache
      config[:deploy].delete(:cache)
      config[:deploy][:inherit] = { default: false }

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    it 'leaves a job with an empty cache alone, whatever its artifacts supply' do
      config[:default][:cache] = cache
      config[:deploy][:cache] = []

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    it 'leaves a job with a blank cache alone' do
      config[:deploy][:cache] = {}

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    it 'skips a blank cache and still checks a job whose other cache restores' do
      config[:deploy][:cache] = [{}, cache]

      expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
    end

    it 'leaves a job without a cache alone' do
      config[:deploy].delete(:cache)

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    it 'leaves a job alone when it opts out of the default cache' do
      config[:default][:cache] = cache
      config[:deploy].delete(:cache)
      config[:deploy][:inherit] = { default: false }

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    it 'leaves a job alone when it only saves a cache' do
      config[:deploy][:cache] = cache.merge(policy: 'push')

      expect(processed[:deploy]).not_to have_key(:before_script)
    end

    context 'when the cache policy is a variable' do
      let(:policy_line) { "_dfw_c_policy_vars='CACHE_POLICY'" }

      before do
        config[:deploy][:cache] = cache.merge(policy: '$CACHE_POLICY')
      end

      it 'checks the job and passes the variable name on, whatever the config defines for it' do
        config[:deploy][:variables] = { CACHE_POLICY: 'push' }

        expect(processed[:deploy][:before_script]).to eq([policy_line, 'cache check', 'project setup'])
      end

      it 'reads a variable in braces' do
        config[:deploy][:cache] = cache.merge(policy: '${CACHE_POLICY}')

        expect(processed[:deploy][:before_script]).to eq([policy_line, 'cache check', 'project setup'])
      end

      it 'passes on the variable of each cache and none twice' do
        config[:deploy][:cache] = [
          cache.merge(policy: '$CACHE_POLICY'), { paths: ['.m2/'], policy: '$MAVEN_POLICY' },
          { paths: ['.gradle/'], policy: '$CACHE_POLICY' }, { paths: ['.cache/'], policy: 'push' }
        ]

        expect(processed[:deploy][:before_script].first).to eq("_dfw_c_policy_vars='CACHE_POLICY MAVEN_POLICY'")
      end

      it 'passes on nothing when another cache restores whatever the variable is' do
        config[:deploy][:cache] = [cache.merge(policy: '$CACHE_POLICY'), { paths: ['.m2/'], policy: 'pull' }]

        expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
      end

      it 'passes on nothing when a cache has no policy, which restores' do
        config[:deploy][:cache] = [cache.merge(policy: '$CACHE_POLICY'), { paths: ['.m2/'] }]

        expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
      end

      it 'treats a policy that is not a plain variable reference as one that restores' do
        config[:deploy][:cache] = cache.merge(policy: 'pull-$SUFFIX')

        expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
      end

      it 'treats a policy whose variable name starts with a digit as one that restores' do
        config[:deploy][:cache] = cache.merge(policy: '$1POLICY')

        expect(processed[:deploy][:before_script]).to eq([empty_policy_line, 'cache check', 'project setup'])
      end

      it 'passes the variable of a cache the job inherits from the default' do
        config[:default][:cache] = cache.merge(policy: '$CACHE_POLICY')
        config[:deploy].delete(:cache)

        expect(processed[:deploy][:before_script]).to eq([policy_line, 'cache check', 'project setup'])
      end

      it 'checks the job when a rule turns the push in the config into pull, since the shell decides' do
        config[:variables] = { CACHE_POLICY: 'push' }
        config[:deploy][:rules] = [{ if: '$CI_COMMIT_BRANCH', variables: { CACHE_POLICY: 'pull' } }]

        expect(processed[:deploy][:before_script]).to eq([policy_line, 'cache check', 'project setup'])
      end
    end
  end

  context 'when the job proxy was injected first' do
    before do
      ::Gitlab::Ci::Config::DependencyFirewall::JobProxyProcessor.new(
        config, before_script: ['proxy start'], after_script: ['ci-summary']
      ).perform
    end

    it 'runs the check before the proxy starts, so the check never goes through it' do
      expect(processed[:build][:before_script])
        .to eq([empty_policy_line, 'cache check', 'proxy start', 'project setup'])
    end
  end
end
