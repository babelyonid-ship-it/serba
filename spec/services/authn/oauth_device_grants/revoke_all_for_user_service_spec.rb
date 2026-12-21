# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthDeviceGrants::RevokeAllForUserService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:other_user) { create(:user) }
  let_it_be(:revoked_by) { create(:user) }

  let(:grant_model) { Doorkeeper::DeviceAuthorizationGrant::DeviceGrant }

  subject(:service) { described_class.new(user, revoked_by: revoked_by) }

  def approved_grant(owner)
    create(:oauth_device_grant, resource_owner_id: owner.id, user_code: nil)
  end

  describe '#initialize' do
    using RSpec::Parameterized::TableSyntax

    where(:case_name, :given_user, :given_revoked_by) do
      'no user'                      | nil             | ref(:revoked_by)
      'a user that is not persisted' | ref(:new_user)  | ref(:revoked_by)
      'a record that is not a user'  | ref(:a_grant)   | ref(:revoked_by)
      'no revoking user'             | ref(:user)      | nil
      'a revoking user that is a name' | ref(:user)    | 'root'
      'a revoking user that is not persisted' | ref(:user) | ref(:new_user)
    end

    with_them do
      let(:new_user) { build(:user) }
      let(:a_grant) { create(:oauth_device_grant) }

      it 'refuses it' do
        expect { described_class.new(given_user, revoked_by: given_revoked_by) }
          .to raise_error(ArgumentError, 'user and revoked_by must be persisted Users')
      end
    end
  end

  describe '#execute' do
    context 'when the user approved devices' do
      let!(:grants) { [approved_grant(user), approved_grant(user)] }
      let!(:pending) { create(:oauth_device_grant) }
      let!(:approved_by_other_user) { approved_grant(other_user) }

      it 'deletes the grants the user approved and counts them', :aggregate_failures do
        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 2, failed_count: 0)
        expect(grant_model.all).to contain_exactly(pending, approved_by_other_user)
      end

      it 'deletes nothing on a second run', :aggregate_failures do
        service.execute

        expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 0)
        expect(grant_model.all).to contain_exactly(pending, approved_by_other_user)
      end

      it 'deletes a grant approved in another organization than the isolated one of the caller' do
        stub_current_data_context(organization: create(:organization, :isolated))

        expect(service.execute.payload).to eq(revoked_count: 2, failed_count: 0)
      end

      it 'leaves the grant another user approved for the same application' do
        same_application = create(:oauth_device_grant, resource_owner_id: other_user.id, user_code: nil,
          application: grants.first.application)

        service.execute

        expect(grant_model.all).to include(same_application)
      end

      it 'refuses to run inside a transaction and deletes nothing', :aggregate_failures do
        expect { ApplicationRecord.transaction { service.execute } }
          .to raise_error(described_class::InsideTransactionError)
        expect(grant_model.count).to eq(4)
      end

      it 'raises a failure of the log after the delete, and not as an incomplete run', :aggregate_failures do
        allow(Gitlab::AppLogger).to receive(:info).and_raise(IOError, 'log is closed')

        expect { service.execute }.to raise_error(IOError, 'log is closed')
        expect(grant_model.all).to contain_exactly(pending, approved_by_other_user)
      end

      it 'does not report a programming error in the delete as an incomplete run' do
        allow(grant_model).to receive(:delete_approved_by).and_raise(NoMethodError, 'a bug')

        expect { service.execute }.to raise_error(NoMethodError, 'a bug')
      end

      it 'logs the run once, with IDs and counts' do
        expect(Gitlab::AppLogger).to receive(:info).once.with(
          hash_including(
            'message' => 'Device grants revoked for user',
            Labkit::Fields::GL_USER_ID => user.id,
            'revoked_by_user_id' => revoked_by.id,
            'revoked_count' => 2,
            'failed_count' => 0
          )
        )

        service.execute
      end

      context 'when the delete fails' do
        before do
          allow(grant_model).to receive(:delete_approved_by).and_raise(ActiveRecord::QueryCanceled)
        end

        it 'tracks the error and reports the grants that are left', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).once
            .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id)

          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:revocation_incomplete)
          expect(response.message).to eq('Not all device grants were revoked')
          expect(response.payload).to eq(revoked_count: 0, failed_count: 2)
        end

        it 'logs the run as a warning' do
          expect(Gitlab::AppLogger).to receive(:warn).once.with(
            hash_including(
              'message' => 'Not all device grants were revoked for user',
              Labkit::Fields::GL_USER_ID => user.id,
              'revoked_count' => 0,
              'failed_count' => 2
            )
          )

          service.execute
        end

        it 'counts the grants left in another organization than the isolated one of the caller' do
          stub_current_data_context(organization: create(:organization, :isolated))

          expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 2)
        end

        it 'finishes on the next run' do
          service.execute
          allow(grant_model).to receive(:delete_approved_by).and_call_original

          expect(service.execute.payload).to eq(revoked_count: 2, failed_count: 0)
        end

        context 'when a device has collected the last grant in the meantime' do
          it 'is still an error: the failed delete has not shown that none was there', :aggregate_failures do
            grant_model.where(id: grants).delete_all

            response = service.execute

            expect(response).to be_error
            expect(response.payload).to eq(revoked_count: 0, failed_count: 0)
          end
        end

        context 'when the grants left cannot be counted either' do
          it 'tracks both errors and raises the second', :aggregate_failures do
            allow(grant_model).to receive(:count_approved_by).and_raise(ActiveRecord::ConnectionTimeoutError)

            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id).ordered
            expect(Gitlab::ErrorTracking).to receive(:track_exception)
              .with(an_instance_of(ActiveRecord::ConnectionTimeoutError), user_id: user.id).ordered

            expect { service.execute }.to raise_error(ActiveRecord::ConnectionTimeoutError)
          end
        end
      end
    end

    context 'when the user approved no device' do
      let!(:pending) { create(:oauth_device_grant) }

      it 'succeeds with zero counts and deletes nothing', :aggregate_failures do
        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 0, failed_count: 0)
        expect(grant_model.all).to contain_exactly(pending)
      end
    end
  end
end
