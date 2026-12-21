# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe ResetNotesUpdateLimitCreatedByDefault, feature_category: :code_review_workflow do
  let(:application_settings) { table(:application_settings) }
  let(:features) { table(:features) }
  let(:feature_gates) { table(:feature_gates) }

  let(:stored_limit) { 300 }

  let!(:application_setting) do
    application_settings.create!(rate_limits: { 'members_delete_limit' => 60, 'notes_update_limit' => stored_limit })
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
            .to eq({ 'members_delete_limit' => 60, 'notes_update_limit' => 120 })
        end
      end
    end

    context 'when the feature flag was enabled' do
      before do
        features.create!(key: 'notes_update_rate_limit')
        feature_gates.create!(feature_key: 'notes_update_rate_limit', key: 'boolean', value: 'true')
      end

      it 'keeps the stored limit' do
        migrate!

        expect(application_setting.reload.rate_limits)
          .to eq({ 'members_delete_limit' => 60, 'notes_update_limit' => 300 })
      end
    end

    context 'when on GitLab.com after the feature flag was deleted' do
      before do
        allow(Gitlab).to receive(:com_except_jh?).and_return(true)
      end

      it 'keeps the stored limit' do
        migrate!

        expect(application_setting.reload.rate_limits)
          .to eq({ 'members_delete_limit' => 60, 'notes_update_limit' => 300 })
      end
    end
  end
end
