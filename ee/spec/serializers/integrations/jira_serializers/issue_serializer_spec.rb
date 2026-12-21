# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Integrations::JiraSerializers::IssueSerializer, feature_category: :team_planning do
  let_it_be(:project) { create(:project) }
  let_it_be(:jira_integration) { create(:jira_integration, project: project) }

  subject(:serialized_issues) { described_class.new.represent(jira_issues, project: project) }

  describe '#represent' do
    context 'when an empty array is being serialized' do
      let(:jira_issues) { [] }

      it 'returns an empty array' do
        expect(serialized_issues).to eq([])
      end
    end

    context 'when multiple objects are being serialized' do
      let(:jira_issues) do
        [double.as_null_object, double.as_null_object]
      end

      it 'serializes the array of jira issues' do
        expect(serialized_issues.size).to eq(jira_issues.size)
      end
    end
  end
end
