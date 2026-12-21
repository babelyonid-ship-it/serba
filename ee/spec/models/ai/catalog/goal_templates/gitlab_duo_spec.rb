# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::GoalTemplates::GitlabDuo, feature_category: :duo_agent_platform do
  let(:resource) { build_stubbed(:issue) }
  let(:earlier_messages) { nil }
  let(:params) do
    {
      source_context: "Issue: https://example.com/issue/1\nTitle: Fix it",
      triggered_by_username: 'arlie',
      thread_visibility: :internal,
      earlier_messages: earlier_messages
    }
  end

  describe '.parts' do
    subject(:parts) do
      described_class.parts(event_type: :mention, resource: resource, user_input: '@GitLabDuo hi', params: params)
    end

    it 'keeps the goal to the comment that mentioned Duo' do
      expect(parts[:goal]).to eq('@GitLabDuo hi')
    end

    it 'says where Duo was mentioned, who asked, and where the reply goes', :aggregate_failures do
      expect(parts[:client_context]).to start_with("Issue: https://example.com/issue/1\nTitle: Fix it\n")
      expect(parts[:client_context]).to include('Requesting user: @arlie')
      expect(parts[:client_context]).to include('Thread visibility: internal')
      expect(parts[:client_context]).to include('Your final response is posted as a reply in this thread.')
      expect(parts[:client_context]).not_to include('<conversation>')
    end

    context 'with earlier messages' do
      let(:earlier_messages) { '<message>before</message>' }

      it 'ends the client context with them' do
        expect(parts[:client_context]).to end_with("<conversation>\n<message>before</message>\n</conversation>")
      end
    end

    context 'with earlier messages that contain a placeholder' do
      let(:earlier_messages) { '%{triggered_by_username}' }

      it 'keeps the placeholder as text' do
        expect(parts[:client_context]).to include("<conversation>\n%{triggered_by_username}\n</conversation>")
      end
    end

    it 'has no goal for other events' do
      expect do
        described_class.parts(event_type: :assign, resource: resource, user_input: '', params: params)
      end.to raise_error(described_class::UnsupportedEventError)
    end
  end

  describe '.resolve' do
    it 'collapses the client context into the goal' do
      goal = described_class.resolve(event_type: :mention, resource: resource, user_input: '@GitLabDuo hi',
        params: params)

      expect(goal).to match(%r{\A<context>\nIssue: .*</context>\n\n@GitLabDuo hi\z}m)
    end
  end
end
