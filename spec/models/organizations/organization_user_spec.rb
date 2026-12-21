# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::OrganizationUser, feature_category: :organization do
  using RSpec::Parameterized::TableSyntax

  describe 'associations' do
    it { is_expected.to belong_to(:organization).inverse_of(:organization_users).required }
    it { is_expected.to belong_to(:user).inverse_of(:organization_users).required }
  end

  describe 'validations' do
    subject { build(:organization_user) }

    it { is_expected.to define_enum_for(:access_level).with_values(described_class.access_levels) }
    it { is_expected.to validate_presence_of(:access_level) }
    it { is_expected.to validate_uniqueness_of(:user).scoped_to(:organization_id) }

    it 'does not allow invalid enum value' do
      expect { build(:organization_user, access_level: '_invalid_') }.to raise_error(ArgumentError)
    end

    context 'when changing access level of owner' do
      let_it_be_with_reload(:owner) { create(:organization_owner, organization: create(:organization)) }

      context 'when user is the last owner' do
        context 'when assigning lower access level' do
          it 'raises validation error' do
            error_message = _(
              'Validation failed: You cannot change the access of the last owner from the organization'
            )

            expect { owner.update!(access_level: 'default') }
              .to raise_error(ActiveRecord::RecordInvalid, error_message)
          end
        end

        context 'when assigning access to same level' do
          it 'does not raise validation error' do
            expect { owner.update!(access_level: 'owner') }.not_to raise_error
          end
        end
      end

      context 'when organization has multiple owners' do
        let_it_be(:other_owner) { create(:organization_owner, organization: owner.organization) }

        it 'does not raise validation error' do
          expect { owner.update!(access_level: 'default') }.not_to raise_error
        end
      end

      context 'when the only other owner belongs to a user who cannot sign in' do
        let_it_be(:blocked_owner) do
          create(:organization_owner, organization: owner.organization, user: create(:user, :blocked))
        end

        it 'raises validation error, because that owner cannot hold the organization' do
          error_message = _(
            'Validation failed: You cannot change the access of the last owner from the organization'
          )

          expect { owner.update!(access_level: 'default') }
            .to raise_error(ActiveRecord::RecordInvalid, error_message)
        end
      end
    end

    context 'on destroy' do
      let(:user) { create(:user, organizations: []) }

      subject(:organization_user) { create(:organization_user, user: user) }

      it 'prevents user leaving their home organization' do
        expect { organization_user.destroy! }.to raise_error(ActiveRecord::RecordNotDestroyed)

        expect(described_class.exists?(organization_user.id)).to be(true)
        expect(organization_user.errors[:base]).to include(_('You cannot delete a user from their home organization'))
      end

      context 'when user is in multiple organizations' do
        let!(:other_organization_user) { create(:organization_user, organization: create(:organization), user: user) }

        it 'prevents user leaving their home organization' do
          expect { organization_user.destroy! }.to raise_error(ActiveRecord::RecordNotDestroyed)

          expect(organization_user.errors[:base]).to include(_('You cannot delete a user from their home organization'))
        end

        it 'does not prevent user from leaving another organization' do
          organization_user

          other_organization_user.destroy!

          expect(described_class.exists?(other_organization_user.id)).to be(false)
          expect(other_organization_user.errors[:base]).to be_empty
        end
      end

      context 'when the user is not loaded' do
        subject(:organization_user) { create(:organization_user, :without_common_organization, user: user) }

        it 'does not block the destroy' do
          organization_user.user = nil

          expect { organization_user.destroy! }.not_to raise_error
        end
      end

      context 'when the home organization record is missing' do
        subject(:organization_user) { create(:organization_user, :without_common_organization, user: user) }

        it 'prevents user leaving all organizations' do
          expect { organization_user.destroy! }.to raise_error(ActiveRecord::RecordNotDestroyed)

          expect(organization_user.errors[:base]).to include(_('A user must associate with at least one organization'))
        end
      end

      context 'when user is destroyed' do
        it 'destroys the organization_user record' do
          organization_user_id = organization_user.id

          user.destroy!

          expect(described_class.exists?(organization_user_id)).to be_falsy
        end
      end
    end
  end

  context 'with foreign key on organization_users.organization_id' do
    let!(:organization) { create(:organization) }
    let!(:organization_user) { create(:organization_user, organization: organization) }

    context 'and organization is attempted to be destroyed' do
      it 'prevents destroying the organization' do
        expect { organization.destroy! }.to raise_error(ActiveRecord::StatementInvalid)
      end
    end
  end

  describe 'scopes' do
    describe '.owners' do
      it 'returns the owners of the organization' do
        organization_user = create(:organization_user, :owner)
        create(:organization_user)

        expect(described_class.owners).to match([organization_user])
      end
    end

    describe '.in_organization' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:organization_users) { create_pair(:organization_user, organization: organization) }

      before do
        create(:organization_user)
      end

      subject { described_class.in_organization(organization) }

      it { is_expected.to match_array(organization_users) }
    end

    describe '#with_active_users' do
      let_it_be(:active_organization_user) { create(:organization_user) }
      let_it_be(:inactive_organization_user) do
        create(:organization_user) do |org_user|
          org_user.user.block!
        end
      end

      subject(:active_user) { described_class.with_active_users }

      it { is_expected.to include(active_organization_user).and exclude(inactive_organization_user) }
    end

    describe '.with_matching_users' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:matching_users) { create_list(:user, 2, organizations: [], name: 'Ann Matching') }
      let_it_be(:outside_user) { create(:user, organizations: [], name: 'Cid Matching') }
      let_it_be(:matching_organization_users) do
        matching_users.map { |user| create(:organization_user, organization: organization, user: user) }
      end

      let(:users) { User.search('matching', use_minimum_char_limit: true).without_order }
      let(:limit) { 10 }

      before_all do
        create(:organization_user, organization: organization)
        create(:organization_user, user: outside_user)
      end

      subject(:scope) { described_class.in_organization(organization).with_matching_users(users, limit: limit) }

      it { is_expected.to match_array(matching_organization_users) }

      it 'does not order, so a large organization can start from the users trigram indexes' do
        expect(scope.to_sql).not_to include('ORDER BY')
      end

      context 'when more members match than the limit' do
        let(:limit) { 1 }

        it { is_expected.to have_attributes(size: 1).and(all(be_in(matching_organization_users))) }
      end
    end

    describe '.newest_first_among' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:users) { create_list(:user, 3, organizations: []) }
      let_it_be(:organization_users) do
        users.reverse.map { |user| create(:organization_user, organization: organization, user: user) }
      end

      let(:matches) { described_class.in_organization(organization).limit(10) }

      subject(:scope) { described_class.newest_first_among(matches, organization) }

      it 'returns the matches, newest user first' do
        expect(scope).to eq(organization_users)
      end

      it 'pages on user_id outside the matches, so the cursor cannot change their plan', :aggregate_failures do
        order = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(scope)
        next_page = order.apply_cursor_conditions(scope, { 'user_id' => users.last.id })

        expect(next_page.to_sql).to match(/LIMIT 10\) organization_users WHERE .*"user_id" < #{users.last.id}/)
        expect(next_page).to eq(organization_users.last(2))
      end

      it 'works with .matched_users_after' do
        expect(scope.matched_users_after(users.first.id)).to eq(organization_users.first(2).reverse)
      end

      it 'pages .matched_users_after on user_id without joining users' do
        expect(scope.matched_users_after(users.first.id).to_sql)
          .to include(%("organization_users"."user_id" > #{users.first.id}))
          .and exclude('JOIN "users"')
      end

      context 'when the matches have no LIMIT' do
        let(:matches) { described_class.in_organization(organization) }

        it 'raises' do
          expect { scope }.to raise_error(ArgumentError, 'matches must have a LIMIT')
        end
      end
    end

    describe '.matched_users_after' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:users) { create_list(:user, 3, organizations: []) }
      let_it_be(:organization_users) do
        users.reverse.map { |user| create(:organization_user, organization: organization, user: user) }
      end

      subject(:scope) do
        described_class.in_organization(organization)
          .with_matching_users_newest_first(User.all)
          .matched_users_after(users.first.id)
      end

      it 'returns the records with a higher user id, oldest user first' do
        expect(scope).to eq(organization_users.first(2).reverse)
      end

      it 'puts the cursor on users.id, so it is an index condition on users_pkey' do
        expect(scope.to_sql).to include(%("users"."id" > #{users.first.id}))
      end

      it 'joins users itself, once', :aggregate_failures do
        expect(described_class.in_organization(organization).matched_users_after(users.first.id))
          .to eq(organization_users.first(2).reverse)
        expect(scope.to_sql.scan('INNER JOIN "users"').size).to eq(1)
      end
    end

    describe '.by_user' do
      let_it_be_with_refind(:user) { create(:user, organizations: []) }
      let_it_be_with_reload(:another_user) { create(:user, organizations: []) }
      let_it_be_with_reload(:organization_1) { create(:organization, users: [user]) }
      let_it_be_with_reload(:organization_2) { create(:organization, users: [user, another_user]) }
      let_it_be(:organization_3) { create(:organization, users: [another_user]) }

      subject(:scope_by_user) { described_class.by_user(user) }

      it 'returns the records for the user' do
        expect(scope_by_user.map(&:organization)).to contain_exactly(
          organization_1, organization_2
        )
      end
    end

    describe '.preload_users' do
      it 'preloads the users' do
        organization_user = create(:organization_user)

        record = described_class.preload_users.find(organization_user.id)

        expect(record.association(:user)).to be_loaded
      end
    end
  end

  it_behaves_like 'having unique enum values'

  describe '.update_home_organization_record_for' do
    let_it_be(:organization) { create(:organization) }
    let_it_be_with_refind(:user) { create(:user, organization: organization, organizations: []) }
    let_it_be(:user_id) { user.id }
    let(:user_is_admin) { false }

    subject(:update_home_organization_record) do
      described_class.update_home_organization_record_for(user, user_is_admin: user_is_admin)
    end

    context 'when record does not exist yet' do
      it 'creates record with correct attributes' do
        expect { update_home_organization_record }.to change { described_class.count }.by(1)
        expect(described_class.member?(organization, user)).to be(true)
      end
    end

    context 'when entry already exists' do
      let_it_be(:organization_user) do
        create(:organization_user, user: user, organization: organization)
      end

      it 'does not create or update existing record' do
        expect { update_home_organization_record }.not_to change { described_class.count }
      end

      context 'when access_level changes' do
        let(:user_is_admin) { true }

        it 'changes access_level on the existing record' do
          expect(described_class.owner?(organization, user)).to be(false)

          expect { update_home_organization_record }.not_to change { described_class.count }

          expect(described_class.owner?(organization, user)).to be(true)
        end
      end
    end

    describe 'Organization Administrator role sync' do
      before do
        allow(Authz::Organizations::OwnerRoleSync).to receive(:enabled?).and_return(true)
      end

      context 'when the record changes from owner to default' do
        let_it_be(:other_owner) { create(:organization_owner, organization: organization) }
        let_it_be(:organization_user) { create(:organization_owner, user: user, organization: organization) }

        it 'enqueues RevokeOwnerRoleWorker with the user as the acting user' do
          expect(Authz::Organizations::RevokeOwnerRoleWorker).to receive(:perform_async)
            .with(organization.id, user.id, user.id)

          update_home_organization_record
        end

        context 'when the owner role sync is unavailable' do
          before do
            allow(Authz::Organizations::OwnerRoleSync).to receive(:enabled?).and_return(false)
          end

          it 'does not enqueue RevokeOwnerRoleWorker' do
            expect(Authz::Organizations::RevokeOwnerRoleWorker).not_to receive(:perform_async)

            update_home_organization_record
          end
        end
      end

      # The grant worker never turns an admin's home organization row into a
      # tuple, so there is nothing to enqueue when the record becomes owner.
      context 'when the record changes from default to owner' do
        let_it_be(:organization_user) { create(:organization_user, user: user, organization: organization) }

        let(:user_is_admin) { true }

        it 'does not enqueue a worker', :aggregate_failures do
          expect(Authz::Organizations::GrantOwnerRoleWorker).not_to receive(:perform_async)
          expect(Authz::Organizations::RevokeOwnerRoleWorker).not_to receive(:perform_async)

          update_home_organization_record
        end
      end

      context 'when the record is already default' do
        let_it_be(:organization_user) { create(:organization_user, user: user, organization: organization) }

        it 'does not enqueue RevokeOwnerRoleWorker' do
          expect(Authz::Organizations::RevokeOwnerRoleWorker).not_to receive(:perform_async)

          update_home_organization_record
        end
      end

      context 'when the record is created' do
        it 'does not enqueue RevokeOwnerRoleWorker' do
          expect(Authz::Organizations::RevokeOwnerRoleWorker).not_to receive(:perform_async)

          update_home_organization_record
        end
      end
    end
  end

  describe '.home_organization_access_level' do
    subject { described_class.home_organization_access_level(user_is_admin: user_is_admin) }

    context 'when user is admin' do
      let(:user_is_admin) { true }

      it { is_expected.to eq(:owner) }
    end

    context 'when user is not admin' do
      let(:user_is_admin) { false }

      it { is_expected.to eq(:default) }
    end
  end

  describe '.create_organization_record_for' do
    let_it_be(:organization) { create(:organization) }
    let_it_be_with_refind(:user) { create(:user, organizations: []) }
    let_it_be(:user_id) { user.id }
    let_it_be(:organization_id) { organization.id }

    subject(:create_organization_record) do
      described_class.create_organization_record_for(user_id, organization_id)
    end

    context 'when record already exists' do
      let_it_be(:existing_record) do
        create(:organization_user, :owner, organization_id: organization_id, user_id: user_id)
      end

      it 'does not change the existing record access_level' do
        expect { create_organization_record }.not_to change { described_class.count }
        expect(described_class.owner?(organization, user)).to be(true)
      end
    end

    context 'when no existing record exists' do
      it 'creates a new record with default access_level' do
        expect { create_organization_record }.to change { described_class.count }.by(1)
        expect(described_class.member?(organization, user)).to be(true)
        expect(described_class.owner?(organization, user)).to be(false)
      end
    end
  end

  describe '#last_owner?' do
    subject(:last_owner?) { organization_user.last_owner? }

    context 'when user is not the owner' do
      let(:organization_user) { build(:organization_user) }

      it { is_expected.to be(false) }
    end

    context 'when user is the owner' do
      let_it_be_with_reload(:organization_user) { create(:organization_owner) }
      let_it_be(:organization) { organization_user.organization }

      context 'when another owner does not exist' do
        it { is_expected.to be(true) }
      end

      context 'when another owner exists' do
        let_it_be_with_reload(:another_owner) { create(:organization_owner, organization: organization) }

        where(:current_owner_active?, :another_owner_active?, :last_owner?) do
          true  | true  | false
          true  | false | true
          false | true  | false
          false | false | false
        end

        with_them do
          before do
            organization_user.user.block! unless current_owner_active?
            another_owner.user.block! unless another_owner_active?
          end

          it { is_expected.to eq(last_owner?) }
        end
      end
    end
  end

  describe '.member_ids_among' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:member) { create(:user) }
    let_it_be(:other_member) { create(:user) }
    let_it_be(:non_member) { create(:user) }

    before_all do
      create(:organization_user, organization: organization, user: member)
      create(:organization_user, organization: organization, user: other_member)
      create(:organization_user, organization: other_organization, user: non_member)
    end

    it 'returns only the given ids that are members of the organization' do
      ids = [member.id, other_member.id, non_member.id]

      expect(described_class.member_ids_among(organization, ids)).to match_array([member.id, other_member.id])
    end

    it 'ignores members of the organization that were not asked about' do
      expect(described_class.member_ids_among(organization, [member.id])).to eq([member.id])
    end

    it 'returns an empty array without querying when no ids are given' do
      expect(described_class).not_to receive(:in_organization)

      expect(described_class.member_ids_among(organization, [])).to eq([])
    end

    it 'answers a batch in a single query' do
      ids = [member.id, other_member.id, non_member.id]

      expect { described_class.member_ids_among(organization, ids) }
        .not_to exceed_query_limit(1)
    end
  end

  describe '.delete_for_organization' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:other_membership) { create(:organization_user, organization: other_organization) }

    before_all do
      # Two full batches of 2 and a partial last batch of 1.
      create_list(:organization_user, 5, organization: organization)
    end

    before do
      stub_const("#{described_class}::DELETE_BATCH_SIZE", 2)
    end

    it 'deletes every membership of the organization across batches' do
      expect { described_class.delete_for_organization(organization) }
        .to change { described_class.in_organization(organization).count }.from(5).to(0)
    end

    it 'keeps memberships of other organizations' do
      described_class.delete_for_organization(organization)

      expect(described_class.exists?(other_membership.id)).to be(true)
    end

    it 'forgets the cached owner user ids', :request_store do
      create(:organization_user, :owner, organization: organization)
      described_class.owner_user_ids(organization)

      described_class.delete_for_organization(organization)

      expect(described_class.owner_user_ids(organization)).to be_empty
    end
  end

  describe '.without_home_organization_check' do
    let_it_be(:user) { create(:user) }
    let_it_be(:other_user) { create(:user) }

    let(:home_membership) { described_class.find_by!(user: user, organization: user.organization) }
    let(:other_home_membership) do
      described_class.find_by!(user: other_user, organization: other_user.organization)
    end

    def skip_setting
      described_class.connection.select_value(
        "SELECT current_setting('#{described_class::SKIP_HOME_ORGANIZATION_USER_CHECK}', true)"
      )
    end

    it 'lets a home membership be deleted inside the block' do
      expect { described_class.without_home_organization_check { home_membership.delete } }
        .to change { described_class.exists?(home_membership.id) }.from(true).to(false)
    end

    it 'turns the setting off again after the block' do
      described_class.without_home_organization_check { expect(skip_setting).to eq('true') }

      expect(skip_setting).to be_blank
    end

    it 'blocks deleting a home membership after the block' do
      described_class.without_home_organization_check { nil }

      expect { other_home_membership.delete }
        .to raise_error(ActiveRecord::StatementInvalid, /home Organization membership is not allowed/)
    end

    it 'returns the value of the block' do
      expect(described_class.without_home_organization_check { :result }).to eq(:result)
    end

    it 'raises outside a transaction, where the setting would not reach the deletes' do
      allow(described_class.connection).to receive(:transaction_open?).and_return(false)

      expect { described_class.without_home_organization_check { nil } }
        .to raise_error(ArgumentError, 'Run inside the organization destroy transaction')
    end
  end

  describe '.member?' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:user) { create(:user) }

    subject { described_class.member?(organization, user) }

    context 'when user is an organization user' do
      before do
        create :organization_user, organization: organization, user: user
      end

      it { is_expected.to be true }
    end

    context 'when user is not an organization user' do
      it { is_expected.to be false }
    end
  end

  describe '.owner?' do
    let_it_be(:organization) { create(:organization) }
    let_it_be_with_reload(:user) { create(:user) }

    subject { described_class.owner?(organization, user) }

    context 'when user is an owner' do
      before do
        create(:organization_user, :owner, organization: organization, user: user)
      end

      it { is_expected.to be true }
    end

    context 'when user is not an owner' do
      before do
        create(:organization_user, organization: organization, user: user)
      end

      it { is_expected.to be false }
    end

    context 'when user is not an organization user' do
      it { is_expected.to be false }
    end
  end

  describe '.owner_user_ids' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:owners) { create_list(:organization_user, 3, :owner, organization: organization) }
    let_it_be(:other_owner) { create(:organization_user, :owner, organization: other_organization) }

    before_all do
      create(:organization_user, organization: organization)
    end

    it 'returns the owner user ids' do
      expect(described_class.owner_user_ids(organization)).to match_array(owners.map(&:user_id))
    end

    it 'caches the result in the request store', :request_store do
      described_class.owner_user_ids(organization)

      expect { described_class.owner_user_ids(organization) }.not_to exceed_query_limit(0)
    end

    it 'returns separate results for each organization', :request_store, :aggregate_failures do
      expect(described_class.owner_user_ids(organization)).to match_array(owners.map(&:user_id))
      expect(described_class.owner_user_ids(other_organization)).to contain_exactly(other_owner.user_id)
    end

    context 'when owners change in the same request', :request_store do
      it 'includes a new owner' do
        described_class.owner_user_ids(organization)
        new_owner = create(:organization_user, :owner, organization: organization)

        expect(described_class.owner_user_ids(organization)).to include(new_owner.user_id)
      end

      context 'with an existing owner' do
        let!(:owner) do
          create(:organization_user, :owner, organization: organization,
            user: create(:user, organization: other_organization))
        end

        before do
          described_class.owner_user_ids(organization)
        end

        it 'drops a demoted owner' do
          owner.update!(access_level: :default)

          expect(described_class.owner_user_ids(organization)).not_to include(owner.user_id)
        end

        it 'drops a removed owner' do
          owner.destroy!

          expect(described_class.owner_user_ids(organization)).not_to include(owner.user_id)
        end
      end
    end
  end

  describe '.membership_for' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:user) { create(:user) }

    subject { described_class.membership_for(organization, user) }

    context 'when the user is a member of the organization' do
      let_it_be(:organization_user) do
        create(:organization_user, organization: organization, user: user)
      end

      it { is_expected.to eq(organization_user) }
    end

    context 'when the user is not a member of the organization' do
      it { is_expected.to be_nil }
    end
  end

  describe '.create_owner' do
    let_it_be(:organization) { create(:organization) }
    let_it_be_with_reload(:user) { create(:user) }

    before_all do
      described_class.create_owner(organization, user)
    end

    it 'adds user as an owner', quarantine: 'https://gitlab.com/gitlab-org/gitlab/-/issues/463107' do
      expect(described_class.owner?(organization, user)).to be(true)
    end

    it 'creates the record in the organization with the owner access level' do
      expect(described_class.membership_for(organization, user)).to have_attributes(
        organization_id: organization.id,
        access_level: 'owner'
      )
    end
  end
end
