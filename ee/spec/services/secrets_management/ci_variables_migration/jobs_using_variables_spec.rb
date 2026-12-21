# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SecretsManagement::CiVariablesMigration::JobsUsingVariables, feature_category: :secrets_management do
  let(:ci_config) do
    <<~YAML
      .deploy:
        script: deploy --password "${DEPLOY_PASSWORD}"
      deploy_prod:
        extends: .deploy
      sign:
        script: sign --key $API_KEY %API_KEY_2%
      notify:
        script: echo $API_KEY_2
      uses_secret:
        script: echo done
        secrets:
          API_KEY:
            gitlab_secrets_manager:
              name: API_KEY
    YAML
  end

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  subject(:jobs) { described_class.new(project, user).for(%w[DEPLOY_PASSWORD API_KEY API_KEY_2 UNUSED]) }

  before do
    stub_ci_pipeline_yaml_file(ci_config)
  end

  it 'finds the jobs that use each variable, with `extends:` resolved and `secrets:` ignored' do
    expect(jobs).to eq(
      'DEPLOY_PASSWORD' => ['deploy_prod'],
      'API_KEY' => ['sign'],
      'API_KEY_2' => %w[sign notify],
      'UNUSED' => []
    )
  end

  it 'expands the configuration once for the commit and the user', :use_clean_rails_memory_store_caching do
    expect(Gitlab::Ci::Config).to receive(:new).once.and_call_original

    2.times { described_class.new(project, user).for(%w[API_KEY]) }
  end

  it 'returns nil for a timeout, and does not cache it', :use_clean_rails_memory_store_caching do
    expect(Gitlab::Ci::Config).to receive(:new).twice.and_raise(Gitlab::Ci::Config::TimeoutError)

    2.times { expect(described_class.new(project, user).for(%w[API_KEY])).to be_nil }
  end

  context 'when top-level variables reference a variable' do
    let(:ci_config) do
      <<~YAML
        variables:
          AUTH_HEADER: "Bearer $API_KEY"
          CURL_OPTIONS: "--header '$AUTH_HEADER'"
        call:
          script: curl --header "$AUTH_HEADER" https://example.com
        upload:
          script: curl $CURL_OPTIONS https://example.com/upload
        lint:
          script: echo done
        isolated:
          script: curl --header "$AUTH_HEADER" https://example.com
          inherit:
            variables: false
        listed:
          script: curl --header "$AUTH_HEADER" https://example.com
          inherit:
            variables: [AUTH_HEADER]
        not_listed:
          script: curl --header "$AUTH_HEADER" https://example.com
          inherit:
            variables: [CURL_OPTIONS]
        overrides:
          variables:
            AUTH_HEADER: none
          script: curl --header "$AUTH_HEADER" https://example.com
        listed_and_overrides:
          variables:
            AUTH_HEADER: none
          script: curl --header "$AUTH_HEADER" https://example.com
          inherit:
            variables: [AUTH_HEADER]
      YAML
    end

    it 'finds the jobs that inherit and reference them' do
      expect(jobs).to include('API_KEY' => %w[call upload listed])
    end
  end

  context 'when the CI/CD configuration is not valid' do
    using RSpec::Parameterized::TableSyntax

    where(:ci_config) do
      [
        "deploy:\n  script: deploy $API_KEY\n  unknown_keyword: true\n",
        'deploy: ['
      ]
    end

    with_them do
      it 'finds no jobs' do
        expect(jobs).to eq('DEPLOY_PASSWORD' => [], 'API_KEY' => [], 'API_KEY_2' => [], 'UNUSED' => [])
      end
    end
  end

  context 'when the project has no CI/CD configuration' do
    let(:ci_config) { nil }

    it 'finds no jobs' do
      expect(Gitlab::Ci::Config).not_to receive(:new)
      expect(jobs).to eq('DEPLOY_PASSWORD' => [], 'API_KEY' => [], 'API_KEY_2' => [], 'UNUSED' => [])
    end
  end

  context 'when the repository is empty' do
    subject(:jobs) { described_class.new(create(:project, :empty_repo), user).for(['API_KEY']) }

    it 'finds no jobs' do
      expect(jobs).to eq('API_KEY' => [])
    end
  end
end
