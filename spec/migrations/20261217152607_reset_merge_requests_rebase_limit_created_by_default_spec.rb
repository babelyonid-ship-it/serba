# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe ResetMergeRequestsRebaseLimitCreatedByDefault, feature_category: :code_review_workflow do
  using RSpec::Parameterized::TableSyntax

  let(:application_settings) { table(:application_settings) }
  let(:features) { table(:features) }
  let(:feature_gates) { table(:feature_gates) }

  let(:stored_limit) { 30 }

  let!(:application_setting) do
    application_settings.create!(
      rate_limits: { 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => stored_limit }
    )
  end

  describe '#up' do
    context 'when the feature flag was not enabled' do
      it 'removes the stored previous default and keeps other limits' do
        migrate!

        expect(application_setting.reload.rate_limits).to eq({ 'members_delete_limit' => 60 })
      end

      context 'when a different limit is stored' do
        let(:stored_limit) { 120 }

        it 'keeps the stored limit' do
          migrate!

          expect(application_setting.reload.rate_limits)
            .to eq({ 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => 120 })
        end
      end
    end

    context 'when the feature flag has a gate' do
      before do
        features.create!(key: 'merge_requests_rebase_rate_limit')
        feature_gates.create!(feature_key: 'merge_requests_rebase_rate_limit', key: gate_key, value: gate_value)
      end

      where(:gate_key, :gate_value, :expected_rate_limits) do
        'boolean'              | 'true'   | { 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => 30 }
        'percentage_of_actors' | '25'     | { 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => 30 }
        'actors'               | 'User:1' | { 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => 30 }
        'boolean'              | 'false'  | { 'members_delete_limit' => 60 }
        'percentage_of_actors' | '0'      | { 'members_delete_limit' => 60 }
        'percentage_of_time'   | '0'      | { 'members_delete_limit' => 60 }
      end

      with_them do
        it 'removes the stored previous default only when the flag is off for everyone' do
          migrate!

          expect(application_setting.reload.rate_limits).to eq(expected_rate_limits)
        end
      end
    end

    context 'when running on GitLab.com' do
      before do
        allow(Gitlab).to receive(:com_except_jh?).and_return(true)
      end

      it 'keeps the stored limit without a flag gate' do
        migrate!

        expect(application_setting.reload.rate_limits)
          .to eq({ 'members_delete_limit' => 60, 'merge_requests_rebase_limit' => 30 })
      end
    end
  end
end
