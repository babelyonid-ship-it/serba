# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::TokenExchange::Audience, feature_category: :system_access do
  let_it_be(:user) { create(:user) }

  describe '.find' do
    it 'finds an audience by name' do
      expect(described_class.find('gitlab-artifact-registry').name).to eq('gitlab-artifact-registry')
    end

    it 'returns nil for an unknown name' do
      expect(described_class.find('gitlab-unknown')).to be_nil
    end
  end

  describe '.names' do
    it 'lists every audience once', :aggregate_failures do
      expect(described_class.names).to include('gitlab-artifact-registry')
      expect(described_class.names).to eq(described_class.names.uniq)
    end
  end

  # Token exchange tokens share the issuer, signing key and token_type with
  # StatelessAccessToken, so a distinct aud is what keeps them out of Rails auth.
  describe '.all' do
    it 'never targets the Rails audience StatelessAccessToken accepts' do
      expect(described_class.all.flat_map(&:audiences))
        .not_to include(::Authn::Tokens::StatelessAccessToken::RAILS_AUDIENCE)
    end
  end

  describe 'gitlab-artifact-registry' do
    subject(:audience) { described_class.find('gitlab-artifact-registry') }

    it 'lasts at most 12 hours' do
      expect(audience.max_ttl).to eq(12.hours.to_i)
    end

    it 'also grants the IAM data access audience' do
      expect(audience.audiences).to eq(%w[gitlab-artifact-registry gitlab-iam-data-access])
    end

    it 'is open to every user and to CI jobs', :aggregate_failures do
      expect(audience.enabled?(user)).to be(true)
      expect(audience.job_token_allowed?).to be(true)
    end

    it 'is open to bots and service accounts' do
      expect(audience.humans_only?).to be(false)
    end
  end

  describe 'gitlab-autoflow' do
    subject(:audience) { described_class.find('gitlab-autoflow') }

    it 'grants no extra audience' do
      expect(audience.audiences).to eq(%w[gitlab-autoflow])
    end

    it 'is closed to CI jobs' do
      expect(audience.job_token_allowed?).to be(false)
    end

    it 'follows token_exchange_autoflow_audience', :aggregate_failures do
      stub_feature_flags(token_exchange_autoflow_audience: false)
      expect(audience.enabled?(user)).to be(false)

      stub_feature_flags(token_exchange_autoflow_audience: user)
      expect(audience.enabled?(user)).to be(true)
    end
  end

  describe 'gitlab-bench-dev' do
    using RSpec::Parameterized::TableSyntax

    subject(:audience) { described_class.find('gitlab-bench-dev') }

    it 'lasts at most 15 minutes' do
      expect(audience.max_ttl).to eq(15.minutes.to_i)
    end

    it 'grants no extra audience' do
      expect(audience.audiences).to eq(%w[gitlab-bench-dev])
    end

    it 'is closed to CI jobs' do
      expect(audience.job_token_allowed?).to be(false)
    end

    where(:env_value, :enabled) do
      nil       | false
      ''        | false
      'false'   | false
      'enabled' | false
      'true'    | true
      '1'       | true
    end

    with_them do
      before do
        stub_env(described_class::BENCH_DEV_AUDIENCE_ENV, env_value)
      end

      it 'is enabled only when the environment variable is set' do
        expect(audience.enabled?(user)).to be(enabled)
      end
    end
  end

  describe '.new' do
    it 'refuses humans_only without a resource' do
      expect { described_class.new(name: 'gitlab-test', max_ttl: 60, humans_only: true) }
        .to raise_error(ArgumentError, 'humans_only needs a resource')
    end
  end

  describe 'Resource#enabled_for?' do
    it 'is true for any record when the resource has no enabled_for' do
      expect(described_class::Resource.new.enabled_for?(build_stubbed(:project))).to be(true)
    end
  end

  describe 'gitlab-repositories' do
    subject(:audience) { described_class.find('gitlab-repositories') }

    it 'lasts at most 15 minutes' do
      expect(audience.max_ttl).to eq(15.minutes.to_i)
    end

    it 'follows repositories_token_exchange', :aggregate_failures do
      stub_feature_flags(repositories_token_exchange: false)
      expect(audience.enabled?(user)).to be(false)

      stub_feature_flags(repositories_token_exchange: user)
      expect(audience.enabled?(user)).to be(true)
    end

    it 'is gated per project by repositories_token_exchange_project', :aggregate_failures do
      project = build_stubbed(:project)

      stub_feature_flags(repositories_token_exchange_project: false)
      expect(audience.resource.enabled_for?(project)).to be(false)

      stub_feature_flags(repositories_token_exchange_project: project)
      expect(audience.resource.enabled_for?(project)).to be(true)
      expect(audience.resource.enabled_for?(build_stubbed(:project))).to be(false)
    end

    it 'is bound to projects, with read and write actions', :aggregate_failures do
      expect(audience.resource.model).to eq(Project)
      expect(audience.resource.actions.keys).to eq(%w[read write])
      expect(audience.resource.default_actions).to eq(%w[read])
    end

    it 'names the repository in its authorization_details' do
      expect(audience.resource.authorization_details).to eq(Authn::TokenExchange::AuthorizationDetails::Repository)
    end

    it 'does not find a project by its path' do
      expect(audience.resource.find_by_full_path('group/project')).to be_nil
    end
  end

  describe 'gitlab-gitregister' do
    subject(:audience) { described_class.find('gitlab-gitregister') }

    it 'is listed' do
      expect(described_class.names).to include('gitlab-gitregister')
    end

    it 'lasts at most 5 minutes' do
      expect(audience.max_ttl).to eq(300)
    end

    it 'is closed to bots and service accounts' do
      expect(audience.humans_only?).to be(true)
    end

    it 'grants no extra audience' do
      expect(audience.audiences).to eq(%w[gitlab-gitregister])
    end

    it 'follows gitregister_token_exchange', :aggregate_failures do
      stub_feature_flags(gitregister_token_exchange: false)
      expect(audience.enabled?(user)).to be(false)

      stub_feature_flags(gitregister_token_exchange: user)
      expect(audience.enabled?(user)).to be(true)
    end

    it 'is gated per project by gitregister_token_exchange_project', :aggregate_failures do
      project = build_stubbed(:project)

      stub_feature_flags(gitregister_token_exchange_project: false)
      expect(audience.resource.enabled_for?(project)).to be(false)

      stub_feature_flags(gitregister_token_exchange_project: project)
      expect(audience.resource.enabled_for?(project)).to be(true)
      expect(audience.resource.enabled_for?(build_stubbed(:project))).to be(false)
    end

    it 'is bound to projects, with the agent transcript abilities', :aggregate_failures do
      expect(audience.resource.model).to eq(Project)
      expect(audience.resource.read_ability).to eq(:read_project)
      expect(audience.resource.global_ability).to eq(:access_git)
      expect(audience.resource.actions).to eq(
        'read' => { ability: :read_agent_transcript, scopes: [] },
        'write' => { ability: :create_agent_transcript, scopes: %i[write_repository] }
      )
      expect(audience.resource.default_actions).to eq(%w[read])
    end

    it 'names the project in its authorization_details' do
      expect(audience.resource.authorization_details).to eq(Authn::TokenExchange::AuthorizationDetails::AgentTranscripts)
    end

    describe 'Resource#find_by_full_path' do
      let_it_be(:group) { create(:group) }
      let_it_be(:project) { create(:project, group: group) }

      it 'finds a project by its path' do
        expect(audience.resource.find_by_full_path(project.full_path)).to eq(project)
      end

      it "follows a renamed project's old path" do
        renamed = create(:project, group: group)
        old_path = renamed.full_path
        renamed.update!(path: "#{renamed.path}-renamed")

        expect(audience.resource.find_by_full_path(old_path)).to eq(renamed)
      end

      it 'does not find a group', :aggregate_failures do
        expect(audience.resource.find_by_full_path(group.full_path)).to be_nil
        expect(audience.resource.find_by_full_path("#{group.full_path}/missing")).to be_nil
      end
    end
  end
end
