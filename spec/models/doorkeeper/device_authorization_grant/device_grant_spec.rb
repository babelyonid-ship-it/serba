# frozen_string_literal: true

require 'spec_helper'
RSpec.describe Doorkeeper::DeviceAuthorizationGrant::DeviceGrant, feature_category: :system_access do
  describe 'associations' do
    it { is_expected.to belong_to(:organization).class_name('Organizations::Organization').optional(false) }
  end

  describe 'grants a user approved' do
    let_it_be(:user) { create(:user) }
    let_it_be(:other_user) { create(:user) }

    let!(:approved) { create(:oauth_device_grant, resource_owner_id: user.id, user_code: nil) }
    let!(:expired) do
      create(:oauth_device_grant, resource_owner_id: user.id, user_code: nil, created_at: 1.hour.ago)
    end

    let!(:pending) { create(:oauth_device_grant) }
    let!(:approved_by_other_user) { create(:oauth_device_grant, resource_owner_id: other_user.id, user_code: nil) }

    shared_examples 'a call that needs a persisted user' do
      using RSpec::Parameterized::TableSyntax

      where(:case_name, :given) do
        'no user'                      | nil
        'a user that is not persisted' | ref(:new_user)
        'a record that is not a user'  | ref(:pending)
      end

      with_them do
        let(:new_user) { build(:user) }

        it 'raises and leaves every grant, the pending ones included', :aggregate_failures do
          expect { call(given) }.to raise_error(ArgumentError, 'user must be a persisted User')
          expect(described_class.count).to eq(4)
        end
      end
    end

    describe '.delete_approved_by' do
      def call(given)
        described_class.delete_approved_by(given)
      end

      it 'deletes the grants the user approved, expired or not, and returns how many', :aggregate_failures do
        expect(call(user)).to eq(2)
        expect(described_class.all).to contain_exactly(pending, approved_by_other_user)
      end

      it 'returns zero when the user approved none' do
        expect(call(create(:user))).to eq(0)
      end

      it 'deletes with one statement' do
        statements = ActiveRecord::QueryRecorder.new { call(user) }.log.grep(/oauth_device_grants/)

        expect(statements).to contain_exactly(a_string_starting_with('DELETE'))
      end

      it 'deletes a grant approved in another organization than the isolated one of the caller' do
        stub_current_data_context(organization: create(:organization, :isolated))

        expect(call(user)).to eq(2)
      end

      it_behaves_like 'a call that needs a persisted user'
    end

    describe '.count_approved_by' do
      def call(given)
        described_class.count_approved_by(given)
      end

      it 'counts the grants the user approved' do
        expect(call(user)).to eq(2)
      end

      it 'counts a grant approved in another organization than the isolated one of the caller' do
        stub_current_data_context(organization: create(:organization, :isolated))

        expect(call(user)).to eq(2)
      end

      it_behaves_like 'a call that needs a persisted user'
    end
  end
end
