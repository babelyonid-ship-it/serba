# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::PersonalAccessTokens::RevokeAllForUserService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:owner) { create(:user) }
  let_it_be(:other_user) { create(:user) }

  subject(:service) { described_class.new(user, current_user: owner) }

  before do
    stub_const("#{described_class}::READ_LIMIT", 3)
    stub_const("#{described_class}::BATCH_SIZE", 2)
    stub_const("#{described_class}::BATCH_REST", 0)
  end

  def create_token(*traits, **attributes)
    create(:personal_access_token, *traits, user: user, **attributes)
  end

  def unrevoked_tokens(token_owner = user)
    PersonalAccessToken.for_user(token_owner).not_revoked
  end

  # @yield once, after the first read of the run has returned its IDs
  def after_first_read
    done = false

    allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_wrap_original do |original, *args, **kwargs|
      original.call(*args, **kwargs).tap do
        next if done

        done = true
        yield
      end
    end
  end

  describe '#initialize' do
    it 'refuses a missing user, whose owner filter would look for tokens without an owner' do
      expect { described_class.new(nil, current_user: owner) }.to raise_error(ArgumentError, /persisted/)
    end

    it 'refuses a user that is not persisted' do
      expect { described_class.new(build(:user), current_user: owner) }.to raise_error(ArgumentError, /persisted/)
    end

    it 'refuses a record that is not a user, whose ID would be read as the ID of a user' do
      expect { described_class.new(build_stubbed(:project, id: user.id), current_user: owner) }
        .to raise_error(ArgumentError, /persisted User/)
    end

    it 'refuses a missing current user' do
      expect { described_class.new(user, current_user: nil) }.to raise_error(ArgumentError, /current_user/)
    end
  end

  describe '#execute' do
    context 'when the user has tokens of every kind' do
      let!(:tokens) { [create_token, create_token, create_token] }
      let!(:revoked_token) { create_token(:revoked) }
      let!(:expired_token) { create_token(:expired) }
      let!(:impersonation_token) { create_token(:impersonation) }
      let!(:other_token) { create(:personal_access_token, user: other_user) }

      it 'revokes the tokens that still authenticate and counts them', :aggregate_failures do
        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
        expect(tokens.map(&:reload)).to all(be_revoked)
      end

      it 'leaves expired tokens, impersonation tokens and the tokens of other users', :aggregate_failures do
        service.execute

        expect(expired_token.reload).not_to be_revoked
        expect(impersonation_token.reload).not_to be_revoked
        expect(other_token.reload).not_to be_revoked
      end

      it 'does not write to a token that was already revoked' do
        expect { service.execute }.not_to change { revoked_token.reload.updated_at }
      end

      it 'revokes nothing on a second run and leaves the tokens as the first run wrote them', :aggregate_failures do
        service.execute

        expect { expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 0) }
          .not_to change { tokens.map { |token| token.reload.updated_at } }
      end

      it 'sends no email, records no audit event and queues no job', :aggregate_failures do
        expect(NotificationService).not_to receive(:new)
        expect(Gitlab::Audit::Auditor).not_to receive(:audit)

        expect { expect { service.execute }.not_to have_enqueued_mail }
          .not_to change { Sidekiq::Worker.jobs.size }
      end

      it 'logs the run once, with user IDs and counts only' do
        expect(Gitlab::AppLogger).to receive(:info).once.with({
          Labkit::Fields::CLASS_NAME => described_class.name,
          'message' => 'Personal access tokens revoked for user',
          Labkit::Fields::GL_USER_ID => user.id,
          'revoked_by_user_id' => owner.id,
          'revoked_count' => 3,
          'failed_count' => 0
        })

        service.execute
      end

      it 'leaves the other credentials of the user', :aggregate_failures do
        oauth_token = create(:oauth_access_token, resource_owner: user)
        key = create(:key, user: user)

        service.execute

        expect(oauth_token.reload).not_to be_revoked
        expect(Key.find_by_id(key.id)).to be_present
      end
    end

    context 'when the user has no tokens' do
      it 'succeeds with zero counts and writes nothing', :aggregate_failures do
        expect(PersonalAccessToken).not_to receive(:revoke_unrevoked_for_user)

        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 0, failed_count: 0)
      end
    end

    context 'when the user has only revoked and expired tokens' do
      it 'succeeds with zero counts and leaves the expired token unrevoked', :aggregate_failures do
        create_token(:revoked)
        expired_token = create_token(:expired)

        expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 0)
        expect(expired_token.reload).not_to be_revoked
      end
    end

    describe 'which users and tokens it takes' do
      it 'revokes a token without an expiry date and one whose revoked column is NULL', :aggregate_failures do
        create_token.update_column(:expires_at, nil)
        create_token.update_column(:revoked, nil)

        expect(service.execute.payload).to eq(revoked_count: 2, failed_count: 0)
        expect(unrevoked_tokens).to be_empty
      end

      it 'revokes a token that still authenticates today on an instance east of UTC', :aggregate_failures do
        utc_date = 2.days.from_now.utc.to_date

        Time.use_zone('Asia/Kolkata') do
          travel_to(utc_date.in_time_zone('UTC').change(hour: 22)) do
            token = create_token(expires_at: utc_date + 1)

            expect(token).not_to be_expired
            expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
          end
        end
      end

      it 'revokes the newest token of a rotated chain and leaves the rotated one as it was', :aggregate_failures do
        rotated = create_token
        newest = PersonalAccessTokens::RotateService.new(user, rotated).execute.payload[:personal_access_token]

        expect { expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0) }
          .not_to change { rotated.reload.updated_at }
        expect(newest.reload).to be_revoked
      end

      it 'revokes a granular token and keeps its scopes', :aggregate_failures do
        boundary = Authz::Boundary.for(create(:project))
        granular = create(:granular_pat, user: user, boundary: boundary, permissions: :create_work_item)

        expect { service.execute }
          .not_to change { granular.personal_access_token_granular_scopes.count }.from(1)
        expect(granular.reload).to be_revoked
      end

      it 'revokes a token in another organization than the isolated one the job runs in', :aggregate_failures do
        token = create_token(organization: create(:organization))
        stub_current_data_context(organization: create(:organization, :isolated))

        expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
        expect(Gitlab::Database::DataIsolation::ScopeHelper.without_data_isolation { token.reload }).to be_revoked
      end

      it 'revokes the tokens of a blocked user' do
        blocked_user = create(:user, :blocked)
        token = create(:personal_access_token, user: blocked_user)

        described_class.new(blocked_user, current_user: owner).execute

        expect(token.reload).to be_revoked
      end

      it 'revokes the tokens of whatever user it is given, a bot included' do
        bot = create(:user, :project_bot)
        token = create(:personal_access_token, user: bot)

        described_class.new(bot, current_user: owner).execute

        expect(token.reload).to be_revoked
      end
    end

    describe 'batching' do
      using RSpec::Parameterized::TableSyntax

      where(:count, :updates, :reads) do
        2 | 1 | 2
        3 | 2 | 2
        4 | 3 | 3
        7 | 5 | 4
      end

      with_them do
        it 'revokes every token, rests after each update, and ends on a read that finds nothing',
          :aggregate_failures do
          create_list(:personal_access_token, count, user: user)

          expect(PersonalAccessToken).to receive(:revocable_ids_for_user).exactly(reads).times.and_call_original
          expect(PersonalAccessToken).to receive(:revoke_unrevoked_for_user).exactly(updates).times.and_call_original
          expect(service).to receive(:sleep).with(described_class::BATCH_REST).exactly(updates).times

          expect(service.execute.payload).to eq(revoked_count: count, failed_count: 0)
          expect(unrevoked_tokens).to be_empty
        end
      end
    end

    describe 'tokens that change during the run' do
      it 'revokes a token created after a read', :aggregate_failures do
        create_token
        after_first_read { create_token }

        response = service.execute

        expect(response).to be_success
        expect(response.payload).to eq(revoked_count: 2, failed_count: 0)
        expect(unrevoked_tokens).to be_empty
      end

      it 'does not count a token that someone else revoked between the read and the update', :aggregate_failures do
        tokens = [create_token, create_token]
        after_first_read { tokens.first.revoke! }

        expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
      end

      it 'reads once more when another run revoked everything it had read', :aggregate_failures do
        create_token
        create_token
        other_run = described_class.new(user, current_user: owner)
        other_response = nil
        after_first_read { other_response = other_run.execute }

        response = service.execute

        expect(response).to be_success
        expect(response.payload[:revoked_count]).to eq(0)
        expect(other_response.payload[:revoked_count]).to eq(2)
        expect(PersonalAccessToken).to have_received(:revocable_ids_for_user).exactly(4).times
      end

      context 'when a token is created after every read' do
        before do
          stub_const("#{described_class}::MAX_READS", 3)
          create_token

          allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_wrap_original do |original, *args, **opts|
            original.call(*args, **opts).tap { create_token }
          end
        end

        it 'stops at the read limit and reports what is left', :aggregate_failures do
          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:revocation_incomplete)
          expect(response.message).to eq(described_class::INCOMPLETE_MESSAGE)
          expect(response.payload).to eq(revoked_count: 3, failed_count: 1)
        end

        it 'logs the run as a warning' do
          expect(Gitlab::AppLogger).to receive(:warn).once.with(
            hash_including(
              'message' => 'Not all personal access tokens were revoked for user',
              'revoked_count' => 3,
              'failed_count' => 1
            )
          )

          service.execute
        end
      end
    end

    describe 'where it runs' do
      it 'refuses to run inside a transaction and revokes nothing', :aggregate_failures do
        create_token

        expect { ApplicationRecord.transaction { service.execute } }
          .to raise_error(described_class::InsideTransactionError)
        expect(unrevoked_tokens.count).to eq(1)
      end

      context 'with the primary' do
        let(:session) { ::Gitlab::Database::LoadBalancing::SessionMap.current(PersonalAccessToken.load_balancer) }
        let(:primary_in_use) { [] }

        before do
          allow(session).to receive(:use_primary).and_wrap_original do |original, &block|
            primary_in_use << true
            original.call(&block)
          ensure
            primary_in_use.clear
          end
        end

        it 'reads from the primary' do
          expect(PersonalAccessToken).to receive(:revocable_ids_for_user).and_wrap_original do |original, *args, **opts|
            expect(primary_in_use).to be_present

            original.call(*args, **opts)
          end

          service.execute
        end

        it 'counts the tokens left on the primary and reports that count' do
          create_token
          allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_raise(ActiveRecord::QueryCanceled)
          expect(PersonalAccessToken).to receive(:revocable_count_for_user).and_wrap_original do |original, *args|
            expect(primary_in_use).to be_present

            original.call(*args)
          end

          expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 1)
        end
      end
    end

    describe 'failures' do
      let!(:tokens) { create_list(:personal_access_token, 3, user: user) }

      context 'when an update fails partway' do
        before do
          calls = 0

          allow(PersonalAccessToken).to receive(:revoke_unrevoked_for_user).and_wrap_original do |original, *args|
            calls += 1
            raise ActiveRecord::QueryCanceled, 'statement timeout in the second update' if calls == 2

            original.call(*args)
          end
        end

        it 'reports what it revoked and what is left, and tracks the error once', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).once.with(
            an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, revoked_count: 2
          )

          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:revocation_incomplete)
          expect(response.payload).to eq(revoked_count: 2, failed_count: 1)
        end

        it 'finishes on the next run', :aggregate_failures do
          service.execute
          allow(PersonalAccessToken).to receive(:revoke_unrevoked_for_user).and_call_original

          expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
          expect(unrevoked_tokens).to be_empty
        end
      end

      context 'when one update is the victim of a deadlock, or runs into a lock timeout' do
        where(:error) { [[ActiveRecord::Deadlocked], [ActiveRecord::LockWaitTimeout]] }

        with_them do
          before do
            calls = 0

            allow(PersonalAccessToken).to receive(:revoke_unrevoked_for_user).and_wrap_original do |original, *args|
              calls += 1
              raise error, 'in the first update' if calls == 1

              original.call(*args)
            end
          end

          it 'tracks it, goes on, and revokes the tokens of that update on the next read', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_exception).once.with(
              an_instance_of(error), user_id: user.id
            )

            response = service.execute

            expect(response).to be_success
            expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
            expect(unrevoked_tokens).to be_empty
          end
        end
      end

      context 'when the tokens exactly fill the last allowed read' do
        it 'succeeds: the count of tokens left stands in for the read that finds nothing', :aggregate_failures do
          stub_const("#{described_class}::MAX_READS", 1)

          response = service.execute

          expect(response).to be_success
          expect(response.payload).to eq(revoked_count: 3, failed_count: 0)
        end
      end

      context 'when an update fails after someone else revoked the tokens it had read' do
        it 'is still an error with nothing left: the run saw no read that found nothing', :aggregate_failures do
          after_first_read { unrevoked_tokens.update_all(revoked: true) }
          allow(PersonalAccessToken).to receive(:revoke_unrevoked_for_user).and_raise(ActiveRecord::QueryCanceled)

          expect(Gitlab::ErrorTracking).to receive(:track_exception).once.with(
            an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, revoked_count: 0
          )

          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:revocation_incomplete)
          expect(response.payload).to eq(revoked_count: 0, failed_count: 0)
        end
      end

      context 'when the first read fails' do
        it 'reports that nothing was revoked and how many tokens are left', :aggregate_failures do
          allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_raise(ActiveRecord::QueryCanceled)

          response = service.execute

          expect(response).to be_error
          expect(response.payload).to eq(revoked_count: 0, failed_count: 3)
        end
      end

      context 'when the run fails in an isolated organization and a token is left in another one' do
        it 'counts the token that is left', :aggregate_failures do
          unrevoked_tokens.update_all(organization_id: create(:organization).id)
          stub_current_data_context(organization: create(:organization, :isolated))
          allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_raise(ActiveRecord::QueryCanceled)

          expect(service.execute.payload).to eq(revoked_count: 0, failed_count: 3)
        end
      end

      context 'when the tokens left cannot be counted either' do
        it 'tracks both errors with what was revoked, and raises the second', :aggregate_failures do
          allow(PersonalAccessToken).to receive(:revocable_ids_for_user).and_raise(ActiveRecord::QueryCanceled)
          allow(PersonalAccessToken).to receive(:revocable_count_for_user).and_raise(ArgumentError, 'count failed')

          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(an_instance_of(ActiveRecord::QueryCanceled), user_id: user.id, revoked_count: 0).ordered
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(an_instance_of(ArgumentError), user_id: user.id, revoked_count: 0).ordered

          expect { service.execute }.to raise_error(ArgumentError, 'count failed')
        end
      end
    end
  end
end
